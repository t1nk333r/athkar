Athkar can now be verified natively on Linux. The real app deck and content models run under XCTest, AthkarCore runs under Swift Testing, and all app sources compile against the existing iOS SDK. Native adhkar and ruqyah completion haptics now fire only on the final tap of a counter whose target is greater than 1. This matches the PWA rule merged in #17. The follow-up plans and the index navigation contract record the remaining work.

This PR publishes two pieces on current main `4ab95ca`: the reviewed preparation `9239844` and the Task010 infrastructure `89be701`/`719becf`. It keeps the merged history fix from #16. PWA `index.html` and `sw.js` are left out so the final-counter haptics and cache v66 from #17 stay as merged. All commits are signed off.

## Review

GPT-6.1 Sol wrote the content, so the reviewer had to come from another model family. Claude Opus 5.5 (xhigh) reviewed exact head `eeb0608` on 2026-10-17 and **approved its source and scope**. The approval covered the lock order and the busy-lane exit 3, caller-held descriptor checks, owned-subreaper cleanup without pattern kills, zero-test rejection, isolated scratch, the portable target compiling the real production files, consistent pins, the `target > 1` haptics gate for every deck, and no PWA, content, or fixture changes. The runtime gates below stay open.

## Linux evidence at exact head eeb0608

Luna, Swift 6.4, `--jobs 2`, runner-owned locks taken in order: `/tmp/hikaya-build-suite.lock` then `/tmp/athkar-build-suite.lock`. Each `resource.log` names `eeb0608`.

- Portable XCTest, Debug: 6 `PortableModelTests` methods passed with 0 failures.
- Portable XCTest, Release (`-enable-testing`): the same 6 passed with 0 failures.
- AthkarCore Swift Testing: 114 tests in 24 suites passed, including #16's session changes at this head.
- iOS SDK app compilation (`tools/ios-linux-compile.sh --jobs 2`): passed.
- iOS SDK test build (`--build-tests`): `AthkarTests.xctest` compiled and linked, then failed in `CopySwiftLibs` with `Passed --strip-bitcode without --strip-bitcode-tool.` Zero iOS tests ran and no installable IPA was produced.

## Draft and BLOCKED for required runtime acceptance

These cases have not run.

- Hosted app-unit tests:
  - `TestInfrastructureTests.testBundledPacksRecordActualChecksumsAndVersions`
  - `TestInfrastructureTests.testAppModelBuildsDecksFromBundledContent`
  - `TestInfrastructureTests.testInMemoryModelsPersistWithoutSharingDatabaseState`
- UI tests that drive the changed `DeckView.tap` path:
  - `DeckUITests.testTapCountsCompletesAndAdvances`
  - `DeckUITests.testRuqyahRepeatCountingToCompletion`
  - `DeckUITests.testTargetChangeOneTenHundred`
  - the `DeckRegressionUITests` tap and completion cases
  - `ScreenshotUITests.testCaptureDeckRuqyahAndCompletion`
  - `AthkarUITests/LaunchTests.testLaunchShowsPrayerRow`
- On-device haptics:
  - A 1-count card is silent.
  - An intermediate tap is silent.
  - The final tap of a counter whose target is greater than 1 vibrates once.
  - Nothing vibrates with the haptics toggle off.
  - A ruqyah segment with one reading is silent, and one with several readings vibrates on the last.
  - Accessibility announcements are unchanged.

Hosted tests start the user's normal bundle, database, and reminder lifecycle. The current route is not approved against the existing Feather installation. These cases need an isolated device route that preserves the user's data; device access is tracked in #4. No new Mac, provisioning, signing, identity, or live CI migration is performed. Feather 1.0 build 1 remains the earlier artifact.

The committed `ios/Athkar.xcodeproj` is stale, so treat `ios/project.yml` as authoritative. An Xcode route must regenerate the project with XcodeGen before building. XcodeGen is not installed on Luna.

## Follow-ups from review (not blocking)

- `ATHKAR_SHARED_BUILD_LOCK` silently moves the shared lane. It should require an explicit fixture mode or warn.
- The supervisor passes a child exit of 2 or 3 straight through. A real failure can then look like a usage error or a busy lane. It should map those exits to 1 and log the original.
- Two signal windows around `child_pid` can write `exit-status` early or signal a PID that was already reaped.
- Plan 010's TERM/INT fixtures, zero-selected fixtures, and shellcheck run are not recorded.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
