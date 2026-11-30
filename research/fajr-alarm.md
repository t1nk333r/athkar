# Research: a Fajr alarm through silent mode — AlarmKit (iOS 26), the iOS 17–25 fallback, App Review

Ticket: [#90](https://github.com/t1nk333r/athkar/issues/90) («Research a Fajr alarm through silent mode»), slice F of `plans/reference-app-adoption.md`
(item G13). Branch `research/fajr-alarm`.
All sources read **2026-11-30** unless a line says otherwise. Apple documentation pages were read through the JSON that backs
`developer.apple.com/documentation` (`/tutorials/data/<path>.json`), the WWDC and Support pages as served HTML, the
Developer Forums threads through a delegated reader that returned verbatim quotes (the pages are a JavaScript shell to a plain
`curl`). Claims that no primary source states are marked `[INFERENCE]`. What nobody documents is listed in §6.

## 0. Answer in brief

| Question | Answer | Basis |
| --- | --- | --- |
| Rings through Silent mode and Focus? | **AlarmKit (iOS 26+): yes, both.** Time-sensitive notification: breaks through Focus, **does not** override the Ring/Silent switch. Critical alert: overrides both, but is an Apple-granted entitlement for health and safety, and Apple staff call it unsuitable for alarm apps. | §1.1, §2.1, §2.2 |
| Entitlement a Feather-re-signed build cannot carry? | **AlarmKit: none documented** (needs `NSAlarmKitUsageDescription` and the user's consent). **Time Sensitive Notifications: yes**, a paid-programme capability that the wildcard profiles likely cannot carry. **Critical alerts: yes**, and not obtainable for this app. | §1.4, §2.1, §2.2 |
| Recurring alarm at a time that differs every day? | Not as one recurring alarm: AlarmKit's repeat is "same hour and minute, weekly". Schedule one **fixed-date** alarm per day, diffed by stable ID, like the notifications. | §1.2 |
| Count limit? | No documented number. Apple: "no set number", the device may refuse (`maximumLimitReached`). Keep the horizon small. | §1.5 |
| Recommendation | AlarmKit on iOS 26+ (store and Feather), a time-sensitive notification chain on 17–25 in the store build, a plain sound notification in the Feather build, always with the existing Fajr prayer notification as a backup. | §4 |

## 1. AlarmKit (iOS 26)

### 1.1 What it is

- Framework "to schedule prominent alarms and countdowns", introduced in **iOS 26.0, iPadOS 26.0, Mac Catalyst 26.0**
  ([AlarmKit](https://developer.apple.com/documentation/alarmkit), read 2026-11-30). It "supports one-time and repeating alarms,
  with the option for countdown durations and snooze functionality" and "handles alarm authorization".
- Breakthrough, in Apple's words: an alarm "overrides both a device's focus and silent mode, if necessary"
  ([Scheduling an alarm with AlarmKit](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)); and in
  WWDC25 session 230: "When it fires, the alert breaks through the silent mode and the current focus"
  ([Wake up to the AlarmKit API](https://developer.apple.com/videos/play/wwdc2025/230/)). Apple's DTS "AlarmKit FAQ" answers
  "Is there a focus mode that AlarmKit cannot break through?" with "No. AlarmKit alarms can break through all focus modes."
  ([forums/thread/797158](https://developer.apple.com/forums/thread/797158), Apple staff, Aug 2025, locked).
- It also shows on the Lock Screen, in StandBy and on a paired Apple Watch, and offers Dynamic Island presentations through
  Live Activities (WWDC25 230). The same session says alarms "are not a replacement for other prominent notifications, like
  critical alerts or time-sensitive notifications."
- "All alarms are expected to persist regardless of app or device state changes, once they are successfully scheduled", and
  "Hidden or passcode required apps do not work with AlarmKit. Currently, any scheduled alarms by such apps will silently fail"
  (forums/thread/797158).

### 1.2 Scheduling a one-off and a "recurring" alarm at a computed time

| API | Fact | Source (read 2026-11-30) |
| --- | --- | --- |
| `AlarmManager.shared.schedule(id:configuration:) async throws -> Alarm` | Schedules a new alarm; `id` is an `Alarm.ID` (a UUID) the app chooses and uses for the whole life cycle. | [schedule(id:configuration:)](https://developer.apple.com/documentation/alarmkit/alarmmanager/schedule(id:configuration:)), [Scheduling an alarm](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit) |
| `AlarmManager.AlarmConfiguration.alarm(schedule:attributes:stopIntent:secondaryIntent:sound:)` | The "traditional alarm" configuration; `sound` defaults to `.default`. | [alarm(schedule:…)](https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmconfiguration/alarm(schedule:attributes:stopintent:secondaryintent:sound:)) |
| `Alarm.Schedule.fixed(Date)` | "A one-shot alarm that fires at a specific time, not a time relative to the current time zone." WWDC: "absolute and does not change when device timezone changes." | [fixed(_:)](https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum/fixed(_:)), WWDC25 230 |
| `Alarm.Schedule.relative(.init(time:repeats:))` | `Relative.Time(hour:minute:)` and `Recurrence` = `.never` or `.weekly([Locale.Weekday])`. It "accounts for timezone changes". There is no daily-varying form and no seconds. | [Relative](https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum/relative), [Recurrence](https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum/relative/recurrence), [Relative.Time](https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum/relative/time-swift.struct) |
| `AlarmManager.shared.alarms` / `alarmUpdates` | The app's alarms in the system. "As soon as an alarm fires and stops it's deleted from the daemon's store"; an alarm missing from the list "fired" or was removed. | [alarms](https://developer.apple.com/documentation/alarmkit/alarmmanager/alarms), Scheduling article |
| `cancel(id:)`, `stop(id:)`, `countdown(id:)` | `cancel` deletes even a repeating alarm; `stop` on a one-shot deletes it, on a repeating one reschedules it; `countdown` "is identical to the repeat function of a timer, or the snooze function of an alarm". | [cancel](https://developer.apple.com/documentation/alarmkit/alarmmanager/cancel(id:)), [stop](https://developer.apple.com/documentation/alarmkit/alarmmanager/stop(id:)), [countdown](https://developer.apple.com/documentation/alarmkit/alarmmanager/countdown(id:)) |

Consequence for Fajr: the time moves by a minute or so every day and by the location, so the repeating `relative` form cannot hold it
`[INFERENCE from the API shape]`. The match for `ReminderPlanner` is one `.fixed` alarm per local date, as it plans one
notification per date. Two reports touch the other form: a `.relative` alarm 2 minutes ahead was scheduled for the next day
([forums/thread/797618](https://developer.apple.com/forums/thread/797618), non-staff report, Apple staff asked for a bug report), and
fixed-schedule alarms "going off exactly at midnight" ([forums/thread/815714](https://developer.apple.com/forums/thread/815714),
Feb–May 2026, not resolved, Apple DTS asked for a sysdiagnose). See §1.6.

### 1.3 Authorization and Info.plist

- Key **`NSAlarmKitUsageDescription`**: "If the key is missing or its value is an empty string, your app can't schedule alarms with
  AlarmKit" ([NSAlarmKitUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nsalarmkitusagedescription)).
  The string is shown in the system prompt.
- `AlarmManager.shared.requestAuthorization() async throws -> AuthorizationState`; `authorizationState` is `.notDetermined`,
  `.authorized` or `.denied` ([AuthorizationState](https://developer.apple.com/documentation/alarmkit/alarmmanager/authorizationstate-swift.enum)).
  "If a person using your app denies authorization, all attempts to schedule alarms fail"
  ([requestAuthorization()](https://developer.apple.com/documentation/alarmkit/alarmmanager/requestauthorization())). If the app
  never asks, AlarmKit asks "automatically … when a person adds their first alarm" (Scheduling article). People can change it in
  Settings per app; WWDC advises making a denial visible in the interface (WWDC25 230).
- This is separate from notification permission (`UNUserNotificationCenter`), which `ReminderModel` already requests.

### 1.4 Live Activity, widget extension, entitlements

- Alert only: needs `AlarmAttributes` (an `AlarmPresentation` with an `Alert`, an optional `AlarmButton`, a `tintColor`, a
  metadata type that conforms to `AlarmMetadata` and may be empty). `AlarmAttributes` is the `ActivityAttributes` type AlarmKit
  uses ([AlarmAttributes](https://developer.apple.com/documentation/alarmkit/alarmattributes),
  [AlarmMetadata](https://developer.apple.com/documentation/alarmkit/alarmmetadata)); the system provides the stop button
  ([AlarmPresentation.Alert](https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct)).
- A countdown (snooze, pre-alert) needs a Live Activity: "If your alarm supports countdown functionality, your app is required to
  implement it using a Live Activity … add your countdown Live Activity to your app's widget extension" (WWDC25 230). The sample's
  note: "AlarmKit expects a widget extension if an app supports a countdown presentation. Otherwise, the system may unexpectedly
  dismiss alarms and fail to alert" (Scheduling article). So **an alert-only alarm needs no widget code**; a snooze does.
  The app already ships `AthkarWidget` (`ios/project.yml`), so a later snooze would add an `ActivityConfiguration` there.
- Whether `NSSupportsLiveActivities` ([doc](https://developer.apple.com/documentation/bundleresources/information-property-list/nssupportsliveactivities),
  iOS 16.1+) must be set for an alert-only alarm is **not stated** in anything read; the Apple sample and WWDC list only
  `NSAlarmKitUsageDescription`. Settle it on a device (§5, slice F1).
- **Entitlements and capabilities:** none documented for AlarmKit. Apple's capability table ("Supported capabilities (iOS)",
  [help/account/reference/supported-capabilities-ios](https://developer.apple.com/help/account/reference/supported-capabilities-ios/))
  has no AlarmKit row; the Alarm docs, the sample and the WWDC session mention only the usage description. A forum poster says
  "No Critical Alerts entitlement (docs suggest AlarmKit doesn't need it)" (forums/thread/825427, non-staff, May 2026), which matches
  the documentation but is not Apple's word. `[INFERENCE: an ad hoc build re-signed with a wildcard profile can use AlarmKit; no
  source says it does or does not, so it is the first thing to prove on a device.]`
- App intents: `stopIntent` / `secondaryIntent` are `LiveActivityIntent`s; a secondary button with behavior `.custom` can open the
  app (`openAppWhenRun`) and `.countdown` is the snooze button (WWDC25 230, Scheduling article). "This is only available after
  first unlock" (Scheduling's [AlarmConfiguration](https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmconfiguration)).
- Sound: `.default`, or `AlertConfiguration.AlertSound` naming a file "in your app's main bundle or Library/Sounds folder"
  (WWDC25 230). No length limit is stated for it.

### 1.5 Count limit

- Apple (DTS, forums/thread/797158): "There is no set number as a limit, but this does not mean you can schedule a limitless number
  of alarms. Depending on device state, available resources, etc., the device may impose a limit, and restrict an app trying to
  schedule too many alarms simultaneously." "When you hit a limit … you will receive the maximumLimitReached error"
  ([AlarmError.maximumLimitReached](https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmerror/maximumlimitreached)).
- No number is published. A non-staff reply in forums/thread/787520 guesses at one ("local notifications has a limit of 64")
  and gets no Apple answer; do not read it as one.

### 1.6 Reliability reports (all non-Apple unless marked) `[matters because a missed Fajr is costly]`

- **Midnight alarms:** users of three apps report alarms firing "exactly at midnight" with fixed schedules, Feb–May 2026
  (forums/thread/815714). The thread's poster says the problem went away after assigning stable IDs and "diffing the current set of
  alarms to the desired set … and only performing the required operations" instead of cancelling and re-adding everything; a later
  poster says that did not fix theirs. Apple DTS asked for a sysdiagnose; no Apple explanation.
- **Late alarms:** "Lateness varies from ~20 seconds up to 4+ minutes" on a locked device, "intermittent" (forums/thread/825427,
  May–Jun 2026, iOS 26.x, no Apple reply); 5–45 minutes late in an iOS 26 beta (forums/thread/798619, Aug–Sep 2025).
- **Uninstall:** "alarms also keep ringing after users uninstall the app" (815714, May 2026, non-staff).
- Consequence `[INFERENCE]`: use stable IDs and a diff, keep the horizon short, never rely on AlarmKit alone for the Fajr
  (§4.3), and do not describe it to users as a guarantee.

## 2. The iOS 17–25 fallback

### 2.1 Time-sensitive notifications

- `UNNotificationInterruptionLevel.timeSensitive`, `UNMutableNotificationContent.interruptionLevel`: iOS 15.0+
  ([UNNotificationInterruptionLevel](https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel),
  [.timeSensitive](https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel/timesensitive)):
  "can break through system controls such as Notification Summary and Focus. The user can turn off the ability for time sensitive
  notification interruptions."
- **Silent mode:** the HIG table (["Managing notifications"](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)):
  Time Sensitive — overrides scheduled delivery **Yes**, breaks through Focus **Yes**, overrides Ring/Silent switch **No**.
  Critical — Yes, Yes, **Yes**. Apple Support: "When Silent mode is on, iPhone doesn't ring or play alerts or other sound effects
  (but iPhone may still vibrate)", while "Clock alarms, audio apps such as Music, and many games play sounds through the built-in
  speaker" ([Silence iPhone](https://support.apple.com/guide/iphone/silence-iphone-iph81c7fd7d1/ios)). So a time-sensitive Fajr
  notification **cannot** wake someone whose phone is on Silent. That is the case AlarmKit exists for.
- **Focus:** the Focus's own setting "Time Sensitive Notifications … allows all apps to send time-sensitive notifications
  immediately" ([Allow or silence notifications for a Focus](https://support.apple.com/guide/iphone/allow-or-silence-notifications-for-a-focus-iph21d43af5b/ios));
  WWDC21 10091: "break through system controls such as notification summary and Focus, if it has been allowed"
  ([session](https://developer.apple.com/videos/play/wwdc2021/10091/)). The first time one arrives the system explains it and lets
  the person turn it off.
- **Capability:** WWDC21 10091: "To configure Time Sensitive notifications, enable the associated capability via Xcode …
  Set the Time Sensitive interruption level on the notification request." The capability "Time Sensitive Notifications" is listed
  for **Apple Developer Program and Enterprise Program** members and **not** for a free Apple Developer account
  (capability table above). Apple documents no `com.apple.developer.usernotifications.time-sensitive` entitlement page (the
  entitlements index lists `…critical-alerts` and `…filtering` only). A capability's checkbox "is disabled if the technology requires
  an explicit App ID and you're creating a wildcard App ID" ([Register an App ID](https://developer.apple.com/help/account/identifiers/register-an-app-id/));
  whether this one requires an explicit ID is not stated `[INFERENCE: probably; `plans/app-store-release.md:206` in this repo already
  assumes it]`.
- **Without the entitlement:** no Apple text read says whether `.timeSensitive` degrades to active or is dropped. A vendor guide says
  "default to active behavior", a forum poster reports non-delivery (a different cause); neither is Apple. `UNNotificationSetting.notSupported`
  ("The setting is not available to your app") exists and `UNNotificationSettings.timeSensitiveSetting` reports the setting
  ([timeSensitiveSetting](https://developer.apple.com/documentation/usernotifications/unnotificationsettings/timesensitivesetting))
  `[INFERENCE: it reads .notSupported in a build without the entitlement; verify on a device before gating on it]`.
- **HIG fit:** "make sure the notification is about an event that's happening now or will happen within an hour" — Fajr − N with
  N ≤ 60 qualifies `[INFERENCE]`. "Never use the Time Sensitive interruption
  level to send a marketing notification."

### 2.2 Critical alerts

- `interruptionLevel = .critical`, `UNAuthorizationOptions.criticalAlert`, `UNNotificationSound.criticalSoundNamed(_:withAudioVolume:)`:
  "Critical alerts ignore the mute switch and Do Not Disturb … You can specify a custom sound and volume … require a special
  entitlement issued by Apple" ([criticalAlert](https://developer.apple.com/documentation/usernotifications/unauthorizationoptions/criticalalert),
  [entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.usernotifications.critical-alerts)).
  Local notifications can carry one: "the system attempts to play a critical sound when the sound property … contains" a critical
  sound ([criticalAlertSetting](https://developer.apple.com/documentation/usernotifications/unnotificationsettings/criticalalertsetting)).
- **Eligibility.** HIG: "Urgent information about health and safety … Critical notifications are extremely rare and typically come
  from governmental and public agencies or apps that help people manage their health or home." Apple's own engineer, on a thread
  "Alarm App": "special entitlement that is only approved for apps that require alerting the users with urgent information about
  personal health and public safety … Use of critical alerts is not suitable for alarm apps"
  ([forums/thread/698940](https://developer.apple.com/forums/thread/698940), Jan 2022). An alarm-clock developer quotes Apple's reply to two
  requests: "Unfortunately, this API is not designed for the use you've identified"
  ([forums/thread/690030](https://developer.apple.com/forums/thread/690030), Sep 2021, a user's quotation). The request form
  (`developer.apple.com/contact/request/notifications-critical-alerts-entitlement/`) needs a sign-in and was not readable.
  Another thread's accepted answer: the entitlement "won't be granted purely for demo purposes" and the audience "is significantly
  restricted" ([forums/thread/106042](https://developer.apple.com/forums/thread/106042), 2018). **A Fajr alarm is outside the stated
  scope** `[INFERENCE]`; do not apply.

### 2.3 Custom notification sounds

- [UNNotificationSound](https://developer.apple.com/documentation/usernotifications/unnotificationsound): Linear PCM, MA4
  (IMA/ADPCM), µLaw or aLaw in `aiff`, `wav` or `caf`; "Sound files must be less than 30 seconds in length. If the sound file is
  longer than 30 seconds, the system plays the default sound instead." The file is looked up in the app container's
  `/Library/Sounds`, a shared group container's, or the main bundle. If the app is not authorized for sound, "the system ignores
  this property" ([sound](https://developer.apple.com/documentation/usernotifications/unmutablenotificationcontent/sound)).
- So the longest one notification rings is under 30 s, and it is muted by the Ring/Silent switch unless critical. A longer ring is
  possible only by delivering several notifications in a row `[INFERENCE]`; each counts toward the 64 pending requests
  ([`ReminderPlanner.budget`](../ios/AthkarCore/Sources/AthkarCore/Reminders/ReminderPlanner.swift)).

### 2.4 What each can and cannot do

| | Silent switch | Focus / Do Not Disturb | Needs Apple approval / paid capability | iOS | Counts toward the 64 |
| --- | --- | --- | --- | --- | --- |
| Active notification (today) | Muted | Silenced unless the app is allowed | No | 10+ `[INFERENCE]` | Yes |
| Time-sensitive | **Muted** | Breaks through unless the person turned it off | Capability, ADP only | 15+ | Yes |
| Critical | Rings | Breaks through | Apple-granted entitlement, not for alarm apps | 12+ `[INFERENCE]` | Yes |
| AlarmKit alarm | **Rings** | **Breaks through** | None documented; user consent | 26+ | No (own store; limit undocumented) |

The row "Counts toward the 64" for AlarmKit is `[INFERENCE: AlarmKit has its own daemon store and error, so it does not share
UNUserNotificationCenter's cap]`.

## 3. App Review considerations

Guidelines read at [developer.apple.com/app-store/review/guidelines](https://developer.apple.com/app-store/review/guidelines/)
(page footer "Last Updated: October 16, 2026").

- No guideline names alarms, AlarmKit or prayer apps; nothing read restricts an alarm or prayer-time app. `[INFERENCE]`
- **2.5.4** "Multitasking apps may only use background services for their intended purposes: VoIP, audio playback, location, task
  completion, local notifications, etc." A scheduled alarm or local notification fits. A keep-alive audio session to ring through
  Silent would not, and is not proposed.
- **2.5.9** "Apps that alter or disable the functions of standard switches, such as the Volume Up/Down and Ring/Silent switches,
  or other native user interface elements or behaviors will be rejected. …" AlarmKit is Apple's own route for an alarm that rings
  on Silent and does not alter the switch `[INFERENCE]`; say so in the Notes for Review (2.3.1(a) below) so a reviewer does not
  read "rings through Silent" as 2.5.9.
- **2.5.16** "Widgets, extensions, and notifications should be related to the content and functionality of your app." A Fajr alarm
  does.
- **4.5.4** concerns push notifications ("must not be required for the app to function … not … for promotions or direct marketing");
  this app uses local notifications only, and the alarm must not become a vehicle for promotion.
- **2.3.1(a)** "All new features, functionality, and product changes must be described with specificity in the Notes for Review":
  describe the alarm, the AlarmKit permission and that it rings on Silent only on iOS 26, so a reviewer finds it.
- **2.1(a)** "tested on-device" — AlarmKit and Silent-mode behaviour are not observable in the simulator `[INFERENCE; `docs/agents/ios-linux.md` in this repo already treats device
  behaviour as separate evidence]`. The forum reports of simulator-vs-device
  differences (forums/thread/825427: "Simulators no bug at all") point the same way.
- **1.1.5** "Inflammatory religious commentary or inaccurate or misleading quotations of religious texts": keep the alert text to a
  plain title (the prayer's name, the offset), without a quoted ayah or hadith unless it comes from the reviewed content packs.
  **1.1.6** "False information and features": do not advertise the alarm as guaranteed, and show the Silent-mode limit of the
  fallback in the UI (§4.2).
- The usage string for `NSAlarmKitUsageDescription` must say why: to ring at the computed Fajr time on the person's request
  (it is shown to people; Arabic, `ar` is the development language in `ios/project.yml`).
- **Time Sensitive:** use it for the Fajr alarm only, never for the adhkar or the Ramadan reminders (HIG above); Review may ask
  why a prayer app uses an interruption level above active, and the HIG "happening now or within an hour" test answers it.
- **Critical alerts:** a request that names an alarm is likely rejected (§2.2); a rejection costs time and says nothing against the
  app itself `[INFERENCE]`.

## 4. Recommendation for this app

### 4.1 Mechanism per iOS version and channel

| | Feather channel (ad hoc IPA, Feather's wildcard profiles) | App Store channel (team-signed) |
| --- | --- | --- |
| **iOS 26+** | AlarmKit: one fixed alarm per day. `[INFERENCE]` it works with no entitlement; **prove on a device first** (slice F1). | Same. |
| **iOS 17–25** | A normal prayer notification with a custom sound ≤ 30 s (`.active`), no alarm claim: it follows Silent and Focus. Not time-sensitive: the entitlement is likely absent `[INFERENCE, §4.3]`. | The notification chain with `.timeSensitive` and the capability, still muted by Silent. |
| **iOS 26+, AlarmKit denied** | Fall back as the row above for the iOS version, and say so in Settings. | Same. |

Reasoning:

- **AlarmKit is the only mechanism that rings through Silent on a consumer entitlement** (§1.1, §2.4), and it needs nothing a
  wildcard profile lacks, so both channels get it `[INFERENCE]`.
- **On 17–25 nothing rings through Silent.** Time-sensitive helps with Focus only (§2.1). Do not apply for critical alerts (§2.2).
  The honest fallback copy: «على iOS 17–25 لا يرنّ التنبيه في الوضع الصامت.» Do not invent a loophole (background audio is out
  under 2.5.4, §3).
- **Do not remove the existing Fajr prayer notification** when the alarm is on: it stays the backup at the prayer time (the
  alarm is `Fajr − N`), because of the §1.6 reports `[INFERENCE]`.
- Floor: the repo ships `iOS 17.0`. The alarm code is `if #available(iOS 26, *)`, compiled with the Xcode 26 SDK that the store
  already requires (`research/ios-version-floor.md` §1) so no floor change is needed.

### 4.2 How it plugs into `ReminderPlanner`

Today `ReminderPlanner.makePlan` is a pure function: rules → `PlannedNotification` per rule per day from
`times[prayer] + offsetMinutes`, 7-day horizon, earliest 64 kept, IDs `prayer.fajr.<date>`
(`ios/AthkarCore/Sources/AthkarCore/Reminders/ReminderPlanner.swift`); `ReminderModel.performReplan` diffs pending requests by ID and
adds or removes (`ios/Athkar/Reminders/ReminderModel.swift`). The alarm fits the same shape:

1. **A new rule kind** `alarm` with `prayerKey = .fajr` and `offsetMinutes` (a negative N, default e.g. −30 `[to be chosen]`), stored
   like the other rules, so the base is prayer-relative and the per-day time comes from the same `schedule(localDate)` and the
   same fixtures (`spec/reminders/fixtures/`). It reuses `notification(for:times:localDate:)`. Skip a day with no Fajr or a
   tracker state `not_applicable`; **no catch-up window** (an alarm 10 minutes late is useless) `[INFERENCE]`.
2. **A second pure output:** `PlannedAlarm {id "alarm.fajr.<localDate>", localDate, fireAt, offsetMinutes}`, from the planner given
   a backend input `alarms: .alarmKit | .notificationFallback`. With `.alarmKit` the alarm rule yields `PlannedAlarm`s and
   **nothing** in the notification plan; with `.notificationFallback` it yields `PlannedNotification`s (target `.alarm`, an id
   prefix `alarm.` added to `ReminderModel.ownedPrefixes`).
3. **Budget.** AlarmKit alarms are outside the 64 (§2.4). Keep their horizon **3 days** `[to be tuned on a device]`: a short
   horizon means fewer alarms to churn (§1.6) but an unopened app loses the alarm after 3 days; the same disclosure as
   `NATIVE_APP_PLAN.md` §7.5 ("reminders beyond the horizon require the app to have been opened") applies and the existing
   `BGAppRefreshTask` replan extends it opportunistically. On the fallback the alarm chain **costs budget**: seven rules over
   7 days use 49 (`NATIVE_APP_PLAN.md` §7.5), so a 3-notification chain for 7 days would need 21 more and exceed 64. Cap the chain
   to the nearest 2 days or 2 notifications per day, and let the planner's drop-the-furthest rule and a new fixture decide;
   the diagnostics screen already shows planned, pending and dropped counts.
4. **AlarmKit adapter:** a `ReminderAlarmCenter` protocol next to `ReminderNotificationCenter` (a fake for the portable tests),
   with `authorization()`, `requestAuthorization()`, `scheduled() -> [ScheduledAlarm]`, `schedule(_:)`, `cancel(id:)`.
   - **IDs.** `Alarm.ID` is a UUID; derive it from the stable string (UUID version 5 over `alarm.fajr.<localDate>`) so replans
     need no stored mapping and stay idempotent. `[INFERENCE]`
   - **Diff, never cancel-all** (the one mitigation any report names, §1.6): compare `alarms` with the plan, cancel only what is
     unwanted, schedule only what is missing. An alarm absent from `alarms` whose `fireAt` is past has fired; do not re-add it
     (the Alarms docs say fired alarms vanish).
   - **Fixed, not relative**, recomputed on the existing triggers (location, zone, calculation settings, foreground, day change).
   - **v1 UI:** system stop button, a secondary «افتح التطبيق» (`.custom`, an open-app intent) — no snooze, so no countdown, no
     Live Activity, no widget change (§1.4). Add «غفوة» later with a widget `ActivityConfiguration`.
   - The authorization prompt is requested when the person turns the alarm on, as `ReminderModel` does for notifications.
5. **Settings and diagnostics:** an alarm toggle and offset in the prayer-reminders screen; a plain state line (rings through
   Silent / does not, per iOS version and permission); alarm counts in `DiagnosticsReport` (scheduled, last replan, denied).

### 4.3 What works under which channel — to prove, not assume

| Item | Feather | Store | Status |
| --- | --- | --- | --- |
| `NSAlarmKitUsageDescription` and the AlarmKit prompt | expected | yes | Info.plist only (`ios/project.yml`); device proof pending |
| An alarm firing from a Feather-signed build, on Silent and under a Focus | expected | yes | **not documented** — slice F1 |
| `.timeSensitive` effect | none (entitlement absent) | with the capability | needs paid-programme App ID; behaviour without it **not documented** |
| Time Sensitive entitlement in the build | cannot (wildcard profile, `[INFERENCE]`) | the store job adds it | CODE_SIGN_ENTITLEMENTS is shared today (`Athkar/Athkar.entitlements`); add the key only in the store job as the keychain group is (`plans/app-store-release.md`, slice 1) `[INFERENCE]` |
| Critical alerts | no | no | do not request |

### 4.4 Slices (estimate for G13: **M to L**, 5 slices)

| Slice | Content | Size |
| --- | --- | --- |
| F1 | Device spike on a Feather build **and** a store-signed build: a fixed alarm two minutes ahead; Silent, Focus, locked, app killed, after reboot; does `NSSupportsLiveActivities` matter; what `.timeSensitive` does with and without the entitlement and what `timeSensitiveSetting` reads; record in `research/` or `docs/agents/`. No Linux check can show it. | S (needs the owner's device) |
| F2 | `alarm` rule kind, storage and backup compatibility (check backup v1/v2 handling of an unknown kind and the PWA), `PlannedAlarm`, planner inputs, fixtures under `spec/reminders/fixtures/`, AthkarCore tests. | M |
| F3 | AlarmKit adapter, UUIDv5 ids, diff, authorization, Info.plist key, the open-app intent, Settings UI and copy, diagnostics. | M |
| F4 | Fallback: the notification chain, the 30-second sound asset, gating of `.timeSensitive`, budget fixtures, store-only entitlement injection. | S–M |
| F5 | Review notes, `NSAlarmKitUsageDescription` and release-note copy, the backup note that the alarm does not replace the prayer notification. | S |

F1 first: it decides whether F3 may ship in the Feather channel. F2 can proceed in parallel (pure Swift, runs on Linux under
`tools/test.sh`).

## 5. Decisions this leaves for the owner

1. Ship the alarm in the Feather channel at all, or wait for the store build (F1 decides what is possible).
2. Default offset N and whether the existing prayer notification at Fajr stays on when the alarm is on (recommended: yes).
3. Whether the iOS 17–25 fallback is a time-sensitive chain (store only) or just the existing notification with a longer sound.
4. Whether v1 includes a snooze (needs the widget `ActivityConfiguration`).

## 6. Not found, or unverified

- AlarmKit's numeric limit (Apple publishes none), its density limit, and its exact firing tolerance.
- Whether a Feather ad hoc build can schedule and ring an alarm; whether `NSSupportsLiveActivities` is needed.
- What `.timeSensitive` does with no entitlement in the build.
- Time-sensitive entitlement documentation: no Apple page found; capability and WWDC21 only.
- The critical-alerts request form's current criteria (it is behind sign-in); eligibility here rests on the HIG and forum posts.
- A report of an alarm playing sound without Lock Screen UI under Do Not Disturb on an iOS 27 beta
  (forums/thread/844479) came up in a search excerpt and was **not read**; nothing above relies on it.
- The AlarmKit sound's volume relationship to the ringer or media volume.
- Forum content (Apple staff in 797158, 797618, 698940; others non-staff) is as fetched on 2026-11-30 by a delegated reader;
  forum posts are not Apple documentation.
