# Task 010 final Linux source and verification plan

Final head: `89be7013dcdd1b8848cb6c03d037feef457eb6d3`. Baseline: `748c5aeee782d9d1ffec08e6ce781059f1121371`.
Host: Luna. Executor: GPT-6.1 Sol xhigh, full-access/default.
Authoritative workflow SHA-256: `55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507`.
Coordinator: `f2900e0b-ee1e-4c67-928c-3ae99fcbd01f`.

The approved source adds hosted AthkarTests, in-memory production support, a deterministic portable package selecting the six existing deck/content/format/hooks production files, official swift-crypto 5.0.1 and its actual resolved revision, and bounded Linux runners. Production changes are AppModel initializer access only and BundledContent CryptoKit/Crypto imports only. Content, fixtures, baseline haptics and published version/build remain unchanged.

The existing Swift 6.4 toolchain satisfies swift-crypto's Swift 6.2 requirement. Debug and Release each executed six actual production-source XCTest methods. Filtered AthkarCore executed 37 Swift Testing tests in six suites. These native runs used committed head c17ccead7d2f3d97850074d480e46b94fb8fada4. Only README/docs changed afterward; native inputs match the final head. The exact final committed head passed 35 harmless runner cases plus bash syntax, shellcheck and full-range diff checks. Harmless checks execute zero Swift/XCTest tests.

The installed xtool SDK route uses `--build-system swiftbuild --triple arm64-apple-ios --toolset <existing-bundle>/toolset-swb.json`, `XCODE_EXTRA_PLATFORM_FOLDERS=<existing-bundle>/Developer/Platforms`, a toolset/bin PATH prefix and unset SDKROOT. App compilation passed at c17ccead7d2f3d97850074d480e46b94fb8fada4. App-unit sources compiled and linked at 39832e4c7033accbcd601996f84d0af9097990f3, then CopySwiftLibs packaging failed with `Passed --strip-bitcode without --strip-bitcode-tool.` The actool asset-symbol step is recorded. No SDK configuration/install, signing, IPA installation, device action or CI migration occurred.

Both locks were acquired nonblocking, shared first then Athkar, for every native run. All native process trees and harmless fixtures are terminal. Both lane locks are released and passed the nonblocking audit. Queue-grant release remains coordinator-owned. No further checks will start without coordinator authorization.

Hosted AthkarTests start the normal `local.dev.athkar` on-disk app DB and reminders before individual in-memory tests. No device run against the existing Feather installation is approved. The generated committed Xcode project is stale; future authorized Xcode use requires regeneration from project.yml. No new Mac work is authorized. Runtime acceptance remains BLOCKED for the three TestInfrastructureTests methods and LaunchTests.testLaunchShowsPrayerRow listed in result.json. Required UI, accessibility, sensors, haptics and notification device evidence remains open.

All seven commits are signed off. Result bundle, exact commands, real test identifiers, earlier failures, source manifest and terminal resource audit are in this evidence directory. Task005 approved earlier source c496551 and preflight prep9239844; the final delta still needs separate read-only exact-head review. Coordinator owns serial integration and completion.

The original preflight is retained in linux-plan-preflight.md. Current commands/outcomes and required unrun methods are authoritative in linux-request.json and result.json.
