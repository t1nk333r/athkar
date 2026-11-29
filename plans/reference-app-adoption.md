# Adopting a reference prayer app's features and look

Planned at `57440ad` (origin/main, iOS 1.12 build 13) on 2026-11-29. Status: ACCEPTED. On 2026-11-29 the owner
answered "go" to this plan, which accepts each recommendation in "Decisions before work starts". Decision 6
(Hisn al-Muslim) still needs the scope change and the licence check it describes before slice G starts.

The owner shared 15 screenshots of a Saudi prayer app, set in Unaizah, and asked for two things: a plan for the
features Athkar should adopt, and a restyle in that app's look. The features are all of its sections, plus three
countdowns the reference app does not have: to the end of Asr, to the end of Isha, and to midnight.

This document is a gap analysis and a set of slices, each ready to become an issue. It changes no code.

## What the reference app shows

| Tab (RTL order) | Content |
| --- | --- |
| **المواقيت** | A location chip («محافظة عنيزة، المملكة العربية السعودية») with a refresh button. A progress ring from the previous prayer to the next, «بقي على الفجر» and a large `HH:MM:SS` countdown. A rule labelled with the weekday and Hijri date. Six time rows; sunrise is outlined, not filled, and marked «≈». Below them, a note on why times can differ by a minute or two from printed calendars. |
| **الأذكار** («حصن المسلم») | A search field over chapter titles and adhkar text. Six category tiles: الصباح، المساء، النوم، الصلاة، الطواف، السفر. A numbered list of the Hisn al-Muslim chapters (1 أذكار الاستيقاظ من النوم … 38 الدعاء قضاء الدين …). |
| **القبلة** | The same location chip. A thick red ring with a pointer, the Kaaba in the centre, and a short explanation of calibration. |
| **رمضان** | Header artwork and a carousel of greeting cards. Three toggles: «منبه الإفطار» (30 min before Maghrib), «منبه السحور» (1 h before Fajr) and «منبه العيد» (30 min before sunrise), each with its computed time. A red «أيام القضاء» counter. An Isha choice for Ramadan: «الوقت الأصلي» / «ساعة ونصف بعد المغرب» / «ساعتين بعد المغرب», with a note on the Saudi ministry's circular. |
| **المزيد** | السبحة، المناسبات، المنبه، المدن، الإعدادات. |

### Its look, sampled from the screenshots

| Role | Colour | Note |
| --- | --- | --- |
| Page background | `#1d2538` | Dark navy. Only a dark scheme is shown. |
| Card / row / tile | `#394a66` | Rounded corners of about 14 pt, no border. |
| Accent | `#e5434e` | Selected tab, icons, toggles, the ring, the next prayer's name. |
| Hero card gradient | `#da434c` → `#862a2f` | The «أيام القضاء» card. |
| Ring track | `#323b4c` | |
| Section rules | `#a5b1c1` | Hairlines on both sides of a centred section title. |
| Primary text | `#ffffff` | Bold, sans-serif. |
| Secondary text | about `#aab4c3` | Estimated from antialiased text. |

Contrast (WCAG 2): white on a card is 8.95:1 and the secondary grey on a card is 4.27:1. **The accent fails as small
text**: 3.82:1 on the background, 2.24:1 on a card. White on an accent fill is 4.0:1. The restyle below uses the red
only for fills, icons and large text, and uses a darker `#c0303b` (5.63:1 under white) wherever small text sits on
red.

### What not to copy

- The countdown is clipped to «07:38:4». Use monospaced digits and a fixed-width layout, and test the longest
  string at the largest Dynamic Type size.
- The chip reads «عنيزة ,المملكة»: a Latin comma in RTL text. Use «،».
- The greeting cards, header artwork and tab icons are the reference app's assets. Use SF Symbols and Athkar's
  own artwork.
- Its Ramadan Isha note cites a ministry circular without a link. Athkar cites a source for every religious or
  regulatory claim (see `IqamaDelays` and `ProhibitedTime`).

## What Athkar already has

Most of the reference app's functions are already in iOS 1.12. Treat these as restyle work, not new features.

| Reference feature | Athkar today |
| --- | --- |
| Next-prayer countdown | `PrayerCountdown` counts to the next adhan, then to its iqama (`AthkarCore/PrayerTimes/Iqama.swift`). It appears on the prayer screen and in the home row. |
| Weekday + Hijri date | The prayer screen's day header, with moon phase and day navigation, plus the home row's date box. |
| Sunrise row marked as approximate | The sunrise row is highlighted (PR #77) and also shows on the lock-screen widget. |
| Qibla | `QiblaView` with heading validity and haptics (task 008). |
| Tasbih | `TasbihView` with presets, custom phrases and targets. |
| Occasions | `HijriOccasion` marks Ramadan, both Eids, the days of Hajj and 1 Muharram on the calendar (PR #78). |
| Ramadan Isha at 120 minutes | Automatic when the method is Umm al-Qura and the day is in Ramadan (`AdhanPrayerTimes.ummAlQuraRamadanIshaInterval`). The Hijri offset decides which days are Ramadan. |
| City choice | `ManualLocationView` searches the bundled GeoNames list offline or takes coordinates. Only one location is stored (`LocationStorage`, `id = 1`). |
| Category: الصباح، المساء، النوم | Decks: adhkar, sleep and salawat. «أذكار بعد الصلاة» and «أذكار الاستيقاظ» are listed as «قريبًا». |
| Night | «الثلث الأخير» (`LastThird`, `spec/night/night.md`), and «الإشراق». |
| Asr yellowing | `PrayerSchedule.yellowing`, an estimate at a shadow of twice the object's length plus its noon shadow. It is used for the prohibited times, but not shown as a time of its own. |

The PWA has no prayer screen, qibla, Hijri date or search. It shows the last third in settings.

## Gaps

| # | Gap | iOS | PWA | Size |
| --- | --- | --- | --- | --- |
| G1 | Countdowns to when Asr and Isha end, and a «منتصف الليل» time | New | Midnight row only | S–M |
| G2 | Progress ring around the countdown | New | — | S |
| G3 | Navy and red palette with filled cards | Replaces `Palette` and the `.card` style | Replaces the CSS variables (own slice) | M |
| G4 | Bottom tab bar: المواقيت، الأذكار، القبلة، رمضان، المزيد | Replaces the الصباح / المساء / أخرى switch | — (the PWA keeps its top strip) | M–L |
| G5 | Ramadan Isha choice (automatic / calculated / 90 / 120) | New setting | — | S–M |
| G6 | Iftar, suhoor and Eid reminders | New reminder kinds with a Hijri-day filter | — | M |
| G7 | Make-up fasts counter (أيام القضاء) | New storage and backup field | — | S–M |
| G8 | Search over adhkar titles and text | New | Later | M |
| G9 | Hisn al-Muslim categories and chapter list | New content packs. **Out of scope by `MOBILE_APP_PLAN.md:91` until approved** | Follows the packs | L, gated |
| G10 | Location chip with the place name | Nearest bundled city (`CityDirectory` already finds it) | — | S |
| G11 | Upcoming occasions with days remaining (المناسبات) | From `HijriOccasion` | — | S |
| G12 | Several saved cities | `LocationStorage` migration | — | M |
| G13 | An alarm that rings through silent mode (المنبه) | AlarmKit on iOS 26+ (the floor is iOS 17), otherwise a time-sensitive notification | — | M, research first |
| G14 | Ramadan greeting cards and artwork | Skip: the assets are not ours | — | — |

## Religious definitions for G1

The source is Muslim 612, the hadith of 'Abdullah ibn 'Amr: «وَوَقْتُ صَلَاةِ الْعَصْرِ مَا لَمْ تَصْفَرَّ الشَّمْسُ … وَوَقْتُ صَلَاةِ
الْعِشَاءِ إِلَى نِصْفِ اللَّيْلِ الْأَوْسَطِ». Bind the quotation to a hadith reference snapshot the way the sleep pack does, before it
appears in the UI.

- **End of Asr's chosen time**: `PrayerSchedule.yellowing`. It is an estimate, so the UI says «نحو». From the
  yellowing to Maghrib is the necessity time («وقت الضرورة»), so after the yellowing the countdown runs to Maghrib
  with that label. With a clamped Asr or no yellowing, there is no Asr exit.
- **Hanafi school**: the Asr adhan falls at about the yellowing estimate, so the chosen window is empty. Show only
  the countdown to Maghrib. Needs the owner's confirmation (decision 5).
- **Midnight («منتصف الليل»)**: `Maghrib + round((Fajr − Maghrib) / 2)`, using the same night and rounding rules
  as `LastThird` in `spec/night/night.md`. The night runs from Maghrib (sunset) to the next Fajr, as Ibn Baz and
  Ibn Uthaymeen define it.
- **End of Isha**: midnight. Some hold that after midnight comes a necessity time that lasts until Fajr; others
  hold that the time has ended. Recommended: after midnight show «خرج وقت العشاء المختار» and make no claim about
  what follows (decision 5).

## Decisions before work starts

Each item has a recommendation, and the owner accepted all of them on 2026-11-29. The **blocking** marks show
which slice each decision gates.

1. **Navigation (blocking for slice C).** Recommended: a five-tab bar in the reference app's order. The app
   remembers the last-used tab and opens on الأذكار the first time. The compact home prayer row stays at the top
   of الأذكار. `NATIVE_APP_PLAN.md` §3.2 planned a different four-tab bar, so record this as a new decision there.
2. **The رمضان tab (blocking for slice D's UI).** Recommended: shown from 1 Sha'ban to the end of Shawwal by the
   offset Hijri date; outside that window, «رمضان والقضاء» appears in المزيد. The make-up counter stays
   reachable all year from المزيد, since make-up fasts happen after Ramadan. `NATIVE_APP_PLAN.md:156` puts
   "Ramadan mode" under Later, so this moves it forward.
3. **Light scheme.** The reference app has no light scheme. Recommended: keep light, dark and system. Light uses
   background `#f2f4f8`, cards `#ffffff`, text `#1d2538` and accent `#c0303b`; dark uses the sampled navy.
4. **PWA parity of the restyle.** `Palette` documents itself as a copy of the PWA's CSS variables. Recommended:
   restyle iOS first (slice B) and the PWA in its own slice (H), so the copy diverges only between the two
   releases.
5. **The G1 rulings above** (the Hanafi window, and what to show after midnight). This needs the content owner.
6. **Hisn al-Muslim scope (blocking for slice G).** `MOBILE_APP_PLAN.md:91` excludes "an all-occasion Hisn
   al-Muslim library". Adopting it needs that line changed, a source and licence check of the compilation, and a
   named reviewer for every pack (issue #8 is still open; R14 and R15 have no reviewer).
7. **Qada data.** Recommended: a counter only, stored on the device, included in the backup and excluded from
   diagnostics. A per-day fasting log is a 1.1 item (`MOBILE_APP_PLAN.md:79`) and stays out of this slice. Slice D still
   brings forward that plan's other 1.1 Ramadan items (Ramadan mode, suhoor and iftar reminders, lines 78–79).

## Slices

The order: A ships what the owner asked for. B and C carry the restyle. D–F are new features, G is gated, and H
brings the PWA along. A's ring uses the existing tokens (`border` for its track, the tint for its arc), so it needs
nothing from B, but A and B both edit `PrayerTimesView.swift`: merge A first and rebase B on it. D, E and F can be
built beside B, and each rebases on whatever merged before it. C touches `HomeView` and `OtherSectionsView`, so it
runs alone.

Every slice follows `AGENTS.md`: work in its own worktree, run `tools/test.sh` (it picks the affected lanes),
regenerate `spec/` fixtures with `node tools/fixtures-generate.mjs` when a spec changes, and bump `CACHE_NAME` in
`sw.js` for any PWA change. SDK compilation, executed portable tests and simulator or device results are reported
separately (`docs/agents/ios-linux.md`).

### A. When Asr and Isha end, and midnight (G1, G2)

- **Core**: in `NightTimes.swift`, add `Midnight` beside `LastThird`, with the same `night(after:)` and
  `tonight(at:)` rules. Add a `PrayerExit` type: at `now`, the current obligatory prayer, the end of its chosen
  time and the end of its whole time, and whether `now` is in the necessity time. Cover Asr and Isha now; Fajr
  (ends at sunrise) costs one more case. Add a `progress` value (previous event → next event) for the ring.
- **Spec**: add "Midnight" to `spec/night/night.md`. The night fixtures are generated from the PWA's functions, so
  add `midnightOfNight` and `tonightMidnight` to `index.html`, list them in `tools/fixtures-generate.mjs` and
  regenerate `spec/night/fixtures/night.json`. The PWA has no Asr or Isha exit, so `spec/night/exit.md` has no
  fixture file: AthkarCore's `PrayerExitTests` cover DST, a missing Fajr, a clamped Asr and the Hanafi school.
- **iOS**: under the countdown, a second line: «يخرج وقت العصر بعد ١:١٢:٣٠ (نحو ٤:٤٥ م)», then «وقت ضرورة حتى
  المغرب ٢٠:١٠». In the times table, «اصفرار الشمس ≈» (Asr's row detail) and «منتصف الليل» above «الثلث الأخير».
  The ring goes around the countdown. Use monospaced digits.
- **PWA**: a «منتصف الليل» row beside «الثلث الأخير» in settings, from `tonightMidnight`.
- **Optional**: a reminder rule relative to the end of Asr and to midnight, a separate issue. Slice D plans its
  Ramadan reminders outside `reminder_rules`, so this issue owns any change to the reminder bases.
- **Tests**: AthkarCore `NightTimesTests` / `PrayerExitTests`, the fixture check, `PrayerTimesUITests`.
- Issue: «Show when Asr and Isha end and the time of midnight».

### B. Navy palette and filled cards (G3, G10)

- Replace the values in `Design/Palette.swift` with the tokens above. Change the `.card(_:)` modifier from "under a rule" to a filled rounded rectangle, and give
  `PageSection` the centred title between hairlines.
- Reading decks keep their KFGQPC typography and reading metrics, on the new surfaces. Check each deck's
  one-screen layout at 360×640 again.
- Use SF Symbols line icons for prayers and categories.
- Location chip (G10): the nearest bundled city plus the country, with a refresh button that runs the one-shot
  location request. Offline only, with no reverse geocoding, which keeps the privacy promise in
  `PrayerTimesView`'s no-location text.
- Qibla: the ring and pointer restyled; the bearing math and validity rules stay unchanged.
- **Tests**: run `ScreenshotUITests` for a look at each screen (it writes PNGs; the repo keeps no snapshot
  baselines). Check contrast with a small script over the token pairs, including marks on `surfaceRaised`.
- Issue: «Restyle iOS: navy surfaces, filled cards and a red accent».

### C. Five-tab bar (G4, G11)

- Add a `TabView` with المواقيت، الأذكار، القبلة، رمضان (seasonal, decision 2) and المزيد. Map `AppRoute` and
  quick actions to tabs; `athkar://prayers` opens المواقيت.
- الأذكار: the home prayer row, the search field (from slice E once it lands), category tiles for the decks that
  exist (الصباح، المساء، النوم، الصلاة على النبي ﷺ، الرقية، سور), then the list. «قريبًا» rows stay until their packs
  exist.
- المزيد: السبحة، المناسبات (G11: the next occasions with days remaining), التقويم، اليوم، التذكيرات، المدن (after
  F), الإعدادات، النسخ الاحتياطي، عن التطبيق.
- Use the standard `TabView` with no custom bar: on the iPhone Duo's inner display, apps built with the iOS 27.1 SDK
  show tab bars vertically below the status bar (`plans/app-store-release.md`, slice 6). Check it on the 27.1
  simulator's Duo before it ships.
- When the seasonal رمضان tab is hidden while it is the remembered tab, the app opens on الأذكار.
- `HomeTab` and `OtherSection` are reorganised; `OtherSectionsUITests`, `DeckUITests` and `ScreenshotUITests` need
  rework.
- Issue: «Move iOS navigation to a five-tab bar».

### D. Ramadan (G5, G6, G7)

- **Ramadan Isha (G5)**: a new settings key `ramadanIsha` with the values `automatic` (current behaviour: Umm
  al-Qura's 120 minutes after Maghrib, no change for any other method), `calculated` (the method's own Isha) and
  `maghrib+90` / `maghrib+120` (that interval after Maghrib, whatever the method). It goes through `CalculationSettings`, `AdhanPrayerTimes`, backup
  envelope v2 (schema and examples), the reminders and the widget. Update `spec/prayer-times/README.md` "Ramadan
  Isha" and source the note's claim about the ministry before writing it.
- **Reminders (G6)**: `iftar` (Maghrib − 30), `suhoor` (Fajr − 60) and `eid` (sunrise − 30, on 1 Shawwal and 10 Dhu
  al-Hijjah), each limited to its Hijri days by the offset date. They are planned from a setting, outside
  `reminder_rules`, whose `kind` and `prayer_key` CHECKs would otherwise need a table migration.
  Changing the Hijri offset already triggers a replan.
- **Make-up counter (G7)**: a `qada_owed` setting holding a count, with − / + controls and «قضيت يومًا». It is included in
  backup v2, removed by the delete-all-data action (`UserDataErasure`) and kept out of diagnostics.
- **UI**: the رمضان tab, with reminders, the counter and the Isha choice, laid out like the reference app; no
  greeting cards.
- **Tests**: AthkarCore planner tests across the end of Ramadan and an offset change, storage migration and
  backup round-trip, the backup validation fixture, and a `RamadanUITests` class.
- Issues: «Ramadan Isha choice», «Iftar, suhoor and Eid reminders», «Make-up fasts counter».

### E. Search over the adhkar (G8)

- An index over every manifest pack's titles, items and details. It strips tashkeel and tatweel and normalises
  alef forms, ى/ي, ة/ه and the Uthmani marks. Quran items are matched through their imla'i reference text
  (`content/reference/quran-com.v4.imlaei.json`), so typing «الله لا إله إلا هو» finds Ayat al-Kursi.
- A result opens its deck at that card, through the card index (task 007).
- Specify the normalisation in `spec/search/` with fixtures so the PWA can follow later.
- Issue: «Search the adhkar by title and text».

### F. Cities and the alarm (G12, G13)

- **Saved cities**: `LocationStorage` grows from one row to several, with an active flag; migrate the existing
  row. The reminders and the widget follow the active city. Add it to backup v2.
- **Alarm research**: what AlarmKit (iOS 26) allows for a Fajr alarm through silent mode, and the fallback on iOS
  17–25 (a time-sensitive notification). Write the findings to `research/` before any code.
- Issues: «Save several cities», «Research a Fajr alarm through silent mode».

### G. Hisn al-Muslim (G9), gated by decision 6

1. Research: the compilation's licence, chapter numbering and edition, and binding each hadith to
   `fawazahmed0/hadith-api` as the sleep pack does.
2. Packs in waves, each with a named reviewer:
   - «أذكار بعد الصلاة» and «أذكار الاستيقاظ», which are already listed as «قريبًا»;
   - the الصلاة, السفر and الطواف categories;
   - the remaining chapters.
3. The UI: category tiles plus the numbered chapter list, in الأذكار.
- Issues: «Decide whether Athkar carries Hisn al-Muslim», then one issue per wave.

### H. PWA restyle (G3 for the PWA)

- The same tokens and filled cards in `index.html`'s CSS variables for both schemes, and `CACHE_NAME` bumped.
  The top tab strip stays.
- Issue: «Restyle the PWA to match iOS».

## Suggested issues

Every issue starts with the `needs-triage` label (`docs/agents/triage-labels.md`). After decisions 1–7, A, B, C,
D, E and F are `ready-for-agent`; G stays `ready-for-human` until decision 6.

| Slice | Title |
| --- | --- |
| — | Decide navigation, the Ramadan tab, the light scheme and the Asr/Isha exit rulings |
| A | Show when Asr and Isha end and the time of midnight |
| A | Reminders relative to the end of Asr and to midnight |
| B | Restyle iOS: navy surfaces, filled cards and a red accent |
| C | Move iOS navigation to a five-tab bar |
| D | Ramadan Isha choice |
| D | Iftar, suhoor and Eid reminders |
| D | Make-up fasts counter |
| E | Search the adhkar by title and text |
| F | Save several cities |
| F | Research a Fajr alarm through silent mode |
| G | Decide whether Athkar carries Hisn al-Muslim |
| H | Restyle the PWA to match iOS |
