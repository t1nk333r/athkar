Reminder planning now runs one replan at a time. Requests that arrive during a pass are merged into one later pass that uses the latest rules, inputs, clock and delivery record. A pass that something newer has replaced removes, adds and publishes nothing. A refused rule save no longer asks for permission or replans, and a failed permission request is reported. This is follow-up task 004 from `plans/`.

It is stacked on #21, which sits on #20, #19 and #18. Merge them in order.

## Changes

- **Notification seam** (`ios/Athkar/Reminders/ReminderNotifications.swift`): `ReminderModel` reaches iOS only through the `ReminderNotificationCenter` protocol and takes an injectable clock. That lets the production model compile in the portable `AthkarModels` target.
  - The UserNotifications adapter, request content, triggers and delegate moved here unchanged. The only edit is one `private` changed to `fileprivate`.
  - `AppModel`, `AthkarApp` and `ReminderViews` keep their call sites through a convenience initializer.
- **Coalescing writer** (`ReminderModel.swift`):
  - `replan()` counts requests and starts a drain only when none is running. The drain repeats while newer requests have arrived.
  - Every effect is gated on the pass still being the newest one: the delivery record, removals, each add, and `nextPending`.
  - An `add` that is already in flight finishes before the next pass reads pending requests and removes it.
  - Only Athkar's own request IDs are removed; other apps' requests are left alone.
- **Save gate**: `setAdhkar` and `setPrayer` stop before asking for permission or replanning when the rule save fails.
- **Permission errors**: reported through the existing failure banner, then the status is read again. No new copy.
- `ios/Package.swift`: the portable target compiles `Reminders/ReminderModel.swift`. The two iOS-only reminder files stay excluded.

## Provenance and review

These are the reviewed author commits, replayed onto #21's head `1690ced`. The only conflict was the portable source list in `ios/Package.swift`, which now also keeps `OneShotLocationRequest.swift`, `App/SettingsModel.swift` and `Qibla/HeadingReading.swift`. The other five files are byte-identical to the reviewed head `a1a83c2`, and the second commit's patch ID is unchanged.

| Commit | Original | Author | Independent review |
| --- | --- | --- | --- |
| 4d9aa34 | 0c071b5 | Claude Opus 5.5 | Claude Fable 5.1, approved 2026-10-17 |
| 41890dd | a1a83c2 | Claude Opus 5.5 | Claude Fable 5.1, head a1a83c2 approved 2026-10-17 |

The original author wrote the source on a host without Swift. The checks below are the first time it was compiled.

## Linux evidence

Run on Luna with Swift 6.4 and `--jobs 2`; the runners held the shared and project lane locks.

At the reviewed author head `a1a83c2`:
- Red run at `0c071b5`, which keeps the old behaviour behind the new seam: the 8 race and gate tests the author predicted failed and the other 7 passed.
- At `a1a83c2`: all 15 `ReminderReplanTests` and the 6 `PortableModelTests` passed in Debug and Release.

At this PR's head `41890dd`:
- Portable XCTest Debug: 77 tests passed, 0 failures. That's 15 `ReminderReplanTests` and the 62 from #21.
- Portable XCTest Release: the same 77 passed, 0 failures.
- AthkarCore Swift Testing: 120 tests in 25 suites passed.
- iOS SDK app compilation passed, including `ReminderNotifications.swift`.
- iOS SDK test build: `AthkarTests` compiled `ReminderNotificationsTests`, then `CopySwiftLibs` failed with `Passed --strip-bitcode without --strip-bitcode-tool.` This is the packaging failure documented in #18. Zero iOS tests ran.
- `git diff --check` and both content checks passed.

## Draft and BLOCKED

These required iOS runtime cases haven't run. Device access is tracked in #4.

- `ReminderNotificationsTests`:
  - `testCalendarRequestKeepsItsIDContentAndWallClock`
  - `testCatchUpRequestFiresOneSecondAfterPlanning`
  - `testPendingRequestReadsItsTitleAndNextFireDate`
  - `testAuthorizationStatusesMapToTheModelsThreeStates`
- `ReminderUITests.testRemindersArePlannedAndPersist`
- Physical notification cases:
  - Rapid reminder toggles, completion and reopening, and a location change all converge on the real notification centre with no stale or duplicate requests.
  - Delivery after the app is terminated, and after a device reboot.
  - A foreground presentation records it as shown. Tapping it opens the adhkar deck or prayer times.
  - The permission prompt works for allow and deny, for revoking in Settings, and on return to the app.
  - Time-zone and clock changes keep calendar triggers on the wall clock.
  - Completing a period removes today's delivered adhkar banner.

Hosted `AthkarTests` start the app, which replans with the real notification centre. They need an isolated device route that preserves the existing installation, database and notifications.

The committed `ios/Athkar.xcodeproj` is stale and doesn't list the new files. Treat `ios/project.yml` as authoritative; an Xcode route must regenerate the project with XcodeGen, as #18 documents.

**Follow-ups:**
- The reminder date gate (009-F2) needs the planner's `inputs` closure to receive each pass's planning instant. That lets `AppModel` use adhkar completion only for the planner's own date. #25 implements it.
- Permission request errors reuse the existing failure banner, whose wording refers to saving.
- An `add` that never returns stalls later replans. No timeout was added; this is within the plan's scope.
- A persistent add failure is reported again on each replan, as before this change.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
