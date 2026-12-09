# Review: Athkar native follow-up fixes (day gate, reminder date gate, reset result), round 1

- Reviewer: Claude Fable 5.1 (independent; the author is Claude Opus 5.5 xhigh on Luna). Read-only: no Swift,
  XCTest, runner, lock or process touched.
- Worktree: `/home/t1nk33r/Projects/athkar-followups/followups-day-gate`, branch `task/athkar-day-gate-followups`,
  clean tree.
- Head reviewed: **84fe0b814f52ab0a8ebf9d1d8bcbacd5405951c1**, diff `774bb95..84fe0b8`: 16 files, +638/−40, five
  signed-off commits (7bb7683 red, 9334b74, 58ef840, 4ea7d20, 84fe0b8). `git diff --check` clean.
- Policy read: `/home/t1nk33r/.agents/AGENTS.md` (sha256 55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507)
  and the worktree's `AGENTS.md`. Date: 2026-10-17.

## Verdict

**APPROVE WITH NON-BLOCKING FOLLOW-UPS** for exact head 84fe0b8. All four brief items are implemented as
specified, the Linux evidence at this head is green (106 portable methods Debug and Release, 120 core tests in 25
suites, SDK app compiled, SDK test bundle compiled and linked then hit the known CopySwiftLibs packaging failure),
and the three red runs show the defects. Nothing below needs a change before merge.

## Findings

### 1. Non-blocking. The native test asserts the device zone instead of skipping outside it

- `ios/AthkarTests/ReminderCompletionInputsTests.swift:85-86`.
- `makeApp` asserts that 12:00 UTC on 2026-10-14/15 is still that date in `TimeZone.current`, which holds from
  UTC−11 to UTC+11 only. On a host at UTC+12 to +14 (Auckland is +13 in October) all four methods fail at
  `makeApp` and then again on every date assertion, which reads as a product failure.
- Fix: `try XCTSkipUnless(SessionCalendar.localDate(of: noonToday, in: .current) == support.today, "...")`, or
  derive `support.today`/`tomorrow` from the two instants in `.current` and compute the expected sets through
  `SessionCalendar` instead of literals. The known device fleet is at UTC+3, and this suite is required-unrun
  anyway, so not a blocker.

### 2. Non-blocking, pre-existing, outside the brief (question C). HomeView's confirmed resets run no rollover

- `ios/Athkar/Screens/HomeView.swift:80`, `:93`, `:104`; the only rollover on this path is the «⋯» button
  at `:178`, before the picker opens.
- Scenario: midnight passes while the picker or the confirmation is open, the ruqyah day cannot be read, so the
  deck still shows day T. Confirming resets T's counters (`RuqyahDeckModel.reset`, `:157`, on `progress.date`)
  and, for week/everything, removes history in a window ending at the real clock.
- Assessment: see decision C. Not a data-integrity defect; acceptable as is. Minimal fix if parity with
  `DeckView.resetCard`'s confirm-time gate is wanted: `guard !app.ensureCurrentDay(for: app.selection) else { return }`
  before `deck.reset(.day)` at `:80` and before `deck.reset(pending.scope)` at `:104`, and
  `guard !app.ensureCurrentDay(for: id) else { return }` before `app.deck(id).reset(.day)` at `:93`. That silently
  drops a confirmed reset on the day that rolls, exactly as the card reset does, so it is a coordinator decision.

### 3. Informational. The session rolls on the device date, the planner reads completion on its own date

- `ios/Athkar/App/AppModel.swift:68` (`ensureCurrentDay(now:)` → `today(now:)`, device zone plus the Debug day
  offset) and `:74` (`completedPeriods(on: localDate(of: now, in: prayer.zone))`, no offset).
- Under `ATHKAR_UITEST_DAY_OFFSET_FILE` the two dates always differ, so `completeToday` is always empty; with a
  saved location zone different from the device zone, a completed period is not applied during the hours in which
  the two civil dates differ (planner zone west of the device). Both follow the 009 plan's strict rule, both are
  strictly safer than the base (which could suppress a new day with the old day's completion), and no UI test
  combines the day offset with reminders. No change; record it so the Debug-offset and `ReminderUITests` device
  cases are read with that in mind.

## Decisions on the author's questions

**A. Correct as implemented.** The PWA's `setManualCompletion` (`index.html:7207-7224`) posts «{section} مكتملة
داخل التطبيق» only when the counters already complete the period and has no failed-save path. Spec §11 lists that
string as `manual.done.locked`. The brief's rule governs the two change announcements, which now fire only after
`setManualCompletion` returned true and the stored flag equals the request (`SettingsView.swift:110-117`; the
second guard is always satisfied after a true result, `SessionRules.swift:143`, so it is literal compliance and
harmless). A failed save announces nothing and the «تعذّر الحفظ» alert carries the error; whether that alert
presents while the Settings sheet is up is 009's existing device item, not this change's. Refusing silently for
the counters-complete case would diverge from the PWA for no gain. Keep it.

**B. Confirmed.** `HomeView.swift:93` never announced the restart; `reset` is `@discardableResult`, a refused
restart leaves the deck complete with the sheet dismissed and the failure alert as the signal, as at the base.
Nothing to change.

**C. Not a data-integrity problem; acceptable; the new gate does not change it.** Both resets write only the rows
of the date the deck shows and the confirmation described: `AdhkarSessionModel.reset` is refused while a load is
pending (`AdhkarDeckModel.swift:197`, `dayIsCurrent()`), and `RuqyahDeckModel.reset` writes `progress.date`.
No other date's rows are written or deleted beyond the intended week/everything removal. The per-deck gate is
never called on this path, so the behaviour is identical before and after 9334b74. The PWA's own resets roll
first through its periodic `ensureCurrentDay` and then reset the new day; native already matches that when the
midnight roll succeeds (NSCalendarDayChanged → `refresh()` → roll under the open alert). The only divergence is a
ruqyah day that cannot be read, where the user resets the day they can see. If a fix is wanted, finding 2 gives
the minimal one; it belongs to a separate HomeView change.

## Verified

Scope and hygiene
- Only the 16 listed files; nothing in `content/`, `index.html`, `sw.js`, `tools/`, plans or fixtures. Light
  checks at the head: content validate, export check and `diff --check` all pass.
- `ios/Package.swift`: exactly one new portable source entry, `App/DayRollover.swift`; the path-based test target
  picks `DayRolloverTests` up. No Arabic string, layout or announcement wording changed; `scope.announcement`
  is reused as before.
- Spec: one §11 row, `deck.index.lock` | يُتاح بعد إكمال {noun} {n}, matching `DeckIndexView.swift:69` and 007-r1
  finding 3 verbatim. `DeckIndexUITests` now queries `descendants(matching: .any).matching(identifier:).firstMatch`
  at all four sites (007-r1 F6); `expectLabel` takes an `XCUIElement`, so the call sites type-check.

`DayRollover` and the overloads
- `DayRollover.roll(to:)` computes staleness per session before rolling, then always calls both rolls. A gesture on
  a deck whose session was stale is dropped whether the roll succeeded or failed; the unconditional adhkar roll
  clears `pendingDay` when the clock returns to the shown date (002-r1 F1, proven by
  `testReturningToTheShownDayEndsAPendingAdhkarLoad`, red at 7bb7683 line 109).
- `ensureCurrentDay()` = `!roll.isEmpty` (combined), `ensureCurrentDay(for:)` = `roll.contains(deck)`,
  `ensureCurrentDay(now:)` = combined at the pass's instant. All three are `@discardableResult` and `() -> Bool`
  compatible; they differ by argument label, so a bare `app.ensureCurrentDay` in a `() -> Bool` slot still resolves.
  No method reference remains: HomeView passes per-deck closures (`:324-333`); `AthkarApp.swift:69`,
  `HomeView.swift:178, 218` and `OtherSectionsView.swift:95` keep the no-argument call. The SDK app build at the
  head confirms there is no ambiguity.
- `today(now:)` keeps `TestHooks.dayOffset` and `TimeZone.current`; `launch` still calls `today()`.
- `DeckView.swift` is untouched: all five guards (`showChosenCard`, `tap`, `setTarget`, `requestReset`,
  `resetCard`) use the injected closure, so index choice, tap, target, card reset and advance are now gated per
  deck. The `card.target > 1` haptic guard and `pendingDay` are unchanged.
- Reentrancy: a roll inside the gate or the reminder closure changes `isComplete`, which fires `.onChange` →
  `replan()` on a later main-actor turn; the running pass is superseded and the next pass's roll is a no-op.
- A failing roll of the other session is still reported on every gesture (`report` → failure alert), as at the
  base; only the gesture now counts. Not a regression.

Reminder date gate
- `ReminderModel.swift` changes exactly two lines: the closure type and `inputs(now)`. `today` for the
  delivered-banner removal (`:147`, `:165`) and `completeToday` derive from the same captured `now` and zone.
  Planner timing, IDs, horizon, `firedToday`, authorization and zone policy untouched.
- `AppModel.swift:66-75`: `ensureCurrentDay(now:)`, zone captured once, `completedPeriods(on:)` with the planner's
  civil date; an empty set still ships a valid schedule and zone (never nil inputs).
- `completedPeriods(on:)` (`AdhkarDeckModel.swift:262-265`) is gated on `state.date`; `isComplete` and deck
  behaviour unchanged. Every effect in a pass is behind `isCurrent()`, so a roll-triggered replan supersedes the
  pass and no stale set can reach `add`, `remove` or `nextPending`.
- Ahead and catch-up paths: `testFailedRolloverDoesNotSuppressNewDayRemindersAndCanRecover` (04:30 ahead, 05:10
  catch-up, both tomorrow, then recovery suppressing only the loaded day's evening). East/west:
  `testCompletionGateUsesPlannerCivilDateAcrossZones` at 2026-10-14T23:00Z in UTC−10 (13:00, same day,
  suppressed) and UTC+10 (09:00 next day, not suppressed). Instant capture: `testInputsAreReadAtThePassInstant`
  with a ticking clock.

Reset result
- `DeckModel.reset` → `@discardableResult Bool`; both conformers (`AdhkarSessionModel` + `AdhkarDeckModel`,
  `RuqyahDeckModel`) return `false` on refusal before any state change and `true` only after the transaction
  stored. No other conformer exists (`DeckIndexView`/`DeckView` are generic consumers). HomeView announces only on
  `true` at `:80` and `:104`; `CompletionSheet` is unchanged.

Tests
- Fault seams are real SQLite on the shipped schema: `ALTER TABLE … RENAME` on `adhkar_item_progress` and
  `ruqyah_segment_progress`, `RAISE(ABORT)` triggers on `adhkar_days` and `ruqyah_segment_progress` UPDATE. No
  hidden table is ever read by key: `AdhkarSessionStore.load` touches the progress table first, and
  `RuqyahStorage.counts(on:)` is a filtered read that runs before `day(on:)`'s `fetchOne(key:)`. Gated gestures
  return before any repository call. `import GRDB` is explicit in `DayRolloverTests`.
- Deterministic: fixed dates `2026-10-14/15`, fixed instants (verified: 1_791_979_200 = 2026-10-14T12:00Z,
  1_792_065_600 = 2026-10-15T12:00Z, 1_792_018_800 = 2026-10-14T23:00Z), fixed +03:00 and ±10 zones, no sleeps.
  The only real-clock use is the week window in `testScopedResetReturnsWhetherItWasStored`, whose assertions are
  the Bool and the report count, both independent of the window.
- Red runs show the defects: red1 on the real commit 7bb7683 (DayRollover with the old single guard): 3 tests,
  15 failures, including cross-deck blocking (003-F3, lines 24-35 and 67-72) and the stuck pending day (002-r1 F1,
  line 109); green at 9334b74. Red2 on scratch 8218ebf over 58ef840 (gate removed from `completedPeriods`,
  `inputs(clock())`): 11 failures in the three new adhkar tests and 1 in `testInputsAreReadAtThePassInstant`,
  all other 17 pass. Red3 on scratch 7759ac9 over 4ea7d20 (refusals report `true`): 5 + 3 failures in the two new
  reset tests. The shims keep the new signatures so the new tests compile; the demonstrated semantics are the
  base's.
- Counts: 9 new portable methods (3 DayRollover, 4 AdhkarPersistence, 1 RuqyahPersistence, 1 ReminderReplan);
  final Debug and Release at 84fe0b8: 106 executed, 0 failures; core: 120 tests, 25 suites, passed. `resource.log`
  for every run names host luna, head, both lanes held by the runner, owned PIDs, and `locks=released`.

## Required unrun (unchanged status, correctly recorded by the author)

Linux SDK test bundle: compiled and linked, then `Passed --strip-bitcode without --strip-bitcode-tool` in
CopySwiftLibs; that is "not run", not passed. iOS runtime: the four `ReminderCompletionInputsTests`,
`DeckIndexUITests` (lock-note query), `ReminderUITests`, and VoiceOver checks that a refused scoped reset,
restart and manual-completion toggle announce nothing on the device.
