Fixes the cross-task issues found while reviewing the native follow-up stack:

- One deck whose day can't be read no longer blocks the other decks.
- Reminders count adhkar completion only for the day they plan.
- VoiceOver no longer announces a reset or a manual completion that wasn't saved.

These resolve the must-fix noted on #19 and the deferred reminder date gate from #20.

It is stacked on #24, which sits on #23, #22, #21, #20, #19 and #18. Merge them in order.

## Changes

**Per-deck day gate.** This is #19's must-fix (003-F3) and the stuck pending day raised in the #24 review.
- The rollover decision moves into the platform-free `ios/Athkar/App/DayRollover.swift`. It is the one new entry in the portable target's `sources`.
- `roll(to:)` checks each deck's day before rolling, then always rolls both decks. It returns the decks whose own day was stale. Rolling both every time clears #24's pending adhkar load once the clock returns to the shown date.
- `AppModel` keeps `ensureCurrentDay() -> Bool` for its existing callers and adds `ensureCurrentDay(for:)`.
- `HomeView` gives each `DeckView` its own closure. An unreadable ruqyah day no longer drops adhkar taps, target changes, resets or index choices, and an unreadable adhkar day no longer blocks the ruqyah deck. `DeckView` itself is unchanged.

**Reminder date gate.** This was deferred in #20 (009-F2, the same issue as 002-F2).
- `ReminderModel.inputs` is now `(Date) -> PlanInputs?`. It's called with the instant each pass captured.
- `AppModel` rolls the day at that instant, reads `prayer.zone` once, and uses the new `AdhkarSessionModel.completedPeriods(on:)` for the planner's own civil date. That method returns completed periods only when the shown day is that date.

  While a new day can't be read, yesterday's completion can't suppress today's reminders. After recovery, suppression follows the loaded day.
- Planner timing, request IDs, horizon, budget, authorization and zone policy are unchanged.

**No announcement for a refused change** (from the #24 review, 003-F4, and 002's F1).
- `DeckModel.reset(_:)` now returns a `@discardableResult Bool` in both models.
- `HomeView` posts «أُعيدت عدادات اليوم», «حُذف سجل آخر سبعة أيام» or «حُذف السجل كاملًا» only when the reset was stored.
- `SettingsView` announces a manual-completion change only when it was saved and the saved value equals the request. As in the PWA, «… مكتملة داخل التطبيق» still announces a request refused because the counters already complete the period. A failed save announces nothing, and the error alert carries it. No string or layout changes.

**Card index** (from the #23 review):
- `DeckIndexUITests` finds the lock note by identifier through `descendants(matching: .any)`.
- Spec §11 gains the `deck.index.lock` row for «يُتاح بعد إكمال {noun} {n}».

## Provenance and review

| Commit | Author | What it does |
| --- | --- | --- |
| 7bb7683 | Claude Opus 5.5 | Red: `DayRollover` with the old single guard, plus `DayRolloverTests` |
| 9334b74 | Claude Opus 5.5 | Per-deck gate |
| 58ef840 | Claude Opus 5.5 | Reminder date gate |
| 4ea7d20 | Claude Opus 5.5 | Reset result and stored-only announcements |
| 84fe0b8 | Claude Opus 5.5 | Lock-note UI query and spec §11 row |

Claude Fable 5.1 independently reviewed exact head `84fe0b8` on 2026-10-17 and approved it with non-blocking follow-ups.

## Linux evidence at 84fe0b8

The coordinator and the author ran these independently on Luna, with Swift 6.4 and `--jobs 2`. The runners held the shared and project lane locks.

- Portable XCTest, Debug: 106 tests passed, 0 failures. That's the 97 from #24 plus 9 new ones: 3 `DayRolloverTests`, 4 `AdhkarPersistenceTests`, 1 `RuqyahPersistenceTests` and 1 `ReminderReplanTests`.
- Portable XCTest, Release: the same 106 passed, 0 failures.
- AthkarCore Swift Testing: 120 tests in 25 suites passed.
- iOS SDK app compilation passed with no source warnings.
- iOS SDK test build: `AthkarTests` compiled and linked, including the new `ReminderCompletionInputsTests`. Then `CopySwiftLibs` failed with `Passed --strip-bitcode without --strip-bitcode-tool.` This is the packaging failure documented in #18. Zero iOS tests ran.
- `git diff --check` and both content checks passed.

Red runs:

| Fix | Run against | Result |
| --- | --- | --- |
| Per-deck gate | commit 7bb7683 | All 3 `DayRolloverTests` failed (15 assertions): a failing day in one deck blocked the other decks, and the pending adhkar load stayed stuck. They pass at 9334b74. |
| Reminder date gate | scratch commit restoring the ungated completion set and a closure that reads the clock itself | The 4 new tests failed: yesterday's completion suppressed the new day's reminders, the zone east of UTC used the wrong day, and the inputs saw a later instant. The other 25 passed. |
| Reset result | scratch commit reporting every reset as stored | The 2 new reset tests failed. |

The failures are real SQLite faults on the shipped schema, injected by renaming a progress table or adding `RAISE(ABORT)` triggers. Dates, instants and zones are fixed.

## Draft and BLOCKED

These required iOS runtime cases haven't run. Device access is tracked in #4.

- `ReminderCompletionInputsTests`, new and compiled only:
  - `testFailedRolloverInputsDoNotUseYesterdayCompletion`
  - `testMatchingPlannerDateSuppressesOnlyCompletedPeriods`
  - `testInputsUsePlannerZoneAndCapturedInstant`
  - `testRecoveredRolloverInputsUseCommittedCurrentDay`
- `DeckIndexUITests` with the new lock-note query, in particular:
  - `testPositionOpensTheMorningIndexWithLaterRowsLocked`
  - `testManualCompletionOpensEveryRowWithoutCompletingThem`
  - `testEveningAndRuqyahIndexes`
  - `testReviewRowNeverLocksTheIndex`
- `ReminderUITests.testRemindersArePlannedAndPersist`, plus the `DeckUITests`, `DeckRegressionUITests` and hosted cases listed in #24 and #18.
- On a device:
  - The per-deck gate through the real `HomeView` and `DeckView` closures. Linux tests cover the gate, not the views.
  - VoiceOver: a refused scoped reset, restart or manual-completion toggle announces nothing, and a stored one announces as before.
  - While a new day's load fails, that day's adhkar reminder and delivered banner survive. After recovery, suppression follows that day's completion.

The committed `ios/Athkar.xcodeproj` is stale and doesn't list `DayRollover.swift` or the new tests. Treat `ios/project.yml` as authoritative; an Xcode route must regenerate the project with XcodeGen, as #18 documents.

**Follow-ups from review, not blocking:**

- `ReminderCompletionInputsTests` asserts that the device's zone is within UTC−11…+11. At UTC+12 to +14 it would fail rather than skip, so it should use `XCTSkipUnless`.
- `HomeView`'s confirmed resets run no rollover, as before this change. If the picker or confirmation is open across midnight and the ruqyah day can't be read, the reset applies to the day still shown, which is the one the user confirmed. No other day's rows are touched. A confirm-time `ensureCurrentDay(for:)` guard would match the card reset, but it would silently drop that confirmed reset.
- The session rolls on the device date with the Debug day offset, while the planner reads completion on its own zone's date. Under the day-offset test hook, `completeToday` is therefore always empty. When the saved location's zone differs from the device's, a completion isn't applied during the hours when the two dates differ. This follows the strict rule in 009's plan and is safer than before.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
