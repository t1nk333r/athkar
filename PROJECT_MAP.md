# Athkar project map

## [TECH_STACK]

- PWA: HTML, CSS and JavaScript with a service worker; no build step.
- Native iOS: Swift 6, SwiftUI, SwiftPM and an XcodeGen project under `ios/`.
- Native tests: Swift Testing for AthkarCore; XCTest UI tests for the app.
- Sideload delivery: a Mac-built IPA uploaded to Feather and re-signed by the client.

## [SYSTEM_FLOW]

Content packs feed both the PWA and bundled native resources. Core tests run on
Linux. The Linux workstation copies the repository to an isolated Mac workspace,
then runs simulator tests or a Release device build under the shared iOS lock.
The requested Feather publish is verified against the downloaded IPA's checksum.
Dhikr counters vibrate only on the tap that completes a target greater than one,
in both the PWA and native decks. Single-count cards and earlier taps stay quiet.

## [ARCHITECTURE]

- `content/`, `data/`, `fonts/` and `spec/` hold shared inputs and behaviour fixtures.
- `ios/AthkarCore/` holds domain logic and storage without UI framework dependencies.
- `ios/Athkar/` and `ios/AthkarUITests/` hold the app and its UI tests.
- `tools/ios-mac-run.sh` runs Mac simulator tests and packages sideload IPAs.
- [`docs/agents/ios-linux.md`](docs/agents/ios-linux.md) owns the build/test procedure
  and recorded verification limits.

## [ORPHANS & PENDING]

- Four existing history-fixture cases fail in the Linux core suite. See the
  verification record in the procedure above.
- The physical-device notification matrix and App Store publisher identity remain
  release gates in [`NATIVE_APP_PLAN.md`](NATIVE_APP_PLAN.md).
