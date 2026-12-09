# Linux IPA packager: evidence (2026-10-18, luna)

- Branch task/athkar-linux-ipa from 81aafb1. Commits: a4f3cdb (version 1.1 build 2), c4de3ad (packager + docs).
- IPA: ~/Projects/athkar-builds/Athkar-1.1+2-linux.ipa, 4,567,983 bytes,
  sha256 8e59989067af491426d3d25a10c77d6f1a3f9e0cf0d61cc8a8d3c25942283033 (+ .sha256, sha256sum -c OK).
- Build: final-build/ (resource.log, toolchain.log, xcodegen.log, build/, package.log, .done = 0).
- Tool verification report: final-build.console / final-build/package.log (all "ok").
- Independent comparison: verify/ (identity, unzip -l both, file-list diff, zip attributes,
  compare.txt, Mach-O, dylibs, rpaths, rcodesign verify on both builds, signature info, Assets.car).
- Debug SDK compile at c4de3ad: sdk-compile-16/ (exit 0), after 15 busy-lane attempts.
- Content checks + git diff --check at c4de3ad: content-checks.log.
- Busy-lane exit 3 test: busy-test.console. Cancelled trial (TERM while waiting): trial-1.console rc=143.
- Packaging dry runs on an earlier Debug product (no SwiftBuild): dry/, dry2/, dry3/.
- Reference IPA extracted (._* excluded): reference/.
