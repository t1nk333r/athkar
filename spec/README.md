# Golden fixtures

These files record what the PWA (`index.html`) does today. The native implementations (Swift first, Kotlin
later) must pass them (NATIVE_APP_PLAN.md §4.3).

## Regenerating

```sh
node tools/fixtures-generate.mjs
```

The script needs no npm packages. It cuts the real functions out of the application `<script>` in `index.html`
and runs them in a `node:vm` context. It stubs only UI side effects: rendering, dialogs, and live-region text.
It also stubs `openConfirmation` to accept the confirmation.
Each case fixes the clock and sets `TZ` to its `timeZone`.
The output is byte-identical on every run, whatever the host time zone. Regenerate only after deliberately changing the PWA behaviour, and review the diff.

## Common shape (`spec/sessions/fixtures/*.json`, `spec/reminders/fixtures/*.json`)

```json
{
  "about": "rule under test",
  "source": "index.html functions exercised",
  "generator": "tools/fixtures-generate.mjs",
  "defaultInput": { "timeZone": "Asia/Riyadh", "collections": { "morning": [...], "evening": [...] } },
  "cases": [ { "name": "...", "input": { ... }, "expected": { ... } } ]
}
```

- **Effective input** is `{ ...defaultInput, ...case.input }`, a shallow merge where the case wins.
- **`collections`** lists the adhkar items with only the fields the rules read: `id`, `count`,
  `targetOptions`, `defaultTarget`, and `review`. The default is the shipped content. Cases that test a rule the shipped content does not trigger override it with synthetic items (`s-*`, `t-*`, `u-*`).
  These cases cover review items, the 9/10 long-item threshold, and decks shorter than three items.
- **`timeZone`** is an IANA zone. Local dates (`YYYY-MM-DD`) and local wall-clock times are interpreted in it.
- **`now`** is an ISO-8601 UTC instant. `nowLocal` is the same instant written in `timeZone`, for readers only.
- **`state`** is an `athkar-progress-v2` object:
  `{date, progress, targets, completedAt, manualCompletion, history[], resets}`.
  - Each history entry is `{date, morning, evening, morningAt, eveningAt}`.
  - Timestamps (`completedAt`, `morningAt`, `eveningAt`) are ISO strings or `null`.
  - `resets` holds reset epochs, `{"YYYY-MM-DD" or "YYYY-MM-DD|<unit>": instant}`, kept for 31 local days
    ([`transfer/transfer-v1.md`](transfer/transfer-v1.md) §5.1). `athkar-suwar-v1` and `athkar-tasbih-v1` carry the
    same field. Inputs may omit it; it defaults to `{}`.

| File | Function(s) | Case input | Expected |
| --- | --- | --- | --- |
| `sessions/fixtures/period-is-complete.json` | `periodIsComplete`, `periodCountersComplete`, `periodIsManuallyComplete` | `state` | per period `{countersComplete, manuallyComplete, complete}` |
| `sessions/fixtures/roll-state-to-date.json` | `rollStateToDate` | `state`, `nextDate` | rolled `state` |
| `sessions/fixtures/load-state.json` | `loadState` (`normalizeState` + rollover at local midnight) | `now`, `timeZone`, `storage` (localStorage key → raw string) | resulting `state` |
| `sessions/fixtures/build-deck.json` | `buildDeck`, `isLongDhikr` | `longAdhkarLast`, `state` (targets) | per period `{deck: [ids], longItems: [ids]}` |
| `sessions/fixtures/first-incomplete-index.json` | `firstIncompleteIndex` | `longAdhkarLast`, `state` | per period `{index, itemId}` |
| `sessions/fixtures/completion-sync.json` | `syncCompletionState`, `setManualCompletion` | `now`, `state`, `operation` | `returned` (sync only, else `null`), resulting `state` |
| `sessions/fixtures/scoped-reset.json` | `resetDayProgress` / `resetWeek` / `resetEverything`, `hasResettableState` | `now`, `timeZone`, `scope` (`day`/`week`/`everything`), `state` | `hasResettableStateBefore`, `deletedHistoryDates` (week), resulting `state` with the reset epochs each scope records |
| `sessions/fixtures/tasbih-load-state.json` | `loadTasbihState` (`normalizeTasbihState`, phrase-key migration, rollover) | `now`, `timeZone`, `storage` (`athkar-tasbih-v1` raw string) | resulting `state` (`{date, selected, target, counts, firstUse, custom, history, resets}`), and `reloaded`: the same load on the saved result, equal to `state` |
| `sessions/fixtures/tasbih-load-migration.json` | `loadTasbihState` | a stored `athkar-tasbih-v1` with aliases, optionally another tab's write between this tab's reads, or a write-ahead record holding the key → the loaded state, the writes made, the stored value after, and a second load (once only) |
| `sessions/fixtures/tasbih-text.json` | `tasbihMatchKey`, `cleanTasbihPhrase`, `findTasbihPhrase`, `tasbihIdentity`, `parseTasbihTarget`, `tasbihStatusText` | `function`, and `text`, `custom`, `key`, `value`, or `count` and `target` | the string (`null` when the PWA returns `null`), the target or `null`, or `{text, check}`; strings compare as UTF-16 code units ([`sessions/tasbih.md`](sessions/tasbih.md)) |
| `sessions/fixtures/card-source.json` | `cardDetails`, `cardSource` | a shipped item's `id` (`content/adhkar.v1.json`), or a synthetic item (`s-*`: `text`, `details`, `noteIndex`) | the source chip `{index, text, label}` or `null`, `wellDetails`, `hasExtendedDetails`; iOS `AdhkarCardSourceTests` reads it |
| `reminders/fixtures/next-reminder-time.json` | `nextReminderTime`, `scheduleReminders`, `prayerTimesForDate` | `now`, `timeZone`, `preferences` (the `athkar-reminders-v2` shape), `state`, `notificationPermission` | `todaySchedule`, per period `nextReminderTime`, and per period `scheduled: {delayMs, fireAt}` or `null` |

`reminders/fixtures/tracker-aware.json` is written by hand, not generated, because the PWAs have no tracker. It checks
that the planner leaves out a prayer notification for an occurrence the tracker records (NATIVE_APP_PLAN.md §7.5):

| File | Rule | Case input | Expected |
| --- | --- | --- | --- |
| `reminders/fixtures/tracker-aware.json` | `ReminderPlanner.plan` with the tracker's states | `now`, `timeZone`, `times` (the same local times every day), `rules`, stored `records` and tracker `steps` in the format of `tracker/fixtures/transitions.json` | `today`: the IDs planned today, in fire order; `count`: everything planned in the horizon; `absent`: IDs that must not be planned; `catchUp`: the catch-up IDs, when given |

### Reminder notes

- `nextReminderTime` ignores completion.
- `scheduled` is the result of `scheduleReminders`. A period is skipped when it is disabled, when
  permission is not `granted`, when `periodIsComplete` is true, or when no time can be computed.
- The catch-up time is `now + 300 ms`, exactly as the PWA does it.
- A prayer occurrence recorded `prayed` or `not_applicable` is not planned, on any day of the horizon, catch-up
  included. An `unrecorded` occurrence keeps its notification, whether it was never recorded, undone, unrecorded,
  unmarked or cleared. Adhkar reminders do not depend on the tracker.
- The native notification IDs (`adhkar.<period>.<local_date>`, §7.5) are new. The PWA has no
  equivalent at scheduling time, so the fixtures do not record them.

## `spec/prayer-times/vectors.json`

The file header contains:

- `tolerance`: 120 s, from NATIVE_APP_PLAN.md §7.2 P1.
- The method and Asr-factor tables, read from the PWA.
- `highLatitudeRule`: the PWA's fixed high-latitude rule.
- `locations`: 30 locations. Coordinates are rounded to 2 decimals, as §7.4 requires.
- `dates`: 12 dates in 2026. They are the solstices, the equinoxes, and the US, EU and AU/NZ DST
  transition days.

`vectors` has one line per location × date × method (5) × Asr school (2), 3600 in total:

```json
{"location":"mecca","latitude":21.42,"longitude":39.83,"timeZone":"Asia/Riyadh","date":"2026-01-15",
 "method":"mwl","fajrAngle":18,"asrSchool":"standard","asrShadowFactor":1,
 "expected":{"computed":true,"fajr":"…Z","sunrise":"…Z","asr":"…Z","sunset":"…Z","fajrRule":"angle"}}
```

- **`fajr`** and **`asr`** come from `prayerTimesForDate`.
- **`sunrise`** and **`sunset`** come from `solarDay` for the same date, since `prayerTimesForDate` does not
  return them.
- **`fajrRule`** is `"angle"`, or `"night-fraction"` when the PWA's clamp moved Fajr.
- **`computed: false`** means `prayerTimesForDate` returned `null`, which happens for Tromsø at both
  solstices. In that case `fajr` and `asr` are `null`.

The adapter configuration, the P1 results and the written explanation for every vector outside tolerance are in
[`prayer-times/README.md`](prayer-times/README.md).

## Backup envelope

`backup/envelope-v1.md` specifies envelope v1, the import format of the native app (NATIVE_APP_PLAN.md §6.4). The
athkar PWA no longer exports a `.athkarbackup` file. Its transfer code (`transfer/transfer-v1.md`) replaced that
export and embeds envelope v1 as its `envelope` field. The ruqyah PWA exports the envelope as a `.athkarbackup` file.
`backup/examples/` holds real exports from both PWAs, made before the athkar PWA's export moved into the transfer
code.

`backup/envelope-v2.md` specifies format 2, the native app's own export («تصدير نسخة احتياطية»). Format 2 contains
every user table, the calculation profile as `prayerSettings`, and the location only when the user includes it.
`backup/examples/native.athkarbackup` is a format 2 export. The native app imports both formats. Validate any
envelope, of either format, with `node tools/backup-validate.mjs <file>`.

## Transfer code

`transfer/transfer-v1.md` specifies the code that moves progress between copies of the PWA: container, deflate +
base45 codec, QR frames, limits, validation, and the merge with reset epochs. It has these fixtures:

| File | Function(s) | Content |
| --- | --- | --- |
| `transfer/fixtures/codec.json` | `base45Encode`/`Decode`, `transferChecksum`, `transferFrames`, `decodeTransfer`, `decodeTransferFrames`, `decodeTransferFile`, `encodeTransfer` | RFC 9285 vectors, checksums, frame splitting; `cases`: a code, frames or file text → `result` (accepted, or the error, reason and path); `roundTrip`: device storage → the container, decoded back from both the text form and the frames |
| `transfer/fixtures/merge.json` | `planTransfer` (`mergeTransfer`) | receiver `storage` and the `incoming` container → the plan and the storage after its writes, or the refusal (`{error: "clock"}`, `{error: "too-big"}`) with storage untouched |
| `transfer/fixtures/properties.json` | `planTransfer` | idempotence, commutativity and two-way convergence for every ordered pair of devices; associativity for triples |
| `transfer/fixtures/real-path.json` | `encodeTransfer` → `decodeTransfer` → `planTransfer` | one device's stored tasbih aliases (equal or different epochs, a reset-only alias), on the sender or the receiver, today or in history → the decoded code's tasbih (canonical) and the receiver's tasbih after the plan's writes |
| `transfer/fixtures/apply.json` | `applyTransfer` | storage before and the plan's writes → result and storage after, including the write-ahead record, rollback (and a failed rollback finished by the next start) and refusal cases |
| `transfer/fixtures/recover.json` | `recoverTransferPending` | storage with an interrupted transfer's write-ahead record → what the next start did (`forward`, `back`, `conflict`, `invalid`) and the storage after |

Codes in `codec.json` use stored (uncompressed) deflate blocks, so they are byte-identical on every zlib. The round
trips use the host's `CompressionStream` and record only the container.

## Prayer tracker

`tracker/tracker.md` specifies the 1.0 prayer tracker: occurrences, the neutral states, commands and their
transitions, metadata captured once, the calendar month summary and the next prayer across a DST change. The PWAs
have no tracker, so its fixtures are written by hand, not generated. Their next-prayer times are copied from
`prayer-times/vectors.json`. The tracker's fixtures are:

| File | Rule | Content |
| --- | --- | --- |
| `tracker/fixtures/transitions.json` | Commands (`PrayerTracker.apply`) | records before and a list of command steps → each step's result and the records after |
| `tracker/fixtures/calendar.json` | Calendar month (`PrayerCalendar.month`) | records, adhkar and ruqyah days → per-day counts and the month's totals, with no missed value |
| `tracker/fixtures/next-prayer.json` | Next prayer (`NextPrayer.upcoming`) | a place and an instant on a DST transition day → today, the next prayer, its date and time |

## Friday window, midnight and last third of the night

`night/night.md` specifies when the opening card of the «الصلاة على النبي ﷺ» deck names «ليلة الجمعة» or «يوم الجمعة», and when
midnight falls and the last third of the night begins. `night/fixtures/night.json` records the PWA's `fridayPhase`,
`tonightMidnight` and `tonightLastThird` on given Maghrib and Fajr times: real ones for Mecca (11–15 November 2026) and Jerusalem (around its change to summer
time on Friday 27 March 2026), and synthetic ones for missing times and rounding.

| File | Function(s) | Case input | Expected |
| --- | --- | --- | --- |
| `night/fixtures/night.json` | `fridayPhase`, `tonightMidnight`, `tonightLastThird` (`tonightNight`, `midnightOfNight`, `lastThirdOfNight`, `localNoon`) | `function`, `now`, `timeZone`, `times` (local date → `{fajr, maghrib}`, either `null`, or `null`) | `"night"`, `"day"` or `null`; an instant or `null`; `{start, end}` or `null` |

`night/exit.md` specifies when the Asr or Isha under way leaves its time, on the iOS prayer screen. It has no PWA
counterpart and no fixture file; AthkarCore's `PrayerExitTests` cover its cases.

## Deck definition

`sessions/deck-definition.md` describes the adhkar, ruqyah and «سور» decks and the «أذكار النوم» and «الصلاة على النبي ﷺ» reading decks (§12) (items, counters, long-order, lock/advance, swipe, completion, reset, copy keys) so the Android `DeckScreen` can be built from the same description (NATIVE_APP_PLAN.md §9.2). `sessions/tasbih.md` describes the «مسبحة» counter (counting, phrases, target, day and reset) and where the native app differs from the PWA.
