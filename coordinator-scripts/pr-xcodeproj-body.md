Regenerates `ios/Athkar.xcodeproj` from `ios/project.yml` with XcodeGen 2.46.0, so the committed project once again matches the spec. The old project was last generated at ba1d56d. It had no hosted `AthkarTests` target, and none of the files added since were in it, including everything from #18–#25.

It is stacked on #25, which sits on #24, #23, #22, #21, #20, #19 and #18. Merge them in order.

## Changes

- **`ios/Athkar.xcodeproj/project.pbxproj`: 166 lines added, none removed.** All 126 existing object IDs and every build setting are unchanged. The file gains:
  - the `AthkarTests` target. It runs inside the app, with `TEST_HOST` and `BUNDLE_LOADER` set for Debug and Release, depends on `Athkar` and links `AthkarCore`;
  - the six app sources that were missing: `OneShotLocationRequest.swift`, `Qibla/HeadingReading.swift`, `Reminders/ReminderNotifications.swift`, `Deck/DeckIndexView.swift`, `App/DayRollover.swift` and `App/SettingsModel.swift`;
  - the new UI tests, among them `DeckIndexUITests.swift`.
- **`Athkar.xcscheme`:** `AthkarTests` joins `AthkarUITests` as a testable.
- **Docs:** `docs/agents/ios-linux.md` and `README.md` no longer call the project stale. `ios-linux.md` explains how to regenerate it on Linux.

`project.yml`, `Info.plist`, the workspace and every source file are unchanged. Nothing was edited by hand.

## How it was generated

XcodeGen tag `2.46.0`, commit `8445e778451c7e44237b90281bde622d764b0084`, matches the version in the dated Mac record. It was built from source on Luna with Swift 6.4 (`swift build -c release --jobs 2 --force-resolved-versions --product xcodegen`), holding the shared and project lane locks. The binary's SHA-256 is `f04bb664e7cbb0b359fec660fe06d64f124d794a99011a19d60729b4c3103f90`. The project was then generated with `xcodegen generate --spec ios/project.yml` from a clean checkout. No Mac was used.

## Provenance and review

| Commit | Author | Independent review |
| --- | --- | --- |
| db02ad6 | Claude Opus 5.5 | Claude Fable 5.1, exact head db02ad6 approved 2026-10-18 |

## Evidence

The author and the reviewer checked independently.

- **Membership.** An independent parser derived the expected files from `project.yml` and the filesystem: 32 app sources, 7 resources, 7 hosted test files and 11 UI test files. Each one is in its target's build phase and every reference resolves to a real file. No portable-only file is in the project, so `Package.swift`, `AthkarPortableTests` and `ControlledReminderCenter.swift` are all absent. No absolute or host path appears anywhere. The author's checker passed 135/135 and the reviewer's 25/25.
- **Determinism.** Regenerating from `git archive db02ad6` in a fresh directory gave byte-identical output: the project, the scheme, the workspace data and `Info.plist`. Regenerating after deleting `Info.plist` recreated the committed file exactly.
- **Linux against macOS.** The reviewer checked the XcodeGen source:
  - Nothing detects the host's Xcode. `LastUpgradeCheck 1430` and `objectVersion 77` are literal defaults.
  - Build phases sort with Swift `<`, and groups with `localizedStandardCompare`. The latter behaves the same on Linux for these names.
  - Object IDs come from a bundled MD5 on Linux, and the 126 preserved IDs confirm it agrees with CryptoKit.
- **No `TestTargetID` on `AthkarTests`.** XcodeGen emits it only for UI test bundles, which set `TEST_TARGET_NAME`. A hosted unit test bundle uses `TEST_HOST` instead, on every platform.
- `git diff --check` and both content checks passed. The Linux native runners don't read the Xcode project, and no Swift source changed, so the native results from #25 stand.

## Draft and BLOCKED

Xcode has not opened the project. These remain unverified:
- opening it without an upgrade prompt;
- resolving the `AthkarCore` package;
- the scheme's test action;
- `xcodebuild build` and `xcodebuild test`;
- running the hosted `AthkarTests` on a simulator or device;
- signing with an empty team.

None of these is specific to Linux. The iOS runtime cases listed in #18 and #25 also stay unrun. Device access is tracked in #4.

**Follow-ups from review, not blocking:**

- The regeneration note says `$src` must stay in place for the setting presets. In fact the binary falls back to its own module bundle and produces identical output without it. The real hazards are an edited `$src/SettingPresets` or a `SettingPresets/` folder at the repo root, which takes precedence over both.
- The note's snippet doesn't define `$src` or `$scratch`, and it leaves out the SwiftPM cache-isolation flags the author used.
- Swift 6.4 prints a harmless `libxml2.so.2: no version information available` warning on every run. A sentence in the note would stop it being mistaken for a failure.
- `project.yml` links `AthkarCore` into both the app and its hosted test bundle. That can cause duplicate-class warnings when the tests launch, which the Xcode route should watch for.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
