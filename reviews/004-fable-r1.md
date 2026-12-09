# Review: Athkar task 004, reminder races (round 1)

Reviewer: Claude Fable 5.1, independent, read-only. Date: 2026-10-17.
Worktree: `/home/t1nk33r/Projects/athkar-followups/mars-004-reminder-races`, branch `task/athkar-004-reminder-races`.
Base: `719becf23a981cd6d152dbaf6a412b4e70797bab`.
**Head reviewed: `a1a83c2a0f2bf525072346e8c52bfef7b4d4d1c0`** (two commits: `0c071b5` seam + tests, `a1a83c2` coalescing writer).
Fleet workflow read: `/home/t1nk33r/.agents/AGENTS.md`, sha256 `55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507` (matches).
Nothing compiled or executed by me. No Swift, XCTest, runner scripts, locks, processes or auth touched.
Static checks I ran: `git diff 719becf..a1a83c2`, `git apply --check` of the range against the stack head
`1690ced` (read-only), and `diff` of the moved blocks between base and head.

## Verdict

**APPROVE WITH NON-BLOCKING FOLLOW-UPS.**

The coalescing writer is correct under main-actor serialisation. I found no lost wake-up, no path that
removes, adds or publishes from stale inputs, and no way for an in-flight `add` to land after the pass that
prunes it. The seam is a faithful move. The 15 portable tests are deterministic by construction. The
follow-ups are integration mechanics (Package.swift conflict), the deferred F2 adapter change, and two
compile/harness lines to watch when the coordinator's Linux run reports.

## Findings

### 1. Non-blocking. F2 adapter amendment is not in this head.

`ios/Athkar/Reminders/ReminderModel.swift:28` keeps `inputs: () -> PlanInputs?`, called at `:145` after
`now = clock()` at `:144`. The 009 plan (`009-settings-save-evidence/linux-plan.md` §"Task002 F2",
ownership table) assigns 004 the change to `inputs: (Date) -> PlanInputs?`, invoked with the pass's captured
`now`. 004's own plan file predates that proposal and does not mention it, so this is not a defect of the
head, but it is the hook the coordinator asked about.

Failure scenario without it: a pass captures `now` at 23:59:59.9 local, the AppModel closure takes its own
`Date()` a tick later and rolls the session to the next civil day, so `completeToday` describes a different
date than the planner's `today` (`:147`) and the delivered-removal ID (`:165`).

Suggested fix, after integration, in 004's file only:
- `:28` → `@ObservationIgnored var inputs: (Date) -> PlanInputs? = { _ in nil }`
- `:145` → `let inputs = inputs(now)`
- `ios/AthkarPortableTests/ReminderReplanTests.swift:422` → `model.inputs = { _ in world.inputs }`
The AppModel closure (`ensureCurrentDay(now:)`, `adhkar.completedPeriods(on: SessionCalendar.localDate(of: now, in: zone))`)
and the `completedPeriods(on:)` method belong to 009 and 002 per that table. See §"Deferred date gate" below
for why 004's writer makes this safe.

### 2. Non-blocking. `ios/Package.swift` does not apply onto the stack head.

`git apply --check` of `719becf..a1a83c2` against `integrate-008-pub` at `1690ced` fails only on
`ios/Package.swift:27`; with that file excluded the whole range applies cleanly (exit 0). The stack's
manifest already replaced the `Qibla` exclude with two files and added three portable sources.

Resolution when cherry-picking `0c071b5`: in the stack's `AthkarModels` target, replace the single
`"Reminders"` exclude entry with `"Reminders/ReminderNotifications.swift", "Reminders/ReminderViews.swift"`,
and append `"Reminders/ReminderModel.swift"` to `sources` after `"Qibla/HeadingReading.swift"`. Keep
`OneShotLocationRequest.swift`, `App/SettingsModel.swift` and `Qibla/HeadingReading.swift`. `a1a83c2` then
applies cleanly (it touches only `ReminderModel.swift`, whose blob at the stack head is identical to base,
`104d45f`). No other adaptation: the stack's `AppModel.swift:66-74` still builds `ReminderModel(repository:report:)`
and the same `inputs` closure shape.

### 3. Non-blocking, compile watch. `ControlledReminderCenter.swift:159-165`.

`waiter.resume(returning: held)` passes `held` as a `sending` argument and then uses it again at `:165`
(`try await held.wait()`). This is legal only because `Held` (`:23-24`, a `@MainActor final class`) is
implicitly `Sendable` through its global-actor isolation. I expect Swift 6.4 to accept it. If the Linux
build reports "'held' used after being passed as a 'sending' parameter", declare the conformance explicitly:
`@MainActor final class Held: Sendable`, which is valid for an isolated class with mutable state.

### 4. Non-blocking, harness watch. First async `@MainActor` XCTest methods in the portable target.

`PortableModelTests` only had synchronous `@MainActor` methods. All 15 `ReminderReplanTests` are
`@MainActor ... async throws`. swift-corelibs-xctest runs an async test inside a `Task` and waits with an
expectation whose wait must pump the main queue for main-actor jobs to run. I expect it does on Swift 6.4.
If it does not, the symptom is all 15 tests hanging identically until the runner's process timeout, not a
flake and not a writer bug. No change to the model would be needed; the tests would have to be driven from
a non-isolated context instead.

### 5. Non-blocking. Each pass reports its own add failures.

`ReminderModel.swift:170-175`: a failed `add` is reported once per pass and only when the pass is current.
A persistent failure (for example a daemon error) is therefore reported again on every replan trigger. This
matches base behaviour (`719becf` `:142-146` reported every failure) and the brief's wording, so I am
recording it as unchanged, not as a regression.

### 6. Non-blocking. "No timeout, by instruction" is not in the plan file.

`plans/004-reminder-races.md` does not mention a timeout; it says "treat non-cancellable center.add
correctly" and "do not add new notification product features". The author's `linux-plan.md` §2.6 records
the stall as accepted residual behaviour and a product decision. Base already had the same property
(an awaited `add` that cancellation did not stop). The behaviour is acceptable and consistent with scope;
the phrase should be read as "within scope", not as a plan directive.

## Race correctness of the coalescing writer (verified)

`ReminderModel.swift:118-184`. All state is main-actor isolated; the only suspension points are the six
`await` calls on the centre and the `await performReplan` in the drain loop.

- **Coalescing.** `replan()` increments `replanRequests` and starts the drain task only if none is running
  (`:119-123`). `drainReplans` snapshots the counter, runs one pass, and repeats only while the snapshot is
  stale (`:128-131`). N requests during a pass yield exactly one more pass with the latest rules, inputs,
  clock and `lastShown`. `testRequestsDuringAPassCoalesceIntoOneLatestPass` asserts 2 permission reads and
  1 delivered read for 1 held pass + 3 requests + 2 input changes.
- **No lost wake-up.** The exit test `planned != replanRequests` and `replanTask = nil` (`:131-132`) run
  synchronously after the pass returns. Any `replan()` either lands before the test (loop continues) or
  after the nil assignment (new task). There is no suspension between them.
- **No stale publish.** `isCurrent()` guards every effect: after the permission read (`:143`), before
  writing delivered history (`:149`), before the removals (`:161`), before each add (`:168`), and before
  `nextPending` (`:182`). A superseded pass's add failure is dropped (`:174`) and the next pass re-adds every
  wanted ID.
- **In-flight add.** Nothing cancels a pass, and passes are serial inside one task, so a started `add`
  returns before the next pass reads pending (`:160`) and prunes it (`:162`). `testDisablingDuringAnInFlightAddLeavesNoObsoleteRequest`
  asserts the add lands, is the only add, and is then removed with `nextPending == nil`.
- **Newer request during the pending read.** The guard at `:161` stops the older removal;
  `testNewerRequestDuringThePendingReadStopsAnOlderRemoval` asserts `pendingRemovals == [[], []]`.
- **Save gate.** `save` returns `Bool` (`:76-85`); `setAdhkar`/`setPrayer` return before permission or
  replan on failure (`:63`, `:70`). The test's year-10000 clock produces `+010000-01-01T00:00:00.000Z` from
  `SessionCalendar.isoString`, which the `reminder_rules.updated_at` GLOB CHECK rejects, so the real SQLite
  path throws. Verified against `AppDatabase.swift:49,108` and `SessionCalendar.swift:22-33`.
- **Permission request failure.** Reported at `:102-106`, then re-read at `:107`. The test asserts the
  event order `[.authorization, .requestAuthorization, .authorization]` and one report.
- **Starvation.** Continuous requests faster than a pass postpone settling but never skip the latest
  inputs; bounded by event rate. Acceptable and documented by the author.
- **Re-entrancy.** The `inputs` closure calls `ensureCurrentDay()`, whose rollover can trigger SwiftUI
  `.onChange(of: app.adhkar.isComplete(...))` → `replan()` on a later main-actor turn. That supersedes
  the running pass once; the next pass's rollover is a no-op, so it converges.
- `authorization` is published before the currency check (`:142-143`). Harmless: it is the latest read,
  and `refreshAuthorization()` from the views writes the same way.

## The seam moves (verified)

`diff` of the moved blocks between `719becf:ReminderModel.swift` and `a1a83c2:ReminderNotifications.swift`:
`trigger` identical modulo `private` → `fileprivate`; `content` identical; `ReminderNotificationDelegate`
identical. `prayerBody`, `minutesLabel`, `ReminderPayload` and `PrayerKey.prayerTime` identical in place.
Only the six listed files change; `AppModel.swift`, `AthkarApp.swift`, `ReminderViews.swift`,
`PrayerTimesView.swift` are untouched. Call sites resolve: `ReminderModel(repository:report:)` →
the convenience init in `ReminderNotifications.swift:65-67` (unambiguous, the designated init requires
`center:`); `ReminderModel.minutesLabel` (`ReminderViews.swift:98`); `markShown`, `replan()`,
`refreshAuthorization()`, `nextPending`, `authorization`, `ReminderNotificationDelegate.shared` all keep
their signatures. The adapter's `authorization` mapping and `pending` fire-date logic reproduce the base
code line for line.

The red commit `0c071b5` preserves base semantics apart from the injected `clock` (production default
`Date()`): cancel-and-restart, cancellation checks only after the delivered read and the removals, `try?` on
the permission request, void `save`, unconditional `nextPending`.

## Swift 6 language mode (reviewed, not compiled)

Both packages use default language mode (tools 6.2 / 6.0, no `swiftSettings`), so Swift 6 strict checking applies.

Portable target (Linux, no UserNotifications/UIKit):
- `ReminderModel.swift` imports only `AthkarCore`, `Foundation`, `Observation`. Every type it uses is
  reachable: `ReminderRepository`, `ReminderRule`, `Period`, `PrayerSchedule`, `PlannedNotification`,
  `ReminderPlanner`, `SessionCalendar`, `PrayerTime` (AthkarCore); `DeckID` (`Deck/DeckModel.swift`, already
  a portable source); `ArabicFormat` (`Design/ArabicFormat.swift`, already portable). No `UN*` symbol
  remains. `AdhkarSessionModel.title` and `PrayerNames` moved out with `content`.
- `@Observable` + `@MainActor` on Linux is already exercised by `AdhkarSessionModel` and `RuqyahDeckModel`
  in the same target.
- `@MainActor protocol ReminderNotificationCenter: AnyObject` with `async`/`async throws` requirements, and
  `any ReminderNotificationCenter` stored in a main-actor class: fine. `DeliveredReminder`,
  `PendingReminder`, `ReminderRequest` are `Equatable, Sendable` over `String`, `Date`, `TimeZone`,
  `PlannedNotification` (all Sendable). `PlanInputs` holds a non-Sendable closure and never crosses isolation.
- `isCurrent()` is a local function inside an isolated async method; it inherits the isolation. The default
  argument `clock: ... = { Date() }` is evaluated in the isolated init (SE-0411). `Task { [weak self] in ... }`
  is the base pattern.
- Test file: file-scope `private let` rules are `Sendable`; `World`/`Harness` are `@MainActor`; closures
  passed to `report:`/`clock:`/`inputs` are non-Sendable closures formed in a main-actor context, the same
  pattern `AppModel.init` already uses. `withCheckedContinuation`/`withCheckedThrowingContinuation` bodies
  mutate main-actor state synchronously under `#isolation` (SE-0420). The one line to watch is finding 3.
- `inputs?.zone ?? .current` only reaches `TimeZone.current` when inputs are nil; every test supplies a
  fixed `+03:00` zone, so no tzdata dependency.

iOS SDK build:
- `ReminderNotifications.swift`: `@MainActor final class UserNotificationCenterAdapter` wraps the same
  `UNUserNotificationCenter.current()` property and the same four async calls the base class made from a
  main-actor class, so nothing new is asked of the SDK. Static helpers are main-actor isolated and only
  called from main-actor code and `@MainActor` tests.
- `extension ReminderModel { convenience init ... }` in another file is legal for a class. `content` is a
  static in a main-actor extension, called from the adapter's static `request`.
- `project.yml` globs the `Athkar` and `AthkarTests` directories, so Xcode and the SDK `executableTarget`
  pick up both new files; the SDK branch of `Package.swift` is unchanged.
- `ReminderNotificationsTests` uses only public/internal API through `@testable import Athkar`; the
  `nextTriggerDate()` assertion holds until the year 2100.

## The tests (deterministic)

I walked every test against the main actor's FIFO queue. Each race is a fixed sequence: a pass suspended on a
held centre call, zero or more synchronous `replan()`/`setAdhkar()` calls (none of which suspend when the
centre passes through), one `resume()`, then `await settle()` on the task handle captured before the drain
clears it. The test only yields inside `held()` and `settle()`, so the writer's next job always runs
in between, and `held()` reads a parked call if the pass got there first. There are no sleeps, timers or
independent tasks; the only way a test can misbehave is to hang on `held()` if the expected call never
arrives, and in every test the inputs guarantee it does (I checked the first planned ID for each held `add`:
evening day 0 at 06:00 with both rules, evening day 1 when today is complete, fajr day 1 for the prayer rule).

Expectations I confirmed against `ReminderPlanner`: ordering `(fireAt, id)` gives `bothPeriods`; day-0
morning (05:00) is 60 minutes past at 06:00 so it is skipped, evening (16:30) is planned; a delivered evening
reminder inside the 15-minute window is suppressed by `firedToday`; the `-10` fajr offset lands at 03:50 and
moves with `shift`. The save-failure test's premise (`updated_at` CHECK) and the permission-failure event
order are verified above.

Red set at `0c071b5`: I replayed three of the author's eight expected failures and one expected pass
(disable-during-add fails because the cancelled task keeps adding; coalescing fails on 4 permission reads;
reopen-during-add passes). Consistent with the author's reasoning; the coordinator's run is the evidence.

## Scope and privacy (verified)

- Changed files are exactly the six listed; no scripts, docs, fixtures, content, PWA or project.yml.
- No new notification copy: the only new user-visible string anywhere is a test-only foreign title.
  Permission errors reuse the existing `AppModel.failure` banner (author's known risk; wording unchanged).
- Owned prefixes `adhkar.`/`prayer.` unchanged (`:41`, `:193`); removals filter by `isOwned` before the
  diff (`:160`), `nextPending` filters by `isOwned` (`:179`), delivered history ignores foreign IDs
  (`:199`). `testWithoutPermissionOnlyOwnedRequestsAreRemoved` asserts a foreign request survives.
- No GRDB import in the portable tests; `AppDatabase.inMemory()` and the public repository API suffice.

## Deferred date gate (F2) in 004's design

Given this writer, the gate belongs at three places, in this order of ownership:
1. **004, `ReminderModel.swift`:** pass the pass's `now` to the closure (finding 1). The writer already
   computes `today` from that same `now` and `inputs.zone` (`:146-147`) and uses the same `today` for the
   delivered-banner IDs (`:165`), so a completion set derived from `localDate(of: now, in: zone)` is
   consistent with everything else in the pass. Because a superseded pass never removes or adds, a rollover
   that happens inside `inputs(now)` cannot leak yesterday's suppression into a published plan: the
   `.onChange` replan it triggers supersedes the pass and the next pass re-evaluates.
2. **009, `AppModel.swift` (stack `:66-74`):** `ensureCurrentDay(now: now)`, capture `prayer.zone` once,
   then `adhkar.completedPeriods(on: SessionCalendar.localDate(of: now, in: zone))`. Return the empty set,
   not nil inputs, when the dates differ.
3. **002, `AdhkarDeckModel.swift`:** `completedPeriods(on:)` beside `isComplete` (`:214`), gated on
   `state.date`. That file is already a portable source, so the gate is Linux-testable.

The reason the gate must be in AppModel and not in the model: `AppModel.today()` uses `TimeZone.current`
and the Debug day-offset hook, while the planner uses `prayer.zone`; only AppModel can compare
`adhkar.state.date` against the planner's label. 004 should not special-case it.

## Verified as correct (summary)

- Head `a1a83c2`, clean tree, two signed-off commits, six files, `git diff --check` clean (author's log).
- Coalescing, no lost wake-up, no stale removal/add/publish, in-flight add drained before pruning.
- Save gate and permission-failure reporting.
- Moved code byte-identical; call sites unchanged; convenience init unambiguous.
- Portable target has no UserNotifications/UIKit dependency; every referenced type is in scope.
- All 15 portable tests deterministic; held-call expectations reachable; fixture arithmetic correct.
- Owned-ID discipline and foreign-request preservation; no new strings.
- Cherry-pick onto `1690ced`: clean except `ios/Package.swift` (mechanical resolution in finding 2).

## Required unrun (unchanged from the author's result)

Linux: `ReminderReplanTests` (15) and the SDK compilation of `Athkar` + `AthkarTests` are owned by the
coordinator's lane. iOS runtime: the four `ReminderNotificationsTests`, `ReminderUITests`, and the
physical-notification cases stay open until an authorised device route exists.
