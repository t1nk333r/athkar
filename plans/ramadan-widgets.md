# A Ramadan widget pack for Ramadan 1448

Planned on 2026-12-15 at `a943fc4` (origin/main, iOS 1.20 build 21). Builds on PR #137 (the Home Screen widgets, the
adhkar ring and «ما الجديد»). Status: PROPOSED.

The owner asked for a pack of Ramadan widgets that ships for Ramadan, in sha Allah. This plan:
- turns `research/widgets.md` into work against the code;
- fixes the order and the dates;
- lists what the owner still has to decide.

## The dates

These are Umm al-Qura dates, computed with ICU's `islamic-umalqura` calendar. The app's «تعديل التاريخ الهجري» offset
(±2 days) moves them for the user, as it already moves the رمضان tab and the Ramadan reminders.

| Hijri | Gregorian | What happens |
| --- | --- | --- |
| 1 Sha'ban 1448 | Sat 2027-01-09 | The رمضان tab appears (slice D of `plans/reference-app-adoption.md`). |
| 1 Ramadan 1448 | **Mon 2027-02-08** | The first fast. The pack must be on users' phones by the evening before. |
| 21 Ramadan 1448 | Sun 2027-02-28 | The last ten days. Their first night begins at Maghrib on 20 Ramadan, Sat 2027-02-27. |
| 29 Ramadan 1448 | Mon 2027-03-08 | Umm al-Qura's last day. The month has 29 days. |
| 1 Shawwal 1448 | **Tue 2027-03-09** | Eid al-Fitr. |

The real start follows the sighting announcement, which can differ from the calendar by a day. The pack must therefore
follow the offset everywhere, and it must say where to change it (slice R4).

## What exists after PR #137

- **The widget extension** reads one keychain snapshot (`PrayerWidgetSnapshot`). The snapshot holds 31 days of adhan and
  iqama times, each tagged with its day, plus the Hijri offset and today's adhkar. There is no App Group, because the
  Feather build cannot carry one (`research/widgets.md` §3).
- **Ramadan's Isha choice** is already applied inside those times (`AdhanPrayerTimes`, `RamadanIsha`). So the widgets get
  Ramadan's Isha with no change.
- **`HijriDate.of(_:offset:)` and `RamadanReminders.Kind.applies(on:)`** are in AthkarCore, which the extension links.
  The extension can tell a Ramadan day, Eid and Sha'ban from the snapshot alone.
- **«أيام القضاء»** (`qada_owed`) lives only in SQLite. The extension cannot read it today.
- **«ما الجديد»** shows once after each update (`AppModel.whatsNewRelease` is the app's version). It lists the lines
  of `store/ar/whats_new.txt`, the store's What's New for that version.
- **The routes** are `morning`, `evening`, `ruqyah` and `prayers` (`spec/routes.md`). There is no `ramadan` route yet.

## The pack

| Piece | Where | Shows | iOS |
| --- | --- | --- | --- |
| «رمضان», small | Home Screen, StandBy | During the fast: «اليوم ١٢ من رمضان», «الإفطار ٥:٤٢ م», a live countdown, and a bar that fills from Fajr to Maghrib. At night: «السحور» until Fajr, with its countdown. | 17 |
| «رمضان», medium | Home Screen | The small widget's countdown. Beside it: the day's suhoor (Fajr), iftar (Maghrib) and Isha. Below: a row of the month's days, with the past ones filled, today marked and the last ten set apart. | 17 |
| «رمضان», Lock Screen | Lock Screen | Circular: a ring that drains to iftar, or to Fajr at night. Rectangular: day, time and countdown. Inline: «الإفطار بعد ٣:١٢». | 17 |
| «عدّاد الإفطار», a Live Activity | Lock Screen, Dynamic Island, StandBy | Counts down to Maghrib from a chosen lead time, then ends after it. It is opt-in, with a switch in the رمضان tab. | 26 |
| «رمضان», a control | Control Center, Lock Screen, Action button | Opens the رمضان tab. This is optional (decision RD6). | 18 |
| «ما الجديد» | In the app, once | The pack, with drawn examples and how to add a widget, as for #137. | 17 |

**Outside Ramadan the widgets stay useful**, so a widget added in Sha'ban isn't blank:
- **In Sha'ban:** «رمضان بعد ١٢ يومًا».
- **On 1 Shawwal:** «عيد الفطر».
- **From 2 Shawwal:** «أيام القضاء: ٣» while fasts are owed.
- **Otherwise:** the days left until the next Ramadan.

**What the widgets carry.** They show times, counts and dates only, with no dua or other religious text. Adding one
would mean a content pack, its source and a named reviewer (#8, decision RD4).

## Rules the model must settle

These live in AthkarCore, so the core suite can test them. They take a snapshot and an instant.

- **The fast:** from that day's Fajr adhan to its Maghrib adhan, on a civil day whose Hijri date (with the offset) is
  in Ramadan.
- **The night:**
  - It runs from Maghrib until the next Fajr. The widget names the fast ahead: the civil date of the next Fajr. From
    Maghrib to midnight that is tomorrow, and after midnight it is today.
  - The night before 1 Ramadan therefore shows «السحور» for the first fast. That is the evening the pack is needed most.
- **The last ten:**
  - These are days 21 to the month's end.
  - Their nights start at the Maghrib before each of those days.
  - The widget marks «العشر الأواخر». It never names a night as Laylat al-Qadr (decision RD5).
- **The month's length:** 29 or 30 days, found by asking `HijriDate.of` for each day under the offset. It is not
  assumed.
- **Eid:** 1 Shawwal by the same rule. The widget shows «عيد الفطر» and no countdown.
- **Missing times:** when the snapshot has no Fajr or Maghrib for the day (polar times), the widget shows the day
  number without a countdown, as the prayer widget does.

## Slices

Each slice is one PR. It is tested with `tools/test.sh` (the lanes it reaches) and `ios-ipa.yml`, and merged before
the next. Estimates are for one person.

1. **R1. The Ramadan phase in AthkarCore (S–M).**
   - Add `RamadanWidgetPhase`, built from the snapshot and an instant, with these cases: `.before(daysLeft)`,
     `.fasting(day, until: maghrib, since: fajr)`, `.night(fastDay, until: fajr, since: maghrib)`, `.eid`,
     `.after(qada)` and `.none`. Each case carries whether the day is in the last ten.
   - Add a `ramadanTimeline(from:limit:)` with an entry at each Fajr, Maghrib and midnight, like `dayTimeline`.
   - Add an optional `qadaOwed` to the snapshot. The app republishes when «أيام القضاء» changes.
   - Tests: the eve of 1 Ramadan, the first Fajr, a 29-day and a 30-day month, offsets of −2 and +2, the last ten's
     first night, Eid and the day after, and an older snapshot without `qadaOwed`.
2. **R2. The «رمضان» widgets (M).**
   - Build the small, medium and three Lock Screen families in `ios/AthkarWidget`, with full-color, accented
     (tinted and clear) and StandBy layouts.
   - Tapping opens a new `ramadan` route to the رمضان tab, or to المزيد's row outside the season, as a tapped Ramadan
     reminder already does.
   - Add the route to `spec/routes.md`'s table and to `AppRoute`. The table's quick-action column decides whether it
     also becomes a quick action, because `MigrationPrivacyTests` checks the table against `AppRoute` and the Info.plist
     shortcut items.
3. **R3. «عدّاد الإفطار» (M, iOS 26+).**
   - Add an `ActivityConfiguration` in the extension and the `NSSupportsLiveActivities` key in the app's Info.plist.
   - Add a switch and a lead time in the رمضان tab, off by default.
   - Whenever the app is in the foreground in Ramadan, schedule the next iftars with `Activity.request(…start:)`,
     drop any the switch or the times no longer match, and end each 30 minutes after Maghrib.
   - Starts with a spike on a device, because the documentation leaves three things open (`research/widgets.md` §9):
     how many activities can be scheduled, what the required `AlertConfiguration` does, and whether one can start
     silently.
   - Fallback if scheduling ahead is too limited: start it from the رمضان tab or from the control
     (`LiveActivityIntent`).
   - Right-to-left: pin the timer digits left-to-right in the compact Dynamic Island (`research/widgets.md` §2.8).
4. **R4. «ما الجديد» and the store (S).**
   - Add a new release name, `ramadan-1448`, and a sheet listing the pack.
   - In the last days of Sha'ban, the رمضان tab shows one line: if the announced start differs from the calendar,
     adjust «تعديل التاريخ الهجري».
   - Update `store/ar/whats_new.txt` and `promotional_text.txt`. The promotional text can change without a review, so it
     can follow the sighting announcement.
5. **R5. The control (S, optional, decision RD6).** A `ControlWidgetButton` with an `OpenIntent` for the `ramadan`
   route, in both targets. These are the app's first App Intents.

R1 → R2 → R4 is the core of the pack. R3 and R5 can be dropped from the release without holding it back.

## Schedule

This counts back from the eve of 1 Ramadan, Sun 2027-02-07. #137 should ship first, as 1.21 in December, so the
snapshot changes are on phones and proven before the pack builds on them.

| By | Step |
| --- | --- |
| 2026-12-31 | #137 merged, and 1.21 released through Feather and the App Store. |
| 2027-01-09 (1 Sha'ban) | R1 merged. |
| 2027-01-17 | R2 merged. R3's device spike decides whether R3 ships. |
| 2027-01-22 | R3 (or nothing), R4 and R5 merged. The version is bumped to 1.22 and the store and Feather tags are pushed. |
| 2027-01-23 → 01-28 | Device checks on 1.22 from Feather and TestFlight (below). |
| 2027-01-29 | Submitted for review, with a manual release. |
| **2027-02-01 → 02-04** | Released once approved. That leaves days for a rejection and a resubmission before the eve. |
| 2027-02-07, after Maghrib | The widgets switch to «السحور» for the first fast. |

**Releasing during Ramadan is the fallback, not the plan.** An update approved after the eve still works from the
day it installs. Users would only lose the first days, and «ما الجديد» would introduce the pack whenever they update.

## Device checks

A simulator can't show widgets and the CI runner can't run the core suite, so these need the owner's iPhone. The tool
for the date is iOS's own setting: Settings › General › Date & Time, with "Set Automatically" off. With it, the phone
can be moved to these moments:

- the eve of 1 Ramadan, 2027-02-07 at 20:00;
- the first fast at 13:00;
- the night of the 21st;
- 29 Ramadan after Maghrib;
- 1 Shawwal.

On each moment, check:
- the small widget, the medium widget and the three Lock Screen families;
- StandBy at night;
- the tinted and clear Home Screens;
- the Hijri offset at −1 and +1;
- R3's Live Activity on iOS 26 and 27, if R3 ships.

After each date change, open the app once: its time-change handler republishes the snapshot and reloads the widgets,
which iOS may not do by itself. Afterwards, set the clock back to automatic.

The core tests (R1) also need Luna's Swift toolchain back. The coordinator owns that lane (`docs/agents/ios-linux.md`).
Until then they compile only as part of the Mac build, and nothing runs them.

## Decisions for the owner

1. **RD1. Release timing.** *Recommended:* live by 2027-02-04, before the eve of Ramadan. *Alternative:* release
   during Ramadan.
2. **RD2. Imsak.** *Recommended:* suhoor ends at the Fajr adhan, as the Umm al-Qura times have it, with no imsak
   offset. An imsak setting would be a new calculation choice that needs a source.
3. **RD3. «عدّاد الإفطار».** Ship it at all, given R3's spike? Its lead time: 30, 60 or 120 minutes before Maghrib
   (*recommended:* 60). *Recommended:* iftar only, no suhoor activity, because the suhoor reminder already exists and
   people are asleep before it.
4. **RD4. Religious text in the widgets.** *Recommended:* none in this pack. An iftar dua would need a content pack, its
   hadith grading and a named reviewer (#8).
5. **RD5. The last ten.** *Recommended:* the «العشر الأواخر» label only, with odd nights neither marked nor named.
6. **RD6. The control.** Include R5, or leave it for the general controls slice (`research/widgets.md` §7)?
7. **RD7. «أيام القضاء» on the widget after Eid.** *Recommended:* show it while fasts are owed and hide it at zero.

## Not in this plan

- The PWA: browsers have no widgets.
- Android.
- A server or push of any kind. Everything stays on the device and needs no APNs, so the Feather build keeps all of it
  except what iOS 26 alone allows.
- Taraweeh times, a Quran khatmah tracker, and fasting records per day. Each would be a new feature with its own data,
  not a widget.
