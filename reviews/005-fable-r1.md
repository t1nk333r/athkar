# Review: task 005 "Reject inconsistent bundled content in Release builds" (round 1)

Reviewer: Claude Fable 5.1 on Luna, read-only. Author: Claude Opus 5.5.
Worktree reviewed: `/home/t1nk33r/Projects/athkar-followups/005-luna-bundled-integrity`, branch `task/athkar-bundled-integrity-luna`.
Exact head: `d6cd9305425c00bc072fc27a614896b9ddde7013` (commits `dbad7ee`, `d6cd930` on base `84fe0b8`).
Packet: `plans/005-bundled-integrity.md` at `task/athkar-followup-source-base`. The "review 9423e08" step was excluded by the coordinator and was not done.

## Verdict

**APPROVE WITH NON-BLOCKING FOLLOW-UPS** for exact head `d6cd9305425c00bc072fc27a614896b9ddde7013`.

The change meets the packet's goal. Every manifest-listed pack is read and digest-checked, the two packs the app reads are decoded and structurally validated, and all of that happens before any pack content is returned or any `content_installs` row is written. Refusals are thrown `BundledContentError` values in Debug and Release; there is no `assert`, `precondition`, `fatalError` or force-unwrap on the validation paths. The install metadata is written in one GRDB transaction. The author's red/green evidence is consistent with the commits, and I reproduced the key claims by reading the logs and the scratch commits. The findings below are quality and follow-up items, none of which block the serial merge.

## Findings

1. **Low, test comment overstates coverage.** `ios/AthkarPortableTests/BundledIntegrityTests.swift:31-40`. The test installs both a `BEFORE INSERT` and a `BEFORE UPDATE` trigger and the comment says the upsert "can reach the row through INSERT or UPDATE". In SQLite an `INSERT ... ON CONFLICT DO UPDATE` runs its `BEFORE INSERT` triggers before conflict resolution, so the INSERT trigger aborts first on both the fresh-row and the existing-row paths and the UPDATE trigger never fires. I confirmed this with sqlite3 3.53.4 (command below). The test still proves all-or-nothing: the adhkar row's UPDATE from the first statement is rolled back, which is the property the packet asks for, and the red run at `fd95b07` shows it failing without the batch write. But a failure raised from the DO UPDATE branch is not exercised anywhere. Suggested fix: keep a single trigger per case and make the comment match, for example `BEFORE UPDATE` only in this test (the ruqyah row already exists, so DO UPDATE is the realistic path; the UPDATE trigger alone also aborts, verified below), leaving the INSERT-path failure to the core test `contentInstallBatchRecordsEveryRowOrNone`.

2. **Low, launch screen loses the diagnostic text.** `ios/Athkar/Content/BundledContent.swift:148` and `:178`, shown by `ios/Athkar/AthkarApp.swift:89`. `LaunchFailureView` renders `error.localizedDescription`. `BundledContentError` is `CustomStringConvertible` but not `LocalizedError`, so a user who hits a refusal in Release sees Foundation's generic "The operation couldn't be completed. (Athkar.BundledContentError error N.)" rather than the message in `description`. For the missing-file case this is a small step back from the base: `CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: name])` produced a localized message naming the file. The other cases were already opaque at base (`missingContent`). Suggested fix, inside the packet's scope: `extension BundledContentError: LocalizedError { var errorDescription: String? { description } }` and a one-line portable test that `localizedDescription == description`.

3. **Info, structural validation covers the two packs the app reads.** `ios/Athkar/Content/BundledContent.swift:76-111`. `verified` digests every pack in the manifest, which is what the packet asks, but `validate()` checks IDs and `noteIndex` only for adhkar and ruqyah. That equals `tools/content-validate.mjs` for today's manifest (two packs) because the validator's single `seen` set spans adhkar, ruqyah and suwar, and suwar is not bundled. When the suwar pack is added to `manifest.json` for the iOS app, its pages will be digest-checked but not ID-checked unless `validate()` grows with it. No change needed now; worth a comment or a note in the suwar bundling task.

4. **Info, packs are verified and decoded twice at launch.** `AppModel.launch` calls `load()` then `recordInstalls`, and both run `verified`. The author listed this. About 60 KB is read, hashed and decoded twice, which is negligible. A later tidy-up could add `recordInstalls(_ content: BundledContent, in:now:)` that reuses the verified value, with the bundle-reading overload kept for tests.

5. **Info, Debug-only override path still throws `CocoaError`.** `ios/Athkar/Content/BundledContent.swift:144-146`. With `ATHKAR_UITEST_CONTENT_DIR` set, a missing file surfaces as `CocoaError` from `Data(contentsOf:)` rather than `.missingResource`. Debug-only and author-listed. Optional: catch and map, so Debug and Release report the same error for the same condition.

6. **Info, one untested mix.** No test records a batch where one pack's row is unchanged and another's changed in the same call (the existing tests cover all-unchanged, this task covers all-changed and all-refused). The `continue`/`append` logic is four lines and reads correctly, so this is optional.

## Checks (what the brief asked)

### Correctness at the exact head (`git diff 84fe0b8 d6cd930`)

- **Use or write before validation.** None. `load(from:)` decodes the manifest and calls `verified`, which reads every listed file, compares its SHA-256 with the manifest, then decodes adhkar and ruqyah, builds `ContentPacks`, runs `validate()` and only then returns. `recordInstalls` calls `verified` first, reads the installed rows, builds the `changed` list and performs one `record(_: [ContentInstall])`. `AppModel.launch` (`ios/Athkar/App/AppModel.swift:105-106`) calls `load()` then `recordInstalls`, and constructs the model only after both. The red logs at `7a8e39c` show the base writing the adhkar row before the ruqyah refusal; at `d6cd930` every refusal test asserts the rows equal the pre-state.
- **ID uniqueness vs `tools/content-validate.mjs`.** The validator (`tools/content-validate.mjs:121-122,126,158,195`) uses one `seen` set across both adhkar periods, ruqyah segments and suwar pages. `validate()` uses one `Set` across both adhkar periods and ruqyah segments. For the bundled packs the scope is the same: cross-period and cross-pack duplicates are refused. The test covers a cross-period duplicate (`evening-01` renamed to `morning-01`) and a within-ruqyah duplicate.
- **`noteIndex` bound vs consumers.** `validate()` requires `details.indices.contains(noteIndex)`, i.e. `0 ..< details.count`. The validator rejects `noteIndex >= details.length` (`tools/content-validate.mjs:144`) and the schema sets `minimum: 0` (`content/schema/adhkar.schema.json:92-94`), so the Swift rule equals validator plus schema. Consumers: `AdhkarItemContent.visibleDetails` (`BundledContent.swift:36-39`) guards `noteIndex < details.count` then slices `details[..<noteIndex]`, which would trap on a negative value, so the lower bound is exactly what makes it safe; `hasExtendedDetails` (`:42`) and `SourceSheet` (`ios/Athkar/Screens/DeckDialogs.swift:17`, `offset == item.noteIndex`) are consistent. The test exercises `-1` and `details.count` on the first morning item with a note (`morning-12`, `noteIndex` 1, 2 details; I checked the first `"noteIndex": 1` in the file belongs to that item, so `replaceFirst` edits the intended item). Today's pack has no item outside the bound and none with `noteIndex == details.count`.
- **Error domain in Release.** `grep -nE "assert|precondition|fatalError|try!|\)!|\]!" ios/Athkar/Content/BundledContent.swift` finds nothing. Thrown types are `BundledContentError`, `DecodingError`, `ContentPackError.wrongPack` and, for the Debug-only directory override, `CocoaError` from `Data(contentsOf:)` (finding 5). `BundledContentError` gained `Equatable`, which the tests use for exact matching.
- **Recorded checksum.** The row stores `pack.sha256`. `verified` has just thrown unless the file's SHA-256 equals `pack.sha256`, so the stored value equals the verified digest and equals what the base stored. `PortableModelTests.testBundledContentRecordsRealChecksumsAndPreservesInstallDate` asserts the row's checksum equals both the recomputed digest and the manifest value, and passed in both configurations.
- **Skip-when-unchanged logic.** A row is skipped only when the installed `version` and `checksum` both equal the manifest's; otherwise a `ContentInstall` with `now` is appended. `guard !changed.isEmpty` avoids an empty transaction. The all-unchanged case preserves `installedAt` (existing portable test, passed); the all-changed case replaces the two older rows with the real ones (`testUnchangedPacksLoadAndReplaceOlderInstalls`, passed). Rows for packs no longer in the manifest are untouched, as before.
- **Existing callers.** `AppModel.swift:105-106`: same signatures, now a thrown error instead of a Release-silent assert. `ios/AthkarTests/NativeTestSupport.swift:22-23` and `ios/AthkarTests/TestInfrastructureTests.swift:8-30` are unchanged and remain valid by reading; the SDK test bundle still fails at the known `CopySwiftLibs` step so they did not execute, and their portable twins (`PortableTestSupport`, `PortableModelTests`) passed. The UI-test pack writer (`ios/AthkarUITests/UITestSupport.swift:201-242`) recomputes each pack's SHA-256 after rewriting it, and the four `makeContentPack` call sites use distinct IDs with the review item at most once, so those packs pass the new checks (by reading; UI tests do not run on Linux).
- **`ContentManifest.file(of:)` removal.** `git grep -n "file(of" d6cd930 -- ios tools` has no match; the two uses in `load` were replaced by the `files` dictionary lookups.

### Atomicity

- **One transaction.** GRDB 7.11.1 (both `Package.resolved` files). `DatabaseWriter.write` (checkout `GRDB/Core/DatabaseWriter.swift:416-425`) is `writeWithoutTransaction { db.inTransaction { result = try updates(db); return .commit } }`, and `Database.inTransaction` (`GRDB/Core/Database.swift:1511` onward) rolls back when `operations` throws and rethrows the first error. `DatabaseQueue` (tests) and `DatabasePool` (production, WAL) both use this default, so `record(_ installs:)` is one transaction on disk as well as in memory. `upsert` is `INSERT ... ON CONFLICT(pk) DO UPDATE SET ...` (`GRDB/Record/MutablePersistableRecord+DAO.swift:64-79`).
- **Trigger tests.** Both tests inject the failure through a `BEFORE INSERT` trigger (see finding 1 for the UPDATE trigger). Core test: an UPDATE of `adhkar` followed by a refused INSERT of `suwar`, rows unchanged, `extendedResultCode == .SQLITE_CONSTRAINT_TRIGGER`. Portable test: an UPDATE of `adhkar` followed by a refused upsert of the existing `ruqyah` row, rows unchanged, same result code. What the batch write has to protect is the first statement's UPDATE, and both tests check exactly that. My sqlite3 experiment below shows the first statement's effect is visible inside the transaction and gone after `ROLLBACK`, which is why the per-row loop at `fd95b07` fails these tests and the batch write passes them.

### Test quality

- **Red proves the tests bite.** Scratch `7a8e39c` (parent `84fe0b8`) adds only the error enum cases to `BundledContent.swift` plus the tests; `load` and `recordInstalls` are byte-identical to base (I diffed it). Release: 9 executed, 8 failed, with `did not throw error` and the adhkar row rewritten while ruqyah was refused; the control test passed. Debug: `testChangedByteIsRefused` reached the base `assert` at `BundledContent.swift:106` and the process trapped (`Illegal instruction`), which is the Debug-only behaviour the packet describes. Scratch `fd95b07` (parent `dbad7ee`) implements the batch method as one transaction per row; the new portable test failed at line 45 in Debug and Release (10 executed, 1 failure), and the core test failed at `StorageRepositoryTests.swift:268`.
- **Green matches the head.** `models-debug-d6cd930` and `models-release-d6cd930` logs: `Test Suite 'BundledIntegrityTests' passed`, `Executed 10 tests`, 10 `passed` lines and 0 `failed`, 116 total in each. `core-debug-d6cd930`: 121 tests in 25 suites passed. `content-validate.d6cd930.log` and `content-export-check.d6cd930.log` end with their success lines. `sdk-compile-d6cd930`: `Build complete!`; `sdk-build-tests-d6cd930`: the known `Passed --strip-bitcode without --strip-bitcode-tool.` failure, zero iOS tests.
- **No vacuous assertions.** `assertRefused` asserts both entry points throw the exact expected `BundledContentError` and that the rows equal the pre-state captured by `olderInstalls`, which itself asserts two rows. `testChangedByteIsRefused` also asserts the edited pack loads after re-digesting, so only the digest was refusing it. The first space in `adhkar.v1.json` is at byte 2 (indentation), so the edit changes bytes without changing meaning.
- **Isolation and cleanup.** Each test builds its own `ContentFixture` and in-memory database. Fixture directories go under `ATHKAR_TEST_TMP` (the runner points it at the results directory) or the system temp directory, named with a UUID, removed in `deinit` and on a failed `init`. Dates are fixed epochs. Files are removed before `bundle()` is first called, avoiding Foundation's bundle directory caching. No shared mutable state.

### Scope

- `git diff --stat 84fe0b8 d6cd930` lists exactly the four files in the brief. The same diff restricted to `content/`, `spec/`, `index.html`, `sw.js`, `manifest.webmanifest`, `tools/`, `ios/AthkarUITests` and `ios/AthkarTests` is empty. `content/manifest.json` still lists adhkar 1.2.0 and ruqyah 1.0.1 with their original digests.
- The only `AthkarCore` change is the 7-line `record(_ installs: [ContentInstall])` plus its 23-line test, as authorized.
- `git diff --check 84fe0b8 d6cd930` is clean.

## Optional independent run

Run independently by the reviewer on Luna from a fresh detached worktree `/tmp/fable-005-review` at `d6cd9305425c00bc072fc27a614896b9ddde7013` (clean, `git status --porcelain` empty), with `ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift`, `--jobs 2 --filter BundledIntegrityTests`, results under `/home/t1nk33r/Projects/athkar-followups/reviews/005-fable-runs/`. The shared lane `/tmp/hikaya-build-suite.lock` was held by Hikaya Gradle runs from 00:07 to 00:52 UTC; the loop retried every 150 s holding nothing (18 attempts exited 3, "Shared native lane is busy") and got the lane on the nineteenth Debug attempt. The Release run followed on its first attempt. The runner's `resource.log` records `head=d6cd930…` and `locks=released` for both.

| Run | Results directory | Exit | BundledIntegrityTests |
| --- | --- | --- | --- |
| Debug | `models-debug-d6cd930-attempt19` | 0 | `Executed 10 tests, with 0 failures`; 10 `passed`, 0 `failed` |
| Release (`-Xswiftc -enable-testing`) | `models-release-d6cd930-attempt1` | 0 | `Executed 10 tests, with 0 failures`; 10 `passed`, 0 `failed` |

The ten methods executed in each: testChangedByteIsRefused, testDuplicateIDsAreRefused, testIncorrectDigestOfALaterPackLeavesEarlierInstallsUnchanged, testManifestWithoutARequiredPackIsRefused, testMissingLaterListedPackLeavesEarlierInstallsUnchanged, testMissingManifestIsRefused, testMissingPackFileIsRefused, testNoteIndexOutsideDetailsIsRefused, testRefusedLaterRowLeavesEarlierInstallsUnchanged, testUnchangedPacksLoadAndReplaceOlderInstalls. This matches the author's counts. The scratch worktree was removed afterwards; `driver.log` and the per-attempt `.out` files are kept beside the results.

## Commands run (read-only unless stated)

```
# packet and diff
git show task/athkar-followup-source-base:plans/005-bundled-integrity.md
git diff --stat 84fe0b8 d6cd930
git diff 84fe0b8 d6cd930 -- ios/Athkar/Content/BundledContent.swift ios/AthkarCore/... ios/AthkarCore/Tests/...
git diff --check 84fe0b8 d6cd930                                   # clean
git diff --stat 84fe0b8 d6cd930 -- content spec index.html sw.js manifest.webmanifest tools ios/AthkarUITests ios/AthkarTests   # empty
git show 84fe0b8:ios/Athkar/Content/BundledContent.swift
git grep -n "file(of" d6cd930 -- ios tools                          # no match
grep -nE "assert|precondition|fatalError|try!|\)!|\]!" ios/Athkar/Content/BundledContent.swift   # no match
git grep -n -E "recordInstalls|BundledContent\.load|TestHooks\.contentDirectory|ATHKAR_UITEST_CONTENT_DIR" d6cd930 -- ios tools
git grep -n "noteIndex" d6cd930 -- ios
grep -nE "noteIndex|duplicate|uniq|Set\(|seen" tools/content-validate.mjs ; sed -n 115,200p tools/content-validate.mjs
grep -n -B1 -A4 '"noteIndex"' content/schema/adhkar.schema.json
node -e '<check first morning item with noteIndex; items outside 0..<details; noteIndex==details.length>'   # morning-12, none, 0
head -c 24 content/adhkar.v1.json | od -c                           # first space at byte 2
# scratch red commits
git show --stat 7a8e39c ; git show 7a8e39c -- ios/Athkar/Content/BundledContent.swift   # only the enum cases
git show --stat fd95b07 ; git show fd95b07 -- ios/AthkarCore/Sources/AthkarCore/Storage/ContentInstallStorage.swift
# evidence
cat 005-luna-evidence/SUMMARY.md ; cat */exit-status ; grep -c "Test Case 'BundledIntegrityTests\..*' passed" models-*-d6cd930/check.log   # 10 and 10
grep -E "Executed|did not throw|Illegal|BundledContent.swift:106" red-*/check.log
tail -2 content-validate.d6cd930.log content-export-check.d6cd930.log
# GRDB 7.11.1 source from the evidence scratch checkout
grep -n -A12 "public func write<T>(_ updates: (Database) throws -> T) throws -> T" GRDB/Core/DatabaseWriter.swift
sed -n 1511,1550p GRDB/Core/Database.swift ; grep -rn -E "ON CONFLICT|DO UPDATE SET" GRDB/Record
# SQLite trigger experiment (sqlite3 3.53.4, throwaway /tmp database)
#   both triggers, upsert of existing row  -> "insert-trigger fired"
#   UPDATE trigger only, same upsert       -> "update-trigger fired"
#   BEGIN; upsert adhkar; upsert ruqyah(aborts); SELECT -> adhkar 1.2.0 visible; ROLLBACK; SELECT -> adhkar 0.9.0
# lane state
ls -la /tmp/hikaya-build-suite.lock /tmp/athkar-build-suite.lock ; fuser -v /tmp/hikaya-build-suite.lock
# scratch worktree for the optional run (created, then removed)
git -C /home/t1nk33r/athkar worktree add --detach /tmp/fable-005-review d6cd9305425c00bc072fc27a614896b9ddde7013
ATHKAR_SWIFT=... /tmp/fable-005-review/tools/test-native-models.sh --jobs 2 --filter BundledIntegrityTests -c debug   --results reviews/005-fable-runs/models-debug-d6cd930-attemptN
ATHKAR_SWIFT=... /tmp/fable-005-review/tools/test-native-models.sh --jobs 2 --filter BundledIntegrityTests -c release --results reviews/005-fable-runs/models-release-d6cd930-attemptN
git -C /home/t1nk33r/athkar worktree remove /tmp/fable-005-review
```

Nothing in the author's worktree was edited, committed, or pushed. No lock was removed; the only locks taken were the runner's own, released by it. No process was killed.
