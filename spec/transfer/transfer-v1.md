# Transfer code, version 1

This format moves a user's progress from one copy of the athkar PWA to another: Safari to the Home Screen app on the
same iPhone, phone to iPad, Android to iPhone, desktop to phone. The sending device builds a **transfer code** from its
stores. The user carries it as copied text, as a file, or as animated QR frames. The receiving device validates it,
shows a preview and merges it. No server is involved and nothing is encrypted. The code is plaintext and leaves the
device only by a channel the user picks (MOBILE_APP_PLAN.md §15). PWA import exists only for this transfer (an
exception the owner approved, NATIVE_APP_PLAN.md §10.4). The transfer code is also the athkar PWA's only export. It
replaced the `.athkarbackup` export button, and the native app reads a code's `envelope` (envelope v1) to import from
the PWA.

The athkar PWA implements it in `index.html` (`encodeTransfer`, `decodeTransfer`, `decodeTransferFrames`,
`decodeTransferFile`, `planTransfer`, `applyTransfer`, `recoverTransferPending`). The fixtures in [`fixtures/`](fixtures/) pin every rule below,
and `node tools/fixtures-generate.mjs` regenerates them (see [`../README.md`](../README.md)). The ruqyah PWA's
section (`app: "ruqyah-pwa"`) is reserved; its slice defines it before it ships.

## 1. Container

The code carries one UTF-8 JSON document:

```json
{
  "transfer": 1,
  "app": "athkar-pwa",
  "envelope": { "meta": {}, "adhkar": {}, "reminders": {}, "preferences": {} },
  "athkar": {
    "adhkar": { "resets": {}, "history": [] },
    "suwar": { "date": "", "selected": "", "read": {}, "completedAt": {}, "history": {}, "resets": {} },
    "tasbih": { "date": "", "selected": "", "target": 33, "counts": {}, "firstUse": [], "custom": [], "history": {}, "resets": {} }
  }
}
```

| Field | Content |
| --- | --- |
| `transfer` | `1`. A larger integer is a newer format, and the receiver refuses it with `newer`. |
| `app` | `"athkar-pwa"`. `"ruqyah-pwa"` is refused with `wrong-app`. |
| `envelope` | Exactly `buildBackup()`: [envelope v1](../backup/envelope-v1.md) of the athkar PWA, never with `reminders.location`. A native importer can hand it to `BackupImporter` unchanged. The encoder leaves out progress and target IDs that §4 would refuse, as `buildBackup` leaves out malformed values. |
| `athkar.adhkar.resets` | The reset epochs of `athkar-progress-v2` (§5.1); units `morning`, `evening`. |
| `athkar.adhkar.history` | The progress history of the whole reset window (envelope-v1 history entries, newest first, every day of the 31 ending on the code's date, today excluded). `envelope.adhkar.history` keeps envelope v1's newest seven; a code's receiver merges this list instead. |
| `athkar.suwar` | `athkar-suwar-v1` as stored, normalized: `read` holds only `true` marks of known pages, `completedAt` only for complete suras, `history` only valid instants. Units of `resets` are sura IDs. |
| `athkar.tasbih` | `athkar-tasbih-v1` in the app's canonical form (§5.4: one key per unit and day, aliases already canonicalised by the epoch rule the app's load uses), normalized; units of `resets` are phrase keys (a preset ID or `c:` + phrase). |

`envelope.adhkar.today.date`, `athkar.suwar.date` and `athkar.tasbih.date` are the same local date, because the
encoder rolls every store to today first.

## 2. Encoding

1. `JSON.stringify(container)` as UTF-8, at most 256 KiB.
2. `CompressionStream("deflate")`: zlib format (RFC 1950). Its Adler-32 checks the whole payload.
3. Base45 (RFC 9285) of the compressed bytes. Every base45 character is in the QR alphanumeric set.

`CompressionStream` and `DecompressionStream` with `deflate` exist in Safari/iOS 16.4+, Chrome 80+ and Firefox 113+.
Where either is missing (iOS before 16.4), encoding and decoding return `unsupported` and the UI says the browser
must be updated. There is no inflate library and no fallback.

## 3. Frames and text form

A **frame** is `AQ1:<app>:<msg>:<i>:<n>:<chunk>:<sum>`:

| Part | Rule |
| --- | --- |
| `AQ1` | Magic and codec version. `AQ<k>` with `k > 1` is `newer`; anything else that does not start `AQ` is `not-code`. |
| `<app>` | `A` (athkar). Any other letter (`R` is ruqyah) is `wrong-app`. |
| `<msg>` | 4 characters `[0-9A-Z]`, random per encoding (`crypto.getRandomValues`). It ties frames of one code together. |
| `<i>`, `<n>` | Frame index and count, decimal `1`–`99` with no leading zero, `i ≤ n`, `n ≤ 64` (more is `too-long`). |
| `<chunk>` | A slice of the base45 payload. |
| `<sum>` | Adler-32 of the frame text before `:<sum>` (from `A` of `AQ1` to the end of `<chunk>`), 8 uppercase hex digits. |

The payload may contain `:`; the parser takes the five fields after `AQ1:` from the left and the 8-digit sum from the
right.

**QR frames.** The base45 payload is cut into `n = ceil(length / 880)` slices of `ceil(length / n)` characters (the
last may be shorter), so every frame is at most 906 characters and fits QR version 20-M (970 alphanumeric characters).
Frames may be read in any order, and a repeated frame must be identical. Missing frames are `incomplete`; frames
whose `msg` or `n` differ, or two different frames with one index, are `mixed`.

**Text form** (copy, file). It is one frame (`i = n = 1`) with every space written as `=`. Base45 contains spaces,
which messengers and editors collapse or wrap. `=` is outside the base45 alphabet, so the mapping is unambiguous. The
file is named `athkar-transfer-YYYY-MM-DD.txt`, has type `text/plain`, and holds the text form plus a newline.

**Reading text.** Drop CR and LF everywhere and whitespace at both ends. If the text contains `=`, drop every other
whitespace character too, then read `=` as a space. This way the text form survives line wrapping, and a QR frame's
text (with spaces) can be pasted as well. A pasted frame with `n > 1` is `one-frame`.

**Files.** A chosen file may hold a transfer code (one leading BOM and surrounding whitespace are ignored) or an
envelope-v1 `.athkarbackup` (one the athkar PWA exported before the transfer replaced its export button, or one
written elsewhere). A backup brings adhkar (today and history) and settings, never suwar, tasbih or reset epochs. It
may carry `reminders.location`, which is validated and never imported. A ruqyah backup is `wrong-app`.

## 4. Limits and validation

The receiver treats every code as hostile until it passes all of these checks. Any failure rejects the whole code and
writes nothing.

| Check | Limit or rule | Error |
| --- | --- | --- |
| Text | ≤ 65 536 characters, in total over all frames | `too-long` |
| Frame syntax, checksum | §3 | `not-code`, `corrupt` (`checksum`) |
| Base45 | length mod 3 ≠ 1; each triple ≤ 65 535, a final pair ≤ 255 | `corrupt` (`base45`) |
| Inflate | zlib stream valid, Adler-32 equal, nothing after it. The compressed bytes are written in 256-byte slices, each only after all output of the one before was read. Both sides are cancelled once the output passes 262 144 bytes (a deflate bomb). Deflate expands at most 1 032-fold, so no more than 262 144 + 264 192 bytes are ever inflated, including the platform's buffers (`codec.json` `inflateBounds`). | `corrupt` (`inflate`, `inflate-cap`) |
| Text decoding | UTF-8, fatal on invalid bytes; then `JSON.parse` | `corrupt` (`json`) |
| `transfer` > 1, envelope `meta.format` > 1 | | `newer` |
| `app` or `meta.app` is `ruqyah-pwa` | | `wrong-app` |
| Shape | Every object has exactly the keys of §1 and envelope v1, with no unknown and no missing key at any depth; envelope v1's optional `preferences.colourTheme` may be absent. `JSON.parse` turns `"__proto__"` into an own key, so it fails here like any unknown key. Map keys are never `__proto__`, `constructor` or `prototype`. Validation descends only into expected keys and types, so nesting depth cannot exhaust the stack. | `corrupt` (`invalid`, with `path`) |
| Dates | real proleptic-Gregorian days (`2026-02-30` fails) | idem |
| Instants | envelope-v1 rule: `YYYY-MM-DDTHH:MM:SS[.f]Z`, round-tripping through `Date` (`T24:00` fails) | idem |
| Envelope | as envelope v1 for `athkar-pwa`, plus: progress and target maps ≤ 128 keys `^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$`, values finite numbers 0 … 2^53 − 1; history ≤ 7 entries, strictly newest first, before today; `timeZone` `^[A-Za-z0-9_+\-/]{1,64}$`; `reminders` without `location`. `athkar.adhkar.history`: the same entries, ≤ 31, strictly newest first, inside the 31-day window before the code's date | idem |
| Suwar | sura and page IDs `^[a-z0-9][a-z0-9-]{0,47}$`, ≤ 16 suras, ≤ 64 pages each, read marks exactly `true`; history days inside the 31-day window before the code's date | idem |
| Tasbih | `target` null or integer 1 … 9 999; counts integers 1 … 99 999, ≤ 256 keys per day; keys a preset-shaped ID `^[a-z][a-z-]{0,31}$` or `c:` + a phrase `canonicalTasbihKey` accepts; `custom` ≤ 8 phrases, each already in `cleanTasbihPhrase` form; no C0 control character in any key or phrase; history days inside the 31-day window before the code's date | idem |
| Reset epochs | ≤ 512 keys `YYYY-MM-DD` or `YYYY-MM-DD\|<unit>`; the date within the 31-day window ending on the code's date, never after it; the unit valid for the store; values instants | idem |

These checks need nothing but the code. Two more run when the receiver plans the merge (§6). They run against one
reading of the receiver's clock and its stores as stored. Either failure refuses the whole code and writes nothing:

| Check | Limit or rule | Error |
| --- | --- | --- |
| Clock | every instant in the code (`exportedAt`, completions, history instants, reset epochs) at most 24 hours after the receiver's clock; `exportedAt` not before 2020-01-01. A far-future reset epoch would take every unit of its day and outrank every later reset there for the 31-day window, so it is refused, never clamped. | `clock` |
| Budget | after the merge: ≤ 256 tasbih count keys on any day, ≤ 512 distinct tasbih keys over today and history, ≤ 1 024 reset entries in each store. The validator caps each code, and this check caps what repeated codes can accumulate. A merge past the budget is refused whole. Existing counts are never dropped to make room. | `too-big` |

Unknown IDs that pass these patterns are not errors. Adhkar item IDs this version does not have are dropped from the
incoming progress and targets before merging. Unknown sura and page IDs take no part in the merge, which walks the
receiver's own suwar. `canonicalTasbihKey` drops unknown preset-shaped tasbih IDs. A `c:` phrase key that is not a
saved phrase on either side is kept with its count, as the tasbih store keeps such keys. The budget bounds them.

## 5. Merge

### 5.1 Units and reset epochs

The merge works on **units**:

| Store | Unit | Today's value | A history day's value |
| --- | --- | --- | --- |
| `athkar-progress-v2` | (date, period) | counts per item, `manualCompletion`, `completedAt` | completed (bool) and its instant |
| `athkar-suwar-v1` | (date, sura) | read pages, `completedAt` | completion instant, or absent |
| `athkar-tasbih-v1` | (date, phrase key) | count | count |

Each store keeps `resets`, which maps `"YYYY-MM-DD"` (every unit of that local day) or `"YYYY-MM-DD|<unit>"` (one
unit) to the ISO instant of the last reset that cleared it. A unit's **epoch** is the later of its day's entry and its
own entry. When the unit was never reset, its epoch is the empty string, which sorts lowest. The stores gained the
field with a default of `{}`, and their normalizers drop malformed keys and entries before the window.

Every reset records its epoch at the current instant (an epoch never moves back):

| Action | Keys written |
| --- | --- |
| card reset (adhkar) | `today\|<period>` |
| page reset (suwar) | `today\|<sura>` |
| phrase reset (tasbih) | `today\|<key>` |
| «إعادة اليوم» (`resetDayProgress`) | `today` in all three stores |
| «حذف سجل هذا الأسبوع» (`resetWeek`) | each of the 7 local dates, in all three stores |
| «حذف كل شيء» (`resetEverything`) | each date of the 31-day window, in all three stores |

Undo is not a reset and records nothing. The higher count wins a later merge, so an undo does not transfer.
Un-marking a manual completion and deleting a saved phrase are not resets either, and neither transfers.

**Window.** Epochs are kept for 31 local days, today included. Older keys are dropped on load, on rollover and in the
merge. The drop depends only on the receiver's today, so every law below holds.

### 5.2 Per-unit rule

For each unit present on either side:

1. If the epochs differ, the side with the later epoch supplies the whole unit. When that side lacks the unit, the
   unit is empty. That is how a reset or a deleted day travels.
2. If they are equal, the units **join**: counts take the max, read marks and completions OR, `manualCompletion` OR,
   instants the earliest non-null.
3. `resets` merge per key by the later instant.

This is a lexicographic product of join-semilattices (epoch, then value), so the merge is idempotent, commutative and
associative, and transfers in both directions converge. The merge takes the max, not the sum. Without per-device
counters, a sum would double on every repeated transfer. The max undercounts only parallel use of one unit on two
devices.

**Accepted limitation (last reset wins).** Taps made on device B after its last transfer, inside a unit that device A
has since reset, are dropped in favour of A's reset. A card, page or phrase reset takes its whole unit. Resetting one
card on A takes that period from A, so B's other cards of that period are dropped too.

### 5.3 Before merging: the receiver's today

Both sides are normalized and rolled to the receiver's local date `T` first.

- Incoming date before `T` (an old code): its today rolls into history as the store's own rollover does (`stale`
  warning).
- Incoming date after `T` (another zone or a clock ahead): its today is ignored, and so are its history days and
  epochs at or after `T` (`future` warning).

### 5.4 Store rules

**`athkar-progress-v2`.** Units are as in §5.2, and counts are read as `finiteCounts` reads them. After it chooses
each period's unit, the merge applies `syncCompletionState`'s bookkeeping. When the counters are complete,
`manualCompletion` becomes false. When the period is incomplete and not manual, `completedAt` becomes null. When it is
complete without an instant (the union completed it), `completedAt` becomes the merge instant. Incoming item IDs this
version does not have are dropped first (§4). `targets` stay the receiver's, and incoming targets fill only keys the
receiver lacks. History keeps the days with a completed period inside the receiver's 31-day window (§5.5), newest
first. For history, this matches spec/schema.md's "an existing non-empty unit wins", except that equal epochs OR
instead of choosing. For today, the merge departs from that rule on purpose, since both sides are the same user's live
counts. The native merge rules are unchanged.

**`athkar-suwar-v1`.** Units are as in §5.2. A sura complete after the merge keeps its chosen instant, or the merge
instant when it has none. History is the union per (date, sura) inside the window. `selected` stays the receiver's.

**`athkar-tasbih-v1`.** Saved phrases are the receiver's, then the incoming phrases that `findTasbihPhrase` does not
match, up to 8. An incoming phrase that does not fit is dropped with its counts and epochs, today and in history, and
the `tasbih-cap` warning lists the dropped phrases. Its counts are never folded into another key. A unit's phrase is
identified by its preset ID or its match key (`tasbihMatchKey`), whatever either side has saved.

*One device's aliases* are keys of one unit on one day: spellings typed apart, or keys that a newly saved phrase now
names. One rule, `canonicalTasbihDays`, canonicalises them, and the app's own load and the transfer share it. Each
stored key has its own epoch (its day's reset or its own). Only the keys with the unit's latest epoch count, and their
counts are summed. A key with only a reset counts 0 at its epoch. The unit is kept under one key with the latest of
its keys' reset epochs. The app saves a store it loaded with aliases back in this form, once, and only over the exact
string it computed that form from. If another tab stored a value in between, the app takes that value instead
(`tasbih-load-migration.json`). So the app shows what the transfer sends. Two spellings with equal epochs show and
send their sum, and a later reset of one spelling leaves only what was counted after it.

*Across devices* the merge reads both sides in that canonical form (`transferTasbihView`, which also canonicalises a
code from an older version that still carries aliases) and joins per unit. The later epoch takes the unit whole, and
with equal epochs the larger count wins. Counts are never summed across devices, because a sum would count a repeated
transfer twice. A unit is stored under its preset ID, else the merged saved spelling, else the receiver's spelling,
else the incoming one (receiver-owned). The `firstUse` order is the receiver's order, then the incoming one, then any
remaining key. `selected` and `target` stay the receiver's.

**Settings.** A setting is written only where the receiver has no stored value and the incoming value differs
from the default the receiver already shows: `athkar-theme`, `athkar-colour-theme`, `athkar-reading-text-size` (also absent from the legacy
`athkar-text-size`), `athkar-line-spacing`, `athkar-haptics`, `athkar-long-order-v1`, `athkar-long-order-prompt-v1`,
and `calculationMethod`/`asrSchool` when `athkar-reminders-v2` and `athkar-reminders-v1` are absent. A backup file
(format 1) can also carry `athkar-advance-unfinished-v1` (`preferences.advanceUnfinished`); a transfer code never
does. Reminder
switches, `lastShown` and location never transfer, because notification permission is per app. The PWA writes
`athkar-reading-text-size` on every launch, so in practice text size never transfers.

**Laws and their exceptions.** Commutativity and convergence hold for everything except receiver-owned fields:
targets, the selected sura and phrase, the tasbih target, the order and spelling of saved phrases and of unsaved
phrase keys (spellings that `tasbihMatchKey` equates keep the receiver's), first-use order, settings, and the phrases a
cap overflow drops. `spec/transfer/fixtures/real-path.json` runs one device's aliases through `encodeTransfer`,
`decodeTransfer` and `planTransfer`, on the sender and on the receiver, today and in history, with equal and with
different epochs. `spec/transfer/fixtures/properties.json` checks idempotence (and that a second receipt of a code
has nothing to commit), commutativity and convergence for every ordered pair of 24 devices, and associativity and
repeated receipt for 14 triples, among them equivalent phrase spellings (across and within a side) and history with
tombstones. Generation fails if any check fails.

### 5.5 History window

All three stores keep history by date. They keep the days of the 31-day reset window before today, however many there
are. Pruning is a pointwise filter on the date, so it composes with the epoch join. A count limit does not compose
with it, because dropping the eighth-newest day in one merge loses what a later tombstone on newer days would have
exposed. Days the merge brings from before the receiver's window are not added (`trimmed` warning). The history list
in Settings and the backup file still show the newest seven days.

## 6. Plan and apply

`planTransfer(local, decoded, now)` is the dry run the preview renders; it writes nothing. `now` is the one reading
of the receiver's clock that both the clock check (§4) and the merge use. A refused code gives `{error: "clock"}` or
`{error: "too-big"}` instead of a plan.

| Field | Meaning |
| --- | --- |
| `createdAt` | `envelope.meta.exportedAt` |
| `source` | `"code"` or `"backup"` |
| `today` | the receiver's date the plan was made on |
| `additions[]` | units that gain something: `{store, date, unit, before, after}`; plus `{unit: "custom"}` when saved phrases are added |
| `resets[]` | units where the other device's later reset replaces this device's copy and something is lost: `{store, date, unit, before, after}` |
| `keptLocal[]` | units where this device's later reset makes it ignore the incoming copy: `{…, incoming}` |
| `settings[]` | `{key, value}` to write |
| `warnings[]` | `{kind}`: `backup`, `stale` / `future` (with `date`), `trimmed`, `tasbih-cap` (with `phrases`) |
| `hidden` | committed changes no row shows: `resets` (newer reset epochs, e.g. a reset or deleted day that removes nothing here), `targets` (targets this side lacked) |
| `empty` | nothing to commit: no additions, resets, settings or `hidden` change. A plan with only `hidden` changes is still previewed and confirmed, so a later stale code cannot bring back what the other device reset |
| `writes` | each storage key → its new string (`null`: remove, the legacy `athkar-progress-v1`) |
| `before` | every key the transfer reads, as stored when planned |

`applyTransfer(plan)` commits exactly that plan, under the tasbih store's storage rules:

- A tab in tasbih memory mode, or one whose storage read throws, writes nothing (`write`).
- If any stored value differs from `plan.before` (another tab wrote meanwhile), or the local date changed, nothing is
  written (`changed`), and the UI plans again.
- Writes are all or nothing, through a write-ahead record:
  1. The record `{id, before, after}` (every planned-on value; every new one) is stored under
     `athkar-transfer-pending-v1` in one `setItem`. If that fails, nothing is written (`write`).
  2. Each key of `plan.writes` is written; then the record is removed.
  3. When a key write throws, the keys before it are restored from `plan.before` and the record is removed (`write`).
     If a restore throws too, the record is kept with `rollback: true`, and the rest of that session holds its keys as
     step 4 describes. A transfer never starts while any record is stored (`write`), so no record is overwritten.
  4. At startup, before the stores load, `recoverTransferPending` finishes an interrupted transfer (a closed or crashed
     tab, or step 3's marked record). If every key still holds its planned-on or its new value, all keys get the new
     values (the user confirmed them), or the planned-on ones for a `rollback` record. Then the record is removed. If
     any key holds something else, another writer changed it meanwhile. Storage is left as it is, the record is
     dropped and the conflict is logged. If a write still fails at startup, the record stays and that session holds
     its keys. No save writes any of them (the tasbih runs in memory mode, its storage-failure state), and no transfer
     applies, so the record still matches at the next start, which completes it (`recover.json`).

  So storage holds all of the plan's writes or none of them, at the latest after the next start. Only the conflict
  case (another tab wrote a planned key while a transfer was interrupted) leaves a mix. If even the marked record
  cannot be stored, the next start completes the transfer although the UI reported `write`.
- Afterwards this tab rereads the stores and shows them, and other tabs follow through their `storage` listeners for
  `athkar-progress-v2`, `athkar-suwar-v1` and `athkar-tasbih-v1`. A tab may see the stores between two writes; the
  record is not a cross-tab lock.

## 7. Errors

`not-code`, `too-long`, `one-frame`, `incomplete`, `mixed`, `wrong-app`, `newer`, `corrupt` (with `reason`:
`checksum`, `base45`, `inflate`, `inflate-cap`, `json`, `invalid`; `invalid` also gives the JSON `path`),
`file-read`, `unsupported`, `clock`, `too-big`, `write`, `changed`. Decoding never touches storage. `applyTransfer`
adds `pending: true` to `write` when a write-ahead record is still stored (its rollback failed, or another
transfer's record is waiting). The next start completes or undoes it, so the UI does not say that nothing changed.

## 8. Sizes

These sizes were measured with `tools/fixtures-generate.mjs` on Node 26.7, using Node's zlib. Browsers use the default
level and should be within a few percent:

| State | JSON | deflate | Text form | QR frames |
| --- | ---: | ---: | ---: | ---: |
| Typical: some of today, one history day, one reset epoch | 1 625 B | 626 B | 963 chars | 2 |
| Full: every store full, 7 history days, a day epoch on all 31 window days (after «حذف كل شيء») | 20 576 B | 1 721 B | 2 606 chars | 3 |
| Worst: as full, plus an epoch on every unit of every window day | 76 929 B | 4 401 B | 6 626 chars | 8 |

All are far below the 64 KiB text and 256 KiB JSON limits.

## 9. Native receiver

The iOS app receives a code in Settings, «استيراد من تطبيق الويب» (NATIVE_APP_PLAN.md §8.3 Slice 7, §6.4): pasted
text, a file opened from Files or shared to the app, or the QR frames scanned with the camera. AthkarCore implements
it (`TransferCodec`, `TransferValidator`, `TransferImporter`). The tests in
`ios/AthkarCore/Tests/AthkarCoreTests/Transfer/` run every case of `fixtures/codec.json` and the applicable cases of
`fixtures/real-path.json` (§9.6) against it.

### 9.1 Decoding

Decoding follows §1–§4 and §7 exactly: the same frames, text form, base45, zlib, cap, JSON and validation, with the
same error, `reason` and `path` for every input of `codec.json`. On Apple platforms the decoder inflates with the
Compression framework, 256 compressed bytes at a time into a 4 KiB buffer, and the app reads the zlib header and
trailer itself. The portable decoder used elsewhere reads the same streams. Both stop at the 256 KiB cap. JSON is
read with `JSON.parse`'s rules (duplicate keys keep the last value, `Object.keys` order, lone surrogates read as
U+FFFD), so a refused code names the PWA's path. A file is read as the browser's `file.text()` reads it (UTF-8
with replacement, one byte-order mark dropped) after the same 256 KB size check.

The PWA's `unsupported` (a browser without `CompressionStream`) has no native counterpart; the receiver never
reports it.

An athkar `.athkarbackup` imports as in the PWA: its adhkar part (today and the seven history days) and its
settings. Its location is validated and never imported. A ruqyah `.athkarbackup` and a ruqyah code stay `wrong-app`,
because this screen receives the athkar PWA's progress only.

### 9.2 Units and the epoch rule

The native stores keep rows per local date and no reset epochs (spec/schema.md), so the receiver compares the code's
epochs with the time of what is stored here. The units are the PWA's: adhkar (date, period), suwar (date, sura),
tasbih (date, phrase identity: preset ID or match key). For each unit:

- **E**, the incoming epoch: the later of the code's day epoch and the unit's own (for tasbih, of any key of the
  unit's identity that day). There is no epoch when the code has neither.
- **A**, the activity here: the latest stamp of the unit's rows (`adhkar_item_progress.updated_at`,
  `adhkar_days.completed_at`, `suwar_page_reads.read_at`, `suwar_sura_days.completed_at`,
  `tasbih_counts.updated_at`); a completion without an instant counts as oldest.

Then:

1. If nothing is stored here for the unit, the code's unit is written.
2. If something is stored and A is earlier than E, the other device reset the unit after everything recorded here, so
   the code's unit replaces it. An empty code unit deletes it, which is how a reset travels. The preview shows such a
   unit as a reset when it loses something.
3. Otherwise the units join: counts take the larger, read pages and completions are kept from both, instants the
   earliest recorded one. A completion stored here is never removed by a join.

The import stamps the rows it writes with the code's `exportedAt`. A raised row takes the later of its own stamp and
`exportedAt`, and an unchanged row keeps its stamp. Every reset epoch of a code precedes its `exportedAt`, so after an
import every touched unit's activity is at least its epoch. Importing the same code again therefore plans nothing
(idempotent), and the result does not depend on when the user confirms. A completion the join itself makes is stamped
with `exportedAt` too (the PWA uses the merge instant).

**Accepted limitation.** A reset made here records no epoch, so a later import of an older code can bring back counts
that were reset here. The preview shows them as additions. Keeping epochs natively would need a schema change. Until
then the preview is the guard.

### 9.3 Store rules

**Adhkar.** `BackupImporter.sessions(from:collections:)` reads the code's envelope into sessions, with the code's
31-day `athkar.adhkar.history` in place of the envelope's seven days. It judges today's completion from its counters
or `manualCompletion`, and reads history entries as imported completions. Item IDs this version does not have are
dropped. Targets stay this device's. Incoming targets fill only items it lacks, and never on a unit already complete
here, because a new target could leave its completion unearned. A joined unit is complete when its joined counters
complete the period (origin `counters`), or when either side recorded it complete (this device's origin first, else
the code's: `manual` or `import`).

**Suwar.** Pages and suras the app's pack lacks are dropped. Today's unit is the sura's read pages, complete when all
of them are read (an incoming completion without every page is dropped, as in the PWA). A history unit is the sura's
completion that day. Page rows the import writes are stamped `exportedAt`. `selected` stays this device's.

**Tasbih.** Saved phrases and the cap follow §5.4: this device's phrases, then the code's that `findTasbihPhrase`
does not match, up to 8. A phrase that does not fit is dropped with its counts (`tasbih-cap`). The code's keys of one
identity on one day are reduced as the sender's own load reduces them (only the keys with the latest epoch count, and
their counts are summed). A unit is stored under its preset ID, else the merged saved spelling, else this device's
spelling, else the code's. A join raises the unit's sum to the larger by raising one row (the row under the chosen
spelling, else the first). A new unit goes last in that day's first-use order. `selected` and `target` stay this
device's.

**Settings.** As in §5.4, a setting is written (origin `athkar-pwa`) only where this device has no stored row and the
code's value differs from the default shown here: theme, colours, text size, line spacing, haptics, long-adhkar order and its
prompt, and the calculation method and Asr school together when neither is stored. Reminder switches, last-shown
dates and the location never transfer.

### 9.4 The receiver's today

`T` is this device's local date. A code dated after `T` brings only its days before `T` (`future`). A code dated
before `T` imports each day as its own date, because the native stores keep rows per date (`stale`). Units before
`T`'s 31-day window are not imported (`trimmed`). Nothing stored here is pruned.

### 9.5 Plan and apply

`TransferImporter.plan` is a dry run. It returns the preview's rows (additions, resets), the saved phrases added, the
settings, whether only repetition choices are added, the warnings, and the exact writes. It refuses a code with an
instant later than this device's clock plus a day, or exported before 2020 (`clock`), and a merge past the tasbih
budget (at most 256 phrases a day and 512 phrase keys over `T`'s window, counting what is stored here; `too-big`).
`apply` reads the device's local date at confirmation. If it is no longer the plan's `T` (the review crossed
midnight), `apply` writes nothing and throws `changed`, as the PWA's `applyTransfer` does. Otherwise it re-plans
inside one write transaction and writes only if the result is the same plan. If the result differs, it writes nothing
and throws `changed`. On `changed` the app plans again on the current date and shows the new preview. A failed write
leaves the database unchanged (`write`).

### 9.6 Fixtures

The native tests run every case of `codec.json`. Of `real-path.json`, the sender cases run the decoded code into an
empty native database and check the unit's count and the stored keys. Of its receiver cases, those whose PWA receiver
holds no reset epoch run with the receiver's counts stored natively. Receiver cases with epochs describe state the
native stores cannot hold (§9.2). `TransferImporterTests` pins the native rules above.

### 9.7 The receiver's screen

«استيراد من تطبيق الويب» in Settings takes the code three ways: pasted, as a file (chosen in the sheet, or shared to
or opened in the app: a `.txt` code, JSON, or an athkar `.athkarbackup`), or scanned frame by frame with the camera.
While scanning, `handleTransferScanText` ignores other QR codes, starts over when the code changes, and ends the scan
on a damaged, newer or other-app frame. The camera only reads the code; nothing is recorded or sent. The review and
every refusal use the PWA's wording (`transferPreviewMarkup`, `transferErrorCopy`), except where this app differs:
`wrong-app` says this app receives only «أذكار المسلم», `newer` asks to update this app, and nothing suggests sending
back (the native app does not send). Confirming applies exactly the reviewed plan. On `changed`, the code is planned
again and written only if the review reads the same; otherwise the new review is shown. After a write, every section
reads its stores again.
