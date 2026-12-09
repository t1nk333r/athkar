# Task006 source handoff and Linux check plan

Updated on 2026-10-14 after the coordinator returned a real Linux Swift 6.4 test-target compiler failure. This revision preserves the approved production design and changes only the portable test helper.

## State and ownership

- Seat remains GPT 6.1 Sol xhigh on Luna, with full-access/default runtime and existing history.
- Coordinator thread is `f2900e0b-ee1e-4c67-928c-3ae99fcbd01f`.
- Worktree is `/home/t1nk33r/Projects/athkar-followups/006-location-wait`, branch `task/athkar-006-location-wait`.
- Supplied base is `c877e4bead5b7da0a61d4f3ead0367559ca56034`.
- Signed-off corrected source head is `274ec73e633a5a2bf17ad25e4ec2a03bce3acd6e`. Implementation parent is `9fd5bc3fb9f14a808a02e5e6eef8ebf4fb9360ce`.
- Source is committed and ready for queued verification. Overall status is BLOCKED. Portable execution, SDK compilation, required native runtime evidence, and opposite-family review are outstanding.
- No native execution grant was issued for this author revision. The author ran no Swift/compiler/SDK/device command, acquired no native lane, and performed no lane/process probe. The coordinator's earlier attempt is terminal with locks released. This turn does not wait for a grant, push, merge, or settle the thread.

The current fleet and account policies were refreshed. Their hashes are recorded in result.json. The authoritative workflow SHA-256 is `55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507`. Current Linux-only instructions supersede the historical Mac procedure. Eris remains on CPA. No account, provider, authentication, host, service, daemon, device-data, or retry-policy change occurred.

## Author compiler correction

The original catch passed `any Error` into `Result<GeoCoordinates, DeviceLocationError>` inside a Task body. The corrected helper catches DeviceLocationError explicitly. Any unexpected error records XCTFail, signals completion once, and returns without inventing a typed result. The existing XCTUnwrap also rejects that missing result promptly. No unknown error is force-cast or treated as success.

Only ios/AthkarPortableTests/DeviceLocationRequestTests.swift changes in this revision. Every existing assertion and all 26 method bodies are unchanged. Production sources, native adapter tests and Package.swift are byte-identical to the implementation parent. Light checks passed, and result.bundle verifies against the supplied base. No Swift run was made to claim the corrected head compiles.

Coordinator integration must include the new author head, the reviewed Task003 delta and final runner base. The future integrated SHA is not yet known and must be recorded before execution. linux-request.json lists exact author hashes, commands and the serial Debug/Release/core/SDK sequence. Original Opus003 must independently review the correction.

## Exact committed paths

| Path | Change |
| --- | --- |
| `ios/Athkar/DeviceLocation.swift` | Existing caller interface delegates to the request module. Real CoreLocation driver maps Apple types and creates a different manager/delegate per admitted call. |
| `ios/Athkar/OneShotLocationRequest.swift` | New adjacent production module owns admission, authorization, deadline, validation, rounding, cancellation, generation, and completion. |
| `ios/AthkarPortableTests/DeviceLocationRequestTests.swift` | 26 authored deterministic XCTest methods, with file-local effect-recording driver and manual clock. Imports AthkarModels. |
| `ios/AthkarTests/DeviceLocationTests.swift` | Seven separate authored native adapter XCTest methods using actual CLLocation, CLAuthorizationStatus, CLError, and CLLocationManager. Imports Athkar. |
| `ios/Package.swift` | Adds only OneShotLocationRequest.swift to the explicit AthkarModels production source list. |

Every existing package dependency, source entry, exclude, pinned resolution, and SDK branch is preserved. Task010's checkout and remaining scripts/docs were not touched. No support, script, generated project, caller/view, content, PWA, fixture, plan index, or PROJECT_MAP edit occurred. The baseline's repeated-counter haptics fix is unchanged.

The implementation commit contains the real production design and regressions. A second signed-off commit corrects only Task-body test error handling after the actual compiler diagnostic. A separate port-only defect commit was not created. The supplied base retains the original implementation for inspection/reproduction; no copied portable algorithm or deliberately failing intermediate implementation was manufactured.

## Production behavior and seam

DeviceLocation keeps its existing default construction and typed-error coordinate operation. PrayerTimesModel remains the only current coordinate caller and still saves a profile only after success. Its existing unavailable message/manual fallback and isLocating defer remain unchanged. No view-disappearance cancellation feature or new reminder trigger was added.

The app and portable package select the same OneShotLocationRequest production source. It imports Foundation and actual AthkarCore types/rounding. It has a narrow driver factory and clock interface. Linux tests replace only those dependencies; they do not implement request policy or shadow CoreLocation.

Admission reserves one active record before suspension and retains it through the permission-to-fix transition. It holds a distinct immutable Sendable generation token, phase, continuation, driver, and deadline cancellation handle. Cancellation, driver events, and the timer use the same generation-aware input handler and terminal completion path. A result slot also covers cancellation arriving before the continuation is installed. Phase registration precedes driver effects, so synchronous decisions and fixes are handled.

Terminal completion takes the continuation, clears matching ownership, cancels the deadline, invalidates the owned driver, and resumes once. It performs no unconditional cleanup after the async caller resumes. Late cancellation from A cannot stop B. Ordered event tests exercise the same internal handler that production callbacks and task cancellation use; separate real Task.cancel tests cover the actual cancellation hop.

CoreLocation callback signatures have no application request identifier. Reusing one manager and stamping an incoming callback with the current generation would misattribute an old callback to a newer request. Each admitted call therefore owns a distinct manager/delegate session. Its sink permanently captures the originating token. Delegate methods also verify their own manager identity. Invalidation clears the sink/delegate and stops only that session's issued fix operation. The module still rejects stale token events defensively, because teardown does not prove that previously queued events disappeared.

The main regression terminates A, admits B, and replays A's fresh valid fix, error, authorization, timeout, and cancellation while B is live. B must remain pending, with its own driver and deadline intact, until its own valid fix completes. Separate variants terminate A by success, failure, timeout, and real cancellation. Fresh replay samples prevent timestamp validation from concealing a generation defect.

## Approved policy

| Rule | Implementation |
| --- | --- |
| Fix deadline | 15 seconds of monotonic time, starting immediately before the sole fix request after authorization. |
| Permission timeout | None. A decision or caller cancellation ends the permission wait. |
| Freshness | Inclusive age range from minus five through 300 seconds. Timestamp and computed age must be finite. |
| Coordinates | Finite latitude/longitude within inclusive degree ranges, validated before rounding. Zero and endpoints remain valid. |
| Accuracy | Finite and nonnegative. There is no upper accuracy cutoff, so approximate fixes remain acceptable. |
| Batch selection | Newest acceptable sample; the last element wins equal-timestamp ties. An invalid final sample does not hide an earlier valid one. |
| Empty/all-invalid batch | Prompt unavailable result, with teardown. No polling or extra fix request. |
| Rounding | Actual LocationProfile.rounded before returning actual GeoCoordinates, including positive and negative half behavior. |

A valid fix processed at or after the deadline cannot beat a delayed timeout action. Before that boundary, the first terminal event processed on the main actor wins. Duplicate allowed authorization does not issue another fix or reset the timer. Revocation ends a fix wait. No temporary full-accuracy, always-permission, continuous/background, or network request was added. Desired accuracy remains kilometer.

Fifteen seconds bounds an explicit user action while allowing a coarse fix. Five minutes permits a recent cached location for prayer calculations. Five seconds permits a small future timestamp mismatch. These are approved app policies; actual approximate-cache freshness still needs device evidence.

## Authored tests and evidence limits

The 26 portable methods cover denied/restricted and both allowed statuses, indefinite permission waiting, synchronized full-lifetime admission, synchronous driver callbacks, monotonic timeout boundaries, delayed timeout delivery, wall-clock changes, coordinate/accuracy/timestamp validation, nonfinite computed age, inclusive freshness/future skew, reduced accuracy, actual storage rounding, batch selection, empty/stale fixes, real pre-cancellation and both wait cancellations, cancelled busy callers, immutable-generation replays, late permission answers, ordered terminal races, authorization revocation, and configurable fix timing.

The file-local clock explicitly advances and replays scheduled actions. Driver doubles only record effects and deliver events. Tests use XCTest expectations as three-second failure watchdogs and cancel abandoned call tasks. They do not use real sleeps or elapsed-time assertions. Assertions also inspect synchronous driver teardown, so a caller task that has not yet resumed cannot conceal premature completion.

Seven native adapter methods remain unrun:

- DeviceLocationTests.testActualAuthorizationStatusesMapWithoutRequestingPermission
- DeviceLocationTests.testActualCoreLocationErrorsMapToExistingErrors
- DeviceLocationTests.testActualLocationMappingPreservesCoarseAccuracyAndTimestamp
- DeviceLocationTests.testSessionsOwnDifferentManagersWithKilometerAccuracy
- DeviceLocationTests.testDelegateRejectsCallbacksFromAnotherManager
- DeviceLocationTests.testInvalidatedDelegateIgnoresItsOwnQueuedCallbacks
- DeviceLocationTests.testNativeDelegateForwardsEmptyBatchesAndMappedFailures

These tests do not request permission or change real permission settings. Their actual Apple-type mapping, manager/delegate wiring, and retired-callback results still require a documented authorized iOS runtime.

Zero XCTest methods have executed for this change. The coordinator attempted Debug XCTest on immutable integration `53ed742e18f106448a00f6124878cda84379e3b4`, containing author `9fd5bc3`, Task003 `1628aee`, and reviewed runner base `719becf`. Linux production sources compiled, but the portable test target failed at DeviceLocationRequestTests.swift:430:39 before any of the 40 selected methods ran. No corrected-head compilation, core test, SDK compilation, packaging success, or iOS runtime result is claimed. The separate Task003 old-code baseline had six failed and eight passed methods, as reported by the coordinator, and does not certify this change. Actual logs, command, toolchain, exit status and terminal resource audit are retained in coordinator-attempt.json.

## Queued checks

linux-request.json contains the full exact-head commands, selectors, expected method identifiers, output directories, and acceptance. The coordinator must grant each native run explicitly. Every Luna run uses at most two jobs, a unique runner-owned snapshot/scratch, and resource.log.

Acquire /tmp/hikaya-build-suite.lock first, then /tmp/athkar-build-suite.lock, both nonblocking. If the project lane is busy, release the shared lane immediately and return. Never wait while holding one lane. Release owned locks only after the actual process tree is terminal. The existing repository runners implement this ownership procedure.

Requested commands, with the installed Swift selected in linux-request.json, are:

```sh
tools/test-native-models.sh --jobs 2 -c debug
tools/test-native-models.sh --jobs 2 -c release
tools/test-native-core.sh --jobs 2 -c debug
tools/ios-linux-compile.sh --jobs 2 -c debug --build-tests
```

The author branch has 26 location methods and six existing model methods. The prior integrated suite has 40 methods, including eight Task003 regressions. Rerun that full suite in Debug and Release after coordinator integration, and record its actual identifiers/counts and full immutable integration head. Run the full core suite next and report its nonempty final Swift Testing summary separately. SDK compilation includes actual app/native test sources, executes zero tests, and leaves installable packaging open. Report compiler and packaging outcomes separately.

No new Mac/Terra job, host/toolchain provisioning, or live CI change is requested. Historical jobs and locks remain with their owners.

## Required device and UI cases

These acceptance cases stay open without an authorized iOS device result orchestrated from Linux:

- Actual unanswered when-in-use permission prompt, subsequent approval, one fix, and a full post-authorization deadline.
- Actual denial/services-off and applicable restricted state, with the existing error/manual fallback.
- Real approximate fix acceptance without full-accuracy escalation, two-decimal persistence, and evidence that the approved freshness rule works with actual OS caches.
- Real manager/delegate run-loop behavior, old-manager authorization propagation, cancellation/unavailability, and following-request retry.
- Spinner/button recovery, preserving the old saved profile on failure, and persisting only successful rounded coordinates. Existing view tasks do not cancel automatically on disappearance.
- PrayerTimesUITests.testManualLocationScheduleDaysSettingsAndRelaunch
- PrayerTimesUITests.testBackToListShowsTheNextPrayer
- PrayerTimesUITests.testManualLocationByCityName

The existing PrayerTimes UI suite has no permission-path method. New UI-source edits need a separate path grant; this handoff does not add them. Portable tests do not establish Apple error/status mapping, UI persistence, or device behavior.

## Light checks and delivery

Content validation and PWA export consistency passed with the existing sibling ruqyah checkout. Content inputs were unchanged throughout the source work. A staged whitespace check found one extra EOF blank line, which was removed; the final staged and committed diff checks passed. The package was checked against the supplied base for exactly its approved source-list addition. Dependency resolutions and the haptics fix remain unchanged. These checks are recorded in light-checks.json and are not native runtime evidence.

result.bundle verifies with HEAD at the signed-off source commit and the supplied base as its prerequisite. result.json records BLOCKED with SOURCE_READY, all required unrun cases, no owned native processes/locks, and outstanding original Opus003 exact corrected-head review. The worktree is clean. All evidence and artifacts remain outside Git.
