# Task 010 source and Linux verification plan

Baseline: `748c5aeee782d9d1ffec08e6ce781059f1121371`.
Branch: `task/athkar-010-native-verification`.
Host: Luna. Executor: GPT-6.1 Sol, xhigh, full-access/default runtime.
Coordinator: `f2900e0b-ee1e-4c67-928c-3ae99fcbd01f`.
Authoritative workflow SHA-256:
`55c8879438136e8f19c4c24685c138774e7f7b1e5f77ac659e22adce47b9e507`.

The packet records START for independent source work. Hikaya retains its unfinished
work and historical jobs. No native execution grant has been issued to this task.
No native build or test will run during this source turn.

## Authorized source work

1. Add an AthkarTests app-unit target to `ios/project.yml`, with an Athkar host,
   AthkarCore dependency and the existing app scheme's test action.
2. Add reusable in-memory production database/content support and XCTest cases
   that load the actual app bundle, record pack checksums/versions and construct
   production models. Keep fixtures isolated and assert database independence.
3. Change only the access of `AppModel(database:content:today:)` from private to
   internal, as the coordinator clarified. Leave its implementation unchanged.
4. Add `tools/test-native-core.sh`: installed Swift selection, filters, at most two
   jobs, unique scratch/output directories, nonblocking shared then project locks,
   verified inherited lock descriptors, and exact process/resource logs.
5. Replace the obsolete Mac procedure in `docs/agents/ios-linux.md` and the README
   testing section with Linux-only instructions and explicit evidence limits.

Light checks include bash syntax, shellcheck, YAML structure, diff review and a
shell runner harness using private fixture locks and a command recorder. That
harness executes no Swift and contributes no native runtime evidence.

## Installed capability inventory

- `/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift` reports Swift 6.4,
  `swift-6.4-RELEASE`, target `x86_64-unknown-linux-gnu`.
- `/home/t1nk33r/.local/bin/xtool` reports commit
  `f0a1f90efdbb0dc023e276ff529da92618da7a87`. Its documented build input is a
  SwiftPM app, while Athkar currently has an XcodeGen application specification.
  `xtool dev build` exposes configuration, sign, IPA and target-triple options,
  but no job-count option. Do not use its default build without a bounded route.
- `~/.swiftpm/swift-sdks/darwin.artifactbundle/swift-sdk.json` describes schema 4.0
  and iOS 27.0 SDK paths for arm64 device and arm64/x86_64 simulator triples.
  Swift 6.4's `swift sdk list` reports no installed SDKs despite those files.
  This discovery discrepancy remains unresolved; no compilation was attempted.
- Apple XCTest frameworks in that artifact bundle are Darwin binaries, not a
  Linux XCTest runtime. No iOS device execution route is granted for this task.
- Shellcheck 0.11.0 and util-linux flock are available. No tool installation,
  credentials, signing, live CI or historical jobs need changes for source work.

## Concrete proposed scope expansion, not implemented

The smallest portable production slice is `DeckModel.swift`,
`AdhkarDeckModel.swift`, `RuqyahDeckModel.swift`, `ArabicFormat.swift`,
`BundledContent.swift` and `TestHooks.swift`, linked to the existing AthkarCore.
Observation is part of the installed Linux Swift toolchain. BundledContent uses
CryptoKit SHA-256; it cannot import CryptoKit on ordinary Linux.

Propose `ios/Package.swift` with a library target selecting those exact existing
files under `ios/Athkar/`, a portable XCTest target, real content resource copies
from this repository and an official `apple/swift-crypto` Crypto dependency.
Propose an import-only `#if canImport(CryptoKit)`/`#else import Crypto` change in
`ios/Athkar/Content/BundledContent.swift`. This uses a real SHA-256 implementation
and preserves Apple builds. The package must use pinned reviewed dependency
versions and lock resolution. Native test support would expose database/content
and deck construction independently of AppModel, while iOS-only AppModel cases
remain required unrun. No model implementation is copied or stubbed.

For SDK compilation, a coordinator-approved scratch SwiftPM executable adapter
can select all existing `ios/Athkar` sources and real repository resources, depend
on AthkarCore, and run SwiftPM `--build-system swiftbuild --jobs 2` with the
existing SDK after resolving the discovery discrepancy. Compile tests separately
with the real SDK XCTest framework search paths if supported. Record exact
compiler and packaging outcomes. Neither command executes iOS XCTest on Linux.

This expansion requires coordinator scope coordination before edits. The source
turn therefore delivers only the authorized paths and a filtered core request.
It does not present the proposed adapters as existing or verified infrastructure.

## Required gates

After Task 001's lane is released, the coordinator queues a real filtered core
run of storage/content suites using the committed wrapper. The full core suite
waits for Task 001's integrated history fix. Both locks must be held on Luna in
this order: `/tmp/hikaya-build-suite.lock`, then `/tmp/athkar-build-suite.lock`.

Portable production-source XCTest execution requires the proposed expansion and
a separate native grant. App-unit TestInfrastructureTests and
`AthkarUITests/LaunchTests.testLaunchShowsPrayerRow` require an authorized iOS
device result. They remain explicitly unrun, and required runtime acceptance is
BLOCKED. Paired opposite-family review by task 005 and serial integration remain
coordinator-owned.

## Coordinator-approved implementation and granted checks

The coordinator approved the portable package, focused XCTest files, import-only
Crypto fallback and SDK adapter in this thread. Task 005's Opus preflight approved
that plan with the implementation conditions recorded in the coordinator's grant.
The native queue grant now covers filtered core tests, portable XCTest Debug and
Release, and SDK compilation with jobs 2. Task 001's grant has been released.

Source head before the first native check:
`f5935ca98cbc0fce5c872697991cc35df6f0c91c`. The worktree is clean.
All commands use this repository's actual source, isolated snapshots and the
shared then project nonblocking lanes. No live host tools, SDK metadata or CI
configuration are changed. The Linux subreaper retains lane and marker lifetime
until all owned descendants terminate, including separate-session orphans.
The harmless shell harness now passes 35 cases with zero native tests.

Swift-crypto 5.0.1's official manifest requires Swift 6.2, compatible with Swift
6.4. Resolution has not run yet; the first portable run will retain its real
Package.resolved for a signed-off revision and exact-head rerun.

SDK discovery diagnosis: implicit discovery misses the existing SDK, while
`swift sdk list --swift-sdks-path /home/t1nk33r/.swiftpm/swift-sdks` returns `darwin`.
All iOS sdkRootPath entries resolve to existing directories. The installed CLI
supports --swift-sdks-path, --swift-sdk, --jobs, --build-system swiftbuild and
--build-tests. No SDK install/configure operation is needed or authorized.

The actual SDK command plan is:
`swift build --package-path <isolated-snapshot>/ios --configuration debug
--scratch-path <run>/scratch --cache-path <run>/cache --config-path <run>/config
--security-path <run>/security --disable-dependency-cache --manifest-cache local
--jobs 2 --build-system swiftbuild
--swift-sdks-path /home/t1nk33r/.swiftpm/swift-sdks --swift-sdk arm64-apple-ios
--target Athkar`, with `ATHKAR_LINUX_SDK_BUILD=1`. When a committed resolution file
exists, add --force-resolved-versions. Optional app-unit compilation replaces
--target Athkar with --build-tests and actual SDK XCTest framework search paths.
These commands remain compiler requests until an actual terminal compiler result.

Version 1.0/build 1 are explicitly declared in ios/project.yml, where XcodeGen
owns Info.plist generation. The dated Mac/Feather record is preserved; the old
Mac runner is retired from current verification and its running copies unchanged.
