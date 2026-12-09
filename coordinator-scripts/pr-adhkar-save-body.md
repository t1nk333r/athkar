The adhkar decks now show a count, target, card reset, manual completion or scoped reset only after SQLite stores it. A refused save reports the error once. Every counter, target, completion, position and the long-order deck then stay as committed, with no haptic, advance or completion dialog. A day load that fails no longer replaces today with an empty day whose first save would delete that date's rows. This is follow-up task 002 from `plans/`.

It is stacked on #23, which sits on #22, #21, #20, #19 and #18. Merge them in order.

## Changes

`ios/Athkar/Deck/AdhkarDeckModel.swift`:

- **Write, then publish.** `tap`, `setTarget`, `resetCard`, `setManualCompletion` and the scoped resets each:
  - work on a copy of the session state;
  - save it through `AdhkarSessionStore`;
  - assign it only after the save succeeds.

  A refused save returns nil (`tap`, `setTarget`), false (`setManualCompletion`) or nothing (resets). Successful changes return the same `DeckChange` values as before.
- **Failed day loads.** `roll(to:)` keeps the earlier day, with its own date, when the new day's rows can't be read. It records the failed date as pending, so `AppModel.ensureCurrentDay` keeps retrying.

  A change made while a load is pending first retries the load, and is then dropped, the same way `DeckView` drops a tap that rolls the day. This covers manual completion from Settings and confirmed resets. Such a change can never write the earlier day's rows. Returning to the shown date ends the retry.
- **Week and full resets** still reread history after a successful save. If that reread fails, the saved state stays shown and the error is reported.

No other production file changes. `DeckView`'s `card.target > 1` haptic guard is untouched.

## Provenance and review

These are the reviewed commits, replayed onto #23's head `c7f9fef` without conflicts. Both files are byte-identical to the reviewed head `d7ba39f`.

| Commit | Original | Author | Independent review |
| --- | --- | --- | --- |
| e55334b | 69b0fdf | Claude Opus 5.5 | Claude Fable 5.1, approved 2026-10-17 |
| 9ae5797 | 97f8c18 | Claude Opus 5.5 | Claude Fable 5.1, head 97f8c18 approved 2026-10-17 |
| 774bb95 | d7ba39f | Claude Opus 5.5 | Claude Fable 5.1, delta 97f8c18..d7ba39f approved 2026-10-17 |

The original author wrote the source on a host without Swift. The first Linux run of `97f8c18` crashed in a test, not in the fix. To simulate a failed day load, the test renamed `adhkar_days`. GRDB treats a key lookup on a missing table as a programmer error and stops the process, so no error was thrown. The third commit hides `adhkar_item_progress` instead, which makes the load throw a real SQLite error first. It also adds `import GRDB` and a comment explaining the choice. It changes tests only.

## Linux evidence

Run on Luna with Swift 6.4 and `--jobs 2`; the runners held the shared and project lane locks.

At the reviewed head `d7ba39f`:
- All 10 `AdhkarPersistenceTests` passed, along with the 6 `PortableModelTests`, in both Debug and Release.
- iOS SDK app compilation passed.
- Red run: the same test file against the unchanged model executed all 10 tests. Each failed on assertions (57 failures, no crash), including the base deleting the next day's saved rows after a failed load.

At this PR's head `774bb95`:
- Portable XCTest Debug: 97 tests passed, 0 failures. That's 10 `AdhkarPersistenceTests` and the 87 from #23.
- Portable XCTest Release: the same 97 passed, 0 failures.
- AthkarCore Swift Testing: 120 tests in 25 suites passed.
- iOS SDK app compilation passed, including the callers `DeckView`, `SettingsView`, `HomeView` and `AppModel`.
- iOS SDK test build: `AthkarTests` compiled, then `CopySwiftLibs` failed with `Passed --strip-bitcode without --strip-bitcode-tool.` This is the packaging failure documented in #18. Zero iOS tests ran.
- `git diff --check` and both content checks passed.

## Draft and BLOCKED

These required iOS runtime cases haven't run. Device access is tracked in #4.

- `DeckUITests`:
  - `testTapCountsCompletesAndAdvances`
  - `testTargetChangeOneTenHundred`
  - `testManualCompletion`
  - `testLongOrderReordersDeck`
  - `testStateSurvivesRelaunch`
- `DeckRegressionUITests`:
  - `testReturningToTheForegroundOnANewDayStartsItAfresh`
  - `testLargeCounterResetAsksAndTargetChangeRollsOverFirst`
  - `testTargetChoiceSurvivesRelaunch`
- The hosted `TestInfrastructureTests` listed in #18.
- On a device:
  - A refused adhkar save shows the committed counter and the error banner. VoiceOver announces no progress, and no haptic plays.
  - A day load that keeps failing across midnight keeps yesterday's rows, and recovers once the database is readable.

The committed `ios/Athkar.xcodeproj` is stale. Treat `ios/project.yml` as authoritative; an Xcode route must regenerate the project with XcodeGen, as #18 documents.

**Follow-ups, fixed in #25:**

- **Shared day gate.** `AppModel.ensureCurrentDay()` uses one gate for all decks, and returns early when both decks already show today. As a result:
  - An adhkar load that keeps failing now blocks ruqyah taps, just as #19's ruqyah case blocks adhkar (003-F3).
  - If the clock moves back to the shown date, the pending retry isn't cleared.
- **Wrong VoiceOver announcements.**
  - HomeView announces a scoped reset that a refused save didn't make.
  - SettingsView's manual-completion toggle announces a completion after a refused save.
- **Reminder date gate.** While a day load keeps failing, `completeToday` reads the earlier day's completion (009-F2).

**Not changed:** `AdhkarSessionModel.init` still throws when the launch day can't be loaded.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
