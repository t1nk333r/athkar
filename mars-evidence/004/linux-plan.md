# Task 004 Linux plan: serialize reminder replans

This plan is read-only preparation for `plans/004-reminder-races.md`. It does not implement the change.

- Seat: Task004, Claude Opus 5.5 (`claude-opus-5-5`), effort xhigh, on host `t3-mars`, with the default full-access runtime.
- Worktree: `/home/t1nk33r/Projects/athkar-followups/004-reminder-races`, branch `task/athkar-004-reminder-races`.
- Base: `748c5aeee782d9d1ffec08e6ce781059f1121371`. The scoped files have no diff against the planned commit `9423e08`.
- Fleet workflow: `/home/t1nk33r/.agents/AGENTS.md`, sha256 `55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507`.
- Account policy: Mars has no `~/.omp/agent/AGENTS.md`. I used the coordinator's snapshots in `/home/t1nk33r/Projects/athkar-followups/policy/`:
  - `AGENTS.md`, sha256 `42de8f45…7a`
  - `omp-general-agent-rules.md`, sha256 `0d6fe49f…8a`
- This turn made no source change and ran no native or Swift execution. It started no agents, made no provider or authentication changes, did no push or merge, and did not settle the thread. I did not inspect Task010's checkout.
- Mars has no `swift` or `xtool`, and no `/home/t1nk33r/Projects/ruqyah-al-qareen` checkout. Linux execution and the content export check must therefore run on a host that has them, under the coordinator.

## 1. What the current code does

The Swift files cited below are in `ios/Athkar/Reminders/ReminderModel.swift` unless stated otherwise.

- `replan()` (107–112) cancels the previous `Task` and starts another one. The old and new passes then run concurrently.
- `performReplan()` (114–149) checks for cancellation only at 121 and 137.
  - The removal at 132 and the delivered removal at 134–136 run before the 137 check, so a cancelled pass still removes requests.
  - The `for item in plan` loop (138–147) has no check, and `center.add` ignores cancellation. An obsolete pass therefore keeps adding after a newer pass has pruned.
  - `refreshNextPending()` (148, 151–161) always runs, so a stale pass can publish the last `nextPending`.
- `requestAuthorization()` (88–93) discards the error with `try?` at 91, so a failed permission request goes unreported.
- `setAdhkar` and `setPrayer` (54–65) request permission and replan even when `save` (67–74) has failed and reported.
- Production callers:
  - `AthkarApp.swift`: `replan()` at 48, 62–65 and 70; `markShown(_:localDate:)` at 44.
  - `AppModel.swift`: the initializer at 108, and the `inputs` closure at 112–121, which calls `ensureCurrentDay()`.
  - `ReminderViews.swift`: `refreshAuthorization()` at 19 and 70; `setAdhkar` at 27; `setPrayer` at 80 and 87; `ReminderModel.minutesLabel` at 98; `authorization` and `nextPending` at 111, 133 and 138.
  - `reload()` has no caller.
- Portability: the model imports `UserNotifications`. `content()` also depends on `PrayerNames` (`PrayerTimesView.swift`, SwiftUI) and `AdhkarSessionModel.title`. The rest of the model needs only AthkarCore, Foundation and Observation.
  - Remaining non-core dependency: `ReminderPayload.deck` uses `DeckID` from `Deck/DeckModel.swift`, which imports only AthkarCore and Foundation.
- `ReminderPlanner` in AthkarCore already produces the IDs, suppression, catch-up and budget, and AthkarCore tests check it on Linux. This task does not change it.

## 2. Decision: the smallest real seam

The seam is a notification-center protocol in the app's own types, injected into `ReminderModel`. Adopting it makes `ReminderModel.swift` itself portable, so `AthkarModels` can compile it on Linux.

The code that references `UserNotifications` moves verbatim into one new iOS-only file. The single writer lives inline in `ReminderModel`, so the change needs no new queue type and no forwarding object. With this layout, Linux XCTest drives the production model's actual entry points: `replan`, `setAdhkar`, `setPrayer`, `refreshAuthorization` and `markShown`. These calls run against a real in-memory `AppDatabase` and a controlled center.

I rejected a separate portable `ReminderReplanner` that the model would forward to. It needs about as much moved code, plus a second observable object and closure wiring. It would also leave the save gate in iOS-only code, where Linux cannot test it.

### 2.1 Protocol and portable values, in `ReminderModel.swift`

```swift
/// The calls reminders make on iOS's notification centre, in the app's own types, so the replan order runs and is
/// tested without UserNotifications. `ReminderNotifications.swift` adapts `UNUserNotificationCenter`.
@MainActor
protocol ReminderNotificationCenter: AnyObject {
    func authorization() async -> ReminderModel.Authorization
    /// Asks for alert, sound and badge permission.
    func requestAuthorization() async throws
    func delivered() async -> [DeliveredReminder]
    func pending() async -> [PendingReminder]
    func removePending(_ ids: [String])
    func removeDelivered(_ ids: [String])
    /// Adds or replaces the request with the same ID. Cancellation does not stop it: once called, it completes.
    func add(_ request: ReminderRequest) async throws
}

struct DeliveredReminder: Equatable, Sendable { let id: String; let ruleId: String?; let date: Date }
struct PendingReminder: Equatable, Sendable { let id: String; let title: String; let fireAt: Date? }
/// A planned notification, its rule, and the instant and zone it was planned in. The catch-up delay and the calendar
/// trigger's wall clock come from them.
struct ReminderRequest: Equatable, Sendable {
    let item: PlannedNotification; let ruleId: String; let now: Date; let zone: TimeZone
}
```

`Authorization`, `PlanInputs`, `ReminderPayload`, `ruleIdKey`/`targetKey` and `PrayerKey.prayerTime` stay where they are, so no call site changes.

### 2.2 The single writer, inline in `ReminderModel`

```swift
@ObservationIgnored private let center: any ReminderNotificationCenter
@ObservationIgnored private let clock: () -> Date
/// Incremented by every `replan()`. A pass started for an older number stops at its next check.
@ObservationIgnored private var replanRequests = 0
/// The one writer. It runs passes until one finishes with no newer request. It is internal so that tests can await it.
@ObservationIgnored private(set) var replanWorker: Task<Void, Never>?

init(repository: ReminderRepository, report: @escaping (any Error) -> Void,
     center: any ReminderNotificationCenter, clock: @escaping () -> Date = { Date() }) throws

/// Rebuilds the pending requests. One pass runs at a time. Calls made while it runs coalesce into one more pass, which
/// reads the latest rules and inputs.
func replan() {
    replanRequests &+= 1
    guard replanWorker == nil else { return }
    replanWorker = Task { [weak self] in await self?.drainReplans() }
}

private func drainReplans() async {
    var planned: Int
    repeat {
        planned = replanRequests
        await performReplan(planned)
    } while planned != replanRequests
    replanWorker = nil   // no suspension since the loop test, so a replan() cannot slip between them
}
```

Everything runs on the main actor, and nothing cancels the worker. An awaited center call, including a non-cancellable `add`, therefore finishes before the next pass reads `pending()`. The next pass then sees what landed and prunes it. This is the plan's requirement to "drain old mutation before final cleanup."

### 2.3 Generation checks around each await

The pass uses `isCurrent = (generation == replanRequests)`.

| # | Await | Check after it | Effect allowed only when current |
| --- | --- | --- | --- |
| ① | `center.authorization()` | The read is published to `authorization` first, because it is a fact about iOS. Then `guard isCurrent`. | Nothing has changed yet. |
| — | sync: `clock()`, `inputs()`, zone, today | — | The pass reads the latest inputs only after ①. |
| ② | `center.delivered()` | `guard isCurrent` | Write `lastShown` through the existing `markShown` rules. A superseded pass leaves this to its successor, which reads the delivered list again. |
| — | sync: `firedToday`, `ReminderPlanner.plan`, using the same arguments as today | — | The plan comes from one consistent main-actor snapshot. |
| ③ | `center.pending()` | `guard isCurrent` | `removePending(owned − wanted)`, then `removeDelivered(adhkar.<period>.<today>)` for complete periods. No removal ever follows a newer request. |
| ④ | before each `add` | `guard isCurrent` | No new add after a newer request. An add already in flight completes, because nothing cancels it. |
| ⑤ | `add` throws | report only if still current | A superseded pass's failure is not shown. The next pass re-adds every wanted request and reports its own failures. |
| ⑥ | `center.pending()` for display | `guard isCurrent` | Only the latest pass publishes `nextPending`, the earliest owned request with a fire date, ties in centre order, as now. A superseded pass leaves the previous value. |

Order inside one pass, unchanged from today:

1. Read pending.
2. Remove unwanted owned requests.
3. Remove today's delivered adhkar for complete periods.
4. Add in plan order, by `(fireAt, id)`.
5. Re-read pending and publish.

Across passes, the order is strictly sequential.

### 2.4 Errors and permission

| Case | Behaviour |
| --- | --- |
| Rule save fails | `save` returns `Bool`. `setAdhkar` and `setPrayer` report the error and return, with no permission request and no replan. `rules` is unchanged, so the toggle reverts. |
| Permission request throws | `do { try await center.requestAuthorization() } catch { report(error) }`, then `refreshAuthorization()`. No new copy is added. The existing `AppModel.failure` text ("تعذّر حفظ التغيير على هذا الجهاز") appears. The reviewer should note that wording, but changing it would be a product decision outside this task. |
| `add` throws in the latest pass | Reported. The remaining items are still added, as today. |
| `setLastShown` throws | Reported, as today, through `markShown`. |
| `refreshAuthorization()` from views | Unchanged. Every completed read publishes. The pass decides from its own read, so plan state never depends on the order in which reads are published. |

### 2.5 Behaviour that must stay the same

- **IDs and payload:**
  - Request IDs: `adhkar.<period>.<date>` and `prayer.<key>.<date>`.
  - `userInfo` keys: `ruleId` and `target`.
  - Thread identifiers, title and body copy, and sound stay the same: `content()` moves byte for byte.
- **Owned requests:** only the owned prefixes `adhkar.` and `prayer.` are ever removed. Unrelated requests and notifications are untouched.
- **Planning and suppression:** `ReminderPlanner` is unchanged. This covers the seven-day horizon, the 64-request budget, Asr clamping, today's complete periods, and `firedToday` from `lastShown`.
- **Timing:**
  - A catch-up is `UNTimeIntervalNotificationTrigger(max(1, fireAt − now))`, using the pass's own `now`.
  - Other requests use a `UNCalendarNotificationTrigger` with components in the plan zone, `repeats: false`.
  - `trigger()` moves byte for byte. It reads `now` and `zone` from `ReminderRequest`.
- **Delivered history:** owned notifications delivered on today's local date in the plan zone are recorded through `markShown`. A notification is recorded only for a known rule, once per day.
- **Without permission:**
  - The plan is empty, all owned pending requests are removed, and delivered notifications are still recorded.
  - Delivered adhkar for complete periods are still removed.
  - `nextPending` becomes nil.
- **Missing inputs:** when `inputs()` is nil, the plan is empty and the zone is `.current`.
- `AppModel.swift`, `AthkarApp.swift` and `ReminderViews.swift` do not change. A convenience `init(repository:report:)` in the iOS file supplies the real center, and `minutesLabel` stays as `ReminderModel.minutesLabel` in an extension.

### 2.6 Accepted residual behaviour (reported, not changed)

- Continuous requests that arrive faster than a pass completes postpone settling until they stop. Replans are triggered by events, and a pass is short.
- An `add` that never returns stalls later replans instead of running them concurrently. A timeout would be a product decision.
- A notification delivered between ② and the plan can still be planned as a catch-up. This is the existing narrow window. Calling `replan()` from the delegate's `markShown` would close it, but that would add a new trigger, so it is a separate decision.
- A failure to read `lastShown` still counts as "not fired" (`try?`), as today.

## 3. Exact paths

| Kind | Path | Notes |
| --- | --- | --- |
| Modified production, portable | `ios/Athkar/Reminders/ReminderModel.swift` | Drops `import UserNotifications`. Adds the protocol and values, the injected center and clock, the single writer and generation checks, the save gate and the permission error report. |
| Added production, iOS only | `ios/Athkar/Reminders/ReminderNotifications.swift` | Contains:<br>• `UserNotificationCenterAdapter` and its static mappers `request(_:)`, `pending(_:)` and `authorization(_:)`.<br>• The convenience `ReminderModel.init(repository:report:)`.<br>• The moved `trigger`, `content`, `prayerBody` and `minutesLabel`.<br>• The moved `ReminderNotificationDelegate`. |
| Added portable test | `ios/AthkarPortableTests/ReminderReplanTests.swift` | XCTest against `@testable import AthkarModels`. |
| Added portable test support | `ios/AthkarPortableTests/ControlledReminderCenter.swift` | Conforms to the app's protocol. It has no `UN*` names and no copied model. |
| Added native test | `ios/AthkarTests/ReminderNotificationsTests.swift` | Covers the adapter mapping only. Mac or iOS runtime is required, so it stays unrun on this route. |

Unchanged: `AppModel.swift`, `AthkarApp.swift`, `ReminderViews.swift`, `ReminderPlanner.swift`, `ReminderStorage.swift`, `project.yml`, content packs, fixtures and the PWA.

## 4. Package source-list change needed after Task010's handoff

Task010 owns the package and scripts. The coordinator or Task010 applies these changes, or approves my applying them, after the final source and evidence handoff:

- **`AthkarModels` sources:** add `ios/Athkar/Reminders/ReminderModel.swift`, which is `Reminders/ReminderModel.swift` relative to `ios/Athkar`.
- **Already required in `AthkarModels`:** `Deck/DeckModel.swift` for `DeckID`, which `ReminderPayload.deck` uses, and the `Design/ArabicFormat.swift` it uses.
  - Fallback if they cannot be included: move `ReminderPayload` into `ReminderNotifications.swift`. The portable `markShown(ruleId:localDate:)` would then sit behind the existing `markShown(_:localDate:)` overload. I have not chosen this fallback.
- **Never in `AthkarModels`:**
  - `Reminders/ReminderNotifications.swift`, because it imports UserNotifications.
  - `Reminders/ReminderViews.swift`, because it imports SwiftUI and UIKit.
  - If the target lists `exclude:` instead of `sources:`, add both files there.
- **Target dependencies:** AthkarCore and the toolchain's Observation module. Observation is already needed if AthkarModels compiles any `@Observable` model.
- **`AthkarPortableTests`:**
  - It picks up the two new files from its directory.
  - Add `.product(name: "GRDB", package: "GRDB.swift")` only if Task010 provides no portable helper that injects SQLite failures. The save-failure case uses a `RAISE(ABORT)` trigger on `reminder_rules` through the public `AppDatabase.writer`.
- **iOS `AthkarTests`:** directory sources from Task010's `project.yml`. No change.

## 5. Tests

### 5.1 `ControlledReminderCenter`, a portable controlled dependency

- **State:**
  - `status`
  - a delivered list
  - pending requests keyed by ID, so an `add` replaces one with the same ID, as iOS does
  - foreign pending requests that must survive
  - an append-only call log: `authorization`, `requestAuthorization`, `delivered`, `pending`, `removePending(ids)`, `removeDelivered(ids)`, `add(id)`
- **Holds:**
  - `hold(.add)` (and so on) makes the next call of that kind suspend on a continuation.
  - `await held(.add)` returns once such a call is suspended.
  - `resume()` or `resume(throwing:)` releases it.
  - Value-returning calls return the state at resume time.
  - A held `add` is logged when called but lands only when resumed. It never checks `Task.isCancelled`, so it models iOS's non-cancellable add.
- **Failures:** `requestAuthorization` can throw, and specific add IDs can throw.
- **Reported pending fields:** the title is the request ID and `fireAt` is `item.fireAt`. Real titles and trigger dates belong to the native adapter tests.
- **Settling:** tests wait with `await model.replanWorker?.value`. Each test is `@MainActor async` and runs under the runner's process timeout.

### 5.2 Portable cases (`ios/AthkarPortableTests/ReminderReplanTests.swift`)

The fixture uses `AppDatabase.inMemory().reminders` (the save-failure case uses `AppDatabase(DatabaseQueue())` and keeps its writer), the zone `TimeZone(secondsFromGMT: 10800)` (no tzdata needed) and `clock` = 1970‑01‑01 06:00 local. The schedule is Fajr 04:00, Dhuhr 12:00, Asr 15:30, Maghrib 18:00 and Isha 19:30 every day, as in `ReminderPlannerTests`.

"Red at A" means the case fails at the behaviour-preserving seam commit and passes after the writer commit (see section 6).

| Test | Proves | Red at A |
| --- | --- | --- |
| `testDisablingDuringAnAddLeavesNoObsoleteRequest` | Pass 1 is held in `add`. The rules are disabled and a replan is requested. After the add resumes, no owned request remains, `nextPending` is nil, and pass 1 adds nothing more. | yes |
| `testCompletingDuringAReplanDropsTodaysReminder` | Completing a period while an add is held: today's adhkar request is removed, tomorrow's is kept, `removeDelivered([adhkar.evening.<today>])` is called, and `nextPending` is the earliest remaining request. | yes |
| `testReopeningDuringAReplanRestoresTodaysReminder` | Reopening a complete period while a pass is held brings today's request back. | maybe |
| `testRequestsDuringAPassCoalesceIntoOneLatestPass` | Three replans plus a schedule change arrive while ① is held. Exactly two passes run, and the second uses the latest schedule. | yes |
| `testNoPassStartsUntilTheInFlightAddFinishes` | No center call is logged after a held add until it resumes. The next call is pass 2's `authorization`. | yes |
| `testSupersededPassPublishesNothing` | Pass 1 is held at ⑥ and a replan is requested. After resuming, `nextPending` is unchanged until pass 2 finishes, then equals pass 2's value. | yes |
| `testAddFailureInTheLatestPassIsReportedAndTheRestAreAdded` | One add fails in a current pass: one report, the other IDs land. | no |
| `testAddFailureInASupersededPassIsRetriedNotReported` | A superseded add fails: no report, and pass 2 adds the request. | yes |
| `testWithoutPermissionOwnedRequestsAreRemovedAndOthersKept` | With denied or notDetermined permission: owned requests are removed, foreign ones kept, nothing is added and `nextPending` is nil. | no |
| `testPlanUsesStableIDsAndReplanningIsIdempotent` | IDs are exactly `adhkar.*.<date>` and `prayer.fajr.<date>`. A second settled replan removes nothing and leaves no duplicates. | no |
| `testDeliveredTodayIsRecordedAndNotPlannedAgain` | `lastShown` becomes today. Delivered notifications from yesterday, from foreign requests or for unknown rules are ignored. Today's request for that rule is suppressed. | no |
| `testCatchUpCarriesThePlanningInstantAndZone` | At 05:10, `adhkar.morning.<today>` is a catch-up with `fireAt == now + 1`, `request.now == now` and `request.zone == zone`. | no |
| `testFailedRuleSaveAsksNoPermissionAndDoesNotReplan` | The trigger makes the save fail: one report, `isEnabled` stays false, and no center call is made. | yes |
| `testFailedPermissionRequestIsReported` | `requestAuthorization` throws: one report, authorization is re-read, and a pass runs. | yes |
| `testPermissionGrantedDuringAPassConverges` | Permission is denied while ② is held. Granting it and requesting a replan, as a return to the foreground does, gives a non-empty final plan and `.allowed`. | maybe |

Only these XCTest methods count as Linux production-source evidence, and only if they actually executed.

### 5.3 Native adapter cases (`ios/AthkarTests/ReminderNotificationsTests.swift`), unrun on this route

- `request(_:)`: the identifier is `item.id`. The calendar trigger has components in the plan zone and `repeats: false`. A catch-up uses an interval trigger of `max(1, fireAt − now)`. Content title, body, thread, `userInfo` and sound are checked for adhkar and for prayer offsets −10, 0 and +5.
- `pending(request(_:))`: the title, and `fireAt` from `nextTriggerDate()`.
- `authorization(_:)` maps notDetermined, denied, authorized, provisional and ephemeral.

### 5.4 Existing suites

- AthkarCore `ReminderPlannerTests` and `ReminderFixtureTests` run on Linux with Swift Testing.
- `AthkarUITests/ReminderUITests.testRemindersArePlannedAndPersist` needs a Mac simulator and stays open if unrun.
- The physical-iPhone notification matrix (termination and reboot delivery) stays open.

## 6. Execution sequence after the grant

1. Wait for Task010's final source and evidence handoff and its release of the package and scripts. Rebase onto that commit, record it, and apply or request the source-list change in section 4.
2. **Commit A (seam only, behaviour preserved):**
   - Add the protocol, the adapter, the injected clock and the moved code.
   - Keep cancel-and-restart, `Task.isCancelled`, `try?` and the ungated save exactly as they are.
   - Add both test files.
   - Run the portable filter. The races, the save gate and the permission report must fail, and the rest must pass. This is the deterministic Linux reproduction.
3. **Commit B:** add the single writer, the generation checks ①–⑥, the superseded-error rule, the save gate and the permission report. The portable filter must then pass, and so must the full `AthkarPortableTests` and AthkarCore suites.
4. Run the Linux checks on a host with Swift 6.4, through Task010's runner, which provides a per-worktree scratch directory, at most four jobs and the build lock:
   - `--filter ReminderReplanTests`, red at A and green at B
   - full `AthkarPortableTests`
   - AthkarCore `--filter Reminder`, then the full suite (the known history failures remain until task001 lands)
   - `git diff --check`
5. If a Linux iOS-SDK lane exists, compile the `Athkar` target. This is compile-only evidence, the only check that compiles `ReminderNotifications.swift`, and it runs no tests. Otherwise record it as not run and open.
6. The coordinator runs the content checks on Luna. Mars has no ruqyah sibling checkout. Content, packs and fixtures are untouched.
7. Return a git bundle and `result.json` with the SHAs, logs, executed XCTest method names, unrun suites and released locks. Task009 (Sol) reviews. I do not push, merge or settle.

## 7. Done-criteria mapping

| Criterion | Evidence | Status after Linux |
| --- | --- | --- |
| An obsolete pass cannot delete or re-add requests after the latest plan settles | Portable races: red at A, green at B | Closable on Linux |
| Rapid rule, permission, completion/reopen and location changes converge | The coalescing, completion, reopening, permission and schedule cases | Closable on Linux |
| Save failure does not trigger success; permission failure is observable | The two error cases | Closable on Linux |
| IDs, owned prefixes, foreign requests, suppression, catch-up, delivered history and the unauthorized case are kept | Invariant cases plus AthkarCore planner tests | Closable on Linux at the policy level |
| The UN adapter maps requests, triggers and content identically | `AthkarTests/ReminderNotificationsTests` and iOS compilation | Open unless a Mac or iOS lane runs them |
| Real center, UI and device behaviour | `ReminderUITests` and the physical-iPhone matrix | Open, recorded as not run |

## 8. Implementation addendum (2026-10-14, base `719becf`)

This section supersedes the earlier sections wherever they differ. Implemented as approved, in two signed-off commits:

- `0c071b51d2514e6cbe46a12b1fc264050d7d85c9` (red): the seam, the package entry and both test files, with pre-fix replan behaviour preserved.
- `a1a83c2a0f2bf525072346e8c52bfef7b4d4d1c0` (fix): `ReminderModel.swift` only.

The tests are identical in both commits.

- **Verification route.** Every check runs on Luna under the coordinator's grant with `--jobs 2`. The runners take `/tmp/hikaya-build-suite.lock` and then `/tmp/athkar-build-suite.lock`. This replaces the "at most four jobs" in section 6 and every Mac route. The exact commands are in `linux-request.json`.
- **Package.** The only change is to `AthkarModels`. It now lists `Reminders/ReminderModel.swift` in `sources`. Its exclude list names `Reminders/ReminderNotifications.swift` and `Reminders/ReminderViews.swift` instead of the whole `Reminders` directory. The `AthkarPortableTests` dependencies are unchanged, so GRDB is **not** added.
- **Save failure without GRDB.** The model's injected clock now also stamps rule `updatedAt`. Production still uses `Date()`. The test sets the clock to 10000-01-01. `ISOInstant` then writes `+010000-…`, and SQLite's `reminder_rules.updated_at` CHECK rejects the rule inside the real repository.
- **What moved.** Only UserNotifications code moved to `ReminderNotifications.swift`: `trigger`, `content`, the delegate and the new adapter. Moved blocks are byte-identical, except that `trigger` changed from `private` to `fileprivate`. `prayerBody`, `minutesLabel`, `ReminderPayload` and `PrayerKey.prayerTime` stay in the model.
- **Writer property.** It keeps the existing name, `replanTask`, now with an internal getter so tests can wait for it. The new counter is `replanRequests`.
- **Portable tests.** The final names are the 15 methods in `linux-request.json`.
  - At the red commit, eight are expected to fail and seven to pass. This follows from the main actor's FIFO executor and has not been executed.
  - At the fix commit, all 15 are expected to pass, also not executed.
- **Native tests.** There are four native cases in `ios/AthkarTests/ReminderNotificationsTests.swift`. They need SDK compilation and an authorized iOS runtime, and they stay open while unrun.
