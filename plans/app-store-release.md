# Releasing Athkar on the App Store

Planned at `57440ad` (origin/main, iOS 1.12 build 13) on 2026-11-29. Status: PROPOSED. The owner asked for a plan
to take the iOS app from the Feather sideload pipeline to an App Store release, including iPhone Duo. The owner
has not yet answered the decisions below. Slices 1–3 need no Apple account and can start now. Three owner choices
touch them, and each waits behind a placeholder or a default: the device family (D3), the store name and copy (D2),
and the contact address on the support page (an owner choice that depends on D1). Slice 4 onwards waits for the
identity gate.

## Decided on 2026-12-02

The owner asked to launch on the App Store and answered:

- **D1:** publish with the owner's existing Apple Developer membership, with no organization conversion first. This
  overrides the organization gate in `NATIVE_APP_PLAN.md` §8.1 and `MOBILE_APP_PLAN.md` §20, and both now say so. The
  EU trader-status answer is still the owner's to give in App Store Connect.
- **D2:** the store name is «بكرة وأصيلا - أذكار ومواقيت», with the Arabic subtitle and Arabic-only metadata in
  `store/ar/`. The owner first chose «بكرة وأصيلا» alone, then heard that the public would not understand it, so
  the store name now says what the app is. The home-screen name (`CFBundleDisplayName`, app and widget) was «أذكار»
  from 1.18. On 2026-12-15 the owner brought «بكرة وأصيلا» back under the icon from the next release (1.21); the
  store name stays as it is. The app's own title and the privacy and support pages keep «بكرة وأصيلا».
- **D3:** iPhone only. `TARGETED_DEVICE_FAMILY` is `1`.
- **D4:** submit `main` as it is at release time. Nothing in the app is marked «قريبًا» any more, and the restyle (B) and
  the tab bar (C) have merged.
- **Adhan recording:** keep «صوت الأذان» in the store build. The owner notes that the other adhan apps all carry this
  recording (`audio/README.md`).

D5 (the bundle ID) and D6 (Feather after launch) are still open. Slice 4 sets D5 when the App IDs are registered.

This plan does not replace `NATIVE_APP_PLAN.md` §8 or `MOBILE_APP_PLAN.md` §20. It turns them into work against
the code as it is today. Where it departs from them, the departure is listed as a decision.

## Where the app stands

The app ships through `.github/workflows/ios-ipa.yml`. It builds unsigned with Xcode 27.1 (iOS SDK 27.1), ad hoc
signs the bundle, and attaches the IPA to the tag's GitHub release, which Feather imports and re-signs per device.
The App Store needs things that path never had:

| Need | Today | File |
| --- | --- | --- |
| Final bundle ID on an owned domain | `local.dev.athkar`, `.widget`, `.tests`, `.uitests` | `ios/project.yml`, `ios/Athkar.xcodeproj/project.pbxproj` |
| Identifiers derived from the bundle ID | BG task `local.dev.athkar.reminders.refresh`, imported UTI `local.dev.athkar.backup` (`UTImportedTypeDeclarations`), URL type `local.dev.athkar.routes`, a queue label | `ios/project.yml`'s `info:` block (which generates `ios/Athkar/Info.plist`), `ReminderModel.swift:266`, `TransferImportView.swift:16`, `QRScanner.swift:61` |
| Team and signing | `DEVELOPMENT_TEAM = ""`, `CODE_SIGNING_ALLOWED=NO`, `codesign --sign -` | `ios-ipa.yml` |
| Entitlements | None. The widget reads `PrayerWidgetStore`'s keychain item from the default access group, which works only because Feather signs the extension with the app's entitlements. Per-target signing gives the widget a different default group, so the widget would show nothing. | `PrayerWidgetStore.swift:5` |
| Privacy manifest | No `PrivacyInfo.xcprivacy`. The app uses `UserDefaults` (`AppModel.swift`, `ReminderModel.swift`), a required-reason API (reason `CA92.1`). No file-timestamp call was found. App Store Connect rejects an upload that uses such an API without declaring a reason. | — |
| Export compliance | `ITSAppUsesNonExemptEncryption` is absent, so every build asks. The app's only crypto is SHA-256 integrity hashing of bundled content (`BundledContent.swift`), and 1.0 backups are plaintext (#14). That is exempt, so the key is `false`. | `Info.plist` |
| Device family | iPhone and iPad (XcodeGen's default `TARGETED_DEVICE_FAMILY = 1,2`; it appears only in the `.pbxproj`), portrait only. iPad support makes a 13-inch iPad screenshot set mandatory, and an iPad app that supports only portrait is likely to fail upload validation (ITMS-90474) unless it opts out of multitasking. | `ios/Athkar.xcodeproj/project.pbxproj` |
| Privacy policy and support URLs | None published. Both are required fields. | — |
| Store screenshots | `ScreenshotUITests` captures deck, ruqyah, settings and prayer times in light and dark at three text sizes, to `/tmp/slice4-shots`, at whatever simulator runs it. | `ios/AthkarUITests/ScreenshotUITests.swift` |
| Upload | None. | — |
| Adhan recording rights | «صوت الأذان» bundles Sheikh Nasser Al-Qatami's adhan from archive.org, where no licence is stated. The owner chose to keep it in the store build (decided 2026-12-02). | `audio/README.md` |

Already in place: Arabic location and camera usage strings, the privacy screen (`PrivacyView.swift`), delete-all,
backup export and PWA import, `content/REVIEW.md`, and font licences that permit free distribution but forbid
selling (`fonts/README.md`). **The app must stay free** while it bundles the KFGQPC fonts.

## Decisions before work starts

The owner decides these. Recommendations are marked.

1. **D1. Publisher identity (#2, #3).** An organization membership shows a brand as seller and developer name. It
   needs a legal entity (a DBA alone does not qualify), a D-U-N-S number, a website and email on the entity's
   domain, and Apple's verification. That takes weeks. An individual membership shows the owner's legal name and
   can publish within days. The developer name is fixed when the first app record is created. *No recommendation:
   this is the owner's call. It sets the timeline.* Ramadan 1448 begins around 8 February 2027. Also decide EU
   distribution: under the Digital Services Act, App Store Connect asks for trader status, and a trader's address,
   phone and email appear on the EU product page. With an individual membership that is personal contact data.
   Declaring non-trader status (allowed for a non-commercial free app, if it is true) or excluding the EU avoids
   showing them. `NATIVE_APP_PLAN.md` §8.1 and `MOBILE_APP_PLAN.md` §20 make an organization membership a hard
   gate and say to pause rather than publish under an individual identity. Choosing an individual membership
   overrides both, and both must be amended in the same change that records the choice.
2. **D2. Store name, subtitle and English listing (#13).** The home-screen name is «بكرة وأصيلا». Store names are
   at most 30 characters and must be unique. *Recommended:* keep «بكرة وأصيلا» as the store name if it is free, with an
   Arabic subtitle naming adhkar, prayer times and ruqyah, and Arabic-only metadata for 1.0.
3. **D3. Device scope for 1.0.** *Recommended:* iPhone only (`TARGETED_DEVICE_FAMILY = 1`). This removes the iPad
   screenshot set and an iPad layout review. iPad apps can be added in a later version. On an iPhone Duo, an app
   built with the iOS 26 SDK runs at its usual size in the centre of the inner display, so 1.0 works there
   without Duo screenshots. See slice 6.
4. **D4. 1.0 feature scope.** `NATIVE_APP_PLAN.md` §8.5 limits 1.0 to the §3.3 1.0 column. The app has already
   shipped more than that through Feather, tested on the owner's phone. *Recommended:* submit the app as it is on
   `main` at release time, minus anything still marked «قريبًا», and amend §8.5 to say so.
5. **D5. Bundle ID and domain.** Needs D1. The bundle ID is permanent. *Recommended:* the reverse-DNS form of the
   domain that hosts the privacy and support pages, with `.widget` for the extension.
6. **D6. The Feather channel after launch.** *Recommended:* keep `ios-ipa.yml` and Feather for pre-release builds
   on the owner's phone, under the `local.dev.athkar` IDs. The store app uses the final IDs, so both can be installed
   side by side. Both declare the `athkar://` scheme, so with both installed a link opens whichever one iOS picks.

## Slices

Each slice is one PR, reviewed independently, tested with `tools/test.sh` (which picks the lanes the change reaches),
and merged before the next one that touches the same files. Slices 1–3 touch `project.yml`, `project.pbxproj`,
`Info.plist` and `ios-ipa.yml`, which the reference-app slices (`plans/reference-app-adoption.md`) also change. Rebase on
`main` after each of those merges.

### 1. Store readiness that needs no account

- **Bundle ID in one place.** Add an `ATHKAR_BUNDLE_ID` build setting in `project.yml` (default `local.dev.athkar`,
  which stays the default for good; only the store job overrides it). Derive every product bundle ID, the BG task
  identifier and the URL type from it. `ios-ipa.yml` passes `ATHKAR_BUNDLE_ID=local.dev.athkar` explicitly and keeps
  its checks of the built IDs. In Swift, read the
  BG task identifier from `Bundle.main` (`Info.plist` substitution) rather than a string literal. Keep importing
  `local.dev.athkar.backup` files as an imported type, so old backups still open. Regenerate the `.pbxproj` with
  XcodeGen 2.46.0.
- **Shared keychain group.** Add `Athkar.entitlements` and `AthkarWidget.entitlements` with
  `keychain-access-groups = [$(AppIdentifierPrefix)$(ATHKAR_BUNDLE_ID).shared]`, used only when the build is signed
  with a team (the store job). The Swift code learns the group from an Info.plist key set to the same expression:
  `$(AppIdentifierPrefix)` is a signing-time value, so on the unsigned Feather build (`CODE_SIGNING_ALLOWED=NO`, no
  `--entitlements`) the key comes out without a team prefix or empty. `PrayerWidgetStore` uses the shared group only
  when the key holds a full prefixed group, and falls back to the default group when it does not or when a query
  returns `errSecMissingEntitlement`. Both the app (writer) and the widget (reader) apply the same rule, so they
  always agree. Update the comment at `PrayerWidgetStore.swift:5`. An App Group is the alternative, but it changes
  the storage and Feather's wildcard profiles cannot name a group.
- **Privacy manifest.** Add `PrivacyInfo.xcprivacy` to the app and widget targets: no tracking, no collected data
  types, and an `NSPrivacyAccessedAPITypes` entry with its reason code for each required-reason API the code actually calls.
  Find them with a grep of the targets and of the pinned packages (GRDB 7.11.1, adhan-swift 1.5.0, swift-crypto
  5.0.1). Packages that ship their own manifest need no entry in ours.
- **`ITSAppUsesNonExemptEncryption = false`** in `project.yml`'s `info:` block, which generates `Info.plist`.
- **D3:** write `TARGETED_DEVICE_FAMILY` into `project.yml` explicitly, as `1` only if the owner accepts.
- **Test selection.** Map the new files in `tools/affected-tests.py` (`store/**` and the pages as `NO_TESTS` or
  `UNTESTED`, the new workflow file with the other workflow inputs) and cover them in `tools/affected-tests-test.py`;
  an unmapped file runs every lane.
- **Pages.** Add `privacy.html` and `support.html` to the PWA's GitHub Pages site, in Arabic. They state what
  `PrivacyView` states: no data leaves the device, location is rounded and kept on the device, there are no accounts and
  no analytics. They give a contact address, a placeholder until the owner chooses one. Their final URLs move to the
  organization domain at slice 4 if D1 says so.
  Bump `CACHE_NAME` in `sw.js` only if the pages are added to its precache list.

Done when `tools/test.sh` passes for the lanes it selects, the IPA workflow's ad hoc build still builds with the
`local.dev.athkar` IDs and the fallback keychain group, and the Pages URLs are live. Installing that build through
Feather and seeing the widget is a manual device check: `docs/agents/ios-linux.md` approves no device run, so it needs
the owner's separate authorisation, and stays open in the PR until then.

### 2. Store screenshots

- Turn `ScreenshotUITests` into a store set: Arabic RTL, light and dark, covering the deck, prayer times with the
  countdown, the home screen, the calendar and qibla. Seed the data with a fixed date, place and progress, so the
  shots are deterministic and show no personal data.
- Write to a directory named per device. Add a `workflow_dispatch` input to `ios-ipa.yml` that runs the class on
  an iPhone simulator at 1206 × 2622 (6.3-inch, the required set) and 1320 × 2868 (6.9-inch, optional). Add the
  13-inch iPad only if D3 keeps iPad. Screenshots must have no alpha channel. Upload the PNGs as a workflow artifact.
- The set is regenerated after the reference-app restyle and tab bar (slices B and C) merge; the tooling can land
  before them.
- Store copy (name, subtitle, description, keywords, what's new) goes in `store/ar/` as plain text, so it is
  reviewed like code. The name waits for D2: use a placeholder until then.

### 3. Upload pipeline, dormant until the account exists

- New workflow `ios-store.yml`. It runs on `workflow_dispatch` and on a tag `store-<version>-build-<build>`. The tag
  must not start with `ios-`: `ios-ipa.yml` triggers on `ios-*` and its tests job picks the previous release with
  `git describe --match 'ios-*'`, so an `ios-store-*` tag would start a failing Feather run and skew that choice.
- `xcodebuild archive` with `ATHKAR_BUNDLE_ID` and `DEVELOPMENT_TEAM` set from repository variables,
  `-allowProvisioningUpdates` and an App Store Connect API key (`-authenticationKeyPath`, `-authenticationKeyID`,
  `-authenticationKeyIssuerID`). Then `xcodebuild -exportArchive` with an `ExportOptions.plist` of
  `method = app-store-connect` and `destination = upload`.
- Secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`. Variables: `ATHKAR_BUNDLE_ID`, `APPLE_TEAM_ID`. When any is
  missing, the job writes a notice and exits successfully, so it can merge before the account exists. Write the key to
  `$RUNNER_TEMP` and delete it in an `always()` step.
- The tag check mirrors the Feather job: the tag must match `CFBundleShortVersionString` and `CFBundleVersion`.
  Store build numbers must only go up, so keep one shared `CFBundleVersion` sequence across both channels.
- Document the job in `docs/agents/ios-linux.md`, "GitHub workflow".

### 4. Account, records and internal TestFlight (needs D1, D2, D5)

Owner steps (an agent cannot do these): enrol or convert the membership, accept the agreements (a free app needs
no Paid Apps agreement, tax or banking details), answer the EU trader-status question from D1, register the App IDs, create the App Store Connect record
with the chosen developer name, create a team App Store Connect API key with the Admin role (automatic signing needs it to create the
cloud-managed distribution certificate), and add the secrets and
variables from slice 3. Record the Team ID and bundle ID privately, never in this repository. The app's Apple ID becomes public with the listing (`apps.apple.com/app/id…`), and the PWA's App Store banner links to it
(`MOBILE_APP_PLAN.md` §20).

Agent steps: move the Pages URLs if needed, and push a store tag. The final bundle ID lives only in the
`ATHKAR_BUNDLE_ID` repository variable the store job reads; the `project.yml` default stays `local.dev.athkar`, so the
Feather build and its checks are unchanged. On the owner's
iPhone, the internal TestFlight build must pass these checks:
- install, launch and widget
- reminders scheduled, and delivered with the app terminated
- background refresh
- backup export, then import on a fresh install
- PWA import
- alternate icons (the restore bug noted in 0e5b7aa)
- deep links
- delete-all

### 5. Listing, external TestFlight and submission

- App Store Connect: category (Lifestyle or Reference), age rating questionnaire, privacy label «Data Not
  Collected», content-rights answer (the Quran text and fonts are KFGQPC's, used under their licence; the adhkar sources are
  in `content/REVIEW.md`; the adhan recording as `audio/README.md` records it), price Free,
  availability, privacy and support URLs, screenshots from slice 2, copy from `store/ar/`.
- External TestFlight group drawn from PWA users. Apple reviews the first external build. One tester completes S4
  (`NATIVE_APP_PLAN.md` §1.4).
- Submit for review. Release manually, so the PWA install banner (`NATIVE_APP_PLAN.md` §3.4) and the first release
  note go out together.

### 6. iPhone Duo

Apple's rules (developer.apple.com/iphone-duo/prepare, and the App Store Connect screenshot specifications):

| SDK | On the Duo |
| --- | --- |
| iOS 26 or earlier | The app runs at its usual size in the centre of the inner display, with empty space around it. On the closed outer display it sits left of the status bar and camera. |
| iOS 27 | The app resizes to fill most of the inner display. |
| iOS 27.1 or later (today) | The app fills the display, and tab bars and toolbars become vertical below the status bar. Duo screenshots are required from April 2027: outer 1398 × 2034, inner 2007 × 2853, as two separate sets. |

Apple usually raises the minimum SDK for submissions each April, so expect this slice to become mandatory around
April 2027.
- The workflow builds with Xcode 27.1. Run the UI tests and `ScreenshotUITests` on the iPhone Duo simulator for both
  displays.
- Check the layout risks Apple lists: `UIScreen.main.bounds`, `userInterfaceIdiom`, treating `horizontalSizeClass ==
  .regular` as iPad, and orientation reads. None appear in the app's Swift today. Recheck after the reference-app
  slices.
- **The five-tab bar (reference-app slice C) becomes vertical on the 27.1 SDK.** Design and test it for that before
  it ships.
- Decide whether the portrait lock stays on the nearly square inner display.
- Upload both Duo screenshot sets to get the "made for iPhone Duo" badge.

## Moving users from Feather

The store app has a new bundle ID, so it cannot read the Feather install's data. The path is the existing one:
«تصدير نسخة احتياطية» in the Feather build, then import in the store build. Backup format 2 carries every table the
user writes, including what the reference-app slices add (the Ramadan settings, saved cities). Slice 4 tests it with
real data. The release note says so in one sentence.

## Alongside the reference-app slices

- D4 submits `main` at release time. Whether 1.0 waits for the restyle (B) and the tab bar (C) is part of D4: a
  half-landed navigation change should not ship.
- An entitlement a reference-app slice needs (for example time-sensitive notifications in slice F) can be carried
  only by the team-signed store build, not by Feather's wildcard profiles. Such a slice records it.

## Suggested issues

| Issue | Slice | Blocked by |
| --- | --- | --- |
| Bundle ID setting, shared keychain group, privacy manifest, encryption key | 1 | D3 for the device family only |
| Privacy and support pages | 1 | the contact address (placeholder until chosen) |
| Store screenshot set and store copy | 2 | slice 1, D2 for the copy |
| Dormant App Store upload job | 3 | slice 1 |
| Account, App Store Connect record, internal TestFlight | 4 | D1, D2, D5 (#2, #3, #13) |
| Listing, external TestFlight, submission | 5 | slice 4 |
| iPhone Duo: layouts, Duo screenshots | 6 | — (Xcode 27.1 is on the runner; reference-app slice C has merged) |

## Sources

- https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
- https://developer.apple.com/iphone-duo/prepare/
- `NATIVE_APP_PLAN.md` §8.1–8.6, `MOBILE_APP_PLAN.md` §20
