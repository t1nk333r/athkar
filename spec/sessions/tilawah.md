# «البقرة»: a whole sura on one page

This document describes the athkar PWA's al-Baqarah reading page: the «البقرة» chip in «سور», the `#baqarah` link
and the store `athkar-tilawah-v1`. The page is not a deck. It has no cards, counters, summary bar or daily
completion, and [`deck-definition.md`](deck-definition.md) does not apply to it. It is a **PWA pilot**. The iOS app
has no page yet, and the tilawah pack is not in `content/manifest.json`, because iOS installs every manifest pack from
its bundle. The decisions behind it are in [`../../research/surat-al-baqarah.md`](../../research/surat-al-baqarah.md).
PWA function names are in backticks, and the copy is the PWA's, verbatim.

## 1. Content

The page reads `content/tilawah.v1.json` (the `tilawah` pack, sura `baqarah`), inlined in `index.html` as
`tilawahContent`. `tools/content-export-pwa.mjs --check` keeps the two equal.

- `ayahs`: the 286 ayat in Uthmani text, stored exactly, with no Unicode normalisation.
- `pages`: the 48 Madani mushaf pages (2–49), each with the first ayah that starts on it.
- `quarters`: the 20 rub' al-hizb the sura touches, each with its first ayah.
- `virtues`: four notes, each bound to `content/reference/hadith.tilawah.json`.

`tools/content-validate.mjs` checks the text, the page and quarter starts and the virtues
(`content/REVIEW.md`, R16).

## 2. Opening it

- In «سور», the chip «البقرة» comes first, in mushaf order before «الكهف». It has no ✓.
- The chip shows the page in place of the deck. A deck chip shows that sura's deck again.
- «سور» remembers which of the two was last open, as it remembers the deck sura: `athkar-tilawah-v1.open` is
  `"baqarah"` while the page is open and `null` otherwise. `athkar-suwar-v1.selected` keeps the deck sura either way.
- `#baqarah` opens the page in «سور», and the address settles on `#suwar`, as the deck-sura links do.
- The session title is «سورة البقرة». The summary bar (progress line and bar) is hidden, because the page has no
  daily progress.

## 3. The page (`renderTilawahPanel`, `tilawahMarkup`)

- A header holds the sura's name, the virtue notes and the basmala.
  - A note about one ayah ends with a link, «الآية ٢٥٥» or «الآية ٢٨٥», that scrolls to it.
- Then come 48 page sections, one per mushaf page, each headed «الصفحة n».
  - The heading names the marks that begin on that page (`tilawahQuarterLabel`): «الجزء ٢ · الحزب ٣» where a hizb
    opens a juz', otherwise «الحزب ٢», «ربع الحزب ٢», «نصف الحزب ٢» or «ثلاثة أرباع الحزب ٢».
  - A mark that begins after the page's first ayah adds «(الآية ٧٥)».
  - The text itself carries ۞ at each quarter.
- The ayat flow inline and centred in KFGQPC HAFS (`kfgqpcEncoding`). Each is followed by its number ﴿n﴾ in Uthman Taha.
- Off screen, a page section skips layout and paint (`content-visibility: auto`). Until it is first drawn, its
  placeholder height is its character count times a height per character. `calibrateTilawahSheets` measures that
  height from the section on screen, for the current width, text size and line spacing.
- A bar above the page reads «الصفحة ٤٢ · الجزء ٣ · الآية ٢٥٣» for the place under it. Its «الفهرس» button opens the
  index (§4).
- On a phone in portrait, the page scrolls inside the panel, under the bar. On a wider screen the window scrolls and
  the bar sticks under the tabs.

## 4. Index («فهرس السورة», `openTilawahIndex`)

The index has four sections:
- «مواضع»: «أول السورة», «آية الكرسي» (2:255) and «خواتيم سورة البقرة» (2:285), each with its page.
- «الآية»: a number field that accepts Western or Arabic-Indic digits. A number outside 1–286 shows
  «أدخل رقمًا من ١ إلى ٢٨٦.».
- «الأجزاء والأحزاب»: the 20 quarters, each «الآية n · الصفحة p».
- «الصفحات»: 2–49.

The quarter and page of the current place are marked (`aria-current`).

Choosing an entry closes the index and scrolls (`scrollTilawahTo`):
- A page, or an ayah that opens a page, goes to the page heading. Ayah 1 goes to the top of the sura.
- Any other ayah goes to the ayah itself, which is briefly highlighted.

The scroll is corrected over the next frames while the sections passed on the way are drawn (their heights were
estimates). It is corrected once more when the mushaf font has loaded, unless the reader has scrolled in the meantime.

## 5. Reading position (`athkar-tilawah-v1`)

```json
{ "open": "baqarah", "position": { "baqarah": { "page": 31, "ayah": 200, "at": "2026-11-22T09:30:00.000Z" } } }
```

- **The place** (`tilawahPlace`) is the first ayah that starts on or below the first line under the bar.
  - An ayah that only ends on that line has been passed.
  - When the next ayah starts more than half a screen lower, the place is the long ayah still covering the line.
- **Recording.** Scrolling records the place 400 ms after it stops (`recordTilawahPlace`), and a pending place is
  written on `pagehide`. A jump from the index or a link records its target at once. Recording waits while a jump
  settles.
- **Resuming.** Opening the page, or returning to it from another tab or sura, scrolls to the recorded ayah. With
  none recorded, it opens at the top.
- **Normalisation** (`normalizeTilawahState`):
  - `open` must name a tilawah sura, or it reads as `null`.
  - A position needs an integer `ayah` in the sura. Its `page` is recomputed from the ayah.
  - `at` is kept only as a valid instant, otherwise `null`.
  - Anything unreadable reads as `{ open: null, position: {} }`.
- **Saving.** Saves go through `saveTilawahState`, which writes nothing while an unfinished transfer holds the key
  (`journalHolds`).
- **Another tab.** When another tab writes the key, this tab takes its positions (`showStoredTilawahState`). It keeps
  its own `open` and its scroll, and records its own place the next time it scrolls.
- **Scope.** The position is a place to resume, not progress:
  - it is not daily, and the history has no entry for it;
  - no header reset clears it, just as no reset changes `suwar_selected_sura`;
  - it stays on the device: neither the transfer (`transferStoreKeys`) nor the backup envelopes carry it.

## 6. Not yet

These are not in the pilot:
- the iOS page and the native setting (see [`../schema.md`](../schema.md), "PWA-only stores");
- a completion record and per-quarter marks;
- moving the position to the device's new layout after the text size or line spacing changes while the page is open.
  The page scrolls back to the recorded ayah the next time it opens.
