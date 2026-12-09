# Task 005 (Luna): bundled integrity, evidence summary

Host luna. Branch task/athkar-bundled-integrity-luna, base 84fe0b8. Final commit dbad7ee8dd2fa847af9576d3f0b744bb083a15a7.
Swift: /home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift (swift-6.4-RELEASE). All native runs: --jobs 2, runner-owned locks, released.

| Run | Head | Command | Exit | Result |
| --- | --- | --- | --- | --- |
| red-release-7a8e39c | 7a8e39c (scratch, detached, off branch) | test-native-models.sh -c release --filter BundledIntegrityTests | 1 | 9 executed, 8 failed, 28 assertion failures; control passed |
| red-debug-7a8e39c | 7a8e39c | test-native-models.sh --filter BundledIntegrityTests | 1 | testChangedByteIsRefused: load did not throw, then BundledContent.swift:106 assert trapped (Illegal instruction); no Executed line |
| models-debug-dbad7ee | dbad7ee | test-native-models.sh | 0 | Executed 115 tests, 0 failures (9 BundledIntegrityTests) |
| models-release-dbad7ee | dbad7ee | test-native-models.sh -c release | 0 | Executed 115 tests, 0 failures (9 BundledIntegrityTests) |
| core-debug-dbad7ee | dbad7ee | test-native-core.sh | 0 | Swift Testing: 120 tests in 25 suites passed |
| sdk-compile-dbad7ee | dbad7ee | ios-linux-compile.sh | 0 | Build complete; zero tests; no IPA |
| sdk-build-tests-dbad7ee | dbad7ee | ios-linux-compile.sh --build-tests | 1 | AthkarTests arm64 bundle linked; accepted known CopySwiftLibs strip-bitcode failure; zero iOS tests |

Scratch red patch: scratch-red/0001-*.patch (tests + error cases only; load/recordInstalls unchanged).
Content checks at dbad7ee: content-validate.dbad7ee.log, content-export-check.dbad7ee.log (both exit 0). git diff --check 84fe0b8..dbad7ee: clean.

## Round 2: atomic batch record (coordinator-authorized scope expansion)

Final commit d6cd9305425c00bc072fc27a614896b9ddde7013 on top of dbad7ee. Scratch red fd95b07 (detached, off branch; patch in
scratch-red-atomic/): recordInstalls keeps dbad7ee's per-row loop; the batch method writes one transaction per row.

| Run | Head | Command | Exit | Result |
| --- | --- | --- | --- | --- |
| red-release-fd95b07 | fd95b07 | test-native-models.sh -c release --filter BundledIntegrityTests | 1 | 10 executed, 1 failure: testRefusedLaterRowLeavesEarlierInstallsUnchanged line 45, adhkar row written while ruqyah refused |
| red-debug-fd95b07 | fd95b07 | test-native-models.sh --filter BundledIntegrityTests | 1 | same: 10 executed, 1 failure |
| red-core-fd95b07 | fd95b07 | test-native-core.sh --filter contentInstall | 1 | 2 tests; contentInstallBatchRecordsEveryRowOrNone failed at StorageRepositoryTests.swift:268 (rows changed) |
| models-debug-d6cd930 | d6cd930 | test-native-models.sh | 0 | Executed 116 tests, 0 failures (10 BundledIntegrityTests) |
| models-release-d6cd930 | d6cd930 | test-native-models.sh -c release | 0 | Executed 116 tests, 0 failures (10 BundledIntegrityTests) |
| core-debug-d6cd930 | d6cd930 | test-native-core.sh | 0 | Swift Testing: 121 tests in 25 suites passed |
| sdk-compile-d6cd930 | d6cd930 | ios-linux-compile.sh | 0 | Build complete; zero tests; no IPA |
| sdk-build-tests-d6cd930 | d6cd930 | ios-linux-compile.sh --build-tests | 1 | AthkarTests arm64 bundle linked; accepted known CopySwiftLibs strip-bitcode failure; zero iOS tests |

Content checks at d6cd930: content-validate.d6cd930.log, content-export-check.d6cd930.log (exit 0). git diff --check 84fe0b8..d6cd930 clean.

## Round 3: review findings 1 and 2 (Fable 5.1 r1 on d6cd930)

Final commit fe6e1063bce1617e170adf3a9828e3c28114eb3d on top of d6cd930. Scratch red 4ec811a (detached, off branch; patch in
scratch-red-review/): final tests over dbad7ee's BundledContent.swift (per-row loop, no LocalizedError).
sqlite-trigger/: sqlite3 3.53.4 trigger-order experiment. experiment-v1's transaction case is invalid (the CLI ran COMMIT after
the aborted statement); experiment-v2 runs one session with ROLLBACK, as GRDB does.

| Run | Head | Command | Exit | Result |
| --- | --- | --- | --- | --- |
| red-release-4ec811a | 4ec811a | test-native-models.sh -c release --filter BundledIntegrityTests | 1 | 11 executed, 5 failures: testRefusedLaterRowLeavesEarlierInstallsUnchanged line 44 (adhkar row written; trigger error matched); testRefusalDescriptionNamesThePackOrFile lines 106-107 x2 (generic "BundledContentError error 3/1") |
| red-debug-4ec811a | 4ec811a | test-native-models.sh --filter BundledIntegrityTests | 1 | same: 11 executed, 5 failures |
| models-debug-fe6e106 | fe6e106 | test-native-models.sh | 0 | Executed 117 tests, 0 failures (11 BundledIntegrityTests) |
| models-release-fe6e106 | fe6e106 | test-native-models.sh -c release | 0 | Executed 117 tests, 0 failures (11 BundledIntegrityTests) |
| core-debug-fe6e106 | fe6e106 | test-native-core.sh | 0 | Swift Testing: 121 tests in 25 suites passed |
| sdk-compile-fe6e106 | fe6e106 | ios-linux-compile.sh | 0 | Build complete; zero tests; no IPA |
| sdk-build-tests-fe6e106 | fe6e106 | ios-linux-compile.sh --build-tests | 1 | AthkarTests arm64 bundle linked; accepted known CopySwiftLibs strip-bitcode failure; zero iOS tests |

Content checks at fe6e106: content-validate.fe6e106.log, content-export-check.fe6e106.log (exit 0). git diff --check 84fe0b8..fe6e106 clean.
