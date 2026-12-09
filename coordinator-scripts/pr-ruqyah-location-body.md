The native location request now waits a bounded time and ignores callbacks from an earlier request. The ruqyah deck now shows a count, completion or reset only after SQLite stores it. Both are follow-up tasks 006 and 003 from `plans/`.

This PR is stacked on #18 because its tests use #18's Linux portable XCTest target. Merge #18 first.

## Changes

- **006 Location waits** (`ios/Athkar/OneShotLocationRequest.swift`, `DeviceLocation.swift`): a one-shot request has a 15-second fix deadline. A new request replaces the old one, and a late callback can't complete a newer request. Invalid fixes are rejected and typed `DeviceLocationError`s are kept. The real CoreLocation adapter stays outside the portable target. `ios/Package.swift` admits the platform-free request file only.
- **003 Ruqyah saves** (`ios/Athkar/Deck/RuqyahDeckModel.swift`): each change runs on a candidate and is published only after its transaction succeeds. A rejected reading returns nil, so there's no haptic, advance or dialog. A failed read during a reset or day roll no longer replaces today with an empty day; the next `ensureCurrentDay` retries the roll. «بدء رقية جديدة» still keeps today's first completion time.

## Provenance and review

The commits are reviewed author commits, replayed onto #18's head `eeb0608` with identical stable patch IDs. The 7 changed files are byte-identical to the earlier validated integration tree.

| Commit | Original | Author | Independent review |
| --- | --- | --- | --- |
| 3b6e4b6 | 9fd5bc3 | GPT-6.1 Sol | Claude Opus 5.5, approved |
| 8a21f38 | 274ec73 | GPT-6.1 Sol | Claude Opus 5.5, delta 9fd5bc3..274ec73 approved 2026-10-17, no findings |
| 792fb70 | 447f6e5 | Claude Opus 5.5 | DeepSeek V4.1 Flash, approved with 1628aee |
| 3470907 | 1628aee | Claude Opus 5.5 | DeepSeek V4.1 Flash, head 1628aee approved 2026-10-17 |

## Linux evidence at 3470907

Run on Luna with Swift 6.4, `--jobs 2`, and runner-owned shared and project lane locks:

- Portable XCTest Debug: 40 tests passed, 0 failures. That's 26 `DeviceLocationRequestTests`, 8 `RuqyahPersistenceTests` and 6 `PortableModelTests`.
- Portable XCTest Release: the same 40 tests passed, 0 failures.
- AthkarCore Swift Testing: 114 tests in 24 suites passed. This includes the Ruqyah and Backup suites.
- iOS SDK app compilation, including the real CoreLocation adapter: passed.
- iOS SDK test build: `AthkarTests.xctest` compiled and linked, then failed in `CopySwiftLibs` with `Passed --strip-bitcode without --strip-bitcode-tool.` This is the packaging failure documented in #18. Zero iOS tests ran and no installable app was produced.
- `git diff --check`, `node tools/content-validate.mjs` and `node tools/content-export-pwa.mjs --check --ruqyah …`: passed.

Before the fixes, the new ruqyah tests reproduced the rejected-write, unreadable-history and unreadable-new-day failures.

## Draft and BLOCKED

**Required iOS runtime cases that haven't run** (device access is tracked in #4):

- `DeviceLocationTests`: testActualAuthorizationStatusesMapWithoutRequestingPermission, testActualCoreLocationErrorsMapToExistingErrors, testActualLocationMappingPreservesCoarseAccuracyAndTimestamp, testSessionsOwnDifferentManagersWithKilometerAccuracy, testDelegateRejectsCallbacksFromAnotherManager, testInvalidatedDelegateIgnoresItsOwnQueuedCallbacks, testNativeDelegateForwardsEmptyBatchesAndMappedFailures
- `PrayerTimesUITests`: testManualLocationScheduleDaysSettingsAndRelaunch, testManualLocationByCityName, testBackToListShowsTheNextPrayer, and the permission prompt path on a device with real permission settings
- `DeckUITests.testRuqyahRepeatCountingToCompletion`, `DeckRegressionUITests.testCompletingTheRuqyahAgainReopensTheDialog`, `AutoFitUITests.testRuqyahPagesFitWithoutScrollingAtEveryTextSizeAndSpacing` and `ScreenshotUITests.testCaptureDeckRuqyahAndCompletion`
- On a device: ruqyah counting, completion and reset with VoiceOver, and the final-counter haptic

The committed `ios/Athkar.xcodeproj` is stale and doesn't list the new `OneShotLocationRequest.swift`, so treat `ios/project.yml` as authoritative. An Xcode route must regenerate the project with XcodeGen, as #18 documents.

**Must fix before merge:** `AppModel.ensureCurrentDay()` uses one guard for all decks. If the ruqyah tables stay unreadable across midnight, this change keeps the ruqyah deck on its old date. The guard then returns true on every call, and `DeckView` drops taps in the morning and evening decks too. Task 002 brings the same retained-date behavior to adhkar, so the fix is a per-deck gate after 002's change is integrated. **#25 implements this gate. Fable 5.1 approved it on 2026-10-17.** The stack merges in order, so don't release from any point between this PR and #25.

**Follow-ups from review, not blocking:**

- With a second writer, a completed deck shows a synthesized `completedAt` and origin, and a `.day` reset shows a cached `hasHistory`. No second writer is wired at this base.
- `HomeView` announces a reset to VoiceOver even when SQLite rejected it. This is a view-layer limitation that existed before this PR.
- `RuqyahDeckModel` duplicates the range semantics of `HistoryRemoval.covers`.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
