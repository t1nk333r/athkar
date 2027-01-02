# Native verification from Linux

All new local iOS checks run on Linux under the current user instruction and
`/home/t1nk33r/.agents/AGENTS.md`; Xcode builds and simulator tests run in the iOS IPA
workflow on GitHub's macOS runner (see "GitHub workflow"). The coordinator owns the native
execution queue.
Source work and light shell checks may proceed before a native grant. Return a
`linux-request.json` with the exact head, commands, selectors and required gates;
do not start a native run without that turn's grant.

| Check | Tool and host | Evidence |
| --- | --- | --- |
| AthkarCore rules, SQLite storage, content, backups and prayer calculations | Installed Linux Swift, Luna | Nonempty Swift Testing summary and exit status |
| Portable app deck models, bundled content and production database writes | Installed Linux Swift and real swift-crypto, Luna | Executed production-source XCTest method identifiers, count and exit status |
| All app sources and optional app-unit test compilation | Existing Linux Darwin SDK, Luna | Compiler and packaging outcomes, zero executed tests |
| Ad hoc signed sideload IPA | Existing Linux Darwin SDK, actool and rcodesign, Luna | IPA path, size, SHA-256 and archive checks; no runtime result |
| Xcode build, IPA and the affected AthkarTests and AthkarUITests classes | `.github/workflows/ios-ipa.yml` on GitHub's macOS runner and an iOS simulator | Run URL, Xcode and SDK versions, IPA SHA-256, the selected test classes and the xcresult bundle |
| AppModel integration, UI, accessibility, location, heading, haptics and notification delivery | An authorized iOS device route orchestrated from Linux | Exact device, test identifiers and runtime result |

Linux XCTest covers the production files selected by `ios/Package.swift`. It
does not import CoreLocation, UserNotifications or SwiftUI. AppModel's iOS
dependencies therefore remain outside that portable target. A compiled Darwin
XCTest bundle cannot execute as Linux XCTest. Keep its compilation result
separate from tests that actually ran.

## Installed tools

On Luna, inspected on 2026-10-14:

- `/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift` reports Swift 6.4,
  `swift-6.4-RELEASE`, target `x86_64-unknown-linux-gnu`.
- `/home/t1nk33r/.local/bin/xtool` reports commit
  `f0a1f90efdbb0dc023e276ff529da92618da7a87`. Its app build route takes a SwiftPM
  project and exposes no job-count argument. The bounded repository adapter uses
  SwiftPM directly instead.
- The existing `~/.swiftpm/swift-sdks/darwin.artifactbundle` contains iOS 27.0 SDKs,
  toolset metadata and Apple XCTest frameworks. Implicit `swift sdk list` found
  no SDKs during inventory. Explicit selection works:

```bash
/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift sdk list \
  --swift-sdks-path /home/t1nk33r/.swiftpm/swift-sdks
# darwin
```

SDK inventory must supply this directory explicitly. Set
`ATHKAR_SWIFT_SDKS_PATH` if the same existing bundle lives elsewhere. It does not
install SDKs or modify their metadata. SDK discovery is not compiler verification.
Mars and Jupiter lack Swift/xtool; send their committed source bundles to the
coordinator. Do not provision hosts or use Terra for new checks.

The portable package pins official `apple/swift-crypto` 5.0.1. Its manifest
requires Swift 6.2, which Luna's Swift 6.4 satisfies. BundledContent uses CryptoKit
on Apple platforms and Crypto on Linux, with the same SHA-256 operation.
`ios/Package.resolved` records the actual resolved revisions, including
swift-crypto `1c80d3aff53fedc445b60692980cb4f19a618657`. Runs use that lockfile with
`--force-resolved-versions`. A dependency update must resolve in an isolated
snapshot, return the generated resolution file for a signed-off source revision,
and rerun the committed head.

## Queue ownership and isolated output

The runners acquire `/tmp/hikaya-build-suite.lock` first, then
`/tmp/athkar-build-suite.lock`, using nonblocking exclusive flock. A busy lane
returns exit 3. If the project lane is busy, the runner immediately releases the
shared lane. It never waits while holding only one lock and never removes a
shared lock file. Existing lock files are not evidence that a lane is free.
`ATHKAR_SHARED_BUILD_LOCK` may select an absolute shared-lane path for a separately
coordinated host or harmless fixture. Luna's native grants use the default above.

The runners select `ATHKAR_SWIFT`, Swift on PATH, or the installed Swift 6.4 path.
They accept only one or two build jobs and disable test parallelism. They archive
the exact clean Git HEAD into a fresh directory outside the checkout. Tests retain
the whole repository because core fixtures and portable content use repository
paths. Scratch, dependency caches, test bundles and logs belong to that run.

### Affected tests

`tools/test.sh` runs every lane, each for only what the changes since the merge base with
`origin/main` reach: the selector's own tests, the Node content checks, the core and portable
suites and the app's SDK compilation. It lists the app-unit and UI classes that need a device or
the Mac, and the AthkarTests compilation, whose bundle packaging still fails on Linux (below).
`tools/test.sh --plan` prints each lane's selection and the reason without running anything.
`--base REF` compares with another branch or commit, and `--all` runs every lane in full. The
last line is `RESULT status=pass|fail|incomplete lanes=<lane>:<outcome>,...`. A busy build lane
is `busy`, and uncommitted changes leave the native lanes `unavailable`. Either makes the run
`incomplete`.

`tools/affected-tests.py` makes the selection. A test runs when it depends on a changed file
through the Swift code compiled into its target, or reads a changed fixture, pack or data file.
A removal also reaches the files still using the removed name. A UI test checks the app files in
its `UI_BLACK_BOX` entry and every app file that spells an accessibility identifier it uses,
directly or through a `UITestSupport.swift` helper; an identifier a change renames or removes
reaches the UI tests that use it. Documentation runs nothing.
`ios/Package.swift`, the lockfiles, these runners, any file no rule maps and any selector error
run everything. `ios/project.yml`, `ios/Athkar.xcodeproj/project.pbxproj`, both `Info.plist` files
and `tools/test-native-core.sh` are compared with the base line by line. A version bump only
compiles the app. A line that names another changed file, such as a resource's `- path:` entry,
its `PBXBuildFile` line or its staging line, registers that file, and the file's own rules decide.
Any other changed line, such as a new `Info.plist` key, a build setting or the group a new folder
adds to the Xcode project, or a file with no version at the base, runs everything; in the widget's
`Info.plist` it only compiles the app, as before. The plan names each of these files and what its
change does.
`python3 tools/affected-tests.py check` fails when a rule no longer matches the repository.
`python3 tools/affected-tests-test.py` tests the rules against fixture changes.

After the coordinator grants the selected check, run from the checkout:

```bash
ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/test-native-core.sh --jobs 2

ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/test-native-models.sh --jobs 2 -c release

ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/test-native-core.sh --jobs 2 --filter 'Storage|BackupContentTests'
```

Without `--filter`, each runner runs only the suites or classes the committed changes reach.
It prints them with the reason, and exits 0 with "Nothing to run" when no change reaches the
suite. `--base REF` changes the comparison, `--all` runs the whole suite, and `--filter REGEX`
runs an explicit selection. The full core suite follows Task
001's integrated history fix. `--results /absolute/new-directory` selects a fresh
output directory with an existing parent. Otherwise the runner creates a unique
directory under `$XDG_CACHE_HOME/athkar-native-checks` or
`$HOME/.cache/athkar-native-checks`. It prints the output path and retains:

- `resource.log`, with host, source head, lane paths, ownership, process/group IDs
  and terminal/release state.
- `toolchain.log`, `command.log`, `check.log` and `exit-status`.
- `repo/`, the source snapshot, and private `scratch/`, caches and test data.

Count the final Swift Testing result for core coverage. An earlier XCTest
"Executed 0 tests" line is not the Swift Testing count. For portable coverage,
record the actual `PortableModelTests` XCTest method names and count. The runners
fail a zero-test selection even if Swift exits successfully.
Release test runs explicitly pass `-Xswiftc -enable-testing` so XCTest can import
the actual production module with `@testable`.

### Caller-held lanes

A coordinator that already owns both locks can pass their inherited descriptors.
The wrapper verifies each descriptor's exact lane path and exclusive flock in
`/proc`. An environment claim alone is insufficient. For example, inside the
coordinator's granted turn:

```bash
(
  exec 8>>/tmp/hikaya-build-suite.lock
  flock -n 8 || exit 3
  exec 9>>/tmp/athkar-build-suite.lock
  if ! flock -n 9; then
    exec 8>&-
    exit 3
  fi
  tools/test-native-core.sh --caller-held-locks 8 9 --jobs 2 --filter Storage
)
```

The wrapper does not unlock the caller's file descriptions. The coordinator
releases them after the wrapper's terminal return. For runner-owned lanes,
cleanup waits for the owned Linux subreaper to reap the whole process tree before
closing lock descriptors or writing the completion marker. The subreaper adopts
orphaned children, including descendants that start separate sessions. TERM/INT
cleanup signals only those owned processes, allows five seconds for termination,
then kills resistant owned descendants and waits for their actual exit.
Never stop shared daemons,
historical jobs or processes belonging to another owner.

## Compile against the existing iOS SDK

Request a separate SDK turn before running either command:

```bash
ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/ios-linux-compile.sh --jobs 2

ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/ios-linux-compile.sh --jobs 2 --build-tests
```

The adapter stages the exact shipped manifest, adhkar/ruqyah/suwar packs, both fonts
and city list in its isolated snapshot. SDK mode selects every actual app source
and the real assets. The adapter follows the installed xtool revision's
[SwiftBuild settings](https://github.com/xtool-org/xtool/blob/f0a1f90efdbb0dc023e276ff529da92618da7a87/Sources/PackLib/BuildSettings.swift#L58-L70).
SwiftPM uses `--build-system swiftbuild`, `--triple arm64-apple-ios`, the existing
`toolset-swb.json` and at most two jobs. The command environment supplies
`XCODE_EXTRA_PLATFORM_FOLDERS` with the existing bundle's `Developer/Platforms`,
prepends its `toolset/bin` to PATH and unsets SDKROOT. These settings apply only
to this process. The optional test build selects `AthkarTests`, enables testable
imports and adds the SDK's actual XCTest framework search path.

SwiftBuild may invoke the existing actool for asset-symbol generation, even with
copied catalogue resources. This adapter does not execute iOS tests, sign an app or
install anything; `tools/ios-linux-ipa.sh` packages the app (below). Report the exact
compiler outcome, each failed build/packaging step and the retained log. A
successful source compilation leaves packaging and device gates open. The initial
2026-10-14 attempt using `--swift-sdk` failed before source compilation with
`unable to find platform for 'iphoneos'`. With xtool's documented platform search
path and toolset, app compilation passed at `c49655124e4159b904db54504ba700d54802ac1d`.
App-unit sources compiled and linked at `39832e4c7033accbcd601996f84d0af9097990f3`,
then XCTest bundle packaging failed in `CopySwiftLibs` with
`Passed --strip-bitcode without --strip-bitcode-tool.` Both runs executed zero
tests and produced no installable IPA. Use the exact run's retained outcome when
verifying a later head. Hikaya's inert CI
candidate is not an approved route. Leave live CI and historical remote jobs
unchanged.

## Package a sideload IPA

`tools/ios-linux-ipa.sh` builds the app on Linux and packages an ad hoc signed IPA
for Feather. Request a native turn for it like any other SDK build:

```bash
ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift \
  tools/ios-linux-ipa.sh --jobs 2 --wait
```

It holds both lanes for the whole build, in the runners' order. A busy lane exits 3
and names its holder. `--wait` retries every 150 seconds for up to 90 minutes and
holds no lock while it waits. The tool archives the clean HEAD and runs XcodeGen 2.46.0
in that snapshot. The committed `ios/Athkar.xcodeproj`, `ios/Athkar/Info.plist` and
`ios/AthkarWidget/Info.plist` must equal the regenerated files. It then builds Release through
`tools/ios-linux-compile.sh` with the lanes it holds. `tools/ios-linux-ipa.py` lays out
`Payload/Athkar.app` from the generated project's Release settings, Info.plist, Resources phase
and Embed Foundation Extensions phase:

- Each resource file is copied byte for byte. The SDK's actool compiles the asset
  catalogue into `Assets.car` and the loose icons, and SwiftBuild's `GRDB_GRDB.bundle`
  is included.
- The generated Info.plist gains Xcode's build keys. The DT keys come from the iOS 27.0
  SDK and the Xcode 27.0 record that xtool kept for it.
- Build-host rpaths are dropped, and LC_BUILD_VERSION records SDK 27.0 instead of the
  deployment target that the Linux link writes.
- The lock-screen widget goes into `PlugIns/AthkarWidget.appex` as Xcode builds it: its
  executable, its own `GRDB_GRDB.bundle` and its Info.plist with the same build keys, without
  `PkgInfo`. Its versions must equal the app's. `ios/Package.swift` links the widget with
  `-e _NSExtensionMain`, as Xcode links an app extension, so it starts at Foundation's
  extension entry point, which finds the `@main` widget bundle.
- rcodesign 0.29.0 signs ad hoc, with no identity and no entitlements: the widget first, then
  the app, as the iOS IPA workflow runs codesign. Like Xcode, it seals each `GRDB_GRDB.bundle`
  in its bundle's `CodeResources`, and every widget file in the app's. The zip carries no
  extended attributes.

The tool writes `Athkar-<CFBundleShortVersionString>+<CFBundleVersion>-linux.ipa` and
its `.sha256` to `~/Projects/athkar-builds` or `--out`. It never replaces an IPA. Before
publishing, it checks the archive: for the app and the widget, architecture,
LC_BUILD_VERSION, every code page and special-slot hash and sealed files; the widget's entry
point, which must be a stub for `_NSExtensionMain`; each resource against the repository; and
the pack digests against `manifest.json`. `rcodesign verify` cannot serve as that check, because
it rejects every ad hoc signature, including the Xcode build's. Results hold
`resource.log`, `toolchain.log`, the XcodeGen and package logs, the compile runner's own
`build/` directory and a `.done` exit marker.

The Linux actool's loose-icon downsampler (darwin-tools `d993142`) writes solid white
PNGs. SpringBoard can read those files when its `Assets.car` lookup misses. The tool
detects a uniform icon from a varied source and replaces it with the same area average,
computed from that source. Remaining differences from the Xcode-built 1.0 (1) IPA:
there is no `BuildMachineOSBuild`, `Assets.car` and the PNGs are not Xcode's bytes, the
PNGs are standard rather than CgBI, the code directory uses 4 KiB rather than 16 KiB
pages, and the binaries keep SwiftBuild's `@loader_path` rpath instead of
`@executable_path/Frameworks` (and, for the widget, `@executable_path/../../Frameworks`).

The same actool accepts `--alternate-app-icon` but compiles no alternate `.appiconset`. The tool
passes `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` to it anyway and logs that the IPA has
only `AppIcon`. Without `CFBundleAlternateIcons`, iOS reports that the app cannot change its
icon, so a Linux-built IPA has no «العثماني» icon and الإعدادات hides «أيقونة التطبيق».
`tools/app-icons.py` draws both icons, the copy of the primary icon that «الأميري» switches to, their
dark and tinted versions and the previews.

A Linux-built IPA has not been run on a device until someone installs it. Packaging,
the signature check and the comparison above are not runtime evidence; Feather re-signs
the app when it installs it. Publishing remains the coordinator's step. This tool does
not read the Feather token, publish or install anything.

## GitHub workflow

`.github/workflows/ios-ipa.yml` builds the app with Xcode 27.1 (the iOS 27.1 SDK) on GitHub's
`xcode-27` runner. Its Mac tests build with Xcode 27.3 instead: on the image of 2026-12-16, Xcode
27.1 took about two hours to compile the app for the tests. Hosted runners cost nothing for this public repository, and the workflow
needs no lane lock or native grant. It runs on three events:

- A pushed version tag, `ios-<CFBundleShortVersionString>-build-<CFBundleVersion>`, such as
  `ios-1.4-build-5`. The tag must name the version in `ios/Athkar/Info.plist`. When the IPA
  and the tests pass, it creates the tag's GitHub release if there is none and attaches
  `Athkar-<version>+<build>.ipa` and its `.sha256`. It never replaces an asset.
- A manual run from the Actions tab. The IPA stays a run artifact. The `base` input chooses
  the tests, as below.
- A pull request that changes the workflow itself. It never releases. The selector treats the
  workflow as a Mac runner, so such a pull request runs both test targets in full, up to three
  hours of runner time per push; a newer push cancels the older run.

`.github/workflows/ios-store.yml` archives the app signed for the App Store and uploads it to
App Store Connect (`plans/app-store-release.md`, slice 3). It runs on a manual run and on a
`store-<CFBundleShortVersionString>-build-<CFBundleVersion>` tag, which must name the version in
`ios/Athkar/Info.plist`; the prefix is not `ios-`, so the Feather workflow neither runs on it nor
takes it as a release. It reads the secrets `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` (an App
Store Connect API key) and the variables `ATHKAR_BUNDLE_ID` and `APPLE_TEAM_ID`. While any of them is
missing it writes a notice and succeeds without checking out the code, so it stays dormant until the
account exists. It signs automatically with the API key, sets `ATHKAR_KEYCHAIN_GROUP` so the app and
the widget share their keychain group, writes the key to `$RUNNER_TEMP` and deletes it at the end.
Store and Feather builds share one `CFBundleVersion` sequence, since a store build number can only go
up. It runs no tests; `tools/affected-tests.py` lists it as untested.

`.github/workflows/ios-store-submit.yml` submits an uploaded build for App Review. Run it by hand with
the version and build number once App Store Connect has processed the upload. `tools/asc-submit.py`, with
the same API key, finds the build, makes the App Store version or takes the open one with that
number, attaches the build, sets a manual release (with `auto_release`, one right after approval), writes What's New from `store/<locale>/whats_new.txt`
and submits. With `submit` off, the default, it only reads and prints what it would change. App Store
Connect allows one open version; `replace_open_version` renumbers an open version that was never
submitted. Without `auto_release`, approval does not release the version: run it again with `release` on to release the approved
version waiting for its manual release (App Store Connect allows no new version while one waits there),
or press Release in App Store Connect. Both files are listed as untested.

The `ipa` job builds Release for `generic/platform=iOS` without signing, then signs ad hoc with
no profile, as `tools/ios-mac-run.sh ipa` did, the lock-screen widget before the app. It checks
the bundle identifier (`local.dev.athkar`), the widget's (`local.dev.athkar.widget`) and that
the widget carries the app's versions, compares each resource `ios/project.yml` bundles with the
repository and checks that the zip holds only `Payload/`. The job summary records Xcode, the SDK, the size and
the SHA-256.

The `tests` job runs the AthkarTests and AthkarUITests classes the changes reach on an iPhone
simulator, chosen by `tools/affected-tests.py select` as `tools/ios-mac-run.sh test` chose them.
A tag or manual run compares with the latest `ios-*` tag before its commit, so a run on a
tagged commit compares with the previous release; a pull request compares with its base
branch. With no earlier tag every class runs. The manual `base` input can name another ref,
`all` or `none`. A release's version bump selects no test of its own: a release
runs the classes its other changes reach, and both targets in full only when it changes a
shared build input, as a new `Info.plist` key does. The job boots the simulator in its own step, with
a ten-minute limit, so its startup does not count against the first test's launch timeout. On the
hosted runner a UI test fails on timing now and then. The 1.4 (5) release run failed in all three
attempts, on three different tests, and each of those tests passed in another attempt. So a
failed test runs again, at most three times in all, and a test that passes on a retry passes the
job. Each retry is its own `xcodebuild test-without-building` run of the tests that failed. A UI
test failure restarts the test runner, and xcodebuild's `-retry-tests-on-failure` then skips the
test. A retry passes only if its log shows each of its tests passing. A run that fails without a
failed test, such as a build error, is not retried, and neither is one whose "Failing tests" list
names a test the log shows no failure for. The job
summary lists the selection and every test that failed a run, and a test that passed only on a
retry also raises a warning annotation. Each run's xcresult bundle is a run artifact. The simulator holds no
user data, so the hosted AthkarTests startup touches nothing of the user's installation. A
simulator result is not a device result: haptics, heading, notification delivery and the
installed app's data still need a device.

GitHub's runners cannot reach the Feather server, which resolves to a LAN address. Feather
pulls instead: its auto-import job `athkar`, added on 2026-10-29, checks this repository's
releases (pre-releases excluded) for one asset matching `Athkar-*.ipa`, asserts
`local.dev.athkar` and publishes a version Feather does not have. Its schedule was every 48
hours on 2026-10-29; "Run now" in Feather's admin page publishes sooner. A release must carry
exactly one IPA matching that pattern: the release job refuses to attach a second one, such as
a Linux-built `Athkar-<version>+<build>-linux.ipa`. A rerun after a partial upload skips an
asset already attached with the same SHA-256 and fails on different bytes.

## Required runtime cases and historical results

`AthkarTests` is a hosted app-unit target. Starting its host runs the normal
`AthkarApp` entry point, which opens `Application Support/Athkar/athkar.sqlite`
through `AppModel.launch()` and attaches and replans reminders. The tests' own
in-memory databases do not isolate that host startup. The host bundle identity is
`local.dev.athkar`, matching the user's existing Feather installation. No current
device run against that installation is approved. Runtime acceptance requires a
separately authorized, isolated route that preserves the user's app, database and
notifications. Do not use `--reset-data`, uninstall, change bundle identity,
pairing or device permissions under this source-verification grant.

The lock-screen widget (`ios/AthkarWidget`) reads the times the app writes to one keychain
item (`PrayerWidgetStore`). In the unsigned Feather build that item is in the default access
group: Info.plist's `AthkarKeychainGroup` (the `ATHKAR_KEYCHAIN_GROUP` setting) is empty there.
A team-signed build sets it to the shared group its entitlements name, and both sides use that
group when it carries a Team ID prefix (`WidgetKeychainGroup`). An App Group needs a provisioning
profile that names the group, which the wildcard profiles Feather signs with cannot. Feather is
expected to sign the extension with the app's own entitlements instead
([claration/feather#723](https://github.com/claration/feather/pull/723)), so both share that
default group.
No simulator or test shows this: it needs a Feather-signed install on a device. Add the widget
to the lock screen after the app has a location. «افتح التطبيق وحدّد موقعك لعرضها.» there
means the extension cannot read the item under that signature. The App Store build
(`plans/app-store-release.md`, slice 3) signs per target with that shared group.

«عدّاد الصلاة», the prayers' Live Activity (`PrayerActivityItem`, iOS 26 and later), needs a device too: no test
shows one. The app schedules the next five prayers whenever it is in the foreground. iOS has no scheduled end, so a
finished one is ended when the app is opened, when a background refresh runs, or when a widget reads its timeline;
with no widget added and the app closed it can stay on the Lock Screen at ٠:٠٠. Check on a device: that it appears at
its time with the app closed and the phone locked, without a sound; that it turns to the iqama at the adhan; that it
leaves after the iqama with a widget added, and without one; how many iOS accepts (the footer names the last prayer
scheduled); the Dynamic Island's digits; and that one swiped away does not come back.

`ios/project.yml` is authoritative. The committed `ios/Athkar.xcodeproj` was
regenerated from it on Luna with XcodeGen 2.46.0. It includes the hosted
`AthkarTests` target and both test targets in the shared scheme. The iOS IPA
workflow builds the committed project with Xcode and does not regenerate it, so a
change must commit the regenerated project. No work on the retired Mac (terra) or
changes to historical jobs and their running copies are authorized by this
infrastructure work.

After a `project.yml` change or an added or removed source file, regenerate on
Linux. Build tag `2.46.0` (commit `8445e778451c7e44237b90281bde622d764b0084`) in a
new directory outside every repository, holding both lane locks:

```bash
git clone --depth 1 --branch 2.46.0 https://github.com/yonaskolb/XcodeGen "$src"
/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift build -c release --jobs 2 \
  --package-path "$src" --scratch-path "$scratch" --force-resolved-versions \
  --product xcodegen
```

Keep `$src` in place, because the binary also looks there for its setting
presets. From the root of a clean checkout, run
`"$scratch/release/xcodegen" generate --spec ios/project.yml`. Commit the
regenerated `ios/Athkar.xcodeproj`, and explain any other changed file.

The iOS IPA workflow runs these cases on a simulator when a change reaches them; record
its run URL as a simulator result. Without an authorized iOS device result, they remain
required unrun on a device:

- `TestInfrastructureTests.testBundledPacksRecordActualChecksumsAndVersions`
- `TestInfrastructureTests.testAppModelBuildsDecksFromBundledContent`
- `TestInfrastructureTests.testInMemoryModelsPersistWithoutSharingDatabaseState`
- `AthkarUITests/LaunchTests.testLaunchShowsPrayerRow`

Keep any task's UI, accessibility, sensor, notification, allocation and device
acceptance criteria open as well. A remaining required runtime gate means
`BLOCKED`, even when committed source is ready for paired review. The coordinator
integrates reviewed source serially; workers do not merge or settle themselves.

`tools/ios-mac-run.sh` is retired from current verification. Its historical
signal cleanup does not provide the required process-tree and marker lifetime.
Its `test` action passes `-only-testing` for just the app-unit and UI classes the
changes reach. The selection compares with `origin/main`, so it needs a Git
checkout with that branch, or `--base REF`. `--all` runs both targets, and a single
test identifier still selects that test.
The iOS IPA workflow now runs the same selection on GitHub's runner; it is the Mac
route for new checks. Leave existing historical jobs and their running copies
untouched. Do not use this script or the retired Mac (terra) for new checks, or
request that Mac's keys, wake-up or provisioning. Preserve the user's
physical-device data and the existing signing/publisher identity.

XcodeGen generates `ios/Athkar/Info.plist` and `ios/AthkarWidget/Info.plist`. Declare future
version/build bumps in `ios/project.yml` under `targets.Athkar.info.properties`, using
`CFBundleShortVersionString` and `CFBundleVersion`, and the same values under
`targets.AthkarWidget.info.properties`; the IPA workflow fails when they differ. Their current values are
`1.31` and `32`. `1.0` (`1`), `1.1` (`2`), `1.2` (`3`), `1.3` (`4`), `1.4` (`5`), `1.5` (`6`), `1.6` (`7`),
`1.7` (`8`), `1.8` (`9`), `1.9` (`10`), `1.10` (`11`), `1.11` (`12`), `1.12` (`13`), `1.13` (`14`), `1.14` (`15`), `1.15` (`16`), `1.16` (`17`), `1.17` (`18`), `1.18` (`19`), `1.19` (`20`), `1.20` (`21`), `1.21` (`22`), `1.22` (`23`), `1.23` (`24`), `1.24` (`25`), `1.25` (`26`), `1.26` (`27`), `1.27` (`28`), `1.28` (`29`), `1.29` (`30`) and `1.30` (`31`) were built before. Feather lists one entry per `CFBundleShortVersionString` and answers a publish
whose short version it already lists with "Already present", storing nothing, so every published IPA needs a
new short version as well as a new build number.

Historical evidence from 2026-10-13 predates this infrastructure: Linux Swift
Testing ran 108 tests in 23 suites, with four session history-fixture failures.
History PR #16 resolved that divergence. Its exact publication head
`e446f126770473df455ae7c4bf0917181f95e7ef` passed all 114 Swift Testing declarations
in 24 suites on Linux on 2026-10-14, including all 22 loadState and ten rollover
fixtures. Pages passed at merge commit `1c8ce891bcda7b6edb74496e8143d62c19c6b39f`.
This is a core-only result, with zero XCTest methods and no device/runtime claim.
The historical Mac simulator passed the single
LaunchTests case, and Feather published `local.dev.athkar` version 1.0, build 1,
with 4,513,557 bytes. Its downloaded SHA-256 matched
`4ca66bbe9a61ec0d5c2be28e148517fadccb483ee1571478d4fe29ad7ada79bd`.
Those records do not verify the current source head or the new tests.
