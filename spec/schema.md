# Local schema

This file specifies the native apps' SQLite database (NATIVE_APP_PLAN.md §6). iOS implements it with GRDB
migrations in `ios/AthkarCore/Sources/AthkarCore/Storage/AppDatabase.swift`. Android will implement the final schema
here when Android development starts (§9.2). A test (`StorageSchemaTests`) checks that every table, column, type,
nullability and primary key below matches what the migrations create, and that the migrations applied are the ones
listed below. Update this file in the same commit as any migration.

## Conventions

- **Types** are SQLite declared types, written exactly as in the `CREATE TABLE` statements.
- **Local dates** are `TEXT` in the form `YYYY-MM-DD`, as the PWAs' `localDateKey` writes them. A local date is a
  civil date in the device's zone at the time of the event. A `CHECK (… GLOB …)` enforces the shape. Writers only
  store real calendar days.
- **Instants** are `TEXT` in the form `YYYY-MM-DDTHH:MM:SS.sssZ`, in UTC with exactly three fraction digits, as JS
  `Date.prototype.toISOString()` writes them. Sub-millisecond precision is truncated, not rounded, as in JS. The
  backup envelope uses the same form. A `CHECK (… GLOB …)` enforces the shape. Text order is time order.
- **Booleans** are `INTEGER` 0 or 1.
- **Enumerations** are `TEXT`. The allowed values are listed in the notes and enforced by `CHECK`.
- **JSON** values are `TEXT` holding one JSON value (object, array, string, number or boolean).
- **Foreign keys** are enforced (`PRAGMA foreign_keys = ON`).
- **WAL** is the journal mode on disk.
- The schema uses no SQLite features newer than 3.8 (no `STRICT`, no JSON1), so any Android API level can
  implement it.

## Migrations

- Migrations are numbered `v1`, `v2`, … and applied in order. On iOS the number is the GRDB `DatabaseMigrator`
  identifier. On Android it is the Room/SQLDelight schema version.
- They are forward-only. There are no down-migrations, and a migration never changes once it has shipped in a
  build that reached any user. A change is always a new migration.
- Each migration ships with a test that opens a database seeded at the previous version and checks the data
  survives (MOBILE_APP_PLAN.md §17).
- A new migration updates this file: the table sections, the migration list below, and the backup mapping if
  it is affected.

| Migration | Contents |
| --- | --- |
| `v1` | The tables under "Tables (migration v1)", and `location_profiles` with at most one row (`CHECK (id = 1)`), which v7 rebuilds. |
| `v2` | `ruqyah_sura_days`: the ruqyah PWA's per-sura completions (`ruqyah-suwar-v1`). |
| `v3` | `suwar_page_reads` and `suwar_sura_days`: the athkar PWA's «سور» (`athkar-suwar-v1`). |
| `v4` | `tasbih_counts`: the athkar PWA's «مسبحة» (`athkar-tasbih-v1`). |
| `v5` | `prayer_records`: the native prayer tracker ([`tracker/tracker.md`](tracker/tracker.md)). |
| `v6` | `reading_item_progress` and `reading_days`: the reading decks «أذكار النوم» and «الصلاة على النبي ﷺ» (`athkar-sleep-v1`, `athkar-salawat-v1`). |
| `v7` | `location_profiles` rebuilt for several saved cities with an `active` flag; the v1 row becomes the active city. |
| `v8` | `reading_item_progress` and `reading_days` rebuilt with the decks «أذكار الاستيقاظ» (`waking`) and «أذكار بعد الصلاة» (one for each prayer) in their `deck` check; every row is kept. |

## Tables (migration v1)

### `settings`

This table stores key/value settings for appearance and deck preferences (mirrored in the backup envelope) and
for the calculation profile (`CalculationSettings`, spec/prayer-times/README.md).

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `key` | TEXT | no | PK | See keys below. |
| `value_json` | TEXT | no | | JSON value. |
| `origin` | TEXT | no | | `native`, `athkar-pwa`, `ruqyah-pwa`: who wrote the row. Used only for import precedence. |
| `updated_at` | TEXT | no | | Instant. |

| Key | JSON value | Default when absent | PWA source |
| --- | --- | --- | --- |
| `theme` | `"system"` \| `"light"` \| `"dark"` | `"system"` | `athkar-theme` / `ruqyah-theme` |
| `colour_theme` | `"classic"` \| `"navy"` \| `"amoled"` | `"classic"` | `athkar-colour-theme` (the colours: «الكلاسيكي», «الأزرق» or «أسود»; `"amoled"` is black in the dark appearance and the classic colours in the light one) |
| `text_size` | `"small"` \| `"medium"` \| `"large"` | `"medium"` | `athkar-reading-text-size` / `ruqyah-text-size` |
| `line_spacing` | `"compact"` \| `"comfortable"` \| `"wide"` | `"comfortable"` | `athkar-line-spacing` / `ruqyah-line-spacing` |
| `haptics` | boolean | `true` | `athkar-haptics` / `ruqyah-haptics` ≠ `"off"` |
| `long_order` | `"last"` \| `"original"` | `"original"` | `athkar-long-order-v1` |
| `long_order_prompt_answered` | boolean | `false` | `athkar-long-order-prompt-v1` |
| `home_prayer_row` | boolean | `true` | none (native only: the home header shows the prayer row, or the title when `false`) |
| `advance_unfinished` | boolean | `false` | `athkar-advance-unfinished-v1 === "on"` («التنقل دون إكمال العدد»: «التالي» and a forward swipe leave an unfinished card in every deck, without counting it) |
| `calculation_method` | `"mwl"` \| `"umm-al-qura"` \| `"egyptian"` \| `"karachi"` \| `"north-america"` (the PWA's five), or a native-only adhan-swift preset: `"dubai"` \| `"moonsighting-committee"` \| `"kuwait"` \| `"qatar"` \| `"singapore"` \| `"tehran"` \| `"turkey"` | `"mwl"` (the key's default and what a backup exports while unset; the app calculates an unset method as `"umm-al-qura"`, or `"mwl"` beyond 48° N/S: `CalculationMethod.unsetDefault`) | `athkar-reminders-v2.calculationMethod` |
| `asr_school` | `"standard"` \| `"hanafi"` | `"standard"` | `athkar-reminders-v2.asrSchool` |
| `high_latitude_rule` | `"twilight-angle"` \| `"middle-of-the-night"` \| `"seventh-of-the-night"` | `"twilight-angle"` | none (the PWA's fixed clamp is the twilight-angle rule) |
| `prayer_adjustments` | `{"fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha"}`, whole minutes each | all `0` | none |
| `hijri_offset` | integer days | `0` | none |
| `ramadan_isha` | `"automatic"`, `"calculated"`, `"maghrib-90"` or `"maghrib-120"`: Isha on the days the shown Hijri date counts as Ramadan (`RamadanIsha`) | `"automatic"` (Umm al-Qura's 120 minutes after Maghrib; every other method unchanged) | none (native only) |
| `ramadan_reminders` | `{"iftar", "suhoor", "eid"}`, booleans: «منبه الإفطار» 30 minutes before Maghrib and «منبه السحور» 60 before Fajr in Ramadan, «منبه العيد» 30 before sunrise on 1 Shawwal and 10 Dhu al-Hijjah (`RamadanReminders`) | all `false` | none (native only) |
| `exit_reminders` | `{"asr"?, "midnight"?}`, minutes 0 … 120: «قبل اصفرار الشمس» and «قبل منتصف الليل», a key only for a reminder that is on (`ExitReminders`, `spec/night/exit.md`) | `{}` (both off) | none (native only) |
| `adhkar_follow_ups` | `{"count", "interval", "alarm"}`: «إعادة التذكير», how many times (0 … 10; `0` is off) an adhkar reminder comes again while its period is not complete, the minutes between them (5 … 240), and whether they ring as alarms on iOS 26 and later (`AdhkarFollowUps`) | `{"count": 0, "interval": 30, "alarm": false}` (off) | none (native only) |
| `adhan_sound` | `"system"` \| `"takbeer"` \| `"full"` | `"system"` | none (native only: «صوت الأذان», the sound of a prayer's reminder at its adhan, `AdhanSound`: the system sound, the takbeer of Sheikh Nasser Al-Qatami's adhan, or the takbeer with the whole adhan played in the app, Fajr excepted. Other than `system`, a prayer's reminder set before its adhan also gets one at the adhan, `ReminderPlanner`) |
| `prayer_alarm` | boolean: «منبّه» in «تنبيهات الصلاة», each prayer's reminder rings as an AlarmKit alarm on iOS 26 and later instead of arriving as a notification | `false` | none (native only) |
| `prayer_activity` | integer 0–120: «عدّاد الصلاة», the minutes before each adhan its Live Activity appears on iOS 26 and later, until the iqama; `0` is off (`PrayerActivityItem`) | `0` | none (native only) |
| `qada_owed` | integer 0–999: «أيام القضاء», the fasts the user owes. Never in the diagnostics | `0` | none (native only) |
| `iqama_delays` | `{"fajr", "dhuhr", "asr", "maghrib", "isha"}`, whole minutes 0–60 from each adhan to its iqama; `0` shows no iqama | Fajr `25`, Dhuhr `20`, Asr `20`, Maghrib `10`, Isha `20` (the Saudi Ministry of Islamic Affairs' waits, `IqamaDelays`) | none (native only) |
| `suwar_selected_sura` | a sura ID of the suwar pack | `"kahf"` (a stored ID the pack no longer has reads as its first sura) | `athkar-suwar-v1.selected` |
| `tasbih_selected` | a preset ID, or `"c:"` and a saved phrase | `"subhan"` (a key that is neither a preset nor a saved phrase reads as `"subhan"`) | `athkar-tasbih-v1.selected` |
| `tasbih_target` | integer 1–9999, or `0` for «بلا هدف» (the PWA's `null`) | `33` (any other value reads as `33`) | `athkar-tasbih-v1.target` |
| `tasbih_custom_phrases` | array of saved phrases, newest first | `[]` (phrases past the eighth, or that clean to nothing or repeat an earlier one or a preset, are dropped on read) | `athkar-tasbih-v1.custom` |

Apply defaults when reading settings, and never write them. A row exists only after the user or an import sets a
value. This keeps rows the app created from overriding an onboarding import.

### `content_installs`

This table records the installed version of each bundled content pack (§5.4). It holds nothing the user did or
chose, so «حذف كل البيانات» keeps it and no backup carries it ("Delete all data").

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `pack_id` | TEXT | no | PK | Pack key in `content/manifest.json` (`adhkar`, `ruqyah`). |
| `version` | TEXT | no | | Semantic version from the manifest. |
| `checksum` | TEXT | no | | Lowercase hex SHA-256 of the pack file (manifest `sha256`). |
| `installed_at` | TEXT | no | | Instant. |

### `adhkar_days`

This table stores one row per (date, period) whose adhkar session is complete. It replaces the PWA's 7-entry
`history`.

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `local_date` | TEXT | no | PK 1 | Local date. |
| `period` | TEXT | no | PK 2 | `morning`, `evening`. |
| `completed_at` | TEXT | yes | | Instant. Null when unknown: a PWA history entry or manual completion without a time. |
| `completion_origin` | TEXT | no | | `counters` (every counted item reached its target), `manual` (the PWA's `manualCompletion`), `import` (a backup file's history entry, which does not say how). |

### `adhkar_item_progress`

This table stores each item's tap counts and chosen targets for each (date, period). Today's rows hold the live
counters. The PWA's `rollStateToDate` collapses past days to booleans. This table keeps their rows.

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `local_date` | TEXT | no | PK 1 | Local date. |
| `period` | TEXT | no | PK 2 | `morning`, `evening`. |
| `item_id` | TEXT | no | PK 3 | Content ID (`morning-NN`, `evening-NN`), immutable once shipped. |
| `count` | INTEGER | yes | | Raw tap count, ≥ 0. Not clamped: it may exceed the target. Null means no count recorded (the item has a chosen target but no `progress` entry) and reads as 0. |
| `target` | INTEGER | yes | | Chosen target, ≥ 0. Null means the item's default. A value that is not one of the item's `targetOptions` also means the default, as in `targetForState`. |
| `updated_at` | TEXT | no | | Instant. |

The table has `CHECK (count IS NOT NULL OR target IS NOT NULL)`. A row with neither is deleted instead.

The rows for one (date, period) are exactly the union of the PWA's `progress[period]` and `targets[period]`
maps. `target` is stored per day, so changing a target tomorrow does not rewrite yesterday.

### `ruqyah_days`

This table stores one row per local date on which every ruqyah segment was completed (`ruqyah-daily-v1.history`).

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `local_date` | TEXT | no | PK | Local date. |
| `completed_at` | TEXT | no | | Instant. |
| `completion_origin` | TEXT | no | | `counters`, `import`. Ruqyah has no manual completion. |

### `ruqyah_segment_progress`

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `local_date` | TEXT | no | PK 1 | Local date. |
| `segment_id` | TEXT | no | PK 2 | Segment ID from the ruqyah pack (`qaf-1-8` … `nas-1-6`). |
| `count` | INTEGER | no | | Repetitions read, 0 … the segment's `repeat`. |
| `updated_at` | TEXT | no | | Instant. |

### `reminder_rules`

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `id` | TEXT | no | PK | Stable. The two adhkar rules use their kind as ID. Other rules use a generated ID. |
| `kind` | TEXT | no | | `adhkar_morning`, `adhkar_evening`, `prayer`, `personal`. |
| `prayer_key` | TEXT | yes | | `fajr`, `dhuhr`, `asr`, `maghrib`, `isha`. Set for prayer-relative rules. |
| `offset_minutes` | INTEGER | yes | | Minutes after (negative: before) the prayer. Set if and only if `prayer_key` is set. |
| `local_time` | TEXT | yes | | `HH:MM`, 00:00 … 23:59, for fixed-time rules. Set if and only if `prayer_key` is null. |
| `weekday_mask` | INTEGER | no | | 0 … 127. Bit *n* is weekday *n* + 1 in `Calendar` numbering (bit 0 Sunday … bit 6 Saturday). 127 means every day. |
| `enabled` | INTEGER | no | | Boolean. |
| `updated_at` | TEXT | no | | Instant. |

Checks:

- `kind NOT IN ('adhkar_morning', 'adhkar_evening') OR id = kind`, so there is at most one rule per adhkar
  period.
- `(prayer_key IS NULL) = (offset_minutes IS NULL)`.
- `(prayer_key IS NULL) <> (local_time IS NULL)`.
- `local_time GLOB '[01][0-9]:[0-5][0-9]' OR local_time GLOB '2[0-3]:[0-5][0-9]'`.

The adhkar rules default to `fajr` + 60 and `asr` + 60, which reproduces the PWA's fixed offsets.

### `reminder_state`

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `rule_id` | TEXT | no | PK | `REFERENCES reminder_rules(id) ON DELETE CASCADE`. |
| `last_shown_local_date` | TEXT | no | | Local date. The last day the rule's notification was shown (`athkar-reminders-v2.lastShown`), needed for the 15-minute catch-up. No row means never shown. |

## Tables (migration v2)

### `ruqyah_sura_days`

This table stores one row per local date and ruqyah sura completed on it (`ruqyah-suwar-v1`: `completedAt` for
today, `history` for earlier days). A sura is the segments whose IDs share its prefix (`qaf`, `jinn`, `takwir`,
`kafirun`, `nas`), as `RUQYAH_SUWAR` groups the pack.

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `local_date` | TEXT | no | PK 1 | Local date. |
| `sura_id` | TEXT | no | PK 2 | The sura's segment-ID prefix. |
| `completed_at` | TEXT | no | | Instant. When the sura's segments first all reached their `repeat` that day. |

## Tables (migration v3)

### `suwar_page_reads`

This table stores one row per local date and «سور» page marked read on it (`athkar-suwar-v1.read`). Page IDs are
unique across the suwar pack, so the row's key uses the page ID without the sura ID.

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `local_date` | TEXT | no | PK 1 | Local date. |
| `sura_id` | TEXT | no | | The pack's sura ID (`kahf`, `yasin`, `saffat`, `waqiah`, `mulk`). |
| `page_id` | TEXT | no | PK 2 | The pack's page ID. |
| `read_at` | TEXT | no | | Instant. When the page was first marked read that day. |

### `suwar_sura_days`

This table stores one row per local date and «سور» sura completed on it (`athkar-suwar-v1`: `completedAt` for
today, `history` for earlier days).

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `local_date` | TEXT | no | PK 1 | Local date. |
| `sura_id` | TEXT | no | PK 2 | The pack's sura ID. |
| `completed_at` | TEXT | no | | Instant. When the sura's last page was read that day. |

## Tables (migration v4)

### `tasbih_counts`

This table stores one row per local date and «مسبحة» phrase counted on it (`athkar-tasbih-v1`: `counts` and
`firstUse` for today, `history` for earlier days). A phrase whose count goes back to zero has no row.

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `local_date` | TEXT | no | PK 1 | Local date. |
| `phrase_key` | TEXT | no | PK 2 | A preset ID (`subhan`, `hamd`, `takbir`, `tahlil`, `istighfar`, `subhan-bihamdih`, `hawqala`, `salawat`), or `c:` and a saved phrase (at most 60 UTF-16 code units). 1–62 characters. |
| `count` | INTEGER | no | | 1–99999 (`tasbihMaxCount`). |
| `first_use` | INTEGER | no | | The phrase's place in the day's order of first counts (`firstUse`), from 1; unique within the date. |
| `updated_at` | TEXT | no | | Instant. |

## Tables (migration v5)

### `prayer_records`

This table stores the prayer tracker's records. It is the `prayer_logs` table of MOBILE_APP_PLAN.md §11, trimmed to
the 1.0 fields, with the Friday choice. It has one row per calculation date and prayer, which is the occurrence's
identity. The rules are in [`tracker/tracker.md`](tracker/tracker.md). The PWAs have no tracker, so no PWA key maps
to it.

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `calculation_date` | TEXT | no | PK 1 | Local date: the day the user recorded the prayer on (Today, or the calendar's day). |
| `prayer_key` | TEXT | no | PK 2 | `fajr`, `dhuhr`, `asr`, `maghrib`, `isha`. |
| `zone_id` | TEXT | no | | IANA zone of the device when the row was created. Never rewritten. |
| `scheduled_at` | TEXT | yes | | Instant: the prayer's calculated time when the row was created. Null when it could not be calculated (no location, polar day or night, a clamped Asr). Never rewritten. |
| `profile_version` | TEXT | no | | The calculation profile when the row was created, as `CalculationSettings.profileVersion` writes it (`umm-al-qura/standard/twilight-angle/0,0,0,0,0,0`). Never rewritten. |
| `state` | TEXT | no | | `unrecorded`, `prayed`, `not_applicable`. |
| `timing` | TEXT | yes | | `on_time`, `late`, `made_up`, chosen by the user; only on `prayed`. |
| `noon_prayer` | TEXT | yes | | `dhuhr`, `jumuah`: which noon prayer a Friday's Dhuhr slot records; only on a `prayed` Dhuhr on a Friday. Null when the user did not say. |
| `logged_at` | TEXT | yes | | Instant the current state was set. Null exactly when `state` is `unrecorded`. |
| `updated_at` | TEXT | no | | Instant. |

Checks:

- `timing IS NULL OR state = 'prayed'`.
- `noon_prayer IS NULL OR (state = 'prayed' AND prayer_key = 'dhuhr' AND strftime('%w', calculation_date) = '5')`.
- `(logged_at IS NULL) = (state = 'unrecorded')`.
- `zone_id` and `profile_version` are not empty.

The primary key makes every write idempotent. `PrayerRecordRepository.apply(_:to:context:)` reads the row, runs the
transition and writes the result in one transaction, so "record as prayed" sent twice stores one row.

Prayer records are not in backup envelope v1 or the transfer code. A format 1 export leaves them out, and a format 1
import never touches them. Envelope format 2 carries them with their metadata ("Backup envelope format 2" below).

## Tables (migration v7)

### `location_profiles`

This table stores the saved cities. Migration v1 created it with at most one row (`CHECK (id = 1)`); v7 rebuilds it
for several, keeps the v1 row as the active city, and adds the `list` source. Whenever a city is saved, exactly one is
active: the prayer times, the reminders and the lock-screen widget follow it. A partial unique index allows at most one
active row and at most one `device` row; the writers (`LocationRepository`) keep one active.

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `id` | INTEGER | no | PK | Row ID, in the order the cities were added. The list shows them in this order. |
| `label` | TEXT | yes | | User-facing name, if any. A city picked from the bundled list carries its name. Null shows the nearest bundled city. |
| `latitude` | REAL | no | | −90 … 90, rounded to 2 decimals before storage (§7.4). |
| `longitude` | REAL | no | | −180 … 180, rounded to 2 decimals before storage (§7.4). |
| `zone_id` | TEXT | yes | | IANA zone. Null means the device's current zone, the only 1.0 behaviour. |
| `source` | TEXT | no | | `device` («الموقع الحالي», the one-shot location; at most one row), `manual` (typed coordinates), `list` (the bundled city list), `import`. |
| `active` | INTEGER | no | | Boolean. Exactly one row is 1 while any row exists. |
| `updated_at` | TEXT | yes | | Instant the coordinates were obtained. Null if unknown (a PWA location without `updatedAt`). |

Rounding is JavaScript/Kotlin `Math.round(x × 100) / 100`, computed as `floor(x × 100 + 0.5) / 100` in IEEE
doubles. Exact halves go toward +∞, so `-33.865` becomes `-33.86` and `33.865` becomes `33.87`.

- A new device fix replaces the coordinates of the `device` row, or adds it, and activates it, so «الموقع الحالي»
  never piles up rows.
- Any other city whose coordinates a saved city other than the `device` row already has activates that city instead
  of adding a copy.
- Deleting the active city activates the first remaining one (lowest `id`), if any.

## Tables (migration v8)

Both tables came with v6; v8 rebuilt them.

### `reading_item_progress`

This table stores one row per reading deck, local date and item counted on it (`athkar-sleep-v1.counts`,
`athkar-salawat-v1.counts` for today). The rules are in [`sessions/deck-definition.md`](sessions/deck-definition.md) §12 and §13. The after-prayer decks' date turns at Fajr.

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `deck` | TEXT | no | PK 1 | `sleep`, `salawat`, `waking`, `after-fajr`, `after-dhuhr`, `after-asr`, `after-maghrib`, `after-isha`. |
| `local_date` | TEXT | no | PK 2 | Local date. |
| `item_id` | TEXT | no | PK 3 | The pack's item ID (`sleep-01`, `salawat-02`). |
| `count` | INTEGER | no | | ≥ 0. Readers clamp it to the item's target in the installed pack. |
| `updated_at` | TEXT | no | | Instant. |

### `reading_days`

This table stores one row per reading deck and local date recorded complete (`completedAt` for today, `history` for
earlier days).

| Column | Type | Null | Key | Notes |
| --- | --- | --- | --- | --- |
| `deck` | TEXT | no | PK 1 | `sleep`, `salawat`, `waking`, `after-fajr`, `after-dhuhr`, `after-asr`, `after-maghrib`, `after-isha`. |
| `local_date` | TEXT | no | PK 2 | Local date. |
| `completed_at` | TEXT | no | | Instant. When every counted card of the deck first reached its target that day. |

## Future tables (not in v7)

- 1.0, added by later slices' migrations: `notification_audit` (redacted).
- 1.1: `not_applicable_ranges`, `favorites`, `optional_practices`, and the 1.1 tracker fields (`prayer_records`
  make-up link, modifiers, entry source).

## Invariants

- An adhkar period is complete for a date if and only if an `adhkar_days` row exists. Writers update the row to
  match the counters and manual completion.
- Readers clamp counters to the effective target, exactly as `countForState` does: floor, then
  `min(count, target)`. Storage keeps raw counts.
- A `review`-kind item never takes part in completion (`periodCountersComplete`).
- Rollover is a pure function of `local_date`. Nothing is deleted at midnight.
- A ruqyah date is complete if and only if a `ruqyah_days` row exists.
- A ruqyah sura is recorded complete on a date if and only if a `ruqyah_sura_days` row exists. Today's chip «✓»
  comes from the counters (the PWA's `suraIsComplete`). The row keeps the completion time. A sura that is complete
  by its counters but has no row takes today's `ruqyah_days` time, in memory only (`backfillSuwarCompletions`). If
  there is no day row either, it has no time.
- A «سور» page is read on a date if and only if a `suwar_page_reads` row exists, and a page ID the current pack does
  not have is ignored on read. A sura is complete on a date when every page the current pack has for it is read. Its
  `suwar_sura_days` row records when, and counts the date as history. The app writes the row with the read that
  completes the sura (keeping a row already there) and deletes it with any of its pages, so the two agree while the
  pack keeps its page IDs. After a pack changes them, a sura can be complete with no row, and so show no time. A
  sura can also keep a row with pages unread. Such a row still makes «سور» resettable, and its recorded time is the
  one shown once every page is read. The PWA drops such a `completedAt` when it loads (`normalizeSuwarState`).
- A prayer occurrence `(calculation_date, prayer_key)` has at most one `prayer_records` row. No row and a row with
  `unrecorded` both mean that nothing is recorded. That is neutral, never missed. Commands never delete a row.
  `unrecord`, an undo and clearing a day set it back to `unrecorded` and keep its metadata (`zone_id`,
  `scheduled_at`, `profile_version`), which no write ever changes. Only `PrayerRecordRepository.delete(_:)` with a
  `HistoryRemoval` deletes rows, and no section's scoped reset calls it.
- A reading deck is complete on a date if and only if a `reading_days` row exists. The app writes the row with the
  count that completes the deck (keeping a row already there) and deletes it with any card reset of that date, so
  completion follows the counters. A count for an item the installed pack does not have, or for an uncounted card, is
  ignored on read.
- A «مسبحة» phrase is counted on a date if and only if a `tasbih_counts` row exists, with a count of at least 1.
  A date holds at most one key per phrase as `tasbihIdentity` reads it. A saved phrase that matches an earlier
  spelling's counts takes them over (`canonicalTasbihDays`). The stored keys are already the cleaned spelling, so
  the PWA's load-time key migration has nothing to do.

## Session state bridge

The session rules use the PWA's `athkar-progress-v2` shape (`SessionState`). `AdhkarSessionStore` converts
between that shape and the adhkar tables. The rules and their fixtures define the contract.

**Load** (`load(date:)`) builds the state for one local date:

- `progress[p]` and `targets[p]` contain numbers from that date's `adhkar_item_progress` rows. Include only
  non-null `count` values in `progress[p]` and non-null `target` values in `targets[p]`.
- Set `completedAt[p]` to the `adhkar_days` row's `completed_at`. Use null when no such row exists or its value is null.
- `manualCompletion[p]` is true if and only if the row's `completion_origin` is not `counters`. An `import` row
  on the loaded date comes from a file whose `today.date` was ahead of this device (exported just after midnight,
  or in a zone further east). The file records only that the period was complete, which the PWA represents as a
  manual completion. If the store loaded it as incomplete, the next save would delete it.
- Set `history` to every earlier date with an `adhkar_days` row, newest first, without a count or date-window
  limit. A period is `true` if and only if it has a row, and `morningAt`/`eveningAt` is that row's `completed_at`.
  Native SQL history is unbounded. The PWA rules separately normalize and roll stored history over 31 local
  dates. Envelope-v1 export separately caps history at seven entries. Neither policy prunes SQL rows.

**Save** (`save(_:)`) makes the rows for `state.date` match the state, in one transaction:

- Upsert or delete item rows to match the union of `progress[p]` and `targets[p]`. Unchanged rows keep their
  `updated_at`.
- Store an `adhkar_days` row for each period if and only if the rules call it complete (`isComplete`). Set its
  origin to `counters` unless `manualCompletion` is true. A manual completion keeps an existing `import` origin.
  Otherwise, set the origin to `manual`.
- Do not write `history`. The store wrote earlier days' rows when those dates were current.

Saving and then loading returns the same state except for the shapes below, which the tables cannot store. The
store reduces each shape to the values the rules read, so `count(for:)`, `target(for:)`, `isComplete`, and deck
order remain unchanged:

- For a counter that is not a non-negative integer number (a string, boolean, fraction, negative, or non-finite
  value), store `floor(Number(value))`. Drop it if the result is not a finite number ≥ 0. Store a counter above
  2^53 − 1 as 2^53 − 1, far above every target.
- After applying `Number()`, store a target if the result is an integer number ≥ 0. Otherwise, drop it. A
  non-integer cannot match a target option, so it already means the default.
- If `progress[p]` or `targets[p]` is an array rather than an object, it has only index keys, which match no
  content item ID. Store no entries.
- Drop `completedAt[p]` when its period is incomplete (a stale stamp, which syncing clears). Store it as null if it
  is not an ISO-8601 UTC instant.
- Do not store a history entry when `morning` and `evening` are both false (the PWA rolls one over for a day with
  nothing complete). The entry is absent after load.
- If history has more than one entry for a date or lists entries out of newest-first order, load returns one
  entry per date, newest first.

**Scoped reset** (`save(_:removing:)`) is the PWA's `resetWeek` / `resetEverything`. The caller first resets the
state with `SessionState.resetWeek(now:timeZone:)` or `resetEverything()`. Then, in one transaction, the store
deletes every `adhkar_item_progress` and `adhkar_days` row that the `HistoryRemoval` covers, and saves the state
as `save(_:)` does:

- `.week(endingAt: now, in: zone)` covers `recentDates(7)`: today and the six local dates before it.
  `.all` covers every date.
- Both periods are reset together, as in the PWA. Earlier days lose all their rows in scope, including counts and
  chosen targets. Today keeps only its chosen targets, which `resetDay` does not clear.
- The store deletes and re-saves rows in one transaction. It never deletes history while today's counters survive,
  or today's counters while history survives.
- The day reset (`resetDay`) is a plain `save(_:)`. It deletes no history.
- The confirmation copy counts recorded days with `AdhkarRepository.completedDayCount(removal, before: today)`.
  That is the number of distinct earlier dates in scope with an `adhkar_days` row. Native history is unbounded,
  so for «كل شيء» this can be more than the PWA's 7.

`AdhkarRepository.deleteRecords(from:through:)` remains as a repository operation. The app's resets do not use
it.

### Ruqyah counters and reset

The ruqyah deck reads `RuqyahProgress` (`counts(on:)`, each clamped to `0…repeat` on read), today's
`ruqyah_days` row and today's `ruqyah_sura_days` rows (`suraDays(on:)`).

- **Counting.** `setCount(_:for:on:completingSura:completingDayAt:at:)` upserts the segment row and, in the same
  transaction, writes what the reading completes, as the PWA's `applyOp` does:
  - When the reading completes its sura, it inserts that sura's `ruqyah_sura_days` row for the date.
  - When it completes every segment, it inserts today's `ruqyah_days` row with `completion_origin = counters`.
  - It never replaces either row, so the first completion time stays, as in the PWA.
- **Segment reset.** `resetSegment(_:of:on:)` sets the segment's `count = 0` and deletes its sura's
  `ruqyah_sura_days` row for the date, in one transaction (`resetSegment`). The `ruqyah_days` row stays.
- **Scoped reset.** `resetCounts(on:removing:)` runs in one transaction:
  - It sets every non-zero count of that date to 0 and deletes that date's `ruqyah_sura_days` rows
    (`resetDayProgress`, `clearDay`). The count rows are kept.
  - With `.week(...)` or `.all`, it also deletes the `ruqyah_days` and `ruqyah_sura_days` rows in scope, today
    included.
  - With no removal (تقدم اليوم, or «بدء رقية جديدة» in the completion dialog), today's `ruqyah_days` row
    stays. Today remains recorded complete.
- **Confirmation copy.** The confirmation copy uses `recordedDayCount(removal, before: today)`. It counts the
  distinct dates in scope with a `ruqyah_days` row, today included, together with the earlier dates with a
  `ruqyah_sura_days` row, as the PWA's `historyDates` counts them. Today's completed suras are today's progress,
  not history. `dayCount(removal)` still counts `ruqyah_days` rows alone.

### Suwar reads and reset

The «سور» section reads today's `suwar_page_reads` (`readPages(on:)`) and `suwar_sura_days` (`suraDays(on:)`).

- **Reading.** `markRead(_:of:on:completingSura:at:)` inserts the page's row and, in the same transaction, writes
  what the read completes, as the PWA's `markPageRead` does. When the read completes its sura, it also inserts that
  sura's `suwar_sura_days` row for the date. It never replaces either row, so the first time stays.
- **Page reset.** `unmarkRead(_:of:on:)` deletes the page's row and its sura's `suwar_sura_days` row for the date,
  in one transaction (`resetSuraPage`).
- **Scoped reset.** `reset(on:removing:)` runs in one transaction:
  - It deletes that date's `suwar_page_reads` and `suwar_sura_days` rows (`resetSuwarProgress`).
  - With `.week(...)` or `.all`, it also deletes both tables' rows in scope (`deleteSuwarHistory`).
  - With no removal (تقدم اليوم), earlier days keep their rows.
- **Confirmation copy.** `recordedDayCount(removal, before: today)` counts the distinct earlier dates in scope with
  a `suwar_sura_days` row, as the PWA counts `suwarState.history`. Today's completed suras are today's progress.
- `suwar_selected_sura` is a preference. No reset changes it.

### Reading decks

The reading decks read today's `reading_item_progress` (`counts(deck, on:)`) and `reading_days` row
(`day(deck, on:)`).

- **Counting.** `setCount(_:for:in:on:completingDayAt:at:)` upserts the item's row and, when the count completes the
  deck, inserts today's `reading_days` row in the same transaction. It never replaces the day row.
- **Card reset.** `resetItem(_:in:on:)` sets the item's `count = 0` and deletes the date's `reading_days` row, in one
  transaction.
- **Scoped reset.** `reset(deck, on:removing:)` runs in one transaction:
  - It deletes that date's `reading_item_progress` rows and `reading_days` row for the deck.
  - With `.week(...)` or `.all`, it also deletes both tables' rows of the deck in scope.
  - With no removal (تقدم اليوم), earlier days keep their rows.
- **Confirmation copy.** `recordedDayCount(deck, removal, before: today)` counts the earlier dates in scope with a
  `reading_days` row for the deck.

### Tasbih counts and reset

The «مسبحة» section reads today's `tasbih_counts` in `first_use` order (`counts(on:)`).

- **Counting.** `setCount(_:for:on:at:)` sets the phrase's count for the date (`setTasbihCount`). A phrase counted
  for the first time that day takes the next `first_use`. A count of zero (an undo to zero, or the phrase's reset)
  deletes the row, so its next count puts it last again. The app never writes a count above 99999.
- **Phrases.** `savePhrases(_:selected:adopting:at:)` writes `tasbih_custom_phrases` and `tasbih_selected` in one
  transaction, as the PWA stores them in one value. A phrase saved in a new spelling of one whose counts remain
  (a deleted phrase keeps its counts) adopts those counts. On every date, the earlier key's row moves to the new
  key. A date that already counts the new key sums the two, up to 99999, and keeps the earlier `first_use`.
  Deleting a saved phrase keeps its counts. The target is `tasbih_target`, written alone.
- **Scoped reset.** `reset(on:removing:)` runs in one transaction:
  - It deletes that date's rows (`resetTasbihProgress`).
  - With `.week(...)` or `.all`, it also deletes the rows in scope (`deleteTasbihHistory`).
  - With no removal (تقدم اليوم), earlier days keep their rows.
- **Confirmation copy.** `recordedDayCount(removal, before: today)` counts the distinct earlier dates in scope with
  a row, as the PWA counts `tasbihState.history`. Today's counts are today's progress.
- `tasbih_selected`, `tasbih_target` and `tasbih_custom_phrases` are preferences. No reset changes them.
- A stored date later than today (the clock moved back) is not merged into today, as for the other sections. Each
  date reads its own rows. The PWA sums such days into today's counts (`rollTasbihStateToDate`).

## Backup import (envelope v1)

Import validates the whole file first. It rejects everything that `spec/backup/envelope-v1.schema.json` and
`tools/backup-validate.mjs` reject:

- a file that is not UTF-8 (one leading BOM is ignored) or not one JSON document;
- unknown keys at any depth;
- `null` for an optional section or key;
- sections not allowed for `meta.app`. An athkar-pwa file requires `adhkar`, `reminders` and `preferences` and
  has no `ruqyah`. A ruqyah-pwa file requires `ruqyah` and `preferences` and has no `adhkar` or `reminders`;
- `longOrder`/`longOrderPromptAnswered` present in a ruqyah file or missing from an athkar file;
- dates that are not calendar days (years 0000–9999, proleptic Gregorian), and instants that are not real UTC
  times;
- adhkar history that is not strictly newest-first, has more than 7 entries, or has an entry on or after
  `adhkar.today.date`;
- more than 365 ruqyah history entries, or any entry after `ruqyah.today.date`;
- item or segment IDs containing U+0000, which SQLite would store truncated;
- counts or targets that are negative, non-finite, or above 2^53 − 1 (`Number.MAX_SAFE_INTEGER`).

Import reads the JSON the way `JSON.parse` does. A duplicate key keeps its last value, a number below the
`Double` range is 0, and a lone surrogate escape is a string (U+FFFD in Swift).

Import then merges the file in one transaction, so a file that fails validation changes nothing. Imported rows
get `updated_at = meta.exportedAt`, which makes import deterministic.

### Mapping

| Envelope | Rows |
| --- | --- |
| `adhkar.today.progress[p]`, `targets[p]` | `adhkar_item_progress` (`today.date`, p, item). One row per key in either map. `count` is the progress value floored (null if the item only has a target). `target` is the target value; a non-integer target is dropped, since it can never match an option and so already means the default. |
| `adhkar.today.manualCompletion[p]` = true | `adhkar_days` (`today.date`, p), `completion_origin = manual`, `completed_at = completedAt[p]` (may be null). |
| `adhkar.today`, not manual, counters complete | `adhkar_days` (`today.date`, p), `completion_origin = counters`, `completed_at = completedAt[p]` (may be null). "Counters complete" is `SessionState.countersComplete` (the PWA's `periodCountersComplete`) evaluated on the file's `progress`/`targets` against the installed adhkar pack. |
| `adhkar.today`, neither | No `adhkar_days` row. A `completedAt[p]` without complete counters or manual completion is dropped. |
| `adhkar.history[]`, `morning`/`evening` = true | `adhkar_days` (`date`, p), `completion_origin = import`, `completed_at = morningAt`/`eveningAt`. History booleans are trusted: they were judged against the content of their day. |
| `ruqyah.today.counts` | `ruqyah_segment_progress` (`today.date`, segment), zeros included, for segments in the installed ruqyah pack only, each clamped to `0 … repeat` (the ruqyah PWA's `normalizeCounts`). Unknown segment IDs are dropped. |
| `ruqyah.history` | `ruqyah_days`, `completion_origin = import`. |
| `reminders.morning`/`evening.enabled` | `reminder_rules` `adhkar_morning` (`fajr` + 60) / `adhkar_evening` (`asr` + 60). |
| `reminders.lastShown` | `reminder_state` for those rules (non-null values only). |
| `reminders.calculationMethod`, `asrSchool` | `settings` `calculation_method`, `asr_school`. |
| `reminders.location` | `location_profiles`, rounded to 2 decimals, `source = import`, `zone_id` null, active. Only on a device with no saved city. The athkar PWA's export writes the active city. |
| `preferences.*` | `settings` `theme`, `text_size`, `line_spacing`, `haptics`, `long_order`, `long_order_prompt_answered`. |

### Merge rules

- Each file merges into its own tables. The two files may be imported alone or both, in either order, and the
  result is the same.
- These are the merge units, each decided as a whole:
  - adhkar `(local_date, period)`: the `adhkar_days` row and all `adhkar_item_progress` rows for that pair;
  - ruqyah `(local_date)`: `ruqyah_days`;
  - ruqyah `(local_date, segment_id)`: `ruqyah_segment_progress`.
- An existing unit wins unless it is **empty**. Then the imported unit replaces it.
  - An adhkar unit is empty when it has no `adhkar_days` row and no positive `count`. Chosen targets alone do
    not count as progress.
  - A segment row is empty when its `count` is 0.
  - A `ruqyah_days` row is never empty.
  - An imported adhkar unit with no rows and no completion contributes nothing.
- For keyed singletons (the two adhkar `reminder_rules`, their `reminder_state`), an existing row wins. The location
  is imported only when the device has no saved city.
- `settings` rows go by origin precedence: `native` > `athkar-pwa` > `ruqyah-pwa`. An imported value is written
  only if there is no row, or if the existing row's origin ranks lower. On a tie the existing row stays. So
  preferences from the athkar file win over the ruqyah file in either order, and values the user set in the
  app are never overwritten.
- Together these make re-import a no-op.

## Backup export and round trip

`BackupExporter` writes what the named PWA would export from the database. For the athkar PWA that is `adhkar`,
`reminders` and `preferences` (with `longOrder` keys). For the ruqyah PWA it is `ruqyah` and `preferences`. The
caller passes `today` (the local date), the zone, the export instant, and the per-export location opt-in.

- `adhkar.today` is the session state `load(date: today)` gives, so `manualCompletion[p]` is true for a `manual`
  or `import` row.
- `adhkar.history` lists the dates before `today` that have any adhkar row, newest first, capped at 7. A period
  is `true` if and only if its `adhkar_days` row exists.
- `ruqyah.history` lists the `ruqyah_days` rows up to `today`, newest 365.
- `ruqyah_sura_days` is not exported, and import writes none, because the ruqyah PWA's backup leaves out
  `ruqyah-suwar-v1` (its `ruqyah` object is closed).
- `suwar_page_reads`, `suwar_sura_days` and `suwar_selected_sura` are not exported, and import writes none, because
  envelope v1 does not carry `athkar-suwar-v1` (NATIVE_APP_PLAN.md, owner-approved exceptions).
- `tasbih_counts`, `tasbih_selected`, `tasbih_target` and `tasbih_custom_phrases` are not exported, and import
  writes none, because envelope v1 does not carry `athkar-tasbih-v1` either.
- `ruqyah.today.counts` are the stored counts as they are. The exporter reads no content pack. Stored counts are
  already within `repeat` because import clamps them and the app bounds them.
- A setting with no row exports its default.
- A native-only `calculation_method` (not one of the PWA's five) exports as `"mwl"`, which is what the PWA's
  loader reads an unknown method as. Envelope v1 allows only the five, and import rejects any other value.
  `high_latitude_rule`, `prayer_adjustments`, `hijri_offset` and `iqama_delays` have no field in envelope v1 and are
  not exported.

Import followed by export with the file's own `meta` reproduces the file in every section it contained, with
these exceptions:

1. **Location precision.** Coordinates come back rounded to 2 decimals. §7.4 exists so that coordinates precise to
   about 11 m are never persisted. Keeping the original next to the rounded value would defeat it, so round-trip
   equality compares `reminders.location.latitude`/`longitude` after rounding the original to 2 decimals.
2. **History days with nothing complete.** The PWA writes a history entry for every day it rolled over, even
   with `morning` and `evening` both false. Such an entry carries no worship data, and the native model
   records completion, not app opens. It is not stored and does not come back. The same applies to a
   `morningAt`/`eveningAt` on a period that is not complete (a stale instant), and to a `today.completedAt[p]`
   when neither the counters nor manual completion make the period complete.
3. **Shapes the PWAs never write.** A fractional count comes back floored. A fractional target is dropped. An
   instant written with other than three fraction digits comes back with three (truncated to milliseconds).
4. **Content the pack does not know.** Ruqyah counts above a segment's `repeat` come back clamped, and counts for
   segment IDs not in the pack do not come back.

The example files in `spec/backup/examples/` contain none of 2, 3 and 4, and round-trip exactly apart from 1.

## Backup envelope format 2

Format 2 is the native app's own backup ([`backup/envelope-v2.md`](backup/envelope-v2.md)). It contains every row
of every user table below (`settings`, `adhkar_days`, `adhkar_item_progress`, `ruqyah_days`,
`ruqyah_segment_progress`, `ruqyah_sura_days`, `suwar_page_reads`, `suwar_sura_days`, `tasbih_counts`,
`reading_item_progress`, `reading_days`, `prayer_records`, `reminder_rules`, `reminder_state`), and `location_profiles`
only when the user includes it.
`BackupExporter.exportNative` writes it. `BackupImporter` reads either format (`BackupFile.decode`, `importFile`) and
rejects a format above 2 as `unsupportedFormat`.

- A setting is exported only when its row exists. An absent one stays absent on import and reads as its default.
- `updated_at`, a city's `source` and `id` are not exported. The active city is `reminders.location` and the others
  are `reminders.otherCities`, in `id` order, each coordinate pair once. Import stamps rows with `meta.exportedAt`, and
  writes cities as `import`.
- Import merges in one transaction, unit by unit, and the device wins wherever it has something. Import writes:
  - an adhkar `(local_date, period)` unit only when empty (as format 1);
  - a `ruqyah_days` row, a `ruqyah_sura_days` row only when absent;
  - a segment count when absent or 0, clamped to `repeat`, unknown segments dropped (as format 1);
  - a «سور» `(local_date, sura_id)` unit (its pages and completion) only when the device has neither;
  - a «مسبحة» date (all its counts, keeping `first_use`) only when the device has no count that date;
  - a reading `(deck, local_date)` unit (its counts and completion) only when the device has neither, counts
    clamped to the item's target and unknown items dropped;
  - a prayer record when absent, or over an `unrecorded` one when the imported record is not;
  - a reminder rule or its `reminder_state` when absent;
  - a city whose coordinates no saved city has, active only when the device had no city (the file's active one).
- Settings are imported with origin `native`, so they replace a PWA's rows and never a native one.
- Re-import is a no-op.
- A fresh database that imported a format 2 file exports it again unchanged, given the same `meta` and location
  opt-in. Unlike format 1, this round trip has no exceptions, because every field maps to one column.

## Delete all data

«حذف كل البيانات» (الإعدادات) returns the app to a fresh install's state. `AppDatabase.deleteAllUserData()` deletes every
row of `AppDatabase.userTables` in one transaction: `settings`, `adhkar_days`, `adhkar_item_progress`,
`ruqyah_days`, `ruqyah_segment_progress`, `ruqyah_sura_days`, `suwar_page_reads`, `suwar_sura_days`,
`tasbih_counts`, `reading_item_progress`, `reading_days`, `prayer_records`, `reminder_state`, `reminder_rules` and `location_profiles`. Every table a later
migration adds is a user table unless this section says otherwise. `AthkarCoreTests` fails when a table is in
neither list.

`content_installs` is kept. Its rows are the bundled packs' versions and checksums, which the app records again at
every launch (`BundledContent.recordInstalls`). They describe the app, not the user, and «حول التطبيق» reads them.
Deleting them would only make the next launch write the same rows.

Outside the database, the app then removes every pending and delivered notification it owns and its `UserDefaults`
keys, and it replans reminders, which finds no rule and schedules nothing. The `UserDefaults` keys are the
diagnostics times `diagnostics.lastReplanAt` and `diagnostics.lastBackgroundRefreshAt`,
`onboarding.webImportOfferClosed`, `display.otherLayout` and `display.timeLeftStyle`. Removing
`onboarding.webImportOfferClosed` brings back the first-launch import offer of spec/routes.md, removing
`display.otherLayout` shows the أخرى list as a list, and removing `display.timeLeftStyle` shows a prayer time's
time left in its row again.
Every section reads its defaults back, and the app returns to the الصباح deck. The confirmation asks twice: «حذف كل
البيانات؟», then «تأكيد الحذف».

