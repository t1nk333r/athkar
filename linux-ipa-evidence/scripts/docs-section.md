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
in that snapshot. The committed `ios/Athkar.xcodeproj` and `ios/Athkar/Info.plist` must
equal the regenerated files. It then builds Release through `tools/ios-linux-compile.sh`
with the lanes it holds. `tools/ios-linux-ipa.py` lays out `Payload/Athkar.app` from the
generated project's Release settings, Info.plist and Resources phase:

- Each resource file is copied byte for byte. The SDK's actool compiles the asset
  catalogue into `Assets.car` and the loose icons, and SwiftBuild's `GRDB_GRDB.bundle`
  is included.
- The generated Info.plist gains Xcode's build keys. The DT keys come from the iOS 27.0
  SDK and the Xcode 27.0 record that xtool kept for it.
- Build-host rpaths are dropped, and LC_BUILD_VERSION records SDK 27.0 instead of the
  deployment target that the Linux link writes.
- rcodesign 0.29.0 signs ad hoc, with no identity and no entitlements, and verifies the
  signature. The zip carries no extended attributes.

The tool writes `Athkar-<CFBundleShortVersionString>+<CFBundleVersion>-linux.ipa` and
its `.sha256` to `~/Projects/athkar-builds` or `--out`. It never replaces an IPA. Before
publishing, it checks the archive: architecture, LC_BUILD_VERSION, signature, sealed
resources, every resource against the repository and the pack digests against
`manifest.json`. Results hold `resource.log`, `toolchain.log`, the XcodeGen and package
logs, the compile runner's own `build/` directory and a `.done` exit marker.

The Linux actool's loose-icon downsampler (darwin-tools `d993142`) writes solid white
PNGs. SpringBoard can read those files when its `Assets.car` lookup misses. The tool
detects a uniform icon from a varied source and replaces it with the same area average,
computed from that source. Remaining differences from the Xcode-built 1.0 (1) IPA:
there is no `BuildMachineOSBuild`, `Assets.car` and the PNGs are not Xcode's bytes, the
PNGs are standard rather than CgBI, and the binary keeps SwiftBuild's `@loader_path`
rpath instead of `@executable_path/Frameworks`.

A Linux-built IPA has not been run on a device until someone installs it. Packaging,
the signature check and the comparison above are not runtime evidence; Feather re-signs
the app when it installs it. Publishing remains the coordinator's step. This tool does
not read the Feather token, publish or install anything.
