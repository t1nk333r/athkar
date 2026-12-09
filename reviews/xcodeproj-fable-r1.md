# Review: iOS Xcode project regeneration (round 1)

- Reviewer: Claude Fable 5.1 (independent, read-only; no lane locks touched)
- Author: Claude Opus 5.5 (coordinator thread d59c8752-2484-490e-8d65-d2cfffab72c0)
- Worktree: `/home/t1nk33r/Projects/athkar-followups/xcodeproj-regen`, branch `task/athkar-xcodeproj-regen`
- Base: `84fe0b8` (head of draft PR #25)
- Head reviewed: `db02ad69304f3a6a86ccfc52ce219d4b9f03f464`, one commit, "iOS: regenerate the Xcode project from project.yml"
- Date: 2026-10-18, host Luna

## Verdict

**APPROVE WITH NON-BLOCKING FOLLOW-UPS** for exact head
`db02ad69304f3a6a86ccfc52ce219d4b9f03f464`.

The project file is a faithful, deterministic rendering of the unchanged
`ios/project.yml`. Every check the author claimed was reproduced independently
with my own tooling, and the Linux-versus-macOS analysis of XcodeGen 2.46.0 found
no code path that would make this output differ from a macOS generation for
these inputs. The follow-ups are documentation precision only.

## Summary of what was verified

| Claim | Result |
| --- | --- |
| Diff is purely additive to the project and scheme | Confirmed. `git diff 84fe0b8 db02ad6 -- ios/` has zero removed lines. |
| All 126 old object IDs remain | Confirmed. 126 old IDs, 166 new IDs, 0 old IDs missing. |
| Header, `objectVersion 77`, `LastUpgradeCheck 1430`, build settings unchanged | Confirmed by the diff (no `-` lines) and by parsing both files. |
| Group child order preserved | Confirmed; new children are inserted at their sorted positions only. |
| Athkar has 32 Swift sources and 7 resources | Confirmed with my own pbxproj parser against `find` over `ios/Athkar`. |
| AthkarTests has 7 files, is hosted, `TEST_HOST`/`BUNDLE_LOADER` in Debug and Release | Confirmed. |
| AthkarUITests has 11 files, `TEST_TARGET_NAME = Athkar` | Confirmed. |
| Both test targets are scheme testables | Confirmed (`Athkar.xcscheme:42-72`). |
| AthkarCore local package reference present | Confirmed: one `XCLocalSwiftPackageReference` with `relativePath = AthkarCore`, listed in `PBXProject.packageReferences`. |
| No path leaks | Confirmed: no `/home`, `/Users`, `/tmp`, `.cache`, `DerivedData`, host name, or absolute path in the project, scheme, workspace data or `Info.plist`. |
| No portable-only or Linux-only file in an iOS target | Confirmed: no file reference contains `Package.swift`, `Package.resolved`, `AthkarPortableTests`, `ControlledReminderCenter`, `AthkarCore/Sources`, `AthkarCore/Tests` or `.build`. |
| Nothing the app needs is missing | Confirmed: every `.swift` under `ios/Athkar`, `ios/AthkarTests`, `ios/AthkarUITests` is in exactly one Sources phase; `Assets.xcassets` plus the six declared external resources are in the Resources phase; every file reference resolves to an existing path; `Athkar/Info.plist` is referenced in the group, in no build phase, and selected by `INFOPLIST_FILE`. |
| Second generation in a fresh copy is byte-identical, including `Info.plist` | Confirmed from a `git archive db02ad6` in a new `mktemp -d` directory. `Info.plist` was also deleted and regenerated: byte-identical to the Mac-era committed file (last changed `c1e1357`, 2026-09-28). |
| Regenerating at db02ad6 changes nothing | Confirmed (same run). |
| `TestTargetID` is emitted only for UI-test bundles | Confirmed from source; see Linux analysis below. |
| Presets load from the source path compiled into the binary | Confirmed, with a nuance (finding 1). |
| `project.yml` not edited, no hand edits | Confirmed: `project.yml` is not in the diff, and the regenerated output equals the committed bytes. |

## Findings

### 1. Low. `docs/agents/ios-linux.md:203-204`: the preset note is imprecise

The note says to keep `$src` in place "because the binary also looks there for
its setting presets". The actual search order in
`Sources/XcodeGenKit/SettingsBuilder.swift:224-245` is:

1. `SettingPresets/<file>.yml` relative to the current directory;
2. `<binary dir>/SettingPresets/...`;
3. `<binary dir>/../share/xcodegen/SettingPresets/...`;
4. `<#file source root>/SettingPresets/...`, i.e. `$src` compiled into the binary;
5. `Bundle.main.resourcePath` (nil for a Linux CLI);
6. the SwiftPM module bundle `$scratch/release/XcodeGen_XcodeGenKit.bundle/SettingPresets`, appended last.

With `$src` present, candidate 4 is the one actually read. When I masked
`$src` with an empty directory in a private mount namespace, generation still
succeeded through candidate 6 and produced byte-identical output. So `$src` is
not a hard requirement; the real hazards are different: an edited
`$src/SettingPresets` silently changes output without a rebuild, and a
`SettingPresets/` directory at the repository root would shadow everything
(the author's `generate.sh` guards against this, the doc does not).

Suggested text: "At run time the binary reads its setting presets from
`$src/SettingPresets` when that checkout exists, otherwise from
`$scratch/release/XcodeGen_XcodeGenKit.bundle`. Keep `$src` unmodified at the
tag, and never run generation from a directory that contains a
`SettingPresets/` folder."

### 2. Low. `docs/agents/ios-linux.md:196-206`: the snippet is not self-contained

`$src` and `$scratch` are used but never defined, and the build command omits
the SwiftPM isolation flags the author actually used (`--cache-path`,
`--config-path`, `--security-path`), so a follower writes into `~/.swiftpm` and
`~/.cache/org.swift.swiftpm`. That still satisfies "outside every repository",
so this is clarity, not correctness. `release` is a symlink the build system
creates to `out/Products/Release-linux-x86_64`, which is fine but worth a word.

Suggested fix: define both variables in the snippet (for example
`src=$HOME/.cache/athkar-xcodegen/src-2.46.0` and
`scratch=$HOME/.cache/athkar-xcodegen/build-2.46.0`), add the three isolation
flags, and ask regeneration commits to record the XcodeGen tag commit and the
binary SHA-256, as this commit does.

### 3. Info. `docs/agents/ios-linux.md:196-206`: expected stderr noise

The Swift 6.4 toolchain prints
`libxml2.so.2: no version information available (required by libFoundationXML.so)`
several times on every `swift build` and every `xcodegen` run. It is harmless
and does not affect output. One sentence in the doc would stop a future runner
from treating it as a failure.

### 4. Info. `ios/project.yml:63-65`, `project.pbxproj:162-169` and `:382-400`: hosted test bundle also links AthkarCore

`AthkarTests` is hosted in `Athkar.app` (`TEST_HOST`/`BUNDLE_LOADER`) and also
links the `AthkarCore` package product in its own Frameworks phase. Linking the
same static SwiftPM product into both the host and a hosted test bundle commonly
produces "Class ... is implemented in both" warnings and duplicate Swift metadata
at test launch. This is exactly what `project.yml` declares, so the regeneration
is correct, and the spec is out of scope for this task. Record it for the future
Xcode route: if it bites, drop `- package: AthkarCore` from
`AthkarTests.dependencies` and rely on the host, or make the product dynamic.

### 5. Info. Lane locks

The doc instructs holding both lane locks for the XcodeGen build. This matches
the existing lock vocabulary in `docs/agents/ios-linux.md:59-63` and `:106`, and
the author's `resource.log` shows both locks held for the 77-second build and
released afterwards. Generation itself ran without locks, which the coordinator
authorized because it is light and writes only into a private checkout. The
doc is consistent with that: it requires locks for the build, not for
generation.

## Linux-versus-macOS analysis of XcodeGen 2.46.0

Source read read-only at `~/.cache/athkar-xcodegen/src-2.46.0`
(`8445e778451c7e44237b90281bde622d764b0084`, `git describe` = `2.46.0`) and the
pinned XcodeProj 9.14.0 checkout (`eb001108f64467b0cc7e8cbf90b3b4aaa1822cbb`).

- **Foundation `PropertyListSerialization` and XML output.**
  `Sources/XcodeGenKit/FileWriter.swift:44-55` short-circuits when the parsed
  existing plist equals the new dictionary, so byte-identity with an existing
  file proves nothing by itself. I deleted `ios/Athkar/Info.plist` and
  regenerated: the Linux writer reproduced the Mac-era file byte for byte
  (sorted keys, tab indentation, `<dict/>` for the empty `UILaunchScreen`,
  Arabic strings as UTF-8). A compiled probe confirmed Linux CoreFoundation
  escapes `&`, `<`, `>` and sorts keys in scalar order, as macOS does.
- **Sorting and `localizedStandardCompare`.** Build-phase file order uses Swift
  `<` on the last path component (`PBXProjGenerator.swift:691`), which is
  platform-independent. Group children use `localizedStandardCompare`
  (`XCProjExtensions.swift:11`, `PBXProjGenerator.swift:604-616`). My probe
  shows the Linux implementation is case-insensitive, numeric-aware
  (`file2` before `file10`, `v9` before `v30`) and diacritic-folding, with a
  fixed `en_001` locale regardless of `LANG`. That matches macOS Finder-style
  ordering for ASCII names. No pair of current file names orders differently
  under the two comparisons, and the Mac-generated group order was preserved
  exactly. Residual risk: future names that depend on locale-specific
  collation could order differently between hosts. That is cosmetic group
  order only, never membership.
- **Xcode version detection.** None. `Sources/XcodeGenKit/Version.swift:7`
  defaults `xcodeVersion` to the literal `"14.3"`, giving `1430` for
  `LastUpgradeCheck` (`PBXProjGenerator.swift:305-309`) and the scheme's
  `LastUpgradeVersion` (`SchemeGenerator.swift:406`). `objectVersion 77`,
  `preferredProjectObjectVersion 77` and `minimizedProjectReferenceProxies 1`
  come from `ProjectFormat.default = .xcode16_0`
  (`Sources/XcodeGenKit/ProjectFormat.swift`). No `xcodebuild`,
  `xcode-select` or `DEVELOPER_DIR` reference exists in the source.
- **`CFBundle` resource lookup for `SettingPresets`.** See finding 1. Both the
  source path and the module bundle resolve on Linux (`Bundle(url:)` on the
  `.bundle` directory works and `path(forResource: "SettingPresets")` returns
  it). Output is identical either way for an unmodified tag. The emitted
  `BUNDLE_LOADER`, `LD_RUNPATH_SEARCH_PATHS`, `SDKROOT` and
  `TARGETED_DEVICE_FAMILY` match `SettingPresets/Products/bundle.unit-test.yml`,
  `bundle.ui-testing.yml` and `Platforms/iOS.yml`.
- **Path normalization.** XcodeProj `Path+Extras.swift` `relative(to:)` is pure
  component arithmetic. The only `#if os(macOS)` branches are `gl_matchc` versus
  `gl_pathc` in glob result counting (both correct) and parallel versus serial
  glob mapping in `XcodeGenCore/Glob.swift:93-97`; results are sorted
  afterwards. `project.yml` uses no glob patterns, and the `../content`,
  `../fonts`, `../data` references match the Mac output exactly.
- **Object identifiers.** XcodeProj `ReferenceGenerator.swift:413-427` derives
  IDs from MD5 of type name plus identifiers. On Linux it uses the bundled
  `slowMD5` instead of CryptoKit (`String+md5.swift:24-44`). All 126
  pre-existing IDs were reproduced, so the two implementations agree.
- **Scheme XML.** `AEXML+XcodeFormat.swift` writes a fixed attribute order with
  three-space indentation in pure Swift. The old scheme bytes are preserved
  exactly; only the `AthkarTests` testable was inserted, and it precedes
  `AthkarUITests` because `Scheme.swift:943` sorts testables by name.
- **`TestTargetID`.** `PBXProjGenerator.swift:540-557` emits `TestTargetID`
  only for test targets that carry a `TEST_TARGET_NAME` setting. XcodeGen sets
  `TEST_TARGET_NAME` only for `.uiTestBundle` (`:1353-1363`) and sets
  `TEST_HOST` for `.unitTestBundle` instead (`:1366-1380`). The author's
  explanation is therefore correct in effect, and the behaviour is
  platform-independent: a macOS XcodeGen run omits it the same way. Xcode's own
  templates do add `TestTargetID` to hosted unit tests, but it is an IDE hint
  for the Host Application picker, and `TEST_HOST` is what the build uses.

Conclusion: nothing in the generation path is host-dependent for this spec. The
only Linux-specific facts are the stderr libxml2 noise (finding 3) and the
preset lookup order (finding 1).

## Documentation check

- `README.md:16`: accurate; the project is now generated from the authoritative spec.
- `docs/agents/ios-linux.md:185-188`: accurate; it correctly says Xcode has not opened the project and that an authorized Xcode route must verify it.
- `docs/agents/ios-linux.md:192-206`: correct procedure (tag, commit, clone, build under both lane locks, generate from a clean checkout root, commit the project and explain any other changed file). Precision follow-ups in findings 1 to 3. Scope is minimal: two documents, a few lines each.

## Unverifiable without Xcode

None of these is Linux-specific, and none should block merging the project
file. The file is the deterministic output of the authoritative spec, no Linux
route consumes `ios/Athkar.xcodeproj` (only the retired `tools/ios-mac-run.sh`
calls `xcodebuild -project`), and the doc already records that Xcode has not
opened it.

- Xcode 16+ opens the `objectVersion 77` project without a repair prompt.
- The hosted `AthkarTests` bundle builds, signs with an empty team, loads into `Athkar.app` and runs; see finding 4 for the duplicate `AthkarCore` link.
- `GENERATE_INFOPLIST_FILE = YES` test bundles get usable generated plists.
- SwiftPM resolution of `AthkarCore` (GRDB 7.11.1, adhan-swift 1.5.0) inside Xcode.
- Asset catalog compilation and the `AppIcon` set.
- The shared scheme's test action actually runs both testables on a device.

## Commands run and results

All runs were outside the author's worktree. Temporary directory
`/tmp/fable-xcodegen-review.QktG2L` was created with `mktemp -d` and deleted at
the end.

```text
git -C xcodeproj-regen rev-parse HEAD
  db02ad69304f3a6a86ccfc52ce219d4b9f03f464
git diff --stat 84fe0b8 db02ad6
  README.md +1/-1, docs/agents/ios-linux.md +20/-3,
  project.pbxproj +166, Athkar.xcscheme +11
git diff 84fe0b8 db02ad6 -- ios/ | grep '^-' | grep -v '^---'
  (no removed lines)
old vs new 24-hex object IDs
  old=126 new=166 old-not-in-new=0

sha256sum ~/.cache/athkar-xcodegen/build-2.46.0/release/xcodegen
  f04bb664e7cbb0b359fec660fe06d64f124d794a99011a19d60729b4c3103f90
readlink -f .../build-2.46.0/release
  .../build-2.46.0/out/Products/Release-linux-x86_64   (same binary, same hash)
git -C ~/.cache/athkar-xcodegen/src-2.46.0 rev-parse HEAD; git describe --tags
  8445e778451c7e44237b90281bde622d764b0084   2.46.0
xcodegen --version
  Version: 2.46.0

git archive db02ad6 | tar -x -C $TMP; cd $TMP; xcodegen generate --spec ios/project.yml
  rc=0
  project.pbxproj  e399741d01731351d0af43e54cd8a8c81fcdf5d04ec2f703eb208a78bfc48d57 (before = after)
  Athkar.xcscheme  72ede123ddff43d37335d75bb361ee7f9fb7716ba511e1ddce29dcab7c8fd2ed (before = after)
  Info.plist       45856f60852578ec249ed47759e021b5a065610eeda120577907fec2134dcc2b (before = after)
  contents.xcworkspacedata 7f3b00b5c3fdb45242d7b87e1e5c4e25d1fa8129a16c94295ecc4e8ea2235c5f (before = after)
  diff -r committed vs regenerated: PROJECT_IDENTICAL; same file set
rm ios/Athkar/Info.plist; xcodegen generate --spec ios/project.yml
  INFOPLIST_IDENTICAL_AFTER_DELETE; PROJECT_STILL_IDENTICAL

python3 -I parse_pbxproj.py (my own OpenStep-plist parser, written in $TMP)
  25 PASS, 0 FAIL: target membership, phases, dependencies, proxies,
  package reference, Info.plist handling, forbidden names, absolute paths,
  existence of every referenced path, TargetAttributes

swiftc probe (locale/sort/bundle/plist), run with LANG=C, en_US.UTF-8, ar_SA.UTF-8, de_DE.UTF-8
  Locale.current = en_001 in all cases
  localizedStandardCompare: case-insensitive, numeric-aware, diacritic-folding
  Bundle(url: .../XcodeGen_XcodeGenKit.bundle) ok; path(forResource: SettingPresets) resolves
  PropertyListSerialization XML: sorted keys, tabs, <dict/>, &amp; &lt; &gt; escaping

unshare -Urm: bind-mount empty dir over ~/.cache/athkar-xcodegen/src-2.46.0 (namespace only),
  remove ios/Athkar.xcodeproj and ios/Athkar/Info.plist from a full git archive db02ad6, regenerate
  rc=0; FALLBACK_PROJECT_IDENTICAL; FALLBACK_INFOPLIST_IDENTICAL
  source dir intact outside the namespace (16 entries)

grep -nE '/Users/|/tmp/|/home|\.cache|DerivedData|Portable|Package\.swift|ControlledReminderCenter' project files
  none

Source read: SettingsBuilder.swift:210-310, PBXProjGenerator.swift:280-330, 520-620, 685-695, 1340-1385,
  Version.swift, ProjectFormat.swift, FileWriter.swift, InfoPlistGenerator.swift, SourceGenerator.swift (sorts),
  XCProjExtensions.swift, XcodeGenCore/Glob.swift:85-110, 220-240; XcodeProj: ReferenceGenerator.swift,
  String+md5.swift, Path+Extras.swift, PBXOutputSettings.swift, PBXProjEncoder.swift (sorts), AEXML+XcodeFormat.swift
```
