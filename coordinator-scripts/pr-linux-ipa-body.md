Adds a Linux route that builds Athkar as an ad hoc signed sideload IPA, and bumps the app to version 1.1, build 2, for the next Feather release. The fleet rule keeps iOS builds on Linux, so there is no Mac or Xcode. Until now `tools/ios-linux-compile.sh` compiled the app but packaged nothing. This change ports Hikaya's Linux IPA route.

It sits directly on `main`, which now includes #18–#27.

## Changes

- **`ios/project.yml` and `ios/Athkar/Info.plist`**: `CFBundleShortVersionString` goes to 1.1 and `CFBundleVersion` to 2. XcodeGen 2.46.0 regenerated `Info.plist`; the Xcode project was unchanged. Feather already has 1.0 (1) and never replaces an existing version's bytes. The bundle ID stays `local.dev.athkar`, so the existing install updates in place.
- **`tools/ios-linux-ipa.sh`** builds a Release IPA and holds the shared and project lane locks while it runs, the same way the other Linux runners do. It:
  - refuses to build if the committed `Info.plist` or Xcode project has drifted from `project.yml`;
  - builds Release for `arm64-apple-ios` with SwiftBuild, using at most two jobs and a private scratch directory;
  - assembles `Payload/Athkar.app`;
  - signs it ad hoc;
  - writes `Athkar-<version>+<build>-linux.ipa` and its `.sha256` without overwriting an existing file.

  A busy lane exits 3 unless `--wait` is given.
- **`tools/ios-linux-ipa.py`** is the helper the shell script drives. It:
  - generates the bundle plist;
  - copies every resource byte for byte;
  - compiles the asset catalog with the SDK's actool and includes `GRDB_GRDB.bundle`;
  - signs with `rcodesign --shallow`, so the GRDB bundle is sealed by the app's `CodeResources` as Xcode does.

  The Linux actool writes all-white loose icons, so the helper detects that and regenerates them from the source image.

  `rcodesign verify` can't parse the empty CMS blob in any ad hoc signature, including Xcode's. So the helper recomputes every code page hash, the three special slots and the `CodeResources` seal itself.
- **`docs/agents/ios-linux.md`**: a new "Package a sideload IPA" section. It states plainly that a Linux-built IPA hasn't been run on a device until someone installs it.

## Provenance and review

These are the reviewed author commits, replayed onto #27's head `937fd14` without conflicts. Each patch ID matches its original, and all five files are byte-identical to the reviewed head `c4de3ad`.

| Commit | Original | Author | Independent review |
| --- | --- | --- | --- |
| bb3683b | a4f3cdb | Claude Opus 5.5 | Claude Fable 5.1 |
| 6410c87 | c4de3ad | Claude Opus 5.5 | Claude Fable 5.1, head c4de3ad approved with non-blocking follow-ups, 2026-10-18 |

## Evidence

The reference is the published Xcode IPA `local.dev.athkar` 1.0 (1). The author and the reviewer each checked a Linux-built IPA against it on their own.

- **File list.** Identical once the Mac `._*` AppleDouble files are excluded. The zip carries no extended attributes.
- **`Info.plist`.** 25 keys are identical. Only the version differs, and `BuildMachineOSBuild` is absent because there is no macOS build machine. The GRDB bundle plist is likewise identical apart from `BuildMachineOSBuild`.
- **Resources.** The packs, `manifest.json`, both fonts and `cities.tsv` match the repository byte for byte, and both pack digests match `manifest.json`. Since #27 the app refuses to launch on a mismatch.
- **Executable.** A `Mach-O 64-bit arm64 executable`, with `LC_BUILD_VERSION` platform iOS, minos 17.0 and SDK 27.0. It links the same 35 libraries at the same versions as the reference and has no entitlements.
- **Signature.** The recomputation check accepts both IPAs. It caught all five tampers the reviewer tried, one of them a single byte in the symbol table.
- **Icons.** The regenerated PNGs are 120×120 and 152×152. They match Xcode's CgBI pixels to within 1/255 per channel.
- **Reproducibility.** The reviewer rebuilt in a fresh checkout and got 14 of 15 files byte-identical. The executable differed only through the results path: its debug-map strings, one immediate, the derived UUID and the signature.
- **Other checks.** XcodeGen reproduces the committed `Info.plist` and project byte for byte. `tools/ios-linux-compile.sh`, both content checks, `git diff --check` and `shellcheck` passed.

No Swift source changed, so the native test results from #27 still apply.

The IPA published from this change is built from `main` after merge.

## Unverified on device

No Linux-built Athkar IPA has been installed or run yet. That leaves unverified:
- whether Feather's re-sign succeeds;
- whether iOS shows the icon from `Assets.car` or from the loose PNGs;
- the launch itself, including #27's pack check.

Hikaya's Linux IPA, built with the same toolchain, runs on an iPhone through Feather. That reduces the toolchain risk but doesn't stand in for the app. The iOS runtime cases listed in #18–#27 also stay unrun. Device access is tracked in #4.

iOS refuses to install a lower `CFBundleVersion`. Rolling a bad 1.1 (2) back to 1.0 (1) therefore means deleting the app and its data first.

**Follow-ups from review, not blocking:**

1. The executable keeps its full debug map: 497 `N_OSO` strings name the results directory under the build user's home, plus one GRDB `#filePath` constant. Fix: strip before signing or pass `-file-prefix-map`, and make the verifier refuse `/home/` strings.
2. The tool writes `.done`, whereas the other Linux runner writes `exit-status`. Fix: write both, or rename one.
3. The seal check reports archived files that aren't sealed, but not sealed entries that are missing from the archive. This is harmless today because each resource is also checked separately.
4. The signature parser has no per-slot bounds checks. It fails closed with a traceback. Fix: port Hikaya's checks.
5. The docs don't mention that `__objc_imageinfo` lacks the compiler-version half, or that chained fixups use pointer format 2 rather than 6. iOS 17 loads both.
6. Toolchain identity is checked by version string only. Hikaya pins it by digest.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
