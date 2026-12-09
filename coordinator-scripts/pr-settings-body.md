Reading settings now keep their last saved value when SQLite refuses a change. A refused toggle or picker change snaps back, reports the error once, and doesn't announce or vibrate for a change that wasn't saved. The «تأجيل الأذكار الطويلة؟» decision saves both rows in one transaction. If either row is refused, the prompt stays unanswered and the decks stay in their current order. This is follow-up task 009 from `plans/`.

This PR is stacked on #19, which is stacked on #18. Merge them in order.

## Changes

- **`SettingsModel` extraction** (`ios/Athkar/App/SettingsModel.swift`): the class moves out of `AppModel.swift` unchanged, apart from the fixes below. The portable Linux target compiles it, and `ios/Package.swift` adds a single source entry.
- **Write, then publish**: each of the five settings observers restores the previous value when its write fails and reports the error once. A flag stops the restore from writing again. `setLongOrder(_:)` writes before publishing and returns whether the save succeeded.
- **Atomic long-order decision**: the new `SettingsRepository.setLongOrderDecision(_:at:)` writes `long_order` and `long_order_prompt_answered` in one `writer.write` with one timestamp, and replaces the two separate writes. Existing imported origins and timestamps survive a refusal.
- **AppModel**: decks are reordered only after a successful save.
- **SettingsView**: the long-order and haptics toggles announce or vibrate only when the saved value equals the request. No strings or layout change.

## Provenance and review

These are the reviewed author commits, replayed onto #19's head `3470907`. The only conflict was the portable source list in `ios/Package.swift`, which now keeps both #19's `OneShotLocationRequest.swift` and this PR's `App/SettingsModel.swift`. The other seven files are byte-identical to the reviewed head `4503c1a`, and the second commit's patch ID is unchanged.

| Commit | Original | Author | Independent review |
| --- | --- | --- | --- |
| 0cdf3db | 0bde58e | Claude Opus 5.5 | DeepSeek V4.1 Flash, approved 2026-10-17 |
| 5270541 | 4503c1a | Claude Opus 5.5 | DeepSeek V4.1 Flash, delta 0bde58e..4503c1a approved 2026-10-17 |

## Linux evidence at 5270541

Run on Luna with Swift 6.4 and `--jobs 2`; the runner owned the shared and project lane locks.

- Portable XCTest, Debug: 49 tests passed, 0 failures. That's 26 `DeviceLocationRequestTests`, 6 `PortableModelTests`, 8 `RuqyahPersistenceTests` and 9 `SettingsPersistenceTests`.
- Portable XCTest, Release: the same 49 tests passed, 0 failures.
- AthkarCore Swift Testing: 120 tests in 25 suites passed, including the new `SettingsDecisionTests` (6 tests covering 20 cases).
- iOS SDK app compilation: passed. The author also compiled the app in Release at `0bde58e`.
- iOS SDK test build: `AthkarTests.xctest` compiled and linked with `SettingsAppModelTests`, then failed in `CopySwiftLibs` with `Passed --strip-bitcode without --strip-bitcode-tool.` This is the packaging failure documented in #18. Zero iOS tests ran.
- `git diff --check` and both content checks passed.

Before the fix, the author ran the new tests against shims that kept the old behaviour. The core tests failed 3 of 6, and the portable tests failed 7 of 9: refused values stayed in memory, the long-order calls published anyway, and the prompt's two rows saved separately.

## Draft and BLOCKED

These required iOS runtime cases haven't run (device access is tracked in #4):

- `SettingsAppModelTests`:
  - `testFailedLongOrderToggleKeepsDecksAndFocusThenRecovers`
  - `testFailedPromptDecisionKeepsDecksAndUnansweredFlagThenRecovers`
  - `testSettingsBindingsRollbackAndReloadCommittedValues`
- `TestInfrastructureTests`: the three hosted cases listed in #18.
- `DeckUITests`:
  - `testLongOrderReordersDeck`
  - `testStateSurvivesRelaunch`
  - `testManualCompletion`
  - `testTargetChangeOneTenHundred`
- `DeckRegressionUITests`:
  - `testOverflowingCardShowsMoreUntilScrolledToTheEnd`
  - `testTargetChoiceSurvivesRelaunch`
  - `testReturningToTheForegroundOnANewDayStartsItAfresh`
  - `testLargeCounterResetAsksAndTargetChangeRollsOverFirst`
- `HomePrayerRowUITests.testRowShowsPrayersOpensPrayerTimesAndCanGiveWayToTheTitle` and `LaunchTests.testLaunchShowsPrayerRow`.
- Device acceptance:
  - A refused change shows the previous value, and the error appears once. Check this with VoiceOver: it doesn't announce a refused long-order or haptics change, and no haptic plays.
  - The save-error alert appears while the Settings sheet is open. It's attached to `HomeView`, beneath the sheet, so it may be deferred.
  - With the prompt's second row refused, a relaunch still asks the question, and a retry succeeds.
  - Arabic RTL, theme, text size and spacing render unchanged.

The committed `ios/Athkar.xcodeproj` is stale and doesn't list `SettingsModel.swift` or the new native test file. Treat `ios/project.yml` as authoritative; an Xcode route must regenerate the project with XcodeGen, as #18 documents.

Deferred: the reminder date gate from 009's approved plan (F2) depends on tasks 002 and 004, so this PR leaves `reminders.inputs`, `ensureCurrentDay` and `ReminderModel` unchanged. #25 implements the gate on top of 004 (#22) and 002 (#24).

🤖 Generated with [Claude Code](https://claude.com/claude-code)
