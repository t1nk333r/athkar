# iOS tests and Feather builds from Linux

Adapted from session `c6aafac4-6d5b-4c8d-914f-de3bbec462d1` and Hikaya's
`scripts/ios-detached.sh` and `scripts/ci-ios.sh`. That session's Jenkins iOS
tests ran on the Mac agent `terra`. Athkar uses the same shared Mac lock.

| Check | Execution host | Evidence |
| --- | --- | --- |
| AthkarCore rules, storage, content, backups and prayer calculations | Linux, native Swift | `swift test` exit status and Swift Testing summary |
| SwiftUI app and UI tests | Mac, driven from Linux over SSH | `xcodebuild test`, `.xcresult`, exit status |
| Device IPA for sideloading | Mac, driven from Linux over SSH | Release build, signature verification, IPA size and SHA-256 |
| Notification delivery after termination or reboot | Physical iPhone | Device test log |

Hikaya also has an xtool/SwiftBuild cross-compilation check on Linux. Its adapter
has not been ported to Athkar. A cross-compiled test bundle does not execute iOS
tests on Linux; use the remote Mac for app verification.

## Run core tests locally

From the repo root on this workstation:

```bash
export PATH="$HOME/.local/share/swift-6.4.0/usr/bin:$PATH"
swift --version
swift test --package-path ios/AthkarCore \
  --scratch-path "$HOME/.cache/athkar-swift-core" --jobs 4
```

An installed Swift 6 toolchain on another host can run the same command. Keep the
whole repository available because the tests read `spec/`, `content/` and `data/`
relative to their source files. Build output stays outside the checkout.

The tests use Swift Testing. The earlier XCTest message saying "Executed 0 tests"
is not the suite result. Read the final Swift Testing summary and process status.
Use `--filter` for a focused run; retain the full-suite result when reporting coverage.

## Connect and copy the current source

Verified on 2026-10-13: `tinker@terra`, identity `~/.ssh/omp-terra`, Xcode 27.0,
XcodeGen 2.46.0 and the iOS 26.5 simulator runtime. The key stays outside the repo.
Pass the identity explicitly because a bare SSH invocation may choose the wrong key.

```bash
set -euo pipefail
export ATHKAR_MAC=tinker@terra
export ATHKAR_MAC_KEY="$HOME/.ssh/omp-terra"
athkar_ssh() {
  ssh -o BatchMode=yes -o ConnectTimeout=10 -o IdentitiesOnly=yes \
    -o IdentityAgent=none -i "$ATHKAR_MAC_KEY" "$ATHKAR_MAC" "$@"
}
athkar_ssh /bin/bash -s <<'REMOTE'
set -e
xcodebuild -version
/opt/homebrew/bin/xcodegen --version
xcrun simctl list runtimes
REMOTE

athkar_remote=$(athkar_ssh 'mktemp -d /tmp/athkar-ios.XXXXXX')
[[ $athkar_remote =~ ^/tmp/athkar-ios\.[A-Za-z0-9]+$ ]]
rsync -az --exclude=.git/ --exclude=.build/ --exclude=DerivedData/ \
  --exclude='*.xcresult/' \
  -e "ssh -o BatchMode=yes -o IdentitiesOnly=yes -o IdentityAgent=none -i $ATHKAR_MAC_KEY" \
  ./ "$ATHKAR_MAC:$athkar_remote/repo/"
```

Use a new snapshot for each source revision. This copies uncommitted edits too.
It preserves the resource and fixture paths without changing another checkout.
Keep `athkar_remote` for polling and downloading that run's results.

## Run simulator tests

The runner creates or reuses its dedicated `Athkar-Agent` iPhone 16 Pro simulator.
`ATHKAR_SIMULATOR` may select another unique `Athkar-*` name. It selects the device
by UDID and disables parallel test clones. Existing personal and Hikaya simulators
retain their data.

Start a launch smoke test, detached so an SSH interruption does not stop Xcode:

```bash
athkar_ssh /bin/bash -s <<REMOTE
nohup env ATHKAR_RESULTS='$athkar_remote/results' \
  /bin/bash '$athkar_remote/repo/tools/ios-mac-run.sh' test AthkarUITests/LaunchTests \
  > '$athkar_remote/test.log' 2>&1 < /dev/null &
echo \$!
REMOTE
athkar_ssh "tail -30 '$athkar_remote/test.log'"
athkar_ssh "cat '$athkar_remote/results/test.done'"
```

The `.done` file appears only when the runner exits and contains its exit code.
Zero means the selected tests passed. A missing marker means completion is still
unknown; inspect the log and process before retrying. A fresh snapshot with `test`
and no identifier runs all `AthkarUITests`; a class or method identifier focuses
the run. `AthkarCoreTests` are run separately with `swift test`, not by this scheme.

`tools/ios-mac-run.sh` acquires `/tmp/mangasync-ios-lane.lock` before project
generation or testing. Hikaya's Jenkins and manual runs use that same lock.
A busy lane returns code 3 and prints its owner. Retry after the owner finishes.
For a suspected stalled owner, inspect its PID and log and coordinate with its
operator before removing anything. The runner releases only its own lock on exit.

Copy the log and `.xcresult` to a local evidence directory with rsync after completion.
Report the test selection, simulator, toolchain and exit status; a launch smoke test
does not establish that the full UI suite or physical-device matrix passed.

## Build a sideload IPA

After the test run completes, start the device build using the same snapshot:

```bash
athkar_ssh /bin/bash -s <<REMOTE
nohup env ATHKAR_RESULTS='$athkar_remote/results' \
  /bin/bash '$athkar_remote/repo/tools/ios-mac-run.sh' ipa \
  > '$athkar_remote/ipa.log' 2>&1 < /dev/null &
echo \$!
REMOTE
athkar_ssh "tail -30 '$athkar_remote/ipa.log'"
athkar_ssh "cat '$athkar_remote/results/ipa.done'"
mkdir -p "$HOME/Projects/athkar-builds"
rsync -az -e "ssh -o BatchMode=yes -o IdentitiesOnly=yes -o IdentityAgent=none -i $ATHKAR_MAC_KEY" \
  "$ATHKAR_MAC:$athkar_remote/results/*.ipa" "$HOME/Projects/athkar-builds/"
```

The runner builds Release for `iphoneos` with signing disabled, then signs the
bundle ad hoc with no certificate or device-bound provisioning profile. Feather
or the installing client re-signs it. It verifies the signature before packaging
`Payload/Athkar.app`, and prints the IPA's SHA-256. No Apple sign-in is needed.

Version fields currently live in `ios/Athkar/Info.plist`. Before a later publish,
check Feather's catalogue and increment the version and build for new bytes.
Retain `local.dev.athkar` for this sideload app until the owner decides its product
identity. Sideload publishing does not create an App Store Connect record or reserve
a product bundle ID. The App Store publisher gate in `NATIVE_APP_PLAN.md` still applies.

## Publish when the owner requests Feather delivery

The source is `https://feather.aloqaili.xyz/source.json`. The upload route is
`POST /api/publish`, with multipart field `file`; the server reads identity and
version from the IPA. The API token is in `~/.config/feather/token`, mode 0600.
Supply it through curl's stdin configuration so it stays out of command arguments.

```bash
athkar_ipa="$HOME/Projects/athkar-builds/Athkar-1.0+1.ipa"
python3 -c 'from pathlib import Path; token=(Path.home()/".config/feather/token").read_text().strip(); print("header = \"Authorization: Bearer " + token + "\"")' | \
  curl --config - --fail-with-body --silent --show-error \
    -F "file=@$athkar_ipa" -F 'name=بكرة وأصيلا' -F 'developerName=t1nk33r' \
    https://feather.aloqaili.xyz/api/publish
sha256sum "$athkar_ipa"
```

Require `success: true` in the receipt. `added: false` is an existing version and
does not replace its bytes. Verify the catalogue's bundle ID, version, build and
size, then download its `downloadURL` and compare SHA-256 with the local IPA.
Report the download URL and verification limits with the delivery.

## Baseline verification

On 2026-10-13, before any app changes, the Linux core build succeeded and Swift
Testing ran 108 tests in 23 suites. Four fixture cases failed in
`SessionsFixtureTests.loadState` and `rollStateToDate`. History normalization and
retention differ, including a 31-day window in the fixtures versus seven entries
in the native session rules. This is existing PWA/native divergence, not a Linux
build failure. Keep it visible in build reports.
Content validation and the PWA export checks passed, using the ruqyah checkout at
`~/Projects/ruqyah-al-qareen/content.js` on this workstation.

The dedicated `Athkar-Agent` simulator passed
`AthkarUITests/LaunchTests.testLaunchShowsPrayerRow` with one test and zero failures.
The Release device build and signature verification passed. Feather published
`local.dev.athkar` version `1.0`, build `1`, with 4,513,557 bytes at
`https://feather.aloqaili.xyz/ipas/local.dev.athkar/1.0.ipa`. Its downloaded SHA-256
matched the local IPA:

```text
4ca66bbe9a61ec0d5c2be28e148517fadccb483ee1571478d4fe29ad7ada79bd
```

Local artifacts and evidence are under `~/Projects/athkar-builds/`. This record
covers the launch smoke test and sideload package, not full UI or physical-device testing.
