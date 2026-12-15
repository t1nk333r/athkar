# Research: the next widgets: Home Screen, interactive, controls and Live Activities (iOS 17–27)

Ticket: none (asked by the owner 2026-12-15). Plan: `MOBILE_APP_PLAN.md` §14, "1.1 widgets". Branch `research/widgets`.
All sources were read **2026-12-15** unless a line says otherwise.
- **Apple documentation:** read through the JSON behind `developer.apple.com/documentation` (`/tutorials/data/<path>.json`).
- **Apple's other pages:** the WWDC26 sessions 277 (widgets), 223 (Live Activities) and 345 (App Intents) as transcripts, and the
  iOS 27, 27.2 and 27.3 release notes. Also the App Review Guidelines (updated 2026-10-16) and the HIG pages.
- **Feather:** the source at `claration/feather@dcd33d8` (2026-12-12) and the zsign package it pins.
- **App Store pages:** listings, version histories and review pages.
- **Delegated readers:** two gathered the sources. Reddit and some Developer Forums pages refused automated access; those lines say so.
- **Marking:** claims that no primary source states are marked `[INFERENCE]`. §9 lists what is still unknown.

## 0. Answer in brief

| Question | Answer | Basis |
| --- | --- | --- |
| What can the widget extension reach today? | One keychain item: 30 days of adhan and iqama times plus the time zone. No App Group, no database, no location. | §1 |
| Can we add an App Group? | Not without breaking the Feather build. Feather signs every extension with the profile's entitlements. A wildcard profile cannot carry an App Group, and Feather does not rewrite group IDs. Keep the keychain. | §3 |
| Home Screen widgets? | Yes, from the same snapshot, extended. They need `containerBackground(for: .widget)` and the accented mode (tinted and clear Home Screens, Liquid Glass). iOS 27 adds `systemExtraLargePortrait`. | §2.1, §2.2 |
| Interactive widget (tasbih)? | Possible without an App Group. The intent runs in the extension and writes a small keychain item, and the app merges it into SQLite on its next launch. On iOS 27 it can run in the app instead (`allowedExecutionTargets = .main`). Each tap costs an intent run plus a timeline reload, so fast counting feels slow `[INFERENCE]`. | §2.4 |
| Controls (Control Center, Lock Screen, Action button)? | Yes, on iOS 18+. An `OpenIntent` in both targets opens a route. `OpenURLIntent` does not work for us: it needs universal links, which a wildcard App ID cannot have. | §2.5 |
| Prayer countdown Live Activity without a server? | iOS 26+: scheduled ahead (`request(…start:)`) while the app is open, with an `AlertConfiguration`. iOS 17–25: only from the foreground or from a widget/control tap (`LiveActivityIntent`). It needs no entitlement, so it works in the Feather build. | §2.6, §3 |
| What do comparable apps have? | Table stakes: next-prayer Home and Lock Screen widgets, Hijri date, Watch. Common: next-prayer or Ramadan Live Activity. Rare but liked: interactive tasbih/tracker widgets, iqama-aware countdowns, Control Center controls. 4 of 14 adhkar apps have no widgets, and reviewers ask for them. | §4 |
| Most common complaint? | Blank or frozen widgets, countdowns stuck at Isha or Fajr, and times that lag after travel. This app's widget would also keep the old city's times after travel. | §1, §4 |
| Recommendation | Slice 1: Home small and medium, plus an adhkar Lock Screen widget, from snapshot v2. Slice 2: controls. Slice 3: a prayer countdown Live Activity on iOS 26+, opt-in, timed for Ramadan (expected about 2027-02-08). The interactive tasbih and the travel fix wait for the owner's decisions. | §7, §8 |

## 1. What the app has today

- **The widget.** One `StaticConfiguration` widget, `prayer` (`ios/AthkarWidget/PrayerWidget.swift`). It supports `accessoryRectangular`,
  `accessoryInline` and `accessoryCircular`: the Lock Screen and, on iPhone, StandBy's Lock Screen views. It shows the prayer whose
  adhan sounded in the last 30 minutes, then the next one. It counts down to the next adhan, or to the iqama until the iqama is due,
  using `Text(timerInterval:)` and `ProgressView(timerInterval:)`. That needs no reloads. Tapping it opens `athkar://prayers`
  (`spec/routes.md`, "Widget").
- **Its data.** `PrayerWidgetSnapshot` (`AthkarCore/PrayerTimes/PrayerWidget.swift`, format 1) holds the five adhan and iqama times and
  sunrise for **30 days** (`days = 30`), plus the time-zone name. "It holds no location, history or settings, so the widget needs neither
  the database nor the calculation." The app writes it to one keychain item (`PrayerWidgetStore`, readable after first unlock,
  this device only) and calls `WidgetCenter.shared.reloadAllTimelines()`.
- **No App Group.** The App Store build shares a team-prefixed keychain group (`AthkarKeychainGroup`). The Feather build uses the default
  group, which works because Feather gives the app and the extension identical entitlements (§3). The app's data lives in
  GRDB SQLite under the app's own Application Support, which the extension cannot reach.
- **App Intents.** The app declares none yet (no `import AppIntents` under `ios/`).
- **Arabic.** The widget forces `layoutDirection = .rightToLeft` and `locale = ar-EG`, and has its own Arabic copy of the prayer names.
- **Plan drift.** §14 asks for a medium widget with "today's five prayer states and both adhkar states". The app no longer records
  prayers (`spec/routes.md`, "Reminders"), so the prayer half becomes the day's times. The adhkar half still applies.
- **Travel `[INFERENCE from the snapshot's contract]`.** The snapshot is fixed to the city and zone the app computed. After travel, the
  widget keeps showing the old city's times, in the old zone, until the app is opened. This is the competitors' most common
  complaint (§4).

## 2. Platform, iOS 17–27

### 2.1 Families and surfaces on iPhone

| Family | iOS | Where |
| --- | --- | --- |
| `systemSmall`, `systemMedium`, `systemLarge` | 14 | Home Screen, Today View. `systemSmall` also appears in StandBy (17) and CarPlay (26). |
| `accessoryCircular`, `accessoryRectangular`, `accessoryInline` | 16 | Lock Screen. Only circular and rectangular can be interactive. |
| `systemExtraLargePortrait` | **27.0** | Home Screen. Press reports describe it as 4×6, a whole page. |

- **Conflicting sources on `systemExtraLargePortrait`.**
  - [Its API page](https://developer.apple.com/documentation/widgetkit/widgetfamily/systemextralargeportrait) says it "can appear on
    the Home Screen on iOS".
  - WWDC26 session 277 says "New in macOS, iOS, and iPadOS 27, the system extra large portrait family is now available."
  - The [HIG Widgets table](https://developer.apple.com/design/human-interface-guidelines/widgets) (changed 2026-10-13) still says "Not
    supported" for iPhone.

  Treat the API page as right, but check on a device before relying on it.
- **StandBy (iOS 17).** It shows `systemSmall` scaled up, with the background removed. It renders vibrant with a red tint in Night Mode,
  and "the system refreshes your widget's display at a system-defined rate that doesn't count against its budget."
- **Other iOS 27 changes.** WWDC26 has one widget session (277) and one Live Activities session (223). The iOS 27 release notes' WidgetKit
  section has one fix only (`@UnionValue` in `WidgetConfigurationIntent`). The reader found no other new families or behavior.

### 2.2 Rendering modes, Liquid Glass, tinted and clear Home Screens

- **Rendering modes** ([optimizing for accented mode and Liquid Glass](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass)):
  - `.fullColor` on the Home Screen, StandBy and CarPlay.
  - `.accented` on the tinted and clear Home Screens.
  - `.vibrant` on the Lock Screen and in StandBy Night Mode.
- **What the accented mode does.** It tints primary and accented content white, tints opaque images a single white, and "Removes the
  background and replaces it with a themed glass or tinted color effect".
- **What a Home Screen widget must do:**
  - Put its background inside `containerBackground(for: .widget)` (iOS 17). Otherwise Xcode overlays a warning, and StandBy cannot
    remove the background.
  - Branch on `widgetRenderingMode`.
  - Mark the elements that carry meaning with `widgetAccentable()`.
  - Set `widgetAccentedRenderingMode(_:)` (iOS 18) on images. Apple: "Reserve the `fullColor` rendering mode for images that represent
    media content."
- **What it means here `[INFERENCE]`.** The restyle's navy surfaces and red accent (#83) disappear in tinted and clear mode. A design
  that tells the current prayer apart only by color loses that cue. Use weight, a marker or `widgetAccentable` instead.

### 2.3 Configurable widgets

- **APIs.** `AppIntentConfiguration`, `WidgetConfigurationIntent` and `AppIntentTimelineProvider` (all iOS 17). Use `AppEnum` for fixed
  options and `EntityQuery` for dynamic ones. A non-optional parameter needs a default.
- **Data.** A query that runs in the extension sees only the keychain. On iOS 27, `EntityQuery.allowedExecutionTargets = .main` lets the
  app answer it.
- **Here.** One plausible option is a fixed choice, for example «الصباح والمساء» versus «النوم» for an adhkar widget. That needs no data.

### 2.4 Interactive widgets

`Button(_:intent:)` and `Toggle(_:isOn:intent:)` are iOS 17. "On a locked device, buttons and toggles are inactive and the system doesn't
perform actions unless a person authenticates and unlocks their device."
([adding interactivity](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities))

**Which process runs `perform()`.** "By default, the system runs the app intent in the same process as the widget extension. However, if
the app intent's openAppWhenRun property is true, or if the intent conforms to AudioPlaybackIntent, ForegroundContinuableIntent,
LiveActivityIntent, or PushToTalkTransmissionIntent, the system performs the app intent in the app's process."

| Way to run in the app | iOS | Fit here |
| --- | --- | --- |
| `LiveActivityIntent` | 17.0 | Launches the app in the background without opening it. Its stated purpose is Live Activities. Using it for an unrelated button risks guideline 2.5.1, "use APIs and frameworks for their intended purposes" `[INFERENCE]`. |
| `openAppWhenRun`, `ForegroundContinuableIntent` | 16, deprecated in 26 | These open the app, which defeats the point of a widget button. |
| `supportedModes` (`.background`, `.foreground(…)`) | 26.0 | The docs do not say whether `.background` alone moves a widget intent into the app. |
| **`allowedExecutionTargets = .main`** | **27.0** | "The system performs the intent or query in the main app process." WWDC26 345 gives exactly this case: "having two processes write to the same data store can cause conflicts… the intent needs to run in the main app." |

- **Without an App Group, an interactive widget has two designs:**
  - **A, any iOS 17+.** The intent runs in the extension and writes a small keychain item of its own, for example today's tasbih counts.
    The timeline provider reads it back, and the app merges it into SQLite at launch.
    - Give each writer its own item, so the app's snapshot write and the widget's tap write never overwrite each other `[INFERENCE]`.
  - **B, iOS 27.** With `.main`, the app process writes SQLite, rewrites the snapshot and reloads.
  - A floor of 17 means shipping A, or shipping B with A as the fallback.
- **After a tap.** "Interactions with a toggle or button always guarantee a timeline reload", and those reloads do not count against
  the budget. `invalidatableContent()` dims the stale view until the reload. Animations are capped at 2 s.
- **For tasbih `[INFERENCE]`.** Every tap is an intent run plus a timeline reload, so a widget counter suits a few dozen deliberate taps,
  not fast counting. Competitors ship it anyway (§4).

### 2.5 Controls (iOS 18)

- **APIs.** `ControlWidget`, `StaticControlConfiguration`/`AppIntentControlConfiguration`, `ControlWidgetButton`, and
  `ControlWidgetToggle` (with a `SetValueIntent`). They appear in Control Center, on the Lock Screen and on the Action button. The reader
  found no new control APIs for iOS in 26 or 27.
- **Opening a route.** Use an intent that conforms to `OpenIntent`. "The system requires the Target Membership of the app intent to be set
  to both the app and the widget extension to open the app." For routing inside the app, iOS 26 adds `TargetContentProvidingIntent` and
  `onAppIntentExecution(_:perform:)`.
- **Not `OpenURLIntent`.** It "uses your app's existing universal link support", and Apple DTS calls universal links "the supported
  mechanism to open your app from an App Intent". Universal links need Associated Domains, and "Wildcard App IDs are for use with code
  signing all apps that do not enable app-specific capabilities" ([QA1713](https://developer.apple.com/library/archive/qa/qa1713/_index.html)).
  `spec/routes.md` already defers them.
- **Data.** A control's value is read in the extension, so a toggle would read the keychain. A button that opens a route needs no data.
- **Here.** Four buttons mirror the quick actions: «أذكار الصباح», «أذكار المساء», «رقية القرين» and «أوقات الصلاة».

### 2.6 Live Activities (ActivityKit)

- **Versions:**
  - ActivityKit: 16.1. `staleDate`: 16.2. `LiveActivityIntent`: 17.0. Push-to-start: 17.2.
  - **Scheduled start: 26.0** ([`request(attributes:content:pushType:style:alertConfiguration:start:)`](https://developer.apple.com/documentation/activitykit/activity/request(attributes:content:pushtype:style:alertconfiguration:start:))).
  - iOS 27: the compact and minimal Dynamic Island views also show in landscape. Handle the reduced width with
    `isDynamicIslandLimitedInWidth`.
- **Surfaces.** Lock Screen, Dynamic Island, StandBy (the Lock Screen view at 200%), the Apple Watch Smart Stack, CarPlay and the Mac menu
  bar. Requirements: the `NSSupportsLiveActivities` Info.plist key and a widget extension.
- **Limits** ([displaying live data](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)):
  - "A Live Activity can be active for up to eight hours… remains on the Lock Screen… for up to four additional hours… a maximum of
    12 hours."
  - Static plus dynamic data: 4 KB.
  - "Each Live Activity runs in its own sandbox… can't access the network or receive location updates." All its data comes through the
    attributes and the content state, so it needs no shared storage.
- **Starting it:**
  - "In general, your app needs to be in the foreground to start a Live Activity", unless it uses a `LiveActivityIntent`.
  - Scheduled start (26): "The system starts the Live Activity at the specified date, even if the app is in the background. Note that
    you must provide an AlertConfiguration." The request is made while the app is in the foreground.
  - Push-to-start needs a server and an explicit App ID (§3).
- **Updates.** A countdown needs none, because `Text(timerInterval:)` ticks by itself. `staleDate` can flip the view at the adhan
  `[INFERENCE]`. There is no API to schedule an end: the app ends it, or it hits the 8-hour cap.
- **HIG** ([Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities)):
  - "Offer Live Activities for tasks and events that have a defined beginning and end."
  - "make it easy for people to turn them off in your app".
  - "Always end a Live Activity immediately when the task or event ends… In most cases, 15 to 30 minutes is adequate."
  - "don't use push notifications alongside Live Activities for the same updates".
- **Here `[INFERENCE]`:**
  - A countdown to the next adhan has a defined start and end, so it fits the HIG.
  - It overlaps the adhan notification, which also fires at the adhan, so the HIG's "same updates" rule argues for an opt-in setting,
    not a default.
  - AlarmKit's countdown presentation is also a Live Activity in this extension (`research/fajr-alarm.md` §1.4, #116). The two should
    share the same `ActivityConfiguration` work.

### 2.7 Refresh, relevance and travel

- **Budget** ([keeping a widget up to date](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)):
  - "For a widget the user frequently views, a daily budget typically includes from 40 to 70 refreshes."
  - Not counted against it: the app in the foreground, intent runs, locale changes.
  - Entries should be "at least about 5 minutes apart".
  - WWDC26 277 warns that reloads while the app is in the foreground may be throttled, and suggests a final reload when the app goes to
    the background.
- **Smart Stack.** On iPhone it uses `TimelineEntryRelevance(score:duration:)`. The newer `relevance()` and `RelevanceConfiguration` APIs
  are watchOS-only. Example `[INFERENCE]`: raise the adhkar widget's score in the morning and evening periods.
- **Push updates.** `WidgetPushHandler` (26) needs a server and the Push capability, so it is out (§3).
- **Memory.** About 30 MB, from crash logs, not documented.
- **Travel.**
  - The system "may" refresh after a "significant time change".
  - Widgets that use location get a reload "after a significant location change". That needs `NSWidgetWantsLocation` and the person's
    approval ([location in widgets](https://developer.apple.com/documentation/widgetkit/accessing-location-information-in-widgets)).
  - The extension already links AthkarCore, which holds the calculation (`AdhanPrayerTimes`). It could compute the times for its own
    location if the snapshot carried the settings (method, Asr school, high-latitude rule, adjustments, iqama delays) instead of the
    times `[INFERENCE]`. §14 says "widget data excludes … precise location". The widget would read its location, not store it, but
    this is the owner's decision (§8).

### 2.8 Arabic and right-to-left

- **Digits.** In a Live Activity under the ar_SA device locale, `Text(timerInterval:)` "shows ١:٠٤ with Arabic-Indic digits" (iOS 26.3
  simulator, [expo/expo#52176](https://github.com/expo/expo/pull/52176)). Unknown: whether the widget's own `.environment(\.locale,
  ar-EG)` changes timer digits when the device language is English.
  - **Check now:** the shipped Lock Screen widget does exactly this, so an iPhone set to English shows the answer.
- **Language.** Widget extensions reportedly use the device language, not the per-app language (a regression in iOS 17 per Apple DTS,
  [thread 719808](https://developer.apple.com/forums/thread/719808)). Setting `.environment(\.locale, …)` did not help localized
  strings. This app hard-codes its Arabic strings, so it is not affected.
- **Digit order.** A blog report says a compact Dynamic Island timer showed "5:23" as "32:5" under right-to-left on iOS 26. The fix was
  `.environment(\.layoutDirection, .leftToRight)` on the numeric `Text` only. That matters for a Live Activity.
- **Width.** A timer `Text` "becomes horizontally flexible and expands to fill the available width". With `.fixedSize` it gets a NaN
  width and disappears (iOS 26.3–27.0, same PR).

## 3. The Feather build constrains every option

What follows is from reading the code at `claration/feather@dcd33d8`, with zsign at `khcrysalis/Zsign-Package@c4ba9da`.

- **The default path.**
  - Feather passes zsign **one** profile.
  - With no entitlements file, zsign uses the profile's `Entitlements` verbatim (`src/openssl.cpp:602-608`).
  - It signs every executable, the `.appex` folders included, with that same blob (`src/archo.cpp:342-343`, `src/bundle.cpp:297-317`).
  - The IPA's own entitlements, `application-groups` and `keychain-access-groups` included, are replaced.
  - The widget gets exactly the app's entitlements, including its `application-identifier`. That is why the default keychain group is
    shared, as `PrayerWidgetStore` expects.
- **"Merge Entitlements"** (PR #723, merged 2026-09-26, shipped in v2.10.1 on 2026-12-09):
  - It starts from the profile and copies only `keychain-access-groups` from the binary, re-prefixed with the Team ID.
  - It writes one plist that is again used for every extension. Its comment: "this will not consider app extensions".
  - A reviewer's report that four extensions all got the app's `application-identifier` went unanswered.
  - `PrayerWidgetStore`'s doc comment cites #723 as the reason it expects identical entitlements. That behavior is in fact zsign's
    default, whether or not the merge option is on.
- **App Groups.**
  - No code in Feather or zsign mentions `application-groups`, and there is no rewrite option. AltStore and SideStore register a
    suffixed group through Apple's API, and Feather has no Apple account session.
  - Apple DTS: App Groups are "controlled by the `com.apple.security.application-groups` entitlement and that must be allowlisted by a
    non-wildcard profile" ([thread 679134](https://developer.apple.com/forums/thread/679134)).
  - Under a wildcard profile, `containerURL(forSecurityApplicationGroupIdentifier:)` returns `nil`. Under an explicit profile, the group
    is the re-signer's and never the compiled-in ID `[INFERENCE]`.
- **Push.** "Only explicit app IDs can be used; wildcard and duplicate app IDs are not eligible for APNS". Feather's own wiki says to
  make the App ID explicit for push.
- **Live Activities.** Apple lists no capability for local ones, only the Info.plist key and a widget extension, so they should work
  under a wildcard profile `[INFERENCE]`. Push-started or push-updated ones are out.
- **Consequence.** Every widget, control and Live Activity here should run on keychain items, and data passed into the activity, only.
  An App Group would split the code by channel and leave the Feather build's widgets blank.

## 4. Comparable apps

Fourteen apps were chosen by rating count from the iTunes Search API on 2026-12-15. The storefronts were US, SA, AE, FR and GB, with
English and Arabic prayer and adhkar terms. Ratings are US unless marked.

| App | Home S/M/L | Lock | Live Activity | Control | Interactive | Dhikr/ayah | Hijri | Paywall |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Muslim Pro (602k) | 13 kinds | Y | N | N | Tasbih tap, prayer check | Y | ? | Times locked for free users |
| Athan, IslamicFinder (52k) | Times, Ramadan | ? | N | N | N | N | N | Free |
| Pillars (5.8k) | S/M | Y | Ramadan; tracker (Premium) | N | ? | ? | Y | Most sizes Premium |
| Sajda (4.7k) | Y | Verse, "prayer day as one track" | Ramadan; **morning/evening adhkar progress** | N | ? | Y | Y | Mixed |
| MAWAQIT (240k FR) | Resizable | Y | **Prayer with iqama** | N | Shortcuts | Hourly verse | Y | Free |
| Salaat First (~1k FR) | Y | Y | N | N | N | N | ? | Free |
| Athan Pro (82k) | S/M/L | Y | Day track or next-prayer timer | **Y** | N | ? | ? | Premium at launch |
| Muslim App (91k) | Y | Y | Ramadan | N | ? | Y | ? | ? |
| AlMosaly (579k SA) | Y | Next prayer | Likely `[INFERENCE]` | N | ? | ? | ? | Subscription |
| Athkar أذكار, Fares (408k SA) | S/M/L+ | At each prayer **and iqama** | Y | N | **Counter, tracker, streaks** | Dua of the day | Y | Core free, designer Pro |
| Azkar اذكار, Oqbah (77k SA) | Y | Y | Y, Dynamic Island (2022) | N | Trackers | Y | Y | Free |
| Moatheni مؤذني (74k SA) | Y | Moon phase | Y, Dynamic Island | **Y** | ? | Y | Y | Premium |
| برنامج الاذان (75k SA) | N | N | N | N | N | N | N | — |
| 4 adhkar apps (اذكار المسلم, ذكر, Hisn, Athkari) | N | N | N | N | N | Silent notifications | N | — |

- **Table stakes.** A next-prayer Home and Lock Screen widget with the day's times, the Hijri date and a Watch complication. A next-prayer
  or Ramadan Live Activity is now common: 8 of 14 apps have one.
- **Rare but well liked:**
  - interactive tasbih and tracker widgets (Athkar, Azkar, Muslim Pro Premium);
  - iqama-aware countdowns (MAWAQIT, Athkar). This app already counts down to the iqama;
  - Sajda's adhkar-progress Live Activity, the only one found;
  - Control Center controls (Athan Pro, Moatheni);
  - free widgets, which get the warmest reviews.
- **Complaints.** These are quotes from App Store review pages; the pages rotate, so §4's sources may no longer show them.
  - Blank or black widgets after an update: "widgets stopped showing any info just a black empty box" (Athkar).
  - Frozen countdowns: "shows fajr is in 256 hours" (Moatheni); "stuck at isya time" (Sajda); "freeze … and show '0 minutes'" (MAWAQIT).
  - Widget and app disagreeing: Fajr "05:12 while the app has 05:06" (Pillars).
  - Travel: "You have to physically open the app… for prayer times to update" (Athan Pro). Pillars' FAQ: "Your Pillars widget can lag
    behind the app after your location changes".
  - Battery: "Some of the widgets are refreshing every second" (MAWAQIT).
  - Paywalls on widgets that used to be free (Muslim Pro, Pillars, Athan Pro).
  - No complaint about a mistimed or unwanted Live Activity turned up in the samples.
- **Widgets are not required for popularity.** The most-rated Arabic adhan app here has none. But reviewers of adhkar apps without
  widgets ask for them: "I just need them to put a widget for this app" (Athkari).

## 5. Guidelines

- **2.5.16:** "Widgets, extensions, and notifications should be related to the content and functionality of your app."
- **4.4:** extensions "should include some functionality… and the extensions may not include marketing, advertising, or in-app
  purchases."
- **4.5.3:** "Do not use Apple Services to spam… including … Live Activities".
- **2.5.1:** "use APIs and frameworks for their intended purposes" (§2.4, `LiveActivityIntent`).
- **HIG Widgets:**
  - "Use system functionality to refresh dates and times in your widget."
  - "Widgets don't show real-time information… consider offering Live Activities."
  - Lock Screen: "don't treat it as an additional way for people to launch into your app".
  - Interactivity: "Offer simple, relevant functionality and reserve complexity for your app."
- **Privacy.** Nothing here is sensitive in the HIG's sense `[INFERENCE]`. Adhkar progress is personal but harmless, and the HIG asks
  only that sensitive content be hidden on a locked device.

## 6. Data each candidate needs

| Candidate | Data | In today's snapshot? |
| --- | --- | --- |
| Next prayer, Home small | Times, iqama, zone | Yes |
| Day's times, Home medium | Same | Yes |
| Hijri date line | The Hijri date with the owner's offset (`hijriOffset`, ±2) per day | **No**: add it, or add the offset and compute in the extension (`HijriMonth`) |
| Morning and evening adhkar state | Today's done or partial state per period, and when each period starts and ends | **No**: add it. The app rewrites it whenever a deck changes |
| Adhkar progress ring (Lock circular) | Counted or total for the current period | **No**: as above |
| Controls (open a route) | None | — |
| Live Activity countdown | Passed in as attributes and content state | — (no shared data) |
| Interactive tasbih | Today's counts per phrase, written by the extension | **No**: a second item, owned by the extension |
| Times after travel | The settings, the extension's own location | **No**: decision D3 |

A snapshot v2 would carry these. The app and the widget always update together, but after an update the new widget finds the old app's
item until the app is next opened. Today `decoded(from:)` reads any other format as "no snapshot", which would blank the widget in that
gap. So v2 should either decode format 1 as well, or add optional fields under format 1, which `JSONDecoder` ignores when absent
`[INFERENCE]`.

## 7. Recommendation and slices

1. **Home small and medium, and an adhkar Lock Screen widget (snapshot v2).** Estimate M.
   - Small: the next prayer and its countdown, the Lock Screen widget's logic at a larger size.
   - Medium: the day's six times with the current or next prayer marked, the Hijri date, and «الصباح ✓ / المساء ○».
   - A Lock Screen `accessoryCircular` ring for the current adhkar period, which opens that deck.
   - All of them: `containerBackground`, the accented mode, `widgetAccentable`, and relevance scores in the adhkar periods.
   - Tests: the snapshot's timeline and state in AthkarCore (portable and models lanes). The views need the Mac build and a device for
     tinted and clear mode.
2. **Controls (iOS 18+).** Estimate S.
   - Four `OpenIntent` buttons for the four routes, compiled into both targets. This adds the app's first App Intents.
   - Gate them with `@available(iOS 18, *)` inside the widget bundle.
   - Few competitors have them; two of fourteen.
3. **Prayer countdown Live Activity, iOS 26+, opt-in.** Estimate M.
   - Scheduled by the reminder planner a set time before each adhan (or only Maghrib in Ramadan, as an iftar countdown). Ended after the
     iqama or 30 minutes.
   - Off by default, with a setting.
   - Share the `ActivityConfiguration` work with #116's AlarmKit countdown.
   - Ramadan 1448 is expected to begin about **2027-02-08** (an astronomical estimate, not a ruling). The iftar countdown is most useful
     then, so this slice has a natural deadline.
4. **Later, after decisions:**
   - the interactive tasbih widget (D1);
   - widgets that recompute after travel (D3);
   - `systemExtraLargePortrait`, once the HIG and devices agree.

Each slice keeps the Feather build working (§3) and needs no server.

## 8. Decisions for the owner

1. **D1. Interactive tasbih widget.** It is possible without an App Group (§2.4, design A), but every tap reloads the timeline.
   Competitors have one. It writes progress outside the database, and the app must merge it at launch. Build it, or leave counting
   in the app?
2. **D2. The Live Activity's scope.** Which prayers (all, or chosen ones), how long before the adhan, and whether the Ramadan iftar
   countdown comes first.
3. **D3. Travel.** Either keep "open the app to update the times", the current behavior and the competitors' top complaint. Or let the
   widget ask for its own location and compute the times. That needs `NSWidgetWantsLocation`, a location prompt for widgets, and the
   calculation settings in the snapshot. §14 rules out precise location in widget data.
4. **D4. Widgets are free.** The app has no purchases (donations are parked). This is noted, because paywalled widgets draw the angriest
   reviews.

## 9. Not established

- Whether `systemExtraLargePortrait` really appears on iPhone (the HIG and the API page disagree), and its size on each device.
- Whether a forced `locale` changes the digits of `Text(timerInterval:)` in a widget. The shipped Lock Screen widget answers this on an
  English-language iPhone.
- Whether `ProgressView(timerInterval:)` mirrors under right-to-left.
- Whether `supportedModes = .background` alone runs a widget intent in the app on iOS 26.
- How a scheduled Live Activity's required `AlertConfiguration` presents (sound, banner), whether it can be silent, and whether its
  8-hour clock starts at the scheduled time.
- The maximum number of concurrent or scheduled Live Activities.
- Whether WidgetKit reloads on a time-zone change specifically.
- Whether iOS loads a widget extension whose signature carries the main app's `application-identifier` (Feather's default). The shipped
  widget working on the owner's phone suggests it does `[INFERENCE]`.
- Whether a wildcard App ID can have Time Sensitive Notifications (also open in `research/fajr-alarm.md`).
- Competitor details: StandBy support (none advertises it), AlMosaly's and Moatheni's widget sizes, which Sajda widgets are paid.
  Reddit refused automated access, so its threads were not read.

## Sources

- **Apple:**
  - The WidgetKit pages linked above, plus [WidgetFamily](https://developer.apple.com/documentation/widgetkit/widgetfamily),
    [preparing widgets for additional contexts](https://developer.apple.com/documentation/widgetkit/preparing-widgets-for-additional-contexts-and-appearances),
    [creating controls](https://developer.apple.com/documentation/widgetkit/creating-controls-to-perform-actions-across-the-system),
    [Smart Stack suggestions](https://developer.apple.com/documentation/widgetkit/widget-suggestions-in-smart-stacks) and
    [WidgetKit push](https://developer.apple.com/documentation/widgetkit/updating-widgets-with-widgetkit-push-notifications).
  - App Intents: [IntentExecutionTargets](https://developer.apple.com/documentation/appintents/intentexecutiontargets),
    [supportedModes](https://developer.apple.com/documentation/appintents/appintent/supportedmodes),
    [LiveActivityIntent](https://developer.apple.com/documentation/appintents/liveactivityintent) and
    [OpenIntent](https://developer.apple.com/documentation/appintents/openintent).
  - WWDC26 [277](https://developer.apple.com/videos/play/wwdc2026/277/), [223](https://developer.apple.com/videos/play/wwdc2026/223/)
    and [345](https://developer.apple.com/videos/play/wwdc2026/345/).
  - [iOS 27 release notes](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes) and
    [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).
  - HIG [Widgets](https://developer.apple.com/design/human-interface-guidelines/widgets),
    [Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities) and
    [Controls](https://developer.apple.com/design/human-interface-guidelines/controls).
  - [Sharing keychain items](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps)
    and [App Groups entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups).
- **Feather and zsign:**
  - [claration/feather@dcd33d8](https://github.com/claration/feather/tree/dcd33d8483120d6c59cf20add4993e9920c39226): `ZsignHandler.swift`
    and `SigningHandler.swift`.
  - [PR #723](https://github.com/claration/feather/pull/723), [issue #676](https://github.com/claration/feather/issues/676) and the
    [v2.10.1 release](https://github.com/claration/feather/releases/tag/v2.10.1).
  - [Zsign-Package@c4ba9da](https://github.com/khcrysalis/Zsign-Package/tree/c4ba9da4283031c07efa03bce42c4b8602d22e73).
- **Competitors:** App Store listings and version histories (`apps.apple.com/<cc>/app/id<ID>?see-all=version-history`) and review pages
  (`?see-all=reviews`) for the ids below. Also the developers' pages:
  [Muslim Pro widgets](https://support.muslimpro.com/hc/en-us/articles/32272726823961-Homescreen-Updated-Widget-iOS),
  [Pillars widget](https://thepillarsapp.com/prayer-times-widget), [Pillars FAQ](https://thepillarsapp.com/faqs) and
  [athkarapp.com](https://athkarapp.com).
  - Muslim Pro 388389451, Athan 505858403, Pillars 1559086853, Sajda 517254891, MAWAQIT 1460522683, Salaat First 1181948844,
    Athan Pro 743843090, Muslim App 1137963102, AlMosaly 438091943, Athkar 374050672, Azkar 1454509502, Moatheni 688053463,
    برنامج الاذان 1227286852, اذكار المسلم 1004470625, ذكر 1245078639, Hisn 1434346841, Athkari 1109857175.
