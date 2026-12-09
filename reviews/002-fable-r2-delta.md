# Review: Athkar follow-up 002 (adhkar save), round 2 delta

- Reviewer: Claude Fable 5.1 (independent; the delta's author is Opus 5.5). Read-only; no Swift run.
- Worktree: `/home/t1nk33r/Projects/athkar-followups/mars-002-adhkar-save`, branch `task/athkar-002-adhkar-save`.
- Head reviewed: **d7ba39f55e04c3fddc4a7cff441f05cdf0bad053**. Delta `97f8c18..d7ba39f`: one file,
  `ios/AthkarPortableTests/AdhkarPersistenceTests.swift`, +10/−4. The full branch `719becf..d7ba39f` still
  touches only the two owned paths; the model blob is identical at 97f8c18 and d7ba39f.
- Policy read: `/home/t1nk33r/.agents/AGENTS.md` (sha256 55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507).
- Date: 2026-10-17.

## Verdict

**APPROVE WITH NON-BLOCKING FOLLOW-UPS** for exact head d7ba39f. The delta needs no change. Round 1's condition
(Linux portable XCTest and SDK compilation of the head passing) is discharged by the evidence below. The
remaining follow-ups are round 1's findings 1, 2 and 4, which live in AppModel/HomeView outside 002's owned
paths and are unchanged. Round 1's finding 3 is resolved by the added `import GRDB`.

## Findings

### 1. Informational. The doc comment says "read" where the history-removing save does a delete
- `ios/AthkarPortableTests/AdhkarPersistenceTests.swift:461-462`.
- Claim: "A day load and a save both read it first, with a plain filter." For `save(_:removing:)`
  (`AdhkarSessionStore.swift:67`) the first statement on `adhkar_item_progress` is `filter(...).deleteAll(db)`,
  not a read. The conclusion still holds: `makeDeleteStatement` (`SQLQueryGenerator.swift:210-248`) emits a plain
  `DELETE FROM … WHERE …` when there is no GROUP BY or join, so SQLite throws "no such table" at prepare and
  nothing else in the transaction runs.
- No failure scenario; wording only. Optional fix: "touch it first" instead of "read it first". Not required.

### 2. Informational. The iOS SDK test-bundle build was not rerun at d7ba39f
- `evidence-mars/002-adhkar-save/sdk-tests-1.console:150-153` (at 97f8c18): compilation reached CopySwiftLibs,
  then failed with `Passed --strip-bitcode without --strip-bitcode-tool`, the packaging failure that
  `docs/agents/ios-linux.md:160-166` records as known. `002-fix-r1` contains `sdk-app-1` only.
- The delta is test-only and adds an import of a module the app already links, so a compile regression is
  unlikely, but under the workflow this suite is "not run at d7ba39f", not passed.
- Fix: the coordinator records it as not run, or reruns it on the lane if the PR body needs it. Not a blocker.

## Verified

Test intent, traced against `AdhkarDeckModel.swift` at d7ba39f and `AdhkarStorage.swift` /
`AdhkarSessionStore.swift` (both unchanged since 719becf):
- Hiding `adhkar_item_progress` makes `load(date:)` throw on its first statement. `AdhkarRepository.session(in:)`
  reads `AdhkarItemProgress.filter(...).fetchAll` (`AdhkarStorage.swift:195-197`) before the
  `AdhkarDay.fetchOne(key:)` at `:202`, and `load` calls it for the first period before the history queries
  (`AdhkarSessionStore.swift:25-26`). The read runs inside `reader.read`, so nothing is written.
- `testFailedDayLoadKeepsTheCommittedDayAndRetriesBeforeAnyChange` (`:250-299`). The five reported failures are
  roll (`:267`), roll (`:275`), then `tap` → `dayIsCurrent()` → `roll` (`AdhkarDeckModel.swift:79, 302-306`),
  `setManualCompletion` → `dayIsCurrent()` (`:155-156`, reached because the rule returns true for the incomplete
  morning), and `reset(.day)` → `dayIsCurrent()` (`:195`). Each returns before `commit` / `store.save`, so no row
  is written or deleted while the table is hidden; `:283` compares the records to `stored` after restore. After
  restore the first `reset(.day)` only rolls (`:285-286`), and the tap at `:292` writes tomorrow's rows while
  today's stay equal to `stored.prefix(2)` (`:297`).
- Had a save been reached, `write()` runs `saveItems` (reads `adhkar_item_progress`,
  `AdhkarSessionStore.swift:83-85`) before `saveCompletion` touches `adhkar_days` (`:103`), and
  `save(_:removing:)` deletes from `adhkar_item_progress` first (`:67`). Both throw at their first statement
  inside the write transaction, so a partial write is impossible.
- `testOnDiskDatabaseKeepsCommittedRowsThroughRejectedWritesAndUnreadableDays` (`:334-369`): snapshot equal after
  the failed roll (`:359`); successful roll after restore (`:361-363`, 2 messages: rejected tap + failed load);
  the reopened `DatabasePool` sees only the committed rows (`:366-368`). This also settles round 1's open
  question: the pool's reader connections see the table again after `ALTER TABLE … RENAME` back, in Debug and
  Release.

Doc comment (`:459-464`) against GRDB 7.11.1, `Package.resolved` revision b83108d, checkout under
`002-fix-r1/models-filter-debug-1/scratch/checkouts/GRDB.swift`:
- `fetchOne(db, key: [String: …])` (`FetchableRecord+TableRecord.swift:474`) and `deleteOne(db, key:)`
  (`TableRecord.swift:754`) both reach `filter(keys:)` (`RequestProtocols.swift:783, 811`). Its
  `filterWhenConnected` (`:822`) calls `columnsForUniqueKey` (`Database+Schema.swift:1101-1140`), which wraps
  `primaryKey(tableName)` in `try?`, swallowing `noSuchTable`, then finds `tableExists` false and returns nil;
  the caller then hits `fatalError("table … has no unique key on column(s) …")` at `RequestProtocols.swift:835`.
  That is the exact text of the round-1 crash (`002-adhkar-save/models-debug-4.console:280`, signal 4).
- Plain `filter(expression)` selects and deletes consult the schema only through `tableExists` in
  `expectsSingleResult` / `grouping` (`SQLQueryGenerator.swift:191, 483`), which throw or return false and never
  trap. The comment's claims are accurate.

Red check (`002-fix-r1/redcheck-filter-debug-1`): `resource.log` head 98900d449818c8f48b07f69b6edbad2fff7e7a40,
a scratch commit on 69b0fdf whose only diff is this delta's test file (10+/4−); the run's repo copy carries the
d7ba39f test blob dc192bb and the base model blob 25e524a. 10 executed, 57 failures, 0 unexpected, no fatal error,
exit 1. `:287` fails with tomorrow's rows gone: morning `[:]` instead of `["morning-03": 2]`, evening completion
`nil` instead of manual. That is the base defect (base `roll` installs `.empty(date:)` on failure and base
`persist()` saves `state` directly), so the regression still detects the deletion of the next day's saved rows.
Tests 9 and 10 also fail on the replaced date (`:312, :316-317, :330`; `:353-354, :359`).

Green runs at d7ba39f (`resource.log` head d7ba39f…, host luna; repo copies with test blob dc192bb, model 4f140c0,
store 1c342b4): `models-filter-debug-1` 10/10; `models-full-debug-1` 16/16; `models-full-release-1` 16/16;
`sdk-app-1` "Build complete!", exit 0. The filter run made 17 busy-lane attempts (`exit 3`) two minutes apart
before attempt 18 acquired the lane, without touching the existing writer, per the workflow.

Other seams (`:13-247`): tests 1-7 use only `RAISE(ABORT)` triggers, under which key lookups still find the table
and primary key and the statement throws. No test calls `records()` while a table is hidden.
`Dictionary(uniqueKeysWithValues:)` at `AdhkarSessionStore.swift:86` is protected by the
`(local_date, period, item_id)` primary key. No index unwraps. No remaining trap-instead-of-throw seam.

Hygiene: `git diff --check` clean; no added line over 120 characters; `import GRDB` resolves through the test
target's `AthkarCore` dependency (`ios/Package.swift:34`), as `RuqyahPersistenceTests` already does on the stack;
the schema (`AppDatabase.swift:67-85`) has no foreign key, trigger or view referencing either adhkar table, so the
rename affects nothing else.

## Not run (by instruction)

Swift build, XCTest, `tools/test-native-models.sh`, `tools/ios-linux-compile.sh`. The iOS runtime cases named in
the author's result stay open.
