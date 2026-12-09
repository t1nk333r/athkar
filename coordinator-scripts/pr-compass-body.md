The Qibla screen no longer claims alignment or plays the alignment haptic from an invalid, failed, stopped, stale or uncalibrated compass reading. The haptic follows the existing haptics setting and plays once for each real turn onto the Qibla. This is follow-up task 008 from `plans/`.

It is stacked on #20, which sits on #19 and #18. Merge them in order.

## Behaviour

- **Valid headings only.** A heading counts only while the compass runs, with finite accuracy of at least 0 and a direction in 0–360°. True north is preferred. Without a location fix, the screen falls back to magnetic north and says so.
  - An invalid heading or `CLError.headingFailure` clears the reading until the next valid heading.
  - Stopping the compass also clears it, and headings that arrive afterwards are ignored.
  - Location errors lose only true north.
- **No claim while calibrating** (user decision, 2026-10-17). While accuracy is worse than 20° the screen shows only «القبلة على … من الشمال»: no «أنت متجه إلى القبلة», no turn instruction, no aligned colour, no haptic. The dial still turns and the calibration note still shows. Exactly 20° counts as calibrated.
- **Haptic once per turn.** The haptic re-arms only on a confident reading that points away from the Qibla. Losing the reading, an invalid heading, a calibration dip or a return from the background at the same angle doesn't replay it. It never plays with haptics off.
- **Lifecycle.** The compass stops on `.background` and restarts on `.active`. It doesn't stop on `.inactive`, so the system calibration overlay keeps working. The screen still never asks for location.
- **Unchanged:** Qibla bearing maths, the 3° tolerance, the calibration and magnetic-north notes, and every Arabic string.
- **Structure.** All of this runs through one platform-free policy, `ios/Athkar/Qibla/HeadingReading.swift`: `facing(bearing:)` drives status, colours, accessibility label and haptic, and `note(compassAvailable:)` picks the note. The portable target admits that single file; `DeviceHeading.swift` and `QiblaView.swift` stay excluded.

## Provenance and review

These are the reviewed author commits, replayed onto #20's head `5270541`. The only conflict was the portable source list in `ios/Package.swift`, which now keeps `OneShotLocationRequest.swift`, `App/SettingsModel.swift` and `Qibla/HeadingReading.swift`. The other seven files are byte-identical to the reviewed head `fe6a832`, and the second commit's patch ID is unchanged.

| Commit | Original | Author | Independent review |
| --- | --- | --- | --- |
| c98c236 | ebfaa07 | Claude Opus 5.5 | DeepSeek V4.1 Flash, approved 2026-10-17 |
| 1690ced | fe6a832 | Claude Opus 5.5 | DeepSeek V4.1 Flash, delta ebfaa07..fe6a832 approved 2026-10-17 |

## Linux evidence at 1690ced

Run on Luna with Swift 6.4, `--jobs 2`, and runner-owned shared and project lane locks.

- Portable XCTest Debug: 62 tests passed, 0 failures. That includes 13 `QiblaHeadingTests` and the 49 from #20.
- Portable XCTest Release: the same 62 passed, 0 failures.
- AthkarCore Swift Testing: 120 tests in 25 suites passed, including `QiblaTests`.
- iOS SDK app compilation: passed, with `HeadingReading`, `DeviceHeading`, `QiblaView` and `HomeView` built as arm64 iOS.
- iOS SDK test build: `DeviceHeadingTests` compiled and the test bundle linked, then `CopySwiftLibs` failed with `Passed --strip-bitcode without --strip-bitcode-tool.` This is the packaging failure documented in #18. Zero iOS tests ran.
- `git diff --check` and both content checks passed.

Red runs:
- First round, against unchanged behaviour: 7 of 9 `QiblaHeadingTests` failed.
- Second round, with the new API surface but the first round's semantics: 4 of 13 failed. Those were the calibration gate, unknown readings leaving the haptic armed, a calibrating reading playing it, and replay after a lost reading.

## Draft and BLOCKED

Required iOS runtime cases that haven't run (device access is tracked in #4):

- `DeviceHeadingTests`: compiled and linked, never run.
  - `testInvalidAccuracyPublishesNoHeading`
  - `testMagneticHeadingWithoutALocationFix`
  - `testOnlyAHeadingFailureDropsTheReading`
  - `testStoppingDropsTheReadingAndIgnoresLateHeadings`
- `QiblaUITests`: not compiled by any Linux route.
  - `testBearingFromTheStoredLocation`
  - `testCompassRestartsWithoutAskingForLocation`. The simulator has no compass, so this one also passes on the old code. It only guards the no-permission-prompt and lifecycle contracts.
- Physical sensor cases:
  - interference clears the live dial
  - while calibrating, the dial turns but only the bearing text shows
  - recovery after calibration
  - true north with location allowed, magnetic north without it
  - background and return restarts the compass without a prompt
- Physical haptic cases:
  - plays once per turn with haptics on, never with haptics off
  - no replay after a failure, an invalid heading, a calibration dip or backgrounding at the same angle
  - plays again after a confident turn away and back

The committed `ios/Athkar.xcodeproj` is stale and doesn't list `HeadingReading.swift` or the new test files. Treat `ios/project.yml` as authoritative; an Xcode route must regenerate the project with XcodeGen, as #18 documents.

Review follow-ups, not blocking:
- The portable fixture updates the haptic on every reading, so `onChange(of: facing)` wiring isn't guarded by a test.
- The initial armed state should be documented.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
