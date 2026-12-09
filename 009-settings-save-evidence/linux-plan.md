# Task009 settings persistence and Task002 F2 proposal

Prepared on 2026-10-14 by Original Task009, GPT-6.1 Sol, xhigh, in T3 Code through the Codex harness. This is a read-only planning handoff against clean source base `719becf23a981cd6d152dbaf6a412b4e70797bab`, branch `task/athkar-009-settings-save`.

The requested implementation scope is pending coordinator approval. This turn creates only this file and `result-plan.json` outside the checkout. It changes no source or package manifest, requests no native grant, probes no lane, starts no additional agent, and performs no commit, push, merge, provider/auth change or thread settlement. All commands below are proposed future checks, not executed evidence.

## Decision for approval

Move the existing `SettingsModel` class from `ios/Athkar/App/AppModel.swift` into `ios/Athkar/App/SettingsModel.swift`. Keep it in the app's source tree and compile that same file in `AthkarModels` on Linux. It already imports only AthkarCore, Foundation and Observation. Keep SwiftUI presentation code in its existing native files. No new display-helper file is needed on this base.

Keep the existing app-facing property types, writable properties, `@MainActor`, `@Observable`, initializer, and AppModel method names and Void returns. Make the extracted long-order helper internal rather than fileprivate so AppModel can call it across files. Its success result is internal coordination, not a replacement for SwiftUI bindings.

Add one narrow repository method, `SettingsRepository.setLongOrderDecision(_:at:)`, which commits the chosen order and the answered flag together. AppModel applies the existing deck reorder only after this method or the ordinary order write returns successfully. Failed changes restore the prior visible setting, report once and remain retryable.

Approve Task002 F2 separately as the ownership split specified below. Task009 owns the AppModel inputs closure and its small clock plumbing. Task002 owns the date-gated session method and portable regressions. Task004 owns passing its captured planning instant to the inputs callback. No worker combines the other tasks' portable source-list additions.

## Inspected baseline and API facts

| Source at 719becf | Fact and implication |
| --- | --- |
| `plans/009-settings-save.md` | Last committed values, safe rollback, one error, successful-save-only deck reordering and an atomic prompt decision are the task's acceptance criteria. The portable seam needs approval before implementation. |
| `ios/Athkar/App/AppModel.swift:5` | SettingsModel has five writable observed properties: Theme, TextSize, LineSpacing, Bool haptics and Bool homePrayerRow. Their didSet observers call a helper that catches the error without rollback. |
| `ios/Athkar/App/AppModel.swift:14` | LongOrder and Bool longOrderPromptAnswered have private setters. The throwing initializer reads seven keys through the concrete SettingsRepository. Repository and error callback are ObservationIgnored. |
| `ios/Athkar/App/AppModel.swift:32` | Two fileprivate methods publish long-order values before writing. They return Void. Only AppModel calls them. |
| `ios/Athkar/App/AppModel.swift:174` | AppModel.setLongOrder always calls `adhkar.applyLongOrder`, even after persistence fails. answerLongOrderPrompt marks answered and writes order through two separate repository writes. |
| `ios/AthkarCore/Sources/AthkarCore/Storage/SettingsStorage.swift:101` | SettingsRepository is a Sendable struct with a concrete GRDB DatabaseWriter. `set(_:for:at:)` encodes JSON and upserts a native row inside `writer.write`. It throws, including transaction/commit errors. |
| `ios/AthkarCore/Sources/AthkarCore/Storage/AppDatabase.swift:19` | `AppDatabase.inMemory()` opens a private migrated real SQLite DatabaseQueue. Its public writer permits test-only SQL fixtures without a new production injection interface. |
| `ios/AthkarCore/Sources/AthkarCore/Storage/AppDatabase.swift:53` | Existing settings columns are key, value_json, origin and updated_at. The proposal adds no table, column, migration, key or JSON shape. |
| `ios/Athkar/Screens/SettingsView.swift:13` | `@Bindable var settings = app.settings` supplies existing theme/text/spacing/homePrayerRow bindings. Haptics uses a manual Binding. Long order calls AppModel through a manual Binding. These call sites remain valid. |
| `ios/Athkar/AthkarApp.swift:73`, `ios/Athkar/Design/ReadingMetrics.swift` | Theme-to-ColorScheme and UIKit/SwiftUI reading metrics already live outside SettingsModel. Leave their types, functions and platform dependencies there. |
| `ios/Athkar/Screens/HomeView.swift:350` | The long-order prompt task presents once and returns. Keeping the persisted flag false permits a later model retry and the prompt on relaunch. This plan does not promise immediate redisplay in the same view lifetime. |
| `ios/Athkar/Deck/AdhkarDeckModel.swift:139` | applyLongOrder rebuilds both decks, keeps the active period's item ID and restarts the other period at its first unread card. Preserve this code and pass `lastPeriod` unchanged. |
| `ios/Athkar/Screens/HomeView.swift:323`, `ios/Athkar/Deck/DeckView.swift:11` | HomeView passes `app.ensureCurrentDay` as a `() -> Bool` method reference for all three decks. Preserve that exact no-argument method when adding F2 clock plumbing. A defaulted Date parameter alone does not preserve the function-reference type. |
| `ios/AthkarTests/TestInfrastructureTests.swift:59` | Existing app-unit success/reload/isolation coverage writes theme and a real deck counter. Preserve it. It has no current-head runtime result from this planning turn. |
| `ios/Package.swift` | Linux AthkarModels explicitly selects six existing production files and excludes AppModel. SDK mode selects the entire Athkar app directory and AthkarTests directory. Test targets discover files in their directories. |

Defaults remain theme system, text medium, spacing comfortable, haptics true, homePrayerRow true, long order original and prompt answered false. Reads must continue to invent no settings rows. Explicit successful selections continue to create native rows even when their value equals the default. Import precedence remains native greater than athkar-pwa greater than ruqyah-pwa, with ties keeping the existing row.

GRDB 7.11.1's actual DatabaseWriter.write implementation and documentation were inspected in Task010's existing dependency checkout. It wraps the closure in a transaction, rolls back thrown errors, and rethrows commit errors. Calling another public repository write from inside that closure would be reentrant and is prohibited.

## Task010 infrastructure used by the proposal

The Task010 final branch head is `89be7013dcdd1b8848cb6c03d037feef457eb6d3`. Comparing it with this source base showed no difference in `ios/Package.swift`, the three Linux runner scripts, or `docs/agents/ios-linux.md`. Sourcebase719becf incorporates that final infrastructure. Its evidence packet at `/home/t1nk33r/Projects/athkar-followups/010-native-verification-evidence/result.json` is historical input, not evidence for this proposal or a future SettingsModel change.

The portable package uses Swift tools version 6.2, iOS 17, AthkarCore and official swift-crypto 5.0.1. AthkarCore uses GRDB 7.11.1 and adhan-swift 1.5.0. Preserve both manifests' dependency declarations and existing resolution files. The pinned crypto revision is `1c80d3aff53fedc445b60692980cb4f19a618657`.

The final runner archives a clean committed HEAD into a unique external snapshot, uses private scratch/cache/test-data directories, disables test parallelism and limits jobs to one or two. It acquires `/tmp/hikaya-build-suite.lock` before `/tmp/athkar-build-suite.lock`, nonblocking. Busy lanes return 3; acquiring neither now is part of this turn's restriction. The runner retains both lanes until its owned process tree is terminal. Core success requires a nonempty Swift Testing result, and models success requires a nonempty passing XCTest result. Release XCTest imports are enabled by the runner.

Task010 reports 37 core Swift Testing tests and six portable XCTest methods per Debug/Release run at its earlier evidence head. Its app SDK build passed there. Its app-unit sources compiled and linked at another recorded head, then CopySwiftLibs packaging failed. None of those counts or results certifies sourcebase719becf, SettingsModel extraction, the proposed tests or iOS runtime behavior. The supported SDK route still executes zero tests and does not establish an installable app.

## Exact Task009 paths and source-list delta

| Proposed path | Proposed edit |
| --- | --- |
| `ios/Athkar/App/SettingsModel.swift` | New production source containing the existing settings class, guarded observer rollback and persistence-success long-order methods. |
| `ios/Athkar/App/AppModel.swift` | Remove the moved class, retain imports needed by AppModel and gate its two existing long-order operations on committed settings. F2 regions need separate approval below. |
| `ios/AthkarCore/Sources/AthkarCore/Storage/SettingsStorage.swift` | Add only the narrow atomic decision method beside the existing setters. |
| `ios/AthkarPortableTests/SettingsPersistenceTests.swift` | New XCTest against the actual extracted class and actual SQLite. |
| `ios/AthkarCore/Tests/AthkarCoreTests/Storage/SettingsDecisionTests.swift` | New Swift Testing storage regressions for transaction success, failure and recovery. |
| `ios/AthkarTests/SettingsPersistenceTests.swift` | New SettingsAppModelTests for the actual native AppModel, existing deck workflow and SwiftUI binding compatibility. |
| `ios/Package.swift` | Proposed one-entry addition to the Linux AthkarModels production sources array, performed only after coordinator scope approval. |

Exact manifest delta, relative to 719becf:

```diff
 sources: ["Deck/DeckModel.swift", "Deck/AdhkarDeckModel.swift", "Deck/RuqyahDeckModel.swift",
-          "Design/ArabicFormat.swift", "Content/BundledContent.swift", "App/TestHooks.swift"]
+          "Design/ArabicFormat.swift", "Content/BundledContent.swift", "App/TestHooks.swift",
+          "App/SettingsModel.swift"]
```

No exclude, target, product, dependency, platform, resource or test-source list changes are proposed. SDK mode and `ios/project.yml` already include the new app source and native test file by directory. No project.yml or generated Xcode-project edit is needed for the Linux seam. The committed generated project remains stale as documented by Task010. A future device route must resolve that through its owner.

Task004, Task006 and Task008 source-list deltas remain in their owned branches. The coordinator combines them with this single addition and verifies the integration head. Task009 does not copy their files or broaden this patch to select their sources. Test SQL can use the inferred database parameter inside `database.writer.write`; no direct GRDB dependency needs to be added to the portable or native test target. Core storage tests already declare and import GRDB. If an explicit GRDB test import proves necessary elsewhere, report the exact reason before expanding the manifest.

## Production behavior to implement after approval

Each of the five writable observed properties retains its setter and didSet. Pass the candidate value and an old-value restoration closure to a private write helper. Add one `@ObservationIgnored private var isRestoringValue = false`. Every observer write first checks this flag.

On error, restore the property's oldValue while the flag is true. End the restoration scope with defer before invoking report(error). This prevents rollback from writing again and leaves the flag clear if the report callback performs another action. Report once, after memory has returned to the committed value. Keep the original error. Avoid making a second database read on the failure path, which could fail independently and obscure the original error. Initialization still uses the throwing repository reads and performs no writes.

Do not replace writable properties with asynchronous setters, publish a separate settings copy, add a repository protocol, or introduce test-only production branches. Linux XCTest will compile and mutate this exact Observable class. Existing bindings will continue to write the same properties synchronously.

Keep `SettingsModel.setLongOrder(_:)`, change its fileprivate access to internal, and let it return Bool with `@discardableResult`. First call repository.set; then publish longOrder and return true. On error, report once and return false without publishing a candidate. Replace the private, independently persisted answered operation with an internal `answerLongOrderPrompt(_ value: LongOrder) -> Bool` helper. It calls the atomic repository method and publishes both model properties only after it succeeds. The removed markLongOrderPromptAnswered method has no caller outside the AppModel source file on this base.

AppModel.setLongOrder retains `(_ enabled: Bool) -> Void` and guards the settings helper before calling `adhkar.applyLongOrder(enabled, active: lastPeriod)`. AppModel.answerLongOrderPrompt retains `(moveLongLast: Bool) -> Void`, makes exactly one atomic settings call, and then directly applies the existing reorder. Do not route it through setLongOrder, which would issue another persistence operation after the transaction. No deck, index, counter, target, completion or current-item change occurs on failure. Successful same-value calls retain existing reorder semantics.

### Narrow atomic storage API

Proposed signature, not implemented:

```swift
public func setLongOrderDecision(_ value: LongOrder, at now: Date = Date()) throws
```

Encode the LongOrder and Bool true using the existing SettingsRepository.json helper before opening one `writer.write` closure. In that closure, upsert `long_order` first, then `long_order_prompt_answered`. Both use origin native and the same supplied timestamp. Use the existing Setting record and existing typed key names. Let every error escape the repository. Return only after the transaction commits.

This method only answers this one prompt. It has no optional answered parameter, arbitrary key collection, caller transaction closure or schema change. The ordinary order toggle continues to write only long_order and must leave the prompt flag untouched. A second-upsert failure rolls back the first upsert as well as metadata. Both absent default rows and previously stored/imported rows must remain exactly as they were after failure.

## Real SQLite tests and recovery

All test names below are proposed. No method has been authored or run in this turn.

Use a fresh `AppDatabase.inMemory()` per case. Seed successful stored values through the real repository. Install test-local SQLite BEFORE INSERT and BEFORE UPDATE triggers for the selected key, using `SELECT RAISE(ABORT, 'task009 rejected settings write')`. Cover both paths because GRDB upsert can encounter either. Install triggers after initialization and baseline snapshots. Remove only those triggers before the recovery attempt. Tests may mutate their private fixture's schema; production migrations and schema remain unchanged.

Use the real repository and writer, not a fake SettingsRepository, fake throwing persistence closure or copied SettingsModel. Assert the model value, repository readback, stored value/origin/timestamp, unrelated rows and the exact error-callback count. For default-valued baselines, assert the rejected operation created no row. A rollback write that changes metadata or reports again must fail the test. Recovery must succeed on the same model and database after removing the failure, with no extra error. Successful reload and database isolation must also pass.

| Proposed portable XCTest method in SettingsPersistenceTests | Required assertions |
| --- | --- |
| `testDefaultsAndInitializationDoNotWriteRows` | All seven effective defaults, zero reports and zero settings writes/rows on construction; initialize from seeded settings as well. |
| `testThemeFailureRollsBackAndCanRetry` | Default and seeded theme failures retain memory and SQLite, one report each, then success and reload. |
| `testTextSizeFailureRollsBackAndCanRetry` | Equivalent assertions for TextSize. |
| `testLineSpacingFailureRollsBackAndCanRetry` | Equivalent assertions for LineSpacing. |
| `testHapticsFailureRollsBackAndCanRetry` | Equivalent assertions for Bool haptics, including prior false. |
| `testHomePrayerRowFailureRollsBackAndCanRetry` | Equivalent assertions for Bool homePrayerRow, including prior false. |
| `testLongOrderFailureRetainsCommittedValueAndCanRetry` | Helper returns false, order and answered flag unchanged, one error, then success; ordinary toggle never answers the prompt. |
| `testPromptDecisionFailureLeavesBothValuesUnchangedAndCanRetry` | Reject the second key after order was attempted. Both choices, absent/default and seeded rows, false answered flag and order remain intact; one error, then both values commit together and reload. |
| `testSuccessfulSettingsReloadAndRemainIsolated` | Write every setting successfully, explicit default selection included; reload actual model and verify a second private database is untouched. |

Core SettingsDecisionTests must exercise the proposed transaction directly, with GRDB DatabaseError/SQLite constraint assertions where available. Proposed cases are `decisionWritesBothNativeRowsAtOneTimestamp`, `decisionRollsBackWhenFirstRowFails`, `decisionRollsBackWhenSecondRowFails`, `decisionFailureDoesNotCreateDefaultRows`, `decisionFailurePreservesExistingOriginsAndTimestamps`, and `decisionRecoversAfterFailureIsRemoved`. Parameterize original/last choices and INSERT/UPDATE paths as needed. Rejecting the second key with RAISE(ABORT), rather than RAISE(ROLLBACK), is deliberate: statement-level abort alone would leave the first statement committed if the implementation mistakenly used two repository transactions. Compare complete settings rows before and after failure and verify both stored JSON forms on success. Keep existing storage-default, on-disk reopen and backup-precedence tests.

## Native AppModel, settings, long-order and device gates

`ios/AthkarTests/SettingsPersistenceTests.swift` should define SettingsAppModelTests and use NativeTestSupport plus private migrated SQLite. Proposed methods:

- `testFailedLongOrderToggleKeepsDecksAndFocusThenRecovers`: test morning and evening active periods, and lastPeriod while the other tab is open. Preserve both arrays, indices, focused IDs, numbers, counters, targets and completion on rejection. Successful retry retains the active item and restarts the other period at first unread.
- `testFailedPromptDecisionKeepsDecksAndUnansweredFlagThenRecovers`: reject the second key for both choices; verify both repository values, memory, deck state and app.failure, then retry and recreate the actual AppModel.
- `testSettingsBindingsRollbackAndReloadCommittedValues`: use real SwiftUI Bindable/Binding writes on the actual extracted Observable model for the writable properties, including successful subsequent writes. Portable Observation tests do not establish SwiftUI control behavior.

SDK compilation must select the actual app and app-unit sources in Debug, and the app in Release. It must cover the moved class, Observation expansion, access-control change, existing SwiftUI bindings, native AppModel methods and any approved F2 integration. Record compiler/link outcomes and packaging outcomes separately. A known packaging failure must still appear as a failed command, with any narrower compiler evidence labeled accurately.

Required existing iOS runtime methods remain open until a documented authorized device route orchestrated from Linux returns results:

- `TestInfrastructureTests.testInMemoryModelsPersistWithoutSharingDatabaseState` and `testAppModelBuildsDecksFromBundledContent`.
- `DeckUITests.testLongOrderReordersDeck`, `testStateSurvivesRelaunch`, `testManualCompletion`, and `testTargetChangeOneTenHundred`.
- `DeckRegressionUITests.testOverflowingCardShowsMoreUntilScrolledToTheEnd`, `testTargetChoiceSurvivesRelaunch`, `testReturningToTheForegroundOnANewDayStartsItAfresh`, and `testLargeCounterResetAsksAndTargetChangeRollsOverFirst`.
- `HomePrayerRowUITests.testRowShowsPrayersOpensPrayerTimesAndCanGiveWayToTheTitle` and `LaunchTests.testLaunchShowsPrayerRow`.
- The proposed SettingsAppModelTests methods above.

Device acceptance also requires rejected setting controls to display the previous value, one save-error presentation, subsequent successful writes, and unchanged Arabic RTL/theme/text/spacing rendering. Exercise both prompt choices, second-row failure, relaunch showing the unanswered prompt, successful retry, and later relaunch without the prompt. Verify active deck focus, other-deck first unread selection, targets/counters and haptics behavior. A prompt model retry is covered portably; alert lifetime/presentation requires device evidence.

SettingsView stays outside Task009's edit scope. Task002 F1's false-result manual-completion VoiceOver announcement belongs to original002. SettingsView also currently posts long-order and haptics announcements from the attempted value. This settings persistence proposal does not change those announcements or certify their failure wording. The coordinator should keep that UI limitation visible when assessing accessibility acceptance. Do not silently add a SettingsView edit to this seam.

Hosted app-unit tests start the normal app's database and reminder lifecycle even when each test constructs an in-memory model. Task010 documents that the existing Feather installation is not an approved hosted-test target. A future route must isolate test app/data/notifications and preserve the user's installation. No new pairing, signing, provisioning, reset-data launch against the real installation, Mac job or SDK installation is authorized here. No new device command is invented in this plan.

## Task002 F2, date-gated reminder completion

At this base, the AppModel inputs closure at lines 112-120 calls ensureCurrentDay then unconditionally collects adhkar.isComplete. ensureCurrentDay at lines 165-170 returns true when it attempted a rollover, not proof that the read succeeded. AdhkarSessionModel.roll at lines 46-56 currently reports a failed read and publishes an empty state dated today. Task002's specified correction retains the prior committed state after that failure. The stale-yesterday suppression defect is therefore an integration risk of that correction, not a claim that this baseline's catch already retains yesterday.

AppModel.today at lines 185-188 shifts Date by TestHooks.dayOffset through Calendar.current and formats it in TimeZone.current. The hook reads a file only in Debug and returns zero in Release. ReminderModel.performReplan captures an unshifted Date before obtaining inputs, then ReminderPlanner formats that instant in inputs.zone. PrayerTimesModel.zone at line 39 uses a stored location's valid zoneId or TimeZone.current. The labels can differ after a zone change/import, at midnight, or under the Debug day-offset hook. Comparing state.date only with AppModel.today is insufficient.

Recommended production rule: a completion set may suppress the planner's current civil date only if `adhkar.state.date == SessionCalendar.localDate(of: plannerNow, in: plannerZone)`. Otherwise it is empty. The empty set must still be supplied with the valid schedule and zone; do not return nil inputs and discard all planning because a session read failed. Do not rewrite stale state, clear yesterday's completion or report a second error while applying the gate.

Proposed method in Task002's existing portable production source:

```swift
func completedPeriods(on localDate: String) -> Set<Period> {
    guard state.date == localDate else { return [] }
    return Set(Period.allCases.filter { isComplete($0) })
}
```

Use this method in the real AppModel inputs closure. This gives Linux tests the actual date gate without copying the gate into a test. It adds no new source selection and leaves isComplete and deck/UI completion behavior unchanged.

### Exact ownership and proposed API delta for F2

| Owner | Proposed path and region |
| --- | --- |
| Original Task009, separate F2 scope approval | `ios/Athkar/App/AppModel.swift`, reminders.inputs closure. Accept the planner instant, call `ensureCurrentDay(now: now)`, capture prayer.zone once, and pass `adhkar.completedPeriods(on: SessionCalendar.localDate(of: now, in: zone))` to PlanInputs. |
| Original Task009, same F2 scope approval | In the same file, retain `ensureCurrentDay() -> Bool` as a wrapper that calls a new `ensureCurrentDay(now: Date) -> Bool` overload with Date(). Move the existing rollover body to that overload. Keep both discardable results. The exact `() -> Bool` callback used by HomeView/DeckView remains valid. Let private today accept `now: Date = Date()`; it still applies the existing TestHooks.dayOffset with Calendar.current and formats in .current. Native tests can use fixed instants without a global clock stub. Launch continues to call today(). |
| Original Task009, same F2 scope approval | New `ios/AthkarTests/ReminderCompletionInputsTests.swift` for the actual AppModel closure at fixed instants. SDK test target discovers it automatically. |
| Original Task002, coordinator-issued F2 amendment | `ios/Athkar/Deck/AdhkarDeckModel.swift`, the internal completedPeriods(on:) method beside isComplete. Extend its owned `ios/AthkarPortableTests/AdhkarPersistenceTests.swift` with gate/recovery/planner tests. Task009 does not edit either file. |
| Original Task004, coordinator-issued adapter amendment | `ios/Athkar/Reminders/ReminderModel.swift`, change `inputs: () -> PlanInputs?` to `inputs: (Date) -> PlanInputs?`, default `{ _ in nil }`; invoke `inputs(now)` using the same captured now supplied to planning and delivered-removal date calculations. If Task004's approved extraction moves that call, its owner makes the equivalent change in the owned source. Task009 does not apply Task004's source-list delta or edit its adapter. |

Passing the captured instant is required for the strict rule. Taking another Date inside the closure could use the next day at midnight while the planner still uses the previous day. Task004 must preserve this contract across its serialized/snapshotted replan work. The coordinator reviews the combined call signature before compiling, without copying ReminderModel or UserNotifications into the Linux target. F2 does not change planner timing, request IDs, horizon, budget, firedToday handling, authorization or prayer-zone policy.

Proposed portable additions in original002's AdhkarPersistenceTests are `testCompletedPeriodsOnlyIncludesMatchingDate`, `testFailedRolloverDoesNotSuppressNewDayRemindersAndCanRecover`, and `testCompletionGateUsesPlannerCivilDateAcrossZones`. Exercise counter and manual completion, yesterday and future dates, same-date completion, incomplete/reopened periods, and a successfully loaded new day. Feed the method's result into the real ReminderPlanner with future and catch-up times, assert today's IDs remain present for stale state, exact-date completion suppresses only today, and future days stay planned. Derive date labels through real SessionCalendar with fixed instants in zones on opposite sides of midnight, not TestHooks offsets applied to the planner.

For real read failure, build a private in-memory app/session with yesterday complete, then temporarily rename `adhkar_item_progress` to a test-only name after initialization. Production load should throw a real SQLite missing-table error. Restore the table name in cleanup before the recovery load, preserving all rows. This failure stays inside the test's database and requires no production failing-store hook. Task002's retained-state behavior must already be present before this case can pass. After restoration, load today's actual rows and verify suppression reflects today's completion only.

Native ReminderCompletionInputsTests should propose `testFailedRolloverInputsDoNotUseYesterdayCompletion`, `testMatchingPlannerDateSuppressesOnlyCompletedPeriods`, `testInputsUsePlannerZoneAndCapturedInstant`, and `testRecoveredRolloverInputsUseCommittedCurrentDay`. Invoke the actual `app.reminders.inputs(fixedNow)` callback and verify its zone, schedule and completion set. Include a valid saved zone different from the device zone and fixed midnight-boundary instants. Debug day-offset and Release no-offset behavior remain separate required SDK/device cases. Do not install a process-global content or clock override for parallel tests.

Linux executes the real completedPeriods method, session/storage behavior and ReminderPlanner. It cannot execute AppModel, SwiftUI or the UserNotifications adapter. Passing the portable gate tests does not prove the AppModel closure uses the gate, receives the same instant or forwards the correct zone. SDK compilation checks integration types. The named native methods and `ReminderUITests.testRemindersArePlannedAndPersist`, plus a physical-device stale-read/recovery notification case, remain required unrun without runtime evidence. Verify that stale completion neither removes today's pending request nor today's delivered notification.

## Proposed Linux queue commands

Run only after the coordinator approves scope, the owners deliver their changes, source is committed and clean, and that turn has a native execution grant. No runner or lock probe was executed for this plan. Use the existing installed Linux Swift, existing Darwin SDK, runner-owned unique results and at most two jobs. Run sequentially under the coordinator queue.

```bash
ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/test-native-core.sh --jobs 2 -c debug --filter 'SettingsDecisionTests|Storage|Backup'

ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/test-native-models.sh --jobs 2 -c debug --filter 'SettingsPersistenceTests|PortableModelTests'

ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/test-native-models.sh --jobs 2 -c release --filter 'SettingsPersistenceTests|PortableModelTests'

# After the separately owned Task002 F2 methods are integrated:
ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/test-native-models.sh --jobs 2 -c debug --filter AdhkarPersistenceTests

ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/test-native-models.sh --jobs 2 -c release --filter AdhkarPersistenceTests

# Each SDK invocation needs its separate granted turn:
ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/ios-linux-compile.sh --jobs 2 -c debug

ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/ios-linux-compile.sh --jobs 2 -c release

ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/ios-linux-compile.sh --jobs 2 -c debug --build-tests
```

Successful core/model runs require exit zero, a nonempty passing result and all requested identifiers actually executed. Record exact source head, host, toolchain, expanded command, log directory, each XCTest method and count, Swift Testing count separately, and terminal process/lock evidence. New proposed names are not an executed count. SDK compilation always records zero executed tests, including when compilation succeeds. Keep packaging failures and every required unrun native/UI/device case visible.

The coordinator's later integration gate runs the full portable Debug/Release and full core suite against its combined immutable head. These do not replace targeted rejection/recovery coverage. Light source checks after implementation are `git diff --check`, `node tools/content-validate.mjs`, and `node tools/content-export-pwa.mjs --check --ruqyah /home/t1nk33r/Projects/ruqyah-al-qareen/content.js`. Content and golden fixtures are unchanged, so no fixture regeneration is proposed. No light content command was executed in this planning turn.

## Approval and unchanged behavior

The concrete Task009 approval is the seven paths above, with exactly one portable production source addition and the one atomic repository method. F2 is a separate bounded approval across the explicitly named owners and paths. Before implementation, reconcile those regions against the coordinator's approved integration base. Return a scope mismatch instead of importing another task's patch or adding a stub, dependency or settings-view edit.

Successful settings persistence/reload/defaults, import precedence, native metadata, SwiftUI property bindings and existing deck ordering/focus/target rules stay intact. Religious content, packs, versions, fonts, PWA/cache behavior, backup schema, publisher identity, auth/providers, fleet policy, model/runtime/history, existing processes and lane ownership stay intact. This handoff does not mark Task009 complete or self-settle it. The coordinator owns implementation approval, native grants, opposite-family review, serial combination/integration and eventual settlement. Required runtime acceptance stays open.
