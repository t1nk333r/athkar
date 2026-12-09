# Review: task 005 "Reject inconsistent bundled content in Release builds" (round 2, delta)

Reviewer: Claude Fable 5.1 on Luna, read-only. Author: Claude Opus 5.5.
Worktree reviewed: `/home/t1nk33r/Projects/athkar-followups/005-luna-bundled-integrity`, branch `task/athkar-bundled-integrity-luna`.
Delta: `d6cd9305425c00bc072fc27a614896b9ddde7013..fe6e1063bce1617e170adf3a9828e3c28114eb3d`, one commit `fe6e106`
"iOS content: name the refused pack or file on the launch screen".
Round 1 (`005-fable-r1.md`) approved `d6cd930` with non-blocking follow-ups; findings 1 and 2 were sent back and are
what this commit addresses. Findings 3 to 6 of round 1 remain recorded follow-ups and were not re-examined here.

## Verdict

**APPROVE** for exact head `fe6e1063bce1617e170adf3a9828e3c28114eb3d`.

Round 1 findings 1 and 2 are resolved. `BundledContentError` now conforms to `LocalizedError` and forwards its existing
`description`, so the launch failure view names the pack, file or item in Release as well as Debug. The new test
exercises that through the real loader and fails without the conformance (red evidence at scratch `4ec811a`). The
mid-write refusal test now installs one `BEFORE INSERT` trigger and its comment states, correctly, why that trigger
fires on an upsert of an existing row. The delta touches only the two files named in the brief, there is no new user
copy, and the full portable, core, SDK and content checks at `fe6e106` match the author's summary. The one item below
is informational and does not need another round.

## Findings

1. **Info, both atomicity tests refuse on the INSERT branch.** `ios/AthkarPortableTests/BundledIntegrityTests.swift:31-39`
   and `ios/AthkarCore/Tests/.../contentInstallBatchRecordsEveryRowOrNone`. With the `UPDATE` trigger removed, the
   portable test's refusal, like the core test's, is raised by a `BEFORE INSERT` trigger. No test now raises a failure
   from the `DO UPDATE` branch of the upsert. I do not want a `BEFORE UPDATE` case added for this merge: what the batch
   write has to guarantee is that GRDB rolls back the whole transaction when any statement throws, and SQLite's
   rollback does not depend on which branch of the failing statement raised. The author's `experiment-v2` and my round
   1 sqlite3 runs both show the first upsert's effect visible inside the transaction and gone after `ROLLBACK`. If a
   later tidy-up wants both branches covered at no cost, change this test's trigger to `BEFORE UPDATE` (the ruqyah row
   exists, so the upsert takes `DO UPDATE`, and an UPDATE trigger alone aborts it, as both experiments show); the core
   test already covers a refused INSERT of a new row. Optional.

No other findings. Round 1 findings 3 to 6 stand as recorded follow-ups.

## Checks (what the brief asked)

### 1. The diff (`git diff d6cd930 fe6e106`)

- **Conformance correct and complete.** `ios/Athkar/Content/BundledContent.swift:179` adds `LocalizedError` to the
  existing `Error, Equatable, CustomStringConvertible` list, and `:205` adds `var errorDescription: String? { description }`.
  `description` (`:193-203`) is a single exhaustive `switch` over the six cases, so `errorDescription` is non-nil and
  names the pack, file or item for every case: `missingContent(id)`, `missingResource(name)`, `missingPack(id)`,
  `checksumMismatch(file, …)`, `duplicateID(id)`, `invalidNoteIndex(id, …)`. `LocalizedError`'s other requirements
  (`failureReason`, `recoverySuggestion`, `helpAnchor`) have protocol-extension defaults of `nil`, which is what the
  launch view wants. `Foundation` is already imported (`:7`). The new doc comment on the enum (`:178`) is accurate.
- **Compiles in the app target.** The portable target `AthkarModels` lists `Content/BundledContent.swift` as a source
  (`ios/Package.swift:35`), and the SDK build at `fe6e106` runs `swift build … --triple arm64-apple-ios --target Athkar`
  over `path: "Athkar"` (`ios/Package.swift:19-23`, `sdk-compile-fe6e106/command.log`), which includes
  `BundledContent.swift` and `AthkarApp.swift`. That build ends `Build complete! (38.40 secs)`, exit 0. The portable
  Debug and Release runs compile the same file for Linux and pass, so the conformance compiles on both Foundations.
- **Launch screen uses `localizedDescription`.** `ios/Athkar/AthkarApp.swift:89`:
  `Text(error.localizedDescription).font(.footnote).foregroundStyle(.secondary)` inside `LaunchFailureView`, which
  takes `let error: any Error`. On both Darwin and swift-corelibs-foundation, `Error.localizedDescription` for a
  `LocalizedError` returns `errorDescription`; the red run shows the pre-fix text was Foundation's generic
  "The operation could not be completed. (AthkarModels.BundledContentError error 3.)", and the green run shows the
  forwarded text. `AthkarApp.swift` is unchanged in the delta.
- **No wording change.** The six `description` strings are byte-identical between `d6cd930` and `fe6e106`; the diff in
  `BundledContent.swift` is one doc comment, one conformance token and one two-line property. The Arabic title in
  `LaunchFailureView` is untouched. No new user copy.

### 2. The new test

`testRefusalDescriptionNamesThePackOrFile` (`BundledIntegrityTests.swift:95-110`) builds two private fixtures: one
with a newline appended to `adhkar.v1.json` (bytes change, JSON still decodes, so only the digest refuses it, through
`.checksumMismatch`) and one with `ruqyah.v1.json` removed (`.missingResource`). For each it calls the production
`BundledContent.load(from:)`, asserts the thrown error's `localizedDescription` contains the file name, and asserts it
equals the error's `description`. Both assertions are meaningful: the first is the user-visible property the launch
view needs, the second pins the forwarding so a later `errorDescription` rewrite cannot drift from `description`
silently. The two cases cover the two refusal kinds a Linux-built IPA is most likely to hit (a mis-bundled file, a
stale manifest digest). Red evidence: scratch `4ec811a` has the final tests over `dbad7ee`'s `BundledContent.swift`
(I confirmed `git diff dbad7ee 4ec811a -- ios/Athkar/Content/BundledContent.swift` and
`git diff fe6e106 4ec811a -- ios/AthkarPortableTests/BundledIntegrityTests.swift` are both empty). In Debug and in
Release it fails at lines 106 and 107 for both fixtures with the generic "BundledContentError error 3." and "error 1."
text, exactly as the author states. Green at `fe6e106`: passed in both configurations.

### 3. The trigger test

`testRefusedLaterRowLeavesEarlierInstallsUnchanged` (`BundledIntegrityTests.swift:28-45`) now creates one trigger,
`reject_ruqyah BEFORE INSERT ON content_installs`, and its comment reads: "The ruqyah row already exists, and SQLite
runs an upsert's BEFORE INSERT triggers before it resolves the conflict into DO UPDATE, so this trigger refuses it."
That is accurate. The ruqyah row exists because `olderInstalls()` inserts adhkar and ruqyah rows first; the author's
`sqlite-trigger/output-v1.log` (sqlite3 3.53.4) shows the INSERT trigger firing on the upsert of the existing row with
both triggers installed and with the INSERT trigger alone, and the UPDATE trigger firing only when installed alone,
matching my round 1 experiment. `output-v2.log` shows the adhkar upsert visible inside the transaction and reverted
after `ROLLBACK`, which is the GRDB path. The author's `README` correctly withdraws the v1 transaction case (the CLI
ran `COMMIT` after the aborted statement). The test still asserts `extendedResultCode == .SQLITE_CONSTRAINT_TRIGGER`
and rows equal to `before`, and at `4ec811a` (per-row loop) it fails at line 44 with the adhkar row rewritten, so it
still bites. On the remaining gap (no `DO UPDATE`-branch refusal) see finding 1: acceptable, no case requested.

### 4. Scope

- `git diff --stat d6cd930 fe6e106`: `ios/Athkar/Content/BundledContent.swift` (+4 −1) and
  `ios/AthkarPortableTests/BundledIntegrityTests.swift` (+23 −7). Nothing else.
- The same diff restricted to `content`, `spec`, `index.html`, `sw.js`, `manifest.webmanifest`, `tools`,
  `ios/AthkarUITests`, `ios/AthkarTests`, `ios/AthkarCore`, `ios/Athkar/App`, `ios/Athkar/AthkarApp.swift` is empty.
- `git diff --check d6cd930 fe6e106` is clean. The worktree is clean at `fe6e106` (`git status --porcelain` empty).
- Commit message describes exactly these two changes; trailers present.

### Author's evidence at `fe6e106` (read from `005-luna-evidence/`)

Every `resource.log` records `head=fe6e1063bce1617e170adf3a9828e3c28114eb3d` and `locks=released`.

| Run | Exit | Observed |
| --- | --- | --- |
| `models-debug-fe6e106` | 0 | `Executed 117 tests, with 0 failures`; `BundledIntegrityTests` passed, 11 executed, 11 `passed` lines |
| `models-release-fe6e106` | 0 | `Executed 117 tests, with 0 failures`; `BundledIntegrityTests` passed, 11 executed, 11 `passed` lines |
| `core-debug-fe6e106` | 0 | `Test run with 121 tests in 25 suites passed` |
| `sdk-compile-fe6e106` | 0 | `Build complete! (38.40 secs)`, `--target Athkar`, arm64-apple-ios |
| `sdk-build-tests-fe6e106` | 1 | known `CopySwiftLibs … --strip-bitcode` failure; zero iOS tests executed |
| `red-release-4ec811a` | 1 | 11 executed, 5 failures: lines 106, 107 (x2) and 44 only |
| `red-debug-4ec811a` | 1 | same 5 failures |
| `content-validate.fe6e106.log`, `content-export-check.fe6e106.log` | 0 | success lines |

The eleven methods in each green run are the ten from round 1 plus `testRefusalDescriptionNamesThePackOrFile`.

## Independent run

Run independently by the reviewer on Luna from a fresh detached worktree `/tmp/fable-005-r2` at
`fe6e1063bce1617e170adf3a9828e3c28114eb3d` (clean, `git status --porcelain` empty), with
`ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift`, `--jobs 2 --filter BundledIntegrityTests`, results
under `/home/t1nk33r/Projects/athkar-followups/reviews/005-fable-r2-runs/`. The shared lane
`/tmp/hikaya-build-suite.lock` was held by another runner's `swift-test` at 04:17 and 04:19 local; the driver retried
every 150 s holding nothing (two attempts exited 3, "Shared native lane is busy") and got the lane on the third Debug
attempt. The Release run followed on its first attempt. Each `resource.log` records `head=fe6e1063…`,
`repo=/tmp/fable-005-r2` and `locks=released`.

| Run | Results directory | Exit | BundledIntegrityTests |
| --- | --- | --- | --- |
| Debug | `models-debug-fe6e106-attempt3` | 0 | `Executed 11 tests, with 0 failures`; 11 `passed`, 0 `failed` |
| Release (`-Xswiftc -enable-testing`) | `models-release-fe6e106-attempt1` | 0 | `Executed 11 tests, with 0 failures`; 11 `passed`, 0 `failed` |

The eleven methods executed in each: testChangedByteIsRefused, testDuplicateIDsAreRefused,
testIncorrectDigestOfALaterPackLeavesEarlierInstallsUnchanged, testManifestWithoutARequiredPackIsRefused,
testMissingLaterListedPackLeavesEarlierInstallsUnchanged, testMissingManifestIsRefused, testMissingPackFileIsRefused,
testNoteIndexOutsideDetailsIsRefused, testRefusalDescriptionNamesThePackOrFile,
testRefusedLaterRowLeavesEarlierInstallsUnchanged, testUnchangedPacksLoadAndReplaceOlderInstalls. This matches the
author's counts. The scratch worktree was removed afterwards; `driver.sh`, `driver.log`, `driver.stdout` and the
per-attempt `.out` files are kept beside the results.

## Commands run (read-only except the scratch worktree)

```
cat reviews/005-fable-r1.md ; cat 005-luna-evidence/SUMMARY.md ; ls -la 005-luna-evidence
cd 005-luna-bundled-integrity
git log --oneline -3 ; git status --porcelain
git diff --stat d6cd930 fe6e106 ; git diff d6cd930 fe6e106 ; git diff --check d6cd930 fe6e106
git diff --stat d6cd930 fe6e106 -- content spec index.html sw.js manifest.webmanifest tools ios/AthkarUITests ios/AthkarTests ios/AthkarCore ios/Athkar/App ios/Athkar/AthkarApp.swift   # empty
sed -n 70,110p ios/Athkar/AthkarApp.swift                              # LaunchFailureView uses error.localizedDescription
grep -n -A40 "enum BundledContentError" ios/Athkar/Content/BundledContent.swift ; head -12 ... | grep import
cat ios/AthkarPortableTests/BundledIntegrityTests.swift
git cat-file -t 4ec811a                                                 # commit (reachable)
git diff --stat dbad7ee 4ec811a -- ios/Athkar/Content/BundledContent.swift            # empty
git diff --stat fe6e106 4ec811a -- ios/AthkarPortableTests/BundledIntegrityTests.swift # empty
git log -1 --format='%H%n%an <%ae>%n%s%n%n%b' fe6e106
sed -n 1,80p ios/Package.swift                                          # AthkarModels sources; sdk target Athkar path "Athkar"
# evidence
for d in red-*-4ec811a models-*-fe6e106: cat $d/exit-status ; grep -E "Executed|error:|failed" $d/check.log ; grep -c "Test Case 'BundledIntegrityTests\..*' passed" ; grep head= $d/resource.log
cat core-debug-fe6e106/exit-status ; grep "tests in .* suites" core-debug-fe6e106/check.log
cat sdk-compile-fe6e106/exit-status ; grep "Build complete" sdk-compile-fe6e106/check.log ; head -5 sdk-compile-fe6e106/command.log
cat sdk-build-tests-fe6e106/exit-status ; grep -E "strip-bitcode|error:" sdk-build-tests-fe6e106/check.log
tail -1 content-validate.fe6e106.log ; tail -1 content-export-check.fe6e106.log ; tail -5 lane-attempts.log
cat sqlite-trigger/experiment-v1.sh sqlite-trigger/experiment-v2.sh sqlite-trigger/output-v1.log sqlite-trigger/output-v2.log sqlite-trigger/README
cat scratch-red-review/0001-*.patch
# lane state (observed only)
ls -la /tmp/hikaya-build-suite.lock /tmp/athkar-build-suite.lock ; fuser -v /tmp/hikaya-build-suite.lock /tmp/athkar-build-suite.lock
# scratch worktree for the independent run (created, then removed)
git -C /home/t1nk33r/athkar worktree add --detach /tmp/fable-005-r2 fe6e1063bce1617e170adf3a9828e3c28114eb3d
reviews/005-fable-r2-runs/driver.sh    # ATHKAR_SWIFT=... /tmp/fable-005-r2/tools/test-native-models.sh --jobs 2 --filter BundledIntegrityTests -c {debug,release} --results reviews/005-fable-r2-runs/models-<cfg>-fe6e106-attemptN ; retry on exit 3 every 150 s, 30 min cap
git -C /home/t1nk33r/athkar worktree remove /tmp/fable-005-r2
```

Nothing in the author's worktree was edited, committed, or pushed. No lock was removed; the only locks taken were the
runner's own, released by it. No process was killed.
