# Existing SDK discovery and command plan

Host: Luna. Source head before adapter correction: 95440cce8f165c91b74a9744ff531e7336ba6db5.
The first granted SDK attempt failed before source compilation with `unable to find platform for iphoneos`. No tests ran.

The installed xtool revision f0a1f90efdbb0dc023e276ff529da92618da7a87 documents its supported SwiftBuild route in [BuildSettings.swift](https://github.com/xtool-org/xtool/blob/f0a1f90efdbb0dc023e276ff529da92618da7a87/Sources/PackLib/BuildSettings.swift#L58-L70). It uses `--triple arm64-apple-ios`, the existing `toolset-swb.json`, and command environment `XCODE_EXTRA_PLATFORM_FOLDERS=<existing bundle>/Developer/Platforms`, with `<existing bundle>/toolset/bin` prepended to PATH and SDKROOT unset. The adapter correction follows this actual route, with jobs2 and private paths. It does not set DEVELOPER_DIR, edit SDK metadata, install/configure tools, or run xtool setup. Upstream source files retained alongside this diagnosis are read-only evidence.

After committing the correction, the granted compiler command is:

```bash
ATHKAR_SWIFT=/home/t1nk33r/.local/share/swift-6.4.0/usr/bin/swift tools/ios-linux-compile.sh --jobs 2 --results /home/t1nk33r/Projects/athkar-followups/010-native-verification-evidence/sdk-app-supported
```

The runner acquires `/tmp/hikaya-build-suite.lock` then `/tmp/athkar-build-suite.lock`, both nonblocking, and releases partial ownership immediately. It archives the exact clean head and logs the full expanded command, command environment, owned process identities and terminal outcome. The process-tree supervisor keeps both locks until all owned descendants terminate. Native grant covers this SDK attempt. A supported optional app-test compiler attempt will use `--build-tests` after diagnosing the app outcome.

This route compiles real app sources and exact resources but executes zero tests. Asset compilation, signing, installable IPA packaging and iOS device gates remain separate.
