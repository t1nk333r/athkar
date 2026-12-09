# Review: Linux IPA packager and version 1.1 (2) for Feather (round 1)

Reviewer: Claude Fable 5.1 on Luna, read-only. Author: Claude Opus 5.5.
Worktree reviewed: `/home/t1nk33r/Projects/athkar-followups/linux-ipa`, branch `task/athkar-linux-ipa`, base `81aafb1`.
Exact head: `c4de3ad266740587af252eb99a4791576d9a1026` (commits `a4f3cdb` version bump, `c4de3ad` packager and docs).
Artifact reviewed: `~/Projects/athkar-builds/Athkar-1.1+2-linux.ipa`, 4,567,983 bytes,
SHA-256 `8e59989067af491426d3d25a10c77d6f1a3f9e0cf0d61cc8a8d3c25942283033` (recomputed).
Reference: `/home/t1nk33r/Projects/athkar-restore/2026-10-18-pre-native-merge/feather-local.dev.athkar-1.0.ipa`,
SHA-256 `4ca66bbe9a61ec0d5c2be28e148517fadccb483ee1571478d4fe29ad7ada79bd`.

## Verdict

**APPROVE WITH NON-BLOCKING FOLLOW-UPS** for exact head `c4de3ad266740587af252eb99a4791576d9a1026`.

Nothing must be fixed before publishing to Feather. I re-derived every artifact claim in the
author's summary from the two IPAs and the repository, and every one holds. The scripts do what
the brief requires on locking, scratch privacy, no pattern kills, no writes outside their
directories, `python3 -I`, version from `project.yml` through XcodeGen, a real drift check and a
refusal to overwrite. The remaining findings are quality and follow-up items.

The one thing no static check can retire is that this binary has never run on a device. The
strongest evidence available is indirect: Hikaya's Linux IPA, linked and signed with the same
installed toolchain (omarchy-apple-dev `d993142`, ld64.lld, rcodesign 0.29.0) and installed
through the same Feather re-sign path, "works on a real iPhone" per
`hikaya/docs/distribution.md:188-189`. Athkar is a different app (SwiftUI, Observation, GRDB,
CoreLocation), so that transfers the toolchain risk but not the app risk. See "Risks".

## Findings

1. **Low, the executable carries the build host's absolute paths and the full debug map.**
   `tools/ios-linux-ipa.py:370-396` drops the toolchain rpath but leaves `LC_SYMTAB` intact:
   38,115 symbols plus 56,438 stab entries, 497 of which are `N_OSO` strings naming
   `/home/t1nk33r/Projects/athkar-followups/linux-ipa-evidence/final-build/build/scratch/...`.
   The Xcode reference has the same class of content (76,756 stabs naming
   `/private/tmp/athkar-ios.8oAvjE/...`), so this is not a regression, but the Linux build leaks
   the user's home directory and the worktree name into a published artifact, and it makes the
   IPA depend on the results path (see "Reproducibility"): my rebuild of the same commit from a
   different results directory differs in those 497 strings, in one `#filePath` length constant
   inside GRDB's `Database._dumpRequest` (`mov w2, #135` vs `#138`, the three-character path
   difference) and consequently in `LC_UUID` and the signature. Neither affects install or
   launch. Fix: strip the symbol table before signing (SwiftPM `-Xlinker -S` plus `-Xlinker
   -x`, or `llvm-strip --strip-all` on the staged executable before `prepare_executable`), pass
   `-Xswiftc -file-prefix-map -Xswiftc "$results=/athkar"` to the compile so `#filePath` and
   debug paths are stable, and have the verifier refuse any `/home/` string so a future build
   cannot regress silently. With both, two clean builds of one commit should produce one IPA.

2. **Low, completion marker name differs from the other Linux runner.** `tools/ios-linux-ipa.sh:98`
   writes `$results/.done`; `tools/test-native-core.sh:75` writes `$results/exit-status`;
   `tools/ios-mac-run.sh:32` writes `<action>.done`. `docs/agents/ios-linux.md:210` documents
   `.done` for this tool, so docs and tool agree, but a coordinator that reads `exit-status` for
   every Linux result directory will not find this run's status. Exit codes (2 usage, 3 busy
   lane, 1 step failure, 130/143 signals) do match the runner. Fix: write `exit-status` as well,
   or rename.

3. **Low, `unsealed_files` reports only archived files.** `tools/ios-linux-ipa.py:692-703`
   iterates the archive and checks each file has a matching `files2` seal. A `files2` entry whose
   file is absent from the bundle, which Apple's verifier reports as a missing resource, passes.
   It cannot happen today because `verify` separately requires every project resource, both
   fonts, `Assets.car` and `PkgInfo` to exist (`:754-766`). Fix: also report
   `sorted(set(sealed) - set(files))`.

4. **Low, the signature parser has no per-slot bounds checks.** `tools/ios-linux-ipa.py:419-435`
   checks the super blob `length` against the region but not each slot's offset or blob length.
   A truncated or hostile signature slices to empty bytes and then fails on a `struct.error` or a
   magic mismatch, so it fails closed, but with a traceback instead of a named failure. Hikaya's
   `code_signature` (`scripts/build-ios-linux.py:313-351`) validates every offset. Only
   rcodesign's own output reaches this code. Fix: port the bounds checks.

5. **Info, two Mach-O differences the docs do not list.** `__objc_imageinfo` is `0x00000740` on
   Linux and `0x06040740` from Xcode: same Swift ABI marker (7), but lld does not record the
   compiler version in the upper half. Chained fixups use pointer format 2
   (`DYLD_CHAINED_PTR_64`) where Xcode writes 6 (`DYLD_CHAINED_PTR_64_OFFSET`); iOS 17 dyld
   accepts both and Hikaya's device-verified build has the same format. `LC_SOURCE_VERSION` is
   absent and `LC_BUILD_VERSION` names tool 4 (lld) instead of 3 (ld). Worth one sentence under
   "Remaining differences" in `docs/agents/ios-linux.md:214-219`.

6. **Info, toolchain identity is checked by version string only.** `tools/ios-linux-ipa.sh:58-59`
   accepts any binary that prints `Version: 2.46.0` or `apple-codesign 0.29.0`; the SDK bundle
   and actool are checked for existence. Hikaya pins the whole toolchain by digest in a manifest
   (`scripts/build-ios-linux.sh:132-149`). The fleet already accepts this installed toolchain, so
   this is a hardening item, not a defect in the change.

7. **Info, rollback after a bad update is not free.** Not a code finding. iOS does not normally
   install a lower `CFBundleVersion` over an installed app, so if 1.1 (2) fails to launch, going
   back to 1.0 (1) means deleting the app and its database. The app has a backup feature; the
   coordinator may want the user to export a backup before installing the first Linux build.

## Checks

### 1. Scripts (`tools/ios-linux-ipa.sh`, `tools/ios-linux-ipa.py`)

- **Lock handling.** `acquire_lanes` (`.sh:116-132`) opens `/tmp/hikaya-build-suite.lock` on fd 8
  with `>>` (never truncates), `flock -n 8`, then `/tmp/athkar-build-suite.lock` on fd 9; a busy
  project lane closes 9 and 8 at once and returns 3. The `--wait` loop (`:133-141`) holds nothing
  while sleeping; its 90-minute deadline is the documented bound. `finish` (`:78-101`) closes
  both descriptors on every exit path after killing and reaping the owned child, and it is the
  EXIT trap, with INT/TERM mapped to 130/143. Pre-lock `fail` calls exit before any lock exists.
  The build step inherits fds 8 and 9 and `test-native-core.sh:82-89` verifies, through
  `/proc/$$/fd` and `fdinfo`, that they are the exact lanes and hold exclusive flocks; the
  xcodegen and package steps run with `8>&- 9>&-` (`:172`). The busy-lane probe in
  `lane_owner` is read-only (`stat`, `/proc/locks`, `ps -o args=`). The evidence console shows
  six busy retries that held no lock, then one build (`final-build/resource.log`).
- **Scratch privacy and cleanup.** Explicit `--results` is `mkdir -m 700`; the default is
  `mktemp -d` (0700). The stage is `mkdir -m 700 "$results/stage"`. The actool partial plist uses
  `tempfile.TemporaryDirectory`, which is removed. Following the runner convention
  (`docs/agents/ios-linux.md:72,96`), the results tree including `stage/` and the compile
  runner's `scratch/` is retained rather than deleted; that matches `test-native-core.sh` and is
  documented.
- **No pattern kills.** The only `kill` calls are to `$sleep_pid` (its own child) and
  `-- "-$child_pid"` (its own setsid child's process group, `:88`). No `pkill`, `killall` or
  name matching. `shellcheck -S warning` is clean.
- **Writes.** Results tree, `$results/stage`, the output directory (via `mkstemp` in that
  directory, `os.link`, then unlink of the temporary), and Python's `TemporaryDirectory`. The
  output directory must be outside the checkout, owned by the user and not group/other writable
  (`:61-65`). `python3 -I` as a script writes no bytecode; I confirmed the author's worktree is
  clean (the one `__pycache__` I created with `py_compile` during review was mine and removed).
- **Untrusted input.** The `pbxproj` parser dies on any parse failure; `Project.path` refuses
  references outside the repository (`.py:198-200`); resources with a build step are refused
  (`:603-605`); duplicate names are refused; actool output names must match a strict regex and
  the partial plist (`:563-566`); non-regular files are refused at archive time (`:680-682`); the
  verifier rejects `..`, absent `Payload/` prefix, AppleDouble names, extra fields and
  non-regular entries (`:718-724`). Nothing executes anything from the extracted tree.
- **`python3 -I`.** Every Python invocation in the shell script uses `-I` (`:53,67,203,215`).
- **Version from `project.yml`.** `name` reads the committed `Info.plist` through the generated
  project's `INFOPLIST_FILE`; the drift check regenerates both from `project.yml` with XcodeGen
  2.46.0 in the archived snapshot and diffs them (`.sh:190-204`); the IPA name is recomputed from
  the regenerated snapshot and must equal the committed one. I regenerated the project from
  `c4de3ad` myself in a temp copy: `Athkar.xcodeproj` and `Info.plist` identical, name
  `Athkar-1.1+2-linux.ipa`.
- **Refuses to overwrite.** Checked before the lock (`.sh:68-70`) and again in `publish` with
  `os.path.lexists`, then `mkstemp` plus `os.link(..., follow_symlinks=False)`, which fails on an
  existing name (`.py:787-805`). The `.sha256` follows the same pattern.
- **Comparison with Hikaya's original.** Same architecture: layout, rpath drop,
  `LC_BUILD_VERSION` SDK stamp, ad hoc `rcodesign sign`, archive to a temp file, verify, hard
  link. Athkar differs by design: `--shallow` so the GRDB bundle is sealed by the app's
  `CodeResources` (matches the Xcode reference, which has no nested `_CodeSignature`); no
  entitlements (none in `project.yml`, matches the reference); a full code-page and special-slot
  recomputation that Hikaya lacks; both lane locks instead of a work-tree lock; no toolchain
  manifest (finding 6); no bounds-checked signature parser (finding 4).

### 2. The IPA (independent, in a `mktemp -d` directory, removed afterwards)

- **File list.** Identical to the reference once its 18 `._*` AppleDouble entries are excluded;
  directory sets identical. The Linux zip has 19 entries, all `unx` with no extra fields,
  directories 0755, files 0644, the executable 0755, timestamps from the commit epoch.
- **Info.plist.** 25 keys identical to the reference; `CFBundleShortVersionString` `1.0 -> 1.1`,
  `CFBundleVersion` `1 -> 2`; only `BuildMachineOSBuild` is absent. Binary plist. All required
  keys present: `CFBundleExecutable=Athkar`, `CFBundleIdentifier=local.dev.athkar`,
  `CFBundleSupportedPlatforms=[iPhoneOS]`, `MinimumOSVersion=17.0`, `UIDeviceFamily=[1,2]`,
  `UILaunchScreen={}`, `UIAppFonts` naming both bundled `.ttf` files,
  `NSLocationWhenInUseUsageDescription` (Arabic, unchanged), `CFBundleIcons` and
  `CFBundleIcons~ipad` with `CFBundleIconName=AppIcon` and icon files that exist as
  `AppIcon60x60@2x.png` and `AppIcon76x76@2x~ipad.png`, `UIRequiredDeviceCapabilities=[arm64]`,
  DT keys equal to the reference (`DTXcode 2700`, `DTXcodeBuild 27A266a`, `DTSDKName
  iphoneos27.0`). `PkgInfo` is `APPL????`, byte-equal. The GRDB bundle's `Info.plist` has 17 keys
  identical to the reference, minus `BuildMachineOSBuild`; its `PrivacyInfo.xcprivacy` is
  byte-equal.
- **Resource digests.** All six bundled files equal `git show 81aafb1:<path>` by SHA-256
  (manifest `e2810fd5…`, adhkar `153c20c2…`, ruqyah `6f84db7a…`, Uthman Taha `f4a2b776…`,
  Hafs `c9dd7e71…`, cities `a7f38169…`), and both pack digests in the bundled `manifest.json`
  match the bundled packs. `content/`, `fonts/`, `data/` and the asset catalogue are unchanged
  between `81aafb1` and `c4de3ad`, so the task 005 launch check will pass on these bytes.
- **Mach-O.** `file`: Mach-O 64-bit arm64 executable, flags `NOUNDEFS|DYLDLINK|TWOLEVEL|
  BINDS_TO_WEAK|PIE`, same as the reference. 54 load commands vs 55 (no `LC_SOURCE_VERSION`).
  `LC_BUILD_VERSION`: platform 2 (iOS), minos 17.0, sdk 27.0, both builds. 23 `LC_LOAD_DYLIB`
  and 12 `LC_LOAD_WEAK_DYLIB`, the same 35 libraries with the same weak set; only two
  informational version fields differ (CoreLocation current version, libswiftDarwin compat
  0.0.0, which always satisfies). Every dylib path is absolute (`/System/Library/...` or
  `/usr/lib/...`); nothing is loaded through `@rpath`, so neither rpath is consulted by dyld.
  `/usr/lib/swift` is the rpath Xcode writes too; `@loader_path` is inert. No
  `@executable_path/Frameworks` is needed: the deployment target is 17.0, so `libswiftCore`,
  `libswift_Concurrency` and `libswiftObservation` come from the OS, and the Swift 5.6
  compatibility shim is linked statically (`__swift56_hooks` present in both). `SwiftUICore` is
  not loaded directly. `LC_ENCRYPTION_INFO_64` cryptid 0. `LC_LOAD_DYLINKER` `/usr/lib/dyld`.
  `LC_MAIN` entry inside `__text`. `LC_UUID` present. Chained fixups present with
  `DYLD_CHAINED_IMPORT`, no `__TEXT` fixups. Entitlements: none in the signature (slot 5 absent;
  `rcodesign print-signature-info` shows only CodeDirectory, RequirementSet and an 8-byte CMS
  slot), same as the reference. `__TEXT` holds the expected sections (`__text`, `__stubs`,
  `__const`, `__cstring`, the `__swift5_*` metadata, `__objc_methname`, `__unwind_info`,
  `__eh_frame`); lld lays them out differently from ld (no `__objc_stubs`, `__objc_methlist`,
  `__objc_classname`, `__objc_methtype`, `__oslogstring`; extra `__literals`, `__objc_catlist`,
  `__objc_clsrolist`), none of which the loader requires. Nothing found that would make iOS
  refuse the image.
- **Signature.** My own driver (`sigcheck.py`, below) imported the author's
  `code_directory_failures` and `unsealed_files` and ran them on the extracted apps:
  - Linux IPA: `sha256 2439 pages of 4096 bytes, 3 special slots`, no failures, nothing unsealed.
  - Xcode reference: `sha256 639 pages of 16384 bytes, 3 special slots`, no failures; the only
    "unsealed" names are the 16 `._*` AppleDouble files, which Apple's rules omit and which the
    Linux archive does not contain.
  - Tampered copies: a flipped byte at `__text` offset 20000 fails code page 4; an added
    `Info.plist` key fails special slot 1; a rewritten `CodeResources` hash fails special slot 3
    and lists `cities.tsv`; a flipped byte in `cities.tsv` alone is caught by `unsealed_files`;
    a flipped byte at offset 5,000,000 (symbol table, inside the signed range) fails page 1220.
  I also parsed the CodeDirectory header directly: version 0x20400, flags ADHOC, identifier
  `local.dev.athkar`, hash type 2, `execSegBase 0`, `execSegLimit 0x3b8000` equal to `__TEXT`
  filesize, `execSegFlags MAIN_BINARY`, codeLimit equal to the signature offset. The reference
  has the same shape with 16 KiB pages and `execSegLimit 0x394000` equal to its `__TEXT`.
  `CodeResources` rules and rules2 are identical to the reference's. `rcodesign verify` fails
  on both IPAs with the same CMS error, confirming the author's claim that it cannot serve as
  the gate. Verdict on soundness: the recomputation covers exactly what the kernel and
  `codesign --verify` check for an ad hoc signature (every code page, Info.plist, requirements,
  resources, absence of entitlements, exec segment) and it fails closed on malformed input, so
  it is an adequate stand-in. Does an ad hoc defect matter at all? Feather re-signs with its own
  identity, which regenerates the CodeDirectory and `CodeResources`, so the published ad hoc
  signature is discarded on install; it only needs to be internally consistent enough for
  re-signing tools to walk the bundle, which it is.
- **Icons.** The regenerated PNGs are standard PNG (chunks `IHDR`, `IDAT`, `IEND`), 8-bit RGBA,
  non-interlaced, 120x120 and 152x152, filter 0, alpha 255 everywhere, 1,917 and 2,545 distinct
  pixels. The reference icons are CgBI (`CgBI`, `gAMA`, `sRGB`, `cHRM`, `eXIf`, `iDOT`). I
  decoded the reference CgBI (raw deflate, BGRA) and compared pixel by pixel: mean absolute
  difference under 1/255 per channel for both sizes, so the Linux area average matches Xcode's
  downsample. The composite in `linux-ipa-evidence/verify/icons-linux.png` shows the expected
  sun-and-horizon artwork. Standard PNG is what every non-Apple pipeline ships and iOS decodes
  it through ImageIO; CgBI is an Xcode-side optimisation. zsign-style re-signers hash the PNG
  bytes and do not decode them.
- **`Assets.car`.** 620,924 bytes vs 583,800; the author's rendition dump shows the same four
  names with the tinted 1024 rendition appearing four times instead of twice. I did not parse
  the BOM container myself; if SpringBoard cannot use it, the loose PNGs above are the fallback
  and they are correct.

### 3. Version bump (`a4f3cdb`)

`project.yml` `CFBundleShortVersionString "1.0" -> "1.1"`, `CFBundleVersion "1" -> "2"`;
`ios/Athkar/Info.plist` the same two values; one docs paragraph. `git diff 81aafb1 c4de3ad --
ios/Athkar.xcodeproj` is empty. Regenerating with the installed XcodeGen 2.46.0 from a fresh
export of `c4de3ad` reproduces both committed files byte for byte. 1.1 (2) is greater than
Feather's 1.0 (1) on both fields. `git diff --check` is clean.

### 4. Docs (`docs/agents/ios-linux.md:171-224`)

Accurate against what I measured: lane order and exit 3, `--wait` 150 s / 90 min, the drift
check, byte-for-byte resources, actool and `GRDB_GRDB.bundle`, DT keys from the iOS 27.0 SDK and
the xtool Xcode 27.0 record, rpath drop and SDK stamp, `--shallow` sealing, no extended
attributes, never replacing an IPA, the verification list, the white-icon defect and its
repair, and each listed remaining difference (no `BuildMachineOSBuild`, different `Assets.car`
and PNG bytes, standard PNG, 4 KiB pages, `@loader_path`). The unverified-on-device limit is
stated plainly: "A Linux-built IPA has not been run on a device until someone installs it", with
the signature check and comparison explicitly called non-runtime evidence, Feather's re-sign
noted, and publication left to the coordinator. Omissions are finding 5 and the Hikaya device
precedent, both optional.

### 5. Reproducibility run

Run once under the brief's conditions: a fresh `git worktree add --detach /tmp/fable-ipa-wt.788xTO
c4de3ad` (removed afterwards, author's worktree left clean), `ATHKAR_SWIFT` pointing at Swift
6.4.0, `--jobs 2 --wait`, `--results reviews/linux-ipa-fable-runs/run1`, `--out
reviews/linux-ipa-fable-runs/out`, the whole thing under `timeout 1800`. The shared lane was
free when I checked and taken by a Hikaya job seconds later; the tool retried every 150 s
holding no lock (four busy messages, each naming the holder's pid and command line), then took
both lanes at 01:46:51Z, finished at 01:48:35Z, released them (`resource.log`: `exit=0
process=exited locks=released`), wrote `.done` = 0, and its own verifier printed every `ok`
line. Both lanes were free again afterwards.

Result: `out/Athkar-1.1+2-linux.ipa`, 4,567,988 bytes, SHA-256
`98fcbafc259e291074fabdb4f2b3656ff0136e9bdc48b752cfd24eaa275d5739`, five bytes larger than the
author's. File list identical. Fourteen of fifteen files byte-identical to the author's IPA,
including `Info.plist`, `CodeResources`, `Assets.car`, both icons, the GRDB bundle and all six
resources. The executable differs only in:

- `LC_UUID` (content-derived);
- the string table: 497 `N_OSO` paths under `.../run1/build/scratch/...` instead of
  `.../final-build/build/scratch/...`, byte-identical after substituting the results root, so
  the symbol table is identical modulo string offsets and `__LINKEDIT` grows by the path
  difference;
- two bytes in `__text`, one `movz w2` immediate (135 vs 138) in GRDB's
  `Database._dumpRequest(format:to:)`, the length of a `#filePath` whose two values differ by
  three characters;
- the code signature, which follows from the above.

`__DATA_CONST`, `__DATA`, every other `__TEXT` section and the linkedit data before the symbol
table are byte-identical. So the build is deterministic for everything except the absolute
results path, and finding 1's two fixes would make it byte-reproducible. The run also confirms
the busy-lane and lock-release behaviour the author claims, on a different repository path and
without the author's environment.

## Risks, ranked by likelihood of a failed install or launch

1. **Never run on a device (moderate impact, low-to-moderate likelihood).** An ld64.lld-linked,
   rcodesign-signed SwiftUI app from this toolchain has launched on a real iPhone once, for
   Hikaya, through Feather. Athkar exercises SwiftUI, Observation, GRDB and CoreLocation
   through the same linker, so the remaining risk is app-specific linking or runtime behaviour
   that only a device shows. Rollback requires deleting the app (finding 7), so take a backup
   first. Not a blocker: every static property that can be checked matches the working 1.0 build.
2. **Icon rendering (low impact).** If iOS rejects the Linux `Assets.car`, SpringBoard falls
   back to the loose PNGs, which are correct. Worst case is a wrong or generic icon, not a
   failed launch.
3. **Ad hoc signature (negligible).** Feather re-signs; the shipped signature is internally
   consistent anyway.
4. **Info.plist or resource mismatch (negligible).** 25 identical keys; resources byte-equal to
   the repository and to the manifest digests the task 005 launch gate checks.
5. **Build-path disclosure (privacy, not launch).** Finding 1.

**Must fix before publishing:** none.

## Commands run

All read-only against the repositories. Scratch lived under `mktemp -d` paths and the
review-owned `reviews/linux-ipa-fable-runs/` directory.

```bash
# identity and diffs
git -C ~/Projects/athkar-followups/linux-ipa rev-parse c4de3ad
git -C ~/Projects/athkar-followups/linux-ipa show --stat a4f3cdb c4de3ad
git -C ~/Projects/athkar-followups/linux-ipa diff 81aafb1 c4de3ad --stat
git -C ~/Projects/athkar-followups/linux-ipa diff 81aafb1 c4de3ad -- ios/Athkar.xcodeproj   # empty
git -C ~/Projects/athkar-followups/linux-ipa diff --check 81aafb1 c4de3ad
shellcheck -S warning tools/ios-linux-ipa.sh
sha256sum ~/Projects/athkar-builds/Athkar-1.1+2-linux.ipa .../feather-local.dev.athkar-1.0.ipa

# extraction and comparison (D = mktemp -d)
unzip -q linux.ipa -d linux; unzip -q ref.ipa -d ref
diff <(cd ref && find . -type f ! -name '._*' | sort) <(cd linux && find . -type f | sort)
zipinfo linux.ipa; zipinfo ref.ipa
python3 -I plist_cmp.py ref/.../Info.plist linux/.../Info.plist        # key-by-key, both plists
for p in content/manifest.json ...; do git show 81aafb1:$p | sha256sum; done  # vs bundled files
python3 -I - (manifest.json pack digest check)
llvm-otool -h / -l / -L on both executables; file; diff of sorted -L output
llvm-objdump --macho --chained-fixups / --exports-trie / --section=__DATA_CONST,__objc_imageinfo
llvm-nm -a (stab counts); strings -n 8 | grep -E '/home/|/Users/'
rcodesign print-signature-info; rcodesign verify (both)
python3 -I sigcheck.py tools/ios-linux-ipa.py <app dir> <label>  # author's checks on pristine + 5 tampered copies
python3 -I - (CodeDirectory header parse: execSeg*, pagelog, codelimit)
python3 -I png_info.py (chunks, IHDR, filters, uniformity); CgBI decode + pixel comparison
python3 -I - (CodeResources files/files2/rules comparison)

# version bump
X=$(mktemp -d); git archive c4de3ad | tar -x -C $X
(cd $X && ~/.cache/athkar-xcodegen/build-2.46.0/release/xcodegen generate --spec ios/project.yml)
diff -r committed.xcodeproj ios/Athkar.xcodeproj; diff committed-Info.plist ios/Athkar/Info.plist
python3 -I $X/tools/ios-linux-ipa.py name --repo $X

# reproducibility (optional run)
git worktree add --detach /tmp/fable-ipa-wt.XXXXXX c4de3ad
timeout --signal=TERM --kill-after=60 1800 env ATHKAR_SWIFT=~/.local/share/swift-6.4.0/usr/bin/swift \
  tools/ios-linux-ipa.sh --jobs 2 --wait --out reviews/linux-ipa-fable-runs/out --results reviews/linux-ipa-fable-runs/run1
```
