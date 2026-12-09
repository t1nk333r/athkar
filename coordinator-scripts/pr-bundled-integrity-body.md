The app now refuses inconsistent bundled content in Release builds, as it already did in Debug. Before any bundled pack is used, and before `content_installs` changes, every pack listed in the manifest is checked:

- its SHA-256 must match the manifest;
- the required packs must be present;
- every ID must be unique across the adhkar and ruqyah packs;
- every `noteIndex` must point to one of its item's details.

A refusal now throws a `BundledContentError` that names the pack or file, which the launch screen shows. The old `assert` vanished in Release builds. The install records are written in a single transaction after validation, so a refused bundle, or a refused row, leaves every earlier record unchanged. This is follow-up task 005 from `plans/`.

It sits directly on `main`, which now includes #18–#26.

## Changes

- **`ios/Athkar/Content/BundledContent.swift`**
  - `load` and `recordInstalls` share one validation step, which runs before any content is returned or any row is written.
  - The recorded checksum is the manifest digest the file was just checked against.
  - The unused `ContentManifest.file(of:)` is removed.
  - `BundledContentError` conforms to `LocalizedError`, so Release builds show its message. No wording changed.
- **`ios/AthkarCore/.../Storage/ContentInstallStorage.swift`**: adds `record(_: [ContentInstall])`, which upserts every row in one `writer.write`. The single-row `record(_:)` stays.
  - This is the only `AthkarCore` change. The coordinator authorized it because the packet's goal requires an atomic metadata update.
- **Tests**:
  - 11 portable `BundledIntegrityTests`. Each runs on a temporary copy of the packs with an in-memory database. They cover:
    - a changed byte;
    - a wrong digest on the later pack;
    - a missing pack, a missing manifest and a manifest without a required pack;
    - duplicate IDs;
    - a `noteIndex` of −1 and one equal to the number of details;
    - a refused later row;
    - error descriptions naming their pack or file.
  - One core test, `contentInstallBatchRecordsEveryRowOrNone`.
- Unchanged: packs, versions, religious text, fixtures and the PWA.

## Provenance and review

These are the reviewed author commits, replayed onto #26's head `db02ad6` without conflicts. Each patch ID matches its original, and all four files are byte-identical to the reviewed head `fe6e106`. A merge with `main` at `fc56162` produces exactly this tree.

| Commit | Original | Author | Independent review |
| --- | --- | --- | --- |
| ca15a21 | dbad7ee | Claude Opus 5.5 | Claude Fable 5.1 |
| 81aafb1 | d6cd930 | Claude Opus 5.5 | Claude Fable 5.1, head d6cd930 approved with non-blocking follow-ups, 2026-10-18 |
| 937fd14 | fe6e106 | Claude Opus 5.5 | Claude Fable 5.1, delta d6cd930..fe6e106 approved, 2026-10-18 |

The task was reassigned on 2026-10-18 from its original Jupiter seat, which produced no commits, to Luna.

## Linux evidence

Run on Luna with Swift 6.4 and `--jobs 2`. The runners held the shared and project lane locks.

**Red runs**, on scratch commits kept off the branch:

| Fix under test | Scratch head | Result |
| --- | --- | --- |
| Validation | `7a8e39c`: tests only | Release: 9 tests ran, 8 failed with 28 assertion failures. Debug: the old `assert` crashed the test process. |
| Single transaction | `fd95b07`: one transaction per row | The new portable test failed in Debug and Release, and the core test failed. |
| `LocalizedError` and trigger comment | `4ec811a`: final tests over the old file | 11 tests ran, with 5 failures in the two targeted tests only. |

**At this PR's head `937fd14`**, run by the coordinator:
- Portable XCTest Debug: 117 tests passed, 0 failures, including 11 `BundledIntegrityTests`.
- Portable XCTest Release: the same 117 passed, 0 failures.
- AthkarCore Swift Testing: 121 tests in 25 suites passed.
- iOS SDK app compilation passed.
- iOS SDK test build: `AthkarTests` linked. Then `CopySwiftLibs` failed with `Passed --strip-bitcode without --strip-bitcode-tool.`, the packaging failure documented in #18. No iOS tests ran.
- `git diff --check` and both content checks passed.

The author ran the same set at `fe6e106` with the same results. The reviewer reran the 11 `BundledIntegrityTests` in Debug and Release, and all passed.

## Unverified on device

Device access is tracked in #4. These iOS runtime cases are still unrun:
- `TestInfrastructureTests.testBundledPacksRecordActualChecksumsAndVersions`, which now goes through the new validation and the batch write;
- `TestInfrastructureTests.testAppModelBuildsDecksFromBundledContent`;
- `TestInfrastructureTests.testInMemoryModelsPersistWithoutSharingDatabaseState`;
- `AthkarUITests/LaunchTests.testLaunchShowsPrayerRow`;
- the launch failure screen text on iOS.

**Follow-ups from review, not blocking:**
- The structural checks cover adhkar and ruqyah only, matching `content-validate.mjs`. A future bundled suwar pack would have its digest checked but not its IDs.
- Launch checks and decodes the packs twice, about 60 KB. A recorder overload that takes the decoded content would remove the second pass.
- The Debug-only `ATHKAR_UITEST_CONTENT_DIR` path still throws `CocoaError` for a missing file.
- No test mixes an unchanged row and a changed row in one call.
- No atomicity test refuses a row on the upsert's `DO UPDATE` branch. A `BEFORE UPDATE` trigger would cover it.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
