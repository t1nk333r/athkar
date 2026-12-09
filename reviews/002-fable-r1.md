# Review: Athkar follow-up 002 (adhkar save), round 1

- Reviewer: Claude Fable 5.1 (independent, opposite family to the Opus 5.5 author). Read-only; no Swift run.
- Worktree: `/home/t1nk33r/Projects/athkar-followups/mars-002-adhkar-save`, branch `task/athkar-002-adhkar-save`.
- Head reviewed: **97f8c1851cbdcc37666bb7c97a447e8a7c502c57** (commits 69b0fdf tests, 97f8c18 fix) over base 719becf.
- Policy read: `/home/t1nk33r/.agents/AGENTS.md` (sha256 55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507) and the worktree's `AGENTS.md`.
- Date: 2026-10-17.

## Verdict

**APPROVE WITH NON-BLOCKING FOLLOW-UPS** for exact head 97f8c18, conditional on the coordinator's Linux
portable XCTest and SDK compilation of this head passing. Nothing below requires a change to the two owned
files before integration. Findings 1 and 2 belong to AppModel/HomeView and should be folded into the planned
per-deck gate change; finding 3 is a one-line hardening of the test file that can ride the next delta.

## Findings

### 1. Non-blocking. `pendingDay` stays stuck when the clock returns to the shown date through the real caller

- `ios/Athkar/Deck/AdhkarDeckModel.swift:56-60` and `:302-306`; caller `ios/Athkar/App/AppModel.swift:165-171`
  (same at stack head 1690ced, `:119-125`).
- The design note says "Returning to the shown date clears pendingDay", and
  `testCallerRetryLoadsTheNewDayAndReturningToTheShownDayEndsTheRetry` proves it by calling
  `session.roll(to: Day.tomorrow)` directly (`AdhkarPersistenceTests.swift:323`). AppModel never makes that
  call: `ensureCurrentDay()` guards on `today != adhkar.state.date || today != ruqyah.progress.date` and returns
  false before rolling when both decks already show today.
- Scenario: both decks show day T. The clock crosses midnight, both loads fail (one SQLite fault affects both),
  so `pendingDay = T+1` and both dates stay T. The clock is moved back to T (user change, zone change).
  Every `ensureCurrentDay()` now short-circuits, so `pendingDay` remains T+1 with the database recovered.
  The next Settings manual-completion toggle runs `dayIsCurrent()` -> `roll(to: T+1)` -> succeeds: the model
  now shows T+1 while the device date is T, the toggle is dropped and SettingsView announces
  "مكتملة داخل التطبيق" (author's F1). A second toggle commits a manual completion to T+1's rows: a
  wrong-day write, not data loss. The next DeckView action or foregrounding rolls back to T and self-heals.
- It needs a load failure, a clock reversal and a Settings or confirmed-reset action before any tab tap,
  so it is rare, and the head is strictly better than the base (which deleted rows). The fix is outside 002's
  owned paths: in the per-deck gate (see Integration), call `adhkar.roll(to: today)` and `ruqyah.roll(to: today)`
  unconditionally; each is a cheap guard when current and the adhkar call is what clears `pendingDay`.
  No change to 002's model is required for that.

### 2. Non-blocking, other owner. HomeView announces a scoped reset that 002 now refuses

- `ios/Athkar/Screens/HomeView.swift:104-105` (unchanged in the stack).
- `deck.reset(pending.scope)` is followed unconditionally by
  `AccessibilityNotification.Announcement(pending.scope.announcement).post()` ("أُعيدت عدادات اليوم",
  "حُذف سجل آخر سبعة أيام", "حُذف السجل كاملًا"). `reset(_:)` returns `Void` through the `DeckModel` protocol.
- Before 002, a rejected save still mutated the shown state, so the announcement matched the screen (though not
  the database). After 002 a rejected save or a pending day leaves counters, history and positions untouched
  (`AdhkarDeckModel.swift:195`, `:216-218`), so VoiceOver reports a reset that did not happen. This is the
  scoped-reset analogue of the author's F1 and is not in the author's findings list. The `CompletionSheet`
  `.restart` path at `HomeView.swift:94` has the same shape for ruqyah.
- Fix (coordinator / HomeView owner): make `reset(_:)` return `Bool` in `DeckModel.swift:198`, in
  `AdhkarSessionModel.reset` and `RuqyahDeckModel.reset`, and announce only on `true`; the failure banner already
  covers the other branch. Until then the behaviour is a wrong announcement only; no data effect.

### 3. Non-blocking. The test file relies on transitive GRDB member visibility

- `ios/AthkarPortableTests/AdhkarPersistenceTests.swift:1-4` and `:440-464`.
- `Faults` calls `db.execute(sql:)` on GRDB's `Database` inside `database.writer.write { db in ... }` but the file
  imports only AthkarCore, Foundation, XCTest and AthkarModels. This compiles in Swift 6 language mode today
  because members of a transitively loaded module are visible (SE-0444 `MemberImportVisibility` is an upcoming
  feature; `ios/Package.swift` enables none). The stack's `RuqyahPersistenceTests.swift:3` imports GRDB
  explicitly for the same seam. If the toolchain or manifest ever enables that feature, this file is the first
  to break. Add `import GRDB` with the next delta. Not a blocker: the same undeclared transitive import already
  compiles for task 003.

### 4. Informational. 002 makes stack issue 003-F3 symmetric; the per-deck gate resolves both

- `AppModel.ensureCurrentDay()` (stack `:119-125`) returns `true` whenever either deck's date differs from
  today before the roll. With 003, a persistently failing ruqyah load already keeps `ruqyah.progress.date`
  stale, so every `DeckView` guard `!ensureCurrentDay()` (`DeckView.swift:195, 206, 233, 243`) drops taps in all
  three decks. 002 brings the same retained date to adhkar, so a persistently failing adhkar load now also
  blocks ruqyah taps. Before 002 the adhkar side installed an empty day, which reopened the gate at the cost
  of deleting that date's rows on the next save. So 002 widens the fail-closed blast radius but introduces no
  data loss, and for the adhkar decks the block is redundant with the model's own `dayIsCurrent()`.
- See Integration for the gate shape.

## Verified and found correct

Write-then-publish (`AdhkarDeckModel.swift`):
- `tap` (:78-91), `setTarget` (:96-117), `resetCard` (:128-136), `setManualCompletion` (:153-160) and
  `reset` (:194-230) each compute on `var candidate = state`, save through `AdhkarSessionStore`, and assign
  `state` only after the save returns. `commit(_:)` (:288-297) reports exactly once and returns `false`.
  A rejected save returns `nil`, `false` or nothing and leaves `state`, `decks`, `cards`, `indices` and
  `longAdhkarLast` untouched, so `DeckView` gets no `DeckChange`: no haptic, advance or completion dialog.
- `completedAt` is stamped on the candidate by `syncCompletion`, so a rejected final tap leaves `completedAt`
  nil and the retry still reports `newlyCompleted` (the store's single transaction rolls back the counter
  upsert with the completion insert, `AdhkarSessionStore.swift:57-78`).
- `setManualCompletion` guard order (:155-157) evaluates the rules, then `dayIsCurrent()`, then `commit`,
  left to right with short-circuit, so a successful retry roll inside `dayIsCurrent()` never commits a
  candidate built from the previous day's state. `tap`/`setTarget`/`resetCard` return before using their
  pre-roll `item` when `dayIsCurrent()` is false.
- `reset(.week)`/`(.everything)`: candidate history removal (`resetWeek` window, `resetEverything`) matches
  the database removal (`HistoryRemoval.week`, `.all`), so if the post-save reread fails the shown state still
  matches the rows. Author's F3 is accurately informational.

Day roll (:56-74): no `.empty(date:)` on failure; the earlier day keeps its date so `ensureCurrentDay`
retries; `pendingDay` is set only on failure and cleared on success or on a request for the shown date.
Changes while pending retry once and are dropped; they cannot write the earlier day's rows. The only stuck
path I found is finding 1, which needs the caller's cooperation.

Swift 6 / Linux and SDK compile (by reading; the coordinator's run decides):
- `let loaded: SessionState` initialised in `do` with a returning `catch` and `let removal: HistoryRemoval?`
  initialised in an exhaustive `switch` both satisfy definite initialisation; `if let removal` shorthand and
  `removal != nil` (HistoryRemoval is Equatable) are fine; no unused results (`resetWeek` and
  `setManualCompletion` are `@discardableResult`, `syncCompletion` is discarded with `_ =`). No new
  throwing signatures. No platform-conditional code, so the SDK build sees the same file.
- Tests: `@MainActor` test methods match `PortableModelTests`; XCTest autoclosures inherit MainActor
  isolation; `Snapshot` is Equatable through `SessionPeriods`'s conditional conformances with `DeckCard`,
  `DeckSummary` and `Int`; `Reports` is non-Sendable but never crosses an isolation boundary; `Faults`
  closures capture only Sendable values, so they compile whether or not GRDB 7.11.1's sync `write` closure is
  `@Sendable`; `AppDatabase.writer` is public; the `setCount`, `markComplete`, `session(on:period:)` and
  `completedDayCount` signatures match `AdhkarStorage.swift`. File-scope `private final class Reports` also
  exists in the stack's `SettingsPersistenceTests.swift:242`; both are fileprivate, so no redeclaration.
- One thing I cannot settle by reading: GRDB `DatabasePool` reader schema-cache refresh after
  `ALTER TABLE ... RENAME` in the on-disk test (`:356-361`). The "no such table" failure comes from SQLite at
  prepare time, so the fault is real either way; the risk is only that the restore step needs a cache refresh,
  which GRDB 7 pools do per read. The Linux run will confirm.

Tests (red on 69b0fdf, green on 97f8c18, by tracing against both model versions):
- Each of the 10 methods has an early assertion the base fails: a non-nil `DeckChange` after a rejected save
  (1, 2, 3, 4, 10), a changed snapshot (5, 7), `true` from manual completion (6), or a replaced date with an
  empty next day (8, 9). Test 8 also shows the base's data loss: its post-recovery `reset(.day)` saves the
  empty state and deletes tomorrow's saved rows. No index or unwrap can trap on either version, so XCTest
  reports failures rather than aborting.
- Fault seams are real SQLite on the shipped schema: `RAISE(ABORT)` triggers on `adhkar_item_progress` /
  `adhkar_days` and `ALTER TABLE RENAME`. `String(describing:)` of GRDB's `DatabaseError` carries the SQLite
  message, so the `injected rejection` and `no such table` assertions hold.
- Fixture assumptions checked against `content/adhkar.v1.json`: morning-02 and morning-03 have count 3;
  morning-01 has no count (target 1); morning-20 has options [1, 10, 100] and is long by default; no item
  before index 19 is long by default, so under long order morning-20 sits after the 22 short items and returns
  to content index 19 once its target is 1 (test 4's `longIndex > contentIndex` and `moved == contentIndex`).
- Test 7 is independent of the real clock: even when the week window no longer covers the 2026-10-13/14
  fixtures, the `.week` and `.day` resets still hit the `adhkar_days` DELETE trigger through today's manual
  evening completion, so each scope reports once.

Scope and hygiene:
- `git diff --name-only 719becf..97f8c18` lists only the two owned paths. `DeckView.swift` is untouched; the
  haptic guard `card.target > 1` at `DeckView.swift:198` is unchanged. `git diff --check` is clean. The two
  122-character lines in the model (:34, :169) pre-date this change and are not in the diff.
- No Arabic string in the model changed; `summary`, `card` and `completion` bodies are byte-identical to the
  base apart from line shifts. VoiceOver behaviour differs only where a change is now refused: `tap` and
  `setTarget` announce nothing (DeckView announces only after a returned change; the banner is the signal,
  author's F5), `resetCard` announces the unchanged card label, which is accurate. The two wrong announcements
  are finding 2 (HomeView) and the author's F1 (SettingsView), both outside 002's paths.

Author's findings: F1, F2 (routed), F3, F4, F5 are accurate as stated. F2 remains valid at the stack head
(`AppModel.swift:66-74`).

## Integration with the stack (1690ced, PRs #18-#21)

- Cherry-pick is clean. `git merge-tree --write-tree --merge-base=719becf 1690ced 97f8c18` produced tree
  71c37c7760d7b45758d98d0302bbc50764bc2095 with zero conflicts (read-only; no ref or worktree change). The
  stack does not touch either owned file; its `ios/Package.swift` edit keeps `Deck/AdhkarDeckModel.swift` in
  the portable sources and the test target is path-based, so `AdhkarPersistenceTests` is picked up without a
  manifest change.
- Expect more than 16 portable methods on the integrated head: the author's 16 (10 new + 6
  `PortableModelTests`) is for this branch alone; the stack adds `RuqyahPersistenceTests`,
  `SettingsPersistenceTests`, `DeviceLocationRequestTests` and `QiblaHeadingTests`.
- Per-deck gate, given 002's `pendingDay`: keep `pendingDay` private and unchanged; fix it in AppModel only.

```swift
/// Rolls both decks to today. Returns whether `deck`'s day changed or still cannot be read, so the
/// change that triggered the call is dropped. Both rolls always run: the adhkar one is what clears a
/// pending load when the clock returns to the shown date (finding 1).
@discardableResult
func ensureCurrentDay(for deck: DeckID? = nil) -> Bool {
    let today = Self.today()
    let adhkarStale = adhkar.state.date != today
    let ruqyahStale = ruqyah.progress.date != today
    adhkar.roll(to: today)
    ruqyah.roll(to: today)
    switch deck {
    case .morning, .evening: return adhkarStale
    case .ruqyah: return ruqyahStale
    case nil: return adhkarStale || ruqyahStale
    }
}
```

  `HomeView.swift:323-331` passes `{ app.ensureCurrentDay(for: .morning) }` etc.; the existing no-argument
  callers (`reminders.inputs`, `HomeView.swift:177, 217`, `OtherSectionsView.swift:95`) keep the combined
  form. "Stale before the roll" equals "changed or still pending after it", which is exactly 002's
  "a change that rolls the day is dropped" and matches the model's own `dayIsCurrent()` for the Settings and
  confirmed-reset paths. For F2, `completeToday` should use adhkar completion only when
  `adhkar.state.date == today`, as the author recommends.
- Known 003-F3 is neither fixed nor newly broken by 002 (finding 4); the gate above resolves both decks.

## Not run (by instruction)

Swift build, XCTest, `tools/test-native-models.sh`, `tools/ios-linux-compile.sh`. The required iOS runtime
cases named in the author's result stay open.
