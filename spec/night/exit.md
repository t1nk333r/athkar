# When Asr and Isha leave their time

The iOS prayer-times screen says, under its countdown, when the Asr or Isha under way leaves its time
(`PrayerExit` in AthkarCore). The PWA has no prayer screen, so this has no PWA counterpart and no fixture file. The
source is the hadith of 'Abdullah ibn 'Amr (Muslim 612): «وَوَقْتُ صَلَاةِ الْعَصْرِ مَا لَمْ تَصْفَرَّ الشَّمْسُ … وَوَقْتُ صَلَاةِ الْعِشَاءِ
إِلَى نِصْفِ اللَّيْلِ الْأَوْسَطِ».

## Asr

Asr's time is from its adhan (included) until Maghrib, on `now`'s local date. A clamped Asr has none.

- **Standard school, with a yellowing after the adhan**: before the yellowing, the chosen time (`chosen`), ending at
  the yellowing. The yellowing is the schedule's estimate, a shadow of twice the object's length plus its noon shadow,
  so the screen says «نحو». From the yellowing on, the necessity time (`necessity`), ending at Maghrib.
- **Hanafi school, or no yellowing, or a yellowing not after the adhan**: Asr's time ends at Maghrib (`whole`). The
  Hanafi Asr begins at about the yellowing estimate, so it has no chosen window here.

## Isha

Isha's time is from its adhan until the next Fajr. Before today's Fajr it is yesterday's Isha, with the night that
began at yesterday's Maghrib; otherwise today's, with the night that begins at today's Maghrib (as in `night.md`).

- Before that night's midnight (`night.md`, "Midnight"): the chosen time (`chosen`), ending at midnight.
- From midnight to Fajr: `chosenEnded`. Whether a necessity time follows is disputed, so the screen only says that the
  chosen time ended at midnight.
- Without a midnight (no Fajr the next day), or when Isha is not before midnight: nothing.

## Wording

| Phase | Line under the countdown |
| --- | --- |
| Asr `chosen` | «يخرج وقت العصر المختار بعد ١:١٢:٣٠، نحو ٤:٤٥ م» |
| Asr `necessity` | «وقت ضرورة، يخرج وقت العصر بالمغرب بعد ٠:٢٠:١٠» |
| Asr `whole` | «يخرج وقت العصر بالمغرب بعد ١:٥٠:٠٠» |
| Isha `chosen` | «يخرج وقت العشاء المختار بمنتصف الليل بعد ٢:١٠:٠٠، ١١:٢٦ م» |
| Isha `chosenEnded` | «خرج وقت العشاء المختار بمنتصف الليل ١١:٢٦ م» |

## Reminders

Two reminders, set in «تنبيهات الصلاة» under «خروج الوقت», follow these ends (#82, `ExitReminders`). Each is off or a
number of minutes before its end: 10, 15, 30 or 60 on the screen, 0 … 120 in a backup.

- «قبل اصفرار الشمس» fires before the yellowing, only on a day when Asr has a chosen window: the standard school, an
  Asr before the yellowing, and not clamped.
- «قبل منتصف الليل» fires before the midnight of the night that begins at the day's Maghrib, only when Isha comes
  before it. That midnight can fall after the civil day ends, so the planner looks at yesterday's night too.

`ReminderPlanner` plans them like the Ramadan reminders: while still ahead, with no catch-up, under the one budget,
with IDs `exit.asr.<date>` and `exit.midnight.<date>` (the date of the day's Asr, or of the night's Maghrib). An Asr
or an Isha that the tracker records as `prayed` or `not_applicable` gets none. They are the `exit_reminders` setting,
not `reminder_rules` rows, and a backup carries them as `reminders.exits`. A tapped one opens أوقات الصلاة.
