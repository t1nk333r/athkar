// Validates content/ (NATIVE_APP_PLAN.md 5.3). Exits non-zero on any failure.
//   node tools/content-validate.mjs
//
// Quran comparison (rule 2). Every quran item is checked against two independent sources:
//   alquran-cloud:quran-uthmani  -> alquran-cloud.quran-uthmani (exact but for the seat of a hamza after lam)
//                                   + quran-com.v4.uthmani (encoding-normalised; the hamza seat compared exactly)
//                                   with «لأٓ» for a hamza and alef after lam in both, as the King Fahd Complex writes it,
//                                   and tatweel + small high yeh for alquran.cloud's small yeh inside a word
//   simplified-rasm              -> alquran-cloud.quran-simple (exact)     + quran-com.v4.imlaei  (letters and vowels)
// For simplified-rasm, letters and fatha/damma/kasra/tanween are two-source. Shadda, sukun, pause and annotation
// marks, superscript alef and tatweel are checked against quran-simple only: imlaei marks idgham differently (no
// sukun on a final nun/meem, shadda on the next word) and carries no pause marks, so it is compared without them.
// Common normalisation for all comparisons: Unicode NFC (canonical order of stacked marks), drop the leading basmala
// alquran.cloud prepends to ayah 1, collapse whitespace. Adhkar texts carry ayah markers ﴿n﴾, which must number
// ayahFrom…ayahTo and close the text; each ayah is compared on its own. A `partial` item is an excerpt pinned by
// word indices in content/reference/excerpts.json and must equal exactly that slice of each source.
// Known, reviewed deviations live in content/reference/exceptions.json; each must match the observed diff exactly.
//
// Quoted scholars (content/reference/quotes.json). A detail that quotes a scholar names its snapshot in
// content/reference/<source>.json; the text between the detail's first « and last » must occur in the snapshot's
// transcript after NFC, with the spaces just inside parentheses dropped on both sides.
//
// Quoted hadith (content/reference/hadith.salawat.json, hadith.sleep.json for the sleep pack and hadith.tilawah.json for
// the tilawah pack's virtues). A salawat or sleep item whose `hadith` names a snapshot entry must be
// that hadith's wording, and a note's «…» quotation must come from the hadith it names: each part between « and »,
// split at «…», must occur in the entry's text. Both sides are compared as bare letters (no harakat, tatweel or
// punctuation; alef maqsura read as ya; a hamza on waw or ya read as a bare hamza), since the snapshot's harakat order
// and spelling of «عَلَيَّ» and «مُؤْوِيَ» differ from ours.
//
// Review (rules 3, 4). Each REVIEW.md row records the SHA-256 of the pack bytes it approved. The manifest's
// reviewRecord must name a row for the pack's current version whose SHA-256 equals the pack's, and each pack's
// rows must have strictly increasing versions, so any text or order change needs a new row and a version bump.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { contentDir, readJSON, schemaErrors, sha256 } from "./content-lib.mjs";

const errors = [];
const fail = message => errors.push(message);
const check = (schema, value, path) => errors.push(...schemaErrors(schema, value, path));

// ---- Load ----
const manifest = readJSON(join(contentDir, "manifest.json"));
check(readJSON(join(contentDir, "schema/manifest.schema.json")), manifest, "manifest");
const adhkar = readJSON(join(contentDir, "adhkar.v1.json"));
check(readJSON(join(contentDir, "schema/adhkar.schema.json")), adhkar, "adhkar");
const ruqyah = readJSON(join(contentDir, "ruqyah.v1.json"));
check(readJSON(join(contentDir, "schema/ruqyah.schema.json")), ruqyah, "ruqyah");
// The suwar pack: the PWA's «سور» tab and the iOS app's «سور» section, which bundles it through manifest.json.
const suwarFile = manifest.packs?.suwar?.file ?? "suwar.v1.json";
const suwar = readJSON(join(contentDir, suwarFile));
check(readJSON(join(contentDir, "schema/suwar.schema.json")), suwar, "suwar");
// The salawat pack: the «الصلاة على النبي ﷺ» page in the PWA and the iOS app's «أخرى».
const salawat = readJSON(join(contentDir, manifest.packs?.salawat?.file ?? "salawat.v1.json"));
check(readJSON(join(contentDir, "schema/salawat.schema.json")), salawat, "salawat");
const hadithSnapshot = readJSON(join(contentDir, "reference/hadith.salawat.json")).hadiths;
// The sleep pack: the «أذكار النوم» page in the PWA and the iOS app's «أخرى».
const sleep = readJSON(join(contentDir, manifest.packs?.sleep?.file ?? "sleep.v1.json"));
check(readJSON(join(contentDir, "schema/sleep.schema.json")), sleep, "sleep");
const sleepHadithSnapshot = readJSON(join(contentDir, "reference/hadith.sleep.json")).hadiths;
// The tilawah pack: whole suras read as one continuous page (the PWA's «البقرة» in «سور»). It is not in manifest.json
// yet: the iOS app installs every manifest pack from its bundle and does not bundle this one, so the pack is bound to its
// REVIEW.md row here, as the suwar pack was before R12.
const tilawahFile = "tilawah.v1.json";
const tilawah = readJSON(join(contentDir, tilawahFile));
check(readJSON(join(contentDir, "schema/tilawah.schema.json")), tilawah, "tilawah");
const tilawahHadithSnapshot = readJSON(join(contentDir, "reference/hadith.tilawah.json")).hadiths;
// The Madani mushaf layout of the tilawah suras (page, juz', rub' al-hizb per ayah), from two sources.
const layouts = Object.fromEntries(["alquran-cloud.layout", "quran-com.v4.layout"]
  .map(name => [name, readJSON(join(contentDir, "reference", `${name}.json`)).verses]));
const reference = Object.fromEntries(
  ["alquran-cloud.quran-uthmani", "alquran-cloud.quran-simple", "quran-com.v4.uthmani", "quran-com.v4.imlaei"]
    .map(name => [name, readJSON(join(contentDir, "reference", `${name}.json`)).verses])
);
const exceptions = readJSON(join(contentDir, "reference/exceptions.json")).exceptions;
const excerpts = readJSON(join(contentDir, "reference/excerpts.json")).excerpts;
const quotes = readJSON(join(contentDir, "reference/quotes.json")).quotes;
const usedExceptions = new Set();

// ---- Manifest, versions, checksums, review records (rules 3, 4) ----
const reviewLog = readFileSync(join(contentDir, "REVIEW.md"), "utf8");
const reviewEntries = new Map();
const semver = version => version.split(".").map(Number);
const newer = (a, b) => { const [x, y] = [semver(a), semver(b)]; const k = x.findIndex((n, i) => n !== y[i]); return k >= 0 && x[k] > y[k]; };
const latestReviewed = new Map();
// The review table runs from its header line to the first blank line. Its rows are Markdown table rows with optional
// outer pipes, read cell by cell (`|R8|`, `| R8 |` and `R8 | … |` alike); after the header and separator every line
// in it must parse as a review row. Anywhere in REVIEW.md, a line that looks like a review row (a fullwidth pipe, a
// line starting with an R<n>-like ID, or a piped line with an R<n>-like cell) and is not a parsed table row is an
// error too, as is a reused review ID: nothing review-like is ever skipped.
// The suwar pack's first rows (R8–R10) leave Reviewer blank: no suwar row named one until R12. Every suwar row after
// the first that names a reviewer must name one too.
const reviewLines = reviewLog.split("\n").map(line => line.trim());
const tableCells = line => line.replace(/^\|/, "").replace(/\|$/, "").split("|").map(cell => cell.trim());
const reviewIdLike = /^[|]?\s*[RrＲｒ]\s*[0-9０-９]/;
const looksLikeReviewRow = line => line.includes("｜") || reviewIdLike.test(line) || (line.includes("|") && tableCells(line).some(cell => /^[RrＲｒ]\s*[0-9０-９]+$/.test(cell)));
const reviewHeader = reviewLines.findIndex(line => tableCells(line).join("|") === "ID|Pack|Version|Pack SHA-256|Reviewer|Scope|Outcome");
if (reviewHeader < 0) fail("REVIEW.md: review table header «| ID | Pack | Version | Pack SHA-256 | Reviewer | Scope | Outcome |» not found");
let reviewTableEnd = reviewHeader;
while (reviewHeader >= 0 && reviewTableEnd + 1 < reviewLines.length && reviewLines[reviewTableEnd + 1]) reviewTableEnd++;
let firstNamedSuwarRow = null;
for (const [i, line] of reviewLines.entries()) {
  if (i === reviewHeader) continue;
  if (reviewHeader < 0 || i < reviewHeader || i > reviewTableEnd) {
    if (looksLikeReviewRow(line)) fail(`REVIEW.md: review-like line outside the review table «${line}»`);
    continue;
  }
  const cells = tableCells(line);
  if (i === reviewHeader + 1 && cells.length === 7 && cells.every(cell => /^:?-+:?$/.test(cell))) continue;
  if (line.includes("｜") || cells.length !== 7 || !/^R\d+$/.test(cells[0])) { fail(`REVIEW.md: cannot parse review row «${line}»`); continue; }
  const [id, pack, version, sha256, reviewer, scope, outcome] = cells;
  if (reviewEntries.has(id)) { fail(`REVIEW.md ${id}: duplicate review ID; rows are append-only with a new ID each`); continue; }
  reviewEntries.set(id, { pack, version, sha256, reviewer, scope, outcome });
  if (pack === "suwar") {
    if (reviewer) firstNamedSuwarRow ??= id;
    else if (firstNamedSuwarRow) fail(`REVIEW.md ${id}: suwar rows after ${firstNamedSuwarRow} (the first with a named reviewer) must name a reviewer`);
  }
  if (!/^[0-9a-f]{64}$/.test(sha256)) fail(`REVIEW.md ${id}: Pack SHA-256 must be the 64-hex digest of the reviewed pack file`);
  if (!/^[0-9]+\.[0-9]+\.[0-9]+$/.test(version)) fail(`REVIEW.md ${id}: version ${version} is not semver`);
  else if (latestReviewed.has(pack) && !newer(version, latestReviewed.get(pack))) fail(`REVIEW.md ${id}: ${pack} ${version} does not bump ${latestReviewed.get(pack)}`);
  else latestReviewed.set(pack, version);
}
for (const [name, pack] of [["adhkar", adhkar], ["ruqyah", ruqyah], ["suwar", suwar], ["salawat", salawat], ["sleep", sleep]]) {
  const ref = manifest.packs[name];
  if (!ref) continue;
  if (ref.version !== pack.version) fail(`manifest.${name}.version ${ref.version} != pack ${pack.version}`);
  if (latestReviewed.get(name) !== pack.version) fail(`REVIEW.md: ${name} ${pack.version} is not the pack's latest reviewed version`);
  const actual = sha256(join(contentDir, ref.file));
  if (ref.sha256 !== actual) fail(`manifest.${name}.sha256 is stale (actual ${actual})`);
  const entry = reviewEntries.get(ref.reviewRecord);
  if (!entry) fail(`manifest.${name}.reviewRecord ${ref.reviewRecord} has no row in REVIEW.md`);
  else {
    if (entry.pack !== name || entry.version !== pack.version) fail(`REVIEW.md ${ref.reviewRecord} covers ${entry.pack} ${entry.version}, not ${name} ${pack.version}`);
    if (entry.sha256 !== ref.sha256) fail(`manifest.${name}.sha256 was not reviewed: ${ref.reviewRecord} approved ${entry.sha256}; a text or order change needs a new REVIEW.md row and a version bump`);
    if (!entry.reviewer && pack.version !== "1.0.0") fail(`REVIEW.md ${ref.reviewRecord}: a named reviewer is required to ship ${name} ${pack.version}`);
  }
}

if (manifest.packs.tilawah) fail("manifest.tilawah: the validator binds the tilawah pack itself until the iOS app bundles it; move that check here when it joins the manifest");
{
  const actual = sha256(join(contentDir, tilawahFile));
  const rows = [...reviewEntries].filter(([, entry]) => entry.pack === "tilawah" && entry.version === tilawah.version);
  if (!rows.length) fail(`REVIEW.md: no row for tilawah ${tilawah.version}; a text or order change needs a new row and a version bump`);
  else if (latestReviewed.get("tilawah") !== tilawah.version) fail(`REVIEW.md: tilawah ${tilawah.version} is not the pack's latest reviewed version`);
  for (const [id, entry] of rows) {
    if (entry.sha256 !== actual) fail(`${tilawahFile} (sha256 ${actual}) was not reviewed: ${id} approved ${entry.sha256}`);
    if (!entry.reviewer && tilawah.version !== "1.0.0") fail(`REVIEW.md ${id}: a named reviewer is required to ship tilawah ${tilawah.version}`);
  }
}

// ---- IDs and structure (rule 1) ----
const seen = new Set();
const unique = (id, where) => (seen.has(id) ? fail(`${where}: duplicate id ${id}`) : seen.add(id));
for (const period of ["morning", "evening"]) {
  for (const [i, item] of adhkar.periods[period].entries()) {
    const where = `adhkar.${period}[${i}] ${item.id}`;
    unique(item.id, where);
    if (!item.id.startsWith(`${period}-`)) fail(`${where}: id prefix does not match period`);
    const quranFields = ["edition", "surah", "ayahFrom", "ayahTo"];
    if (item.kind === "quran") {
      for (const f of quranFields) if (item[f] === undefined) fail(`${where}: quran item missing ${f}`);
      if (item.ayahTo < item.ayahFrom) fail(`${where}: ayahTo < ayahFrom`);
      // Both apps set every Quran item in KFGQPC HAFS through the Complex's encoding, which reads Uthmani text only.
      // Items in the Uthmani text are rendered through the Complex's encoding; the al-Baqarah 201 dua is kept in the
      // simplified (imla'i) text the reviewer chose (R7), checked against quran-simple and quran.com imlaei.
      if (item.edition !== "alquran-cloud:quran-uthmani" && !(item.edition === "simplified-rasm" && item.partial === true)) fail(`${where}: quran items must be alquran-cloud:quran-uthmani (rendered in KFGQPC HAFS), or simplified-rasm for a partial excerpt, not ${item.edition}`);
      if (item.prefix !== undefined) {
        const basmala = reference["alquran-cloud.quran-uthmani"][`${item.surah}:1`]?.normalize("NFC").split(/\s+/).slice(0, 4).join(" ");
        if (item.prefix.normalize("NFC") !== basmala) fail(`${where}: prefix must be the basmala as alquran-cloud.quran-uthmani gives it for ${item.surah}:1`);
      }
    } else if ([...quranFields, "partial"].some(f => item[f] !== undefined)) fail(`${where}: quran fields on ${item.kind} item`);
    if ((item.kind === "review") !== (item.review === true)) fail(`${where}: kind review must match review: true`);
    if (item.count !== undefined && item.targetOptions) fail(`${where}: count and targetOptions are exclusive`);
    if (item.targetOptions && !item.targetOptions.includes(item.defaultTarget)) fail(`${where}: defaultTarget not in targetOptions`);
    if (item.noteIndex !== undefined && item.noteIndex >= item.details.length) fail(`${where}: noteIndex out of range`);
  }
}
// Surahs the ruqyah segments use: display name, id slug, ayah count. A new surah needs a row here.
const surahs = {
  50: ["سورة ق", "qaf", 45],
  72: ["سورة الجن", "jinn", 28],
  81: ["سورة التكوير", "takwir", 29],
  109: ["سورة الكافرون", "kafirun", 6],
  114: ["سورة الناس", "nas", 6]
};
const arabicDigits = n => String(n).replace(/[0-9]/g, d => String.fromCharCode(0x0660 + Number(d)));
for (const [i, segment] of ruqyah.segments.entries()) {
  const where = `ruqyah.segments[${i}] ${segment.id}`;
  unique(segment.id, where);
  segment.ayahs.forEach((ayah, j) => {
    if (j > 0 && ayah.number !== segment.ayahs[j - 1].number + 1) fail(`${where}: ayah ${ayah.number} not contiguous`);
    if (/[﴿﴾]/.test(ayah.text)) fail(`${where}: ayah ${ayah.number} text carries an ayah marker (the PWA numbers ayahs itself)`);
  });
  if (!segment.ayahs.length) continue;
  const first = segment.ayahs[0].number;
  const last = segment.ayahs.at(-1).number;
  const surah = surahs[segment.surahNumber];
  if (!surah) fail(`${where}: surah ${segment.surahNumber} is not in the validator's surah table`);
  else {
    const [name, slug, ayahCount] = surah;
    if (segment.surah !== name) fail(`${where}: surah «${segment.surah}» is not surah ${segment.surahNumber} «${name}»`);
    if (segment.id !== `${slug}-${first}-${last}`) fail(`${where}: id must be ${slug}-${first}-${last}`);
    if (last > ayahCount) fail(`${where}: surah ${segment.surahNumber} has ${ayahCount} ayahs`);
    const range = first === 1 && last === ayahCount ? "كاملة" : `الآيات ${arabicDigits(first)} – ${arabicDigits(last)}`;
    if (segment.range !== range) fail(`${where}: range «${segment.range}» must be «${range}»`);
  }
  const basmala = first === 1 && segment.surahNumber !== 9;
  if (segment.basmala !== basmala) fail(`${where}: basmala must be ${basmala} (only a segment opening a surah other than at-Tawbah)`);
  const previous = ruqyah.segments[i - 1];
  if (previous && (segment.surahNumber < previous.surahNumber || (segment.surahNumber === previous.surahNumber && first <= previous.ayahs.at(-1).number))) {
    fail(`${where}: segments must follow mushaf order (surah, then ayah) without overlap`);
  }
}
// The suras of the suwar pack, in mushaf order: id, display name, number, ayah count. Pages cover each sura exactly.
const suwarTable = [["kahf", "سورة الكهف", 18, 110], ["yasin", "سورة يس", 36, 83], ["saffat", "سورة الصافات", 37, 182], ["waqiah", "سورة الواقعة", 56, 96], ["mulk", "سورة الملك", 67, 30]];
if (suwar.suwar.map(s => s.id).join() !== suwarTable.map(([id]) => id).join()) fail(`suwar: suras must be ${suwarTable.map(([id]) => id).join(", ")} in that order`);
for (const [id, name, number, count] of suwarTable) {
  const sura = suwar.suwar.find(s => s.id === id);
  if (!sura) continue;
  if (sura.surah !== name || sura.surahNumber !== number) fail(`suwar ${id}: must be surah ${number} «${name}»`);
  const basmala = reference["alquran-cloud.quran-uthmani"][`${number}:1`]?.normalize("NFC").split(/\s+/).slice(0, 4).join(" ");
  if (suwar.basmala.normalize("NFC") !== basmala) fail(`suwar.basmala must be the basmala as alquran-cloud.quran-uthmani gives it for ${number}:1`);
  let next = 1;
  for (const [i, page] of sura.pages.entries()) {
    const where = `suwar.${id}.pages[${i}] ${page.id}`;
    unique(page.id, where);
    page.ayahs.forEach(ayah => {
      if (ayah.number !== next++) fail(`${where}: ayah ${ayah.number} out of order (pages must cover the sura contiguously)`);
      if (/[﴿﴾]/.test(ayah.text)) fail(`${where}: ayah ${ayah.number} text carries an ayah marker (the PWA numbers ayahs itself)`);
    });
    if (!page.ayahs.length) continue;
    const first = page.ayahs[0].number;
    const last = page.ayahs.at(-1).number;
    if (page.id !== `${id}-${first}-${last}`) fail(`${where}: id must be ${id}-${first}-${last}`);
    const range = first === last ? `الآية ${arabicDigits(first)}` : `الآيات ${arabicDigits(first)} – ${arabicDigits(last)}`;
    if (page.range !== range) fail(`${where}: range «${page.range}» must be «${range}»`);
  }
  if (next !== count + 1) fail(`suwar ${id}: pages cover ayahs 1…${next - 1}, surah ${number} has ${count}`);
}

// The suras of the tilawah pack: id, display name, number, ayah count. Ayahs cover the sura exactly; pages and quarters
// are where the Madani mushaf's pages and rub' al-hizb begin, equal in both layout snapshots.
const tilawahTable = [["baqarah", "سورة البقرة", 2, 286]];
if (tilawah.suwar.map(s => s.id).join() !== tilawahTable.map(([id]) => id).join()) fail(`tilawah: suras must be ${tilawahTable.map(([id]) => id).join(", ")} in that order`);
for (const [id, name, number, count] of tilawahTable) {
  const sura = tilawah.suwar.find(s => s.id === id);
  if (!sura) continue;
  const where = `tilawah ${id}`;
  if (sura.surah !== name || sura.surahNumber !== number) fail(`${where}: must be surah ${number} «${name}»`);
  const basmala = reference["alquran-cloud.quran-uthmani"][`${number}:1`]?.normalize("NFC").split(/\s+/).slice(0, 4).join(" ");
  if (tilawah.basmala.normalize("NFC") !== basmala) fail(`tilawah.basmala must be the basmala as alquran-cloud.quran-uthmani gives it for ${number}:1`);
  sura.ayahs.forEach((ayah, i) => {
    if (ayah.number !== i + 1) fail(`${where}: ayah ${ayah.number} out of order (ayahs must cover the sura contiguously)`);
    if (/[﴿﴾]/.test(ayah.text)) fail(`${where}: ayah ${ayah.number} text carries an ayah marker (the PWA numbers ayahs itself)`);
  });
  if (sura.ayahs.length !== count) fail(`${where}: ${sura.ayahs.length} ayahs, surah ${number} has ${count}`);
  for (const [field, key] of [["pages", "page"], ["quarters", "quarter"]]) {
    for (const [source, verses] of Object.entries(layouts)) {
      const expected = [];
      for (let ayah = 1; ayah <= count; ayah++) {
        const value = verses[`${number}:${ayah}`]?.[key];
        if (value === undefined) { fail(`${where}: reference/${source}.json lacks ${number}:${ayah} (run content-reference-refresh)`); break; }
        if (expected.at(-1)?.[key] !== value) expected.push({ [key]: value, from: ayah });
      }
      const ours = sura[field].map(entry => ({ [key]: entry[key], from: entry.from }));
      if (JSON.stringify(ours) !== JSON.stringify(expected)) fail(`${where}: ${field} differ from reference/${source}.json`);
    }
  }
  for (const [i, virtue] of sura.virtues.entries()) {
    if (virtue.ayah !== undefined && virtue.ayah > count) fail(`${where} virtues[${i}]: ayah ${virtue.ayah} is past the sura's ${count}`);
  }
}

for (const [i, item] of salawat.items.entries()) unique(item.id, `salawat.items[${i}] ${item.id}`);
if (!(salawat.quran.ayahTo >= salawat.quran.ayahFrom)) fail("salawat.quran: ayahTo < ayahFrom");

// ---- Quran comparison (rule 2) ----
const normalise = text => text.normalize("NFC").replace(/\s*﴿[\u0660-\u0669]+﴾/g, "").replace(/\s+/g, " ").trim();
const dropBasmala = (key, text) => (key.endsWith(":1") && key !== "1:1" && text.startsWith("بِسْمِ") ? text.split(" ").slice(4).join(" ") : text);
// quran.com encodes a few marks differently from tanzil-derived alquran.cloud; each rule removes only its own mark,
// in its own context: tatweel before superscript alef («تَبَـٰرَكَ»), and the small meem after tanween («شَيْـًۭٔا»,
// also after a shadda on the same letter, «ظِلٍّۢ»). Every other tatweel stays, so the seat of a hamza is compared
// exactly: hamza above on tatweel (U+0640 U+0654) and a bare hamza (U+0621) differ.
// Removing a tatweel can leave two marks out of canonical order («ٱلْـَٔـٰنَ»: hamza above before the superscript alef), so
// the result is put back into NFC.
const quranComEncoding = text => text.replace(/\u0640(?=\u0670)/g, "").replace(/([\u064B-\u064D]\u0651?)[\u06E2\u06ED]/g, "$1").normalize("NFC");
// Tanzil, and so alquran.cloud, writes a bare hamza after a lam inside a word («لِءَابَآئِهِمْ», «ٱلْءَاخِرِينَ»), which
// leaves the lam unjoined; quran.com joins the lam to a tatweel carrying the hamza («لِـَٔابَآئِهِمْ»). This maps
// alquran.cloud's spelling to quran.com's (a word-final hamza after lam, «مِّلْءُ», stays bare in every source and is
// not touched).
const tanzilHamzaSeat = text => tanzilSmallYeh(text.replace(/\u0644([\u064E\u0650\u0652]?)\u0621([\u064B-\u0650])(?=\p{L})/gu, "\u0644$1\u0640$2\u0654"));
// Tanzil writes a small yeh inside a word with U+06E6 («إِبْرَٰهِۦمَ», «ٱلنَّبِيِّۦنَ»), a spacing letter of joining type U
// that breaks the join of the letters around it; quran.com and the King Fahd Complex write a tatweel carrying the small
// high yeh U+06E7 («إِبْرَٰهِـۧمَ»). This maps alquran.cloud's spelling to theirs; a final small yeh («بِهِۦ») is untouched.
function tanzilSmallYeh(text) {
  return text.replace(/\u06E6(?=[\u0621-\u064A])/g, "\u0640\u06E7");
}
// Where that hamza carries a fatha and an alef follows, the King Fahd Complex's mushaf (text_qpc_hafs on quran.com)
// writes alef with hamza and madda joined to the lam: «لِأٓبَآئِهِمۡ», «ٱلۡأٓخِرِينَ», «ٱلۡأٓنَ». On a tatweel the hamza
// shows on a tooth, read «الئاخرين». Across the whole Quran each of quran.com's 277 «لـَٔا» is «لأٓ» in text_qpc_hafs, and
// every other tatweel hamza («فَـَٔامَنُوا۟», «مُتَّكِـِٔينَ») is spelt the same in both. Packs follow the King Fahd
// Complex; this maps the reference only, so a pack that keeps «لـَٔا» still fails.
const lamHamzaMadda = text => text.replace(/\u0644([\u064E\u0650\u0652]?)\u0640\u064E\u0654\u0627/g, "\u0644$1\u0623\u0653");
// Letters and vowels: drops shadda, sukun, Quranic annotation and pause marks, superscript alef and tatweel; keeps
// fatha, damma, kasra and tanween. Equal between quran-simple and imlaei on every reference verse.
const vowelled = text => text.replace(/[\u0651\u0652\u06D6-\u06ED\u0670\u0640]/g, "").replace(/\s+/g, " ").trim();

// [source, transform for both texts, spelling applied to the reference only]
const comparisons = {
  "alquran-cloud:quran-uthmani": [["alquran-cloud.quran-uthmani", tanzilHamzaSeat, lamHamzaMadda], ["quran-com.v4.uthmani", quranComEncoding, lamHamzaMadda]],
  "simplified-rasm": [["alquran-cloud.quran-simple", t => t, t => t], ["quran-com.v4.imlaei", vowelled, t => t]]
};

/** Word-level diff (LCS) as ["-ours", "+reference", …]; empty when equal. */
function wordDiff(ours, ref) {
  const a = ours.split(" ");
  const b = ref.split(" ");
  const lcs = Array.from({ length: a.length + 1 }, () => new Array(b.length + 1).fill(0));
  for (let i = a.length - 1; i >= 0; i--) for (let j = b.length - 1; j >= 0; j--) {
    lcs[i][j] = a[i] === b[j] ? lcs[i + 1][j + 1] + 1 : Math.max(lcs[i + 1][j], lcs[i][j + 1]);
  }
  const out = [];
  let i = 0;
  let j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] === b[j]) { i++; j++; }
    else if (j < b.length && (i === a.length || lcs[i][j + 1] >= lcs[i + 1][j])) out.push(`+${b[j++]}`);
    else out.push(`-${a[i++]}`);
  }
  return out;
}

/** Words wordFrom…wordTo (1-based, counting only tokens with a letter, so pause marks are not words) of `text`. */
function wordSlice(text, { wordFrom, wordTo }) {
  const tokens = text.split(" ");
  const words = tokens.flatMap((token, i) => (/\p{L}/u.test(token) ? [i] : []));
  if (!(Number.isInteger(wordFrom) && Number.isInteger(wordTo) && wordFrom >= 1 && wordFrom <= wordTo && wordTo <= words.length)) return null;
  return tokens.slice(words[wordFrom - 1], words[wordTo - 1] + 1).join(" ");
}

function compareQuran(where, id, edition, surah, from, to, text, excerpt) {
  for (const [source, transform, spelling] of comparisons[edition]) {
    const keys = Array.from({ length: to - from + 1 }, (_, k) => `${surah}:${from + k}`);
    const missing = keys.filter(k => reference[source][k] === undefined);
    if (missing.length) { fail(`${where}: ${source} lacks ${missing.join(", ")} (run content-reference-refresh)`); continue; }
    const ours = transform(normalise(text));
    let ref = spelling(transform(normalise(keys.map(k => dropBasmala(k, reference[source][k])).join(" "))));
    if (excerpt) {
      ref = wordSlice(ref, excerpt);
      if (ref === null) { fail(`${where}: excerpts.json words ${excerpt.wordFrom}…${excerpt.wordTo} are outside ${source}`); continue; }
    }
    if (ours === ref) continue;
    const diff = wordDiff(ours, ref);
    const exception = exceptions.find(e => e.items.includes(id) && e.source === source);
    if (exception && JSON.stringify(exception.diff) === JSON.stringify(diff)) { usedExceptions.add(exception); continue; }
    fail(`${where}: differs from ${source}: ${diff.join(" ")}`);
  }
}

/** Splits an adhkar Quran text at its ayah markers ﴿n﴾, which must number ayahFrom…ayahTo and close the text. */
function ayahTexts(where, item) {
  const markers = [...item.text.matchAll(/﴿([\u0660-\u0669]+)﴾/g)];
  const found = markers.map(m => m[1]).join(",");
  const expected = Array.from({ length: item.ayahTo - item.ayahFrom + 1 }, (_, k) => arabicDigits(item.ayahFrom + k)).join(",");
  if (found !== expected) { fail(`${where}: ayah markers ﴿${found || "none"}﴾, expected ﴿${expected}﴾`); return null; }
  if (item.text.match(/[﴿﴾]/g).length !== 2 * markers.length) { fail(`${where}: stray ﴿ or ﴾ outside an ayah marker`); return null; }
  if (item.text.slice(markers.at(-1).index + markers.at(-1)[0].length).trim()) { fail(`${where}: text continues after the last ayah marker`); return null; }
  return markers.map((m, k) => item.text.slice(k ? markers[k - 1].index + markers[k - 1][0].length : 0, m.index));
}

const partialItems = new Set();
for (const period of ["morning", "evening"]) {
  for (const item of adhkar.periods[period]) {
    if (item.kind !== "quran" || !(item.ayahTo >= item.ayahFrom)) continue;
    const where = `adhkar ${item.id}`;
    const texts = ayahTexts(where, item);
    if (!texts) continue;
    if (item.partial === true) {
      partialItems.add(item.id);
      if (!excerpts[item.id]) fail(`${where}: partial item needs its word range in reference/excerpts.json`);
      else compareQuran(where, item.id, item.edition, item.surah, item.ayahFrom, item.ayahTo, item.text, excerpts[item.id]);
      continue;
    }
    texts.forEach((text, k) => {
      const ayah = item.ayahFrom + k;
      compareQuran(`${where} ${item.surah}:${ayah}`, item.id, item.edition, item.surah, ayah, ayah, text, null);
    });
  }
}
for (const id of Object.keys(excerpts)) if (!partialItems.has(id)) fail(`excerpts.json: ${id} is not a partial Quran item`);
for (const segment of ruqyah.segments) {
  for (const ayah of segment.ayahs) {
    compareQuran(`ruqyah ${segment.id} ${segment.surahNumber}:${ayah.number}`, segment.id, ruqyah.edition, segment.surahNumber, ayah.number, ayah.number, ayah.text, null);
  }
}
for (const sura of suwar.suwar) {
  for (const page of sura.pages) {
    for (const ayah of page.ayahs) {
      compareQuran(`suwar ${page.id} ${sura.surahNumber}:${ayah.number}`, page.id, suwar.edition, sura.surahNumber, ayah.number, ayah.number, ayah.text, null);
    }
  }
}
// Tilawah ayahs: compared one by one; an exception names the ayah as `<sura id>-<ayah>`.
for (const sura of tilawah.suwar) {
  for (const ayah of sura.ayahs) {
    compareQuran(`tilawah ${sura.id} ${sura.surahNumber}:${ayah.number}`, `${sura.id}-${ayah.number}`, tilawah.edition, sura.surahNumber, ayah.number, ayah.number, ayah.text, null);
  }
}
if (salawat.quran.ayahTo >= salawat.quran.ayahFrom) {
  const { quran } = salawat;
  ayahTexts("salawat quran", quran)?.forEach((text, k) => {
    const ayah = quran.ayahFrom + k;
    compareQuran(`salawat quran ${quran.surah}:${ayah}`, "salawat-quran", quran.edition, quran.surah, ayah, ayah, text, null);
  });
}
// Sleep items: exactly one of quran, sura, text or steps; each Quran passage is compared ayah by ayah, and a sura names
// one of the suwar pack's.
const sleepIds = new Set();
for (const item of sleep.items) {
  const where = `sleep ${item.id}`;
  if (sleepIds.has(item.id)) fail(`${where}: duplicate id`);
  sleepIds.add(item.id);
  const bodies = ["quran", "sura", "text", "steps"].filter(key => item[key] !== undefined);
  if (bodies.length !== 1) fail(`${where}: needs exactly one of quran, sura, text or steps (has ${bodies.join(", ") || "none"})`);
  if (item.hadith && item.text === undefined) fail(`${where}: hadith names the wording of a text the item does not have`);
  if ((item.count === undefined) !== (item.countLabel === undefined)) fail(`${where}: count and countLabel go together`);
  if (item.sura !== undefined && !suwar.suwar.some(sura => sura.id === item.sura)) fail(`${where}: sura ${item.sura} is not in the suwar pack`);
  for (const [k, passage] of (item.quran ?? []).entries()) {
    if (!(passage.ayahTo >= passage.ayahFrom)) { fail(`${where} quran[${k}]: ayahTo before ayahFrom`); continue; }
    ayahTexts(`${where} quran[${k}]`, passage)?.forEach((text, n) => {
      const ayah = passage.ayahFrom + n;
      compareQuran(`${where} ${passage.surah}:${ayah}`, item.id, passage.edition, passage.surah, ayah, ayah, text, null);
    });
  }
}
for (const exception of exceptions) {
  if (!usedExceptions.has(exception)) fail(`exceptions.json: stale exception for ${exception.items.join(",")} vs ${exception.source}`);
  if (!reviewEntries.has(exception.reviewRecord)) fail(`exceptions.json: ${exception.reviewRecord} has no row in REVIEW.md`);
}

// ---- Quoted hadith ----
const bareLetters = text => text.normalize("NFC").replace(/[\u064B-\u065F\u0670\u0640\u06D6-\u06ED]/g, "").replace(/ى/g, "ي")
  .replace(/[ؤئ]/g, "ء")
  .replace(/[^\p{L}\s]/gu, " ").replace(/\s+/g, " ").trim();
const hadithText = (where, key, snapshot = hadithSnapshot, file = "hadith.salawat.json") => {
  const entry = snapshot[key];
  if (!entry) fail(`${where}: hadith ${key} is not in reference/${file}`);
  return entry ? bareLetters(entry.text) : null;
};
const checkNote = (where, note, snapshot, file) => {
  const quoted = note.text.includes("«") ? note.text.slice(note.text.indexOf("«") + 1, note.text.lastIndexOf("»")) : null;
  if (!note.hadith) { if (quoted !== null) fail(`${where}: a «…» quotation needs the hadith it comes from`); return; }
  if (!quoted) { fail(`${where}: names hadith ${note.hadith} but quotes nothing in «…»`); return; }
  const source = hadithText(where, note.hadith, snapshot, file);
  for (const part of quoted.split("…")) {
    if (source !== null && !source.includes(bareLetters(part))) fail(`${where}: «${part.trim()}» is not in hadith ${note.hadith}`);
  }
};
checkNote("salawat.virtue", salawat.virtue);
for (const item of salawat.items) {
  if (item.hadith) {
    const source = hadithText(`salawat ${item.id}`, item.hadith);
    if (source !== null && !source.includes(bareLetters(item.text))) fail(`salawat ${item.id}: text is not the wording of hadith ${item.hadith}`);
  }
  if (item.note) checkNote(`salawat ${item.id} note`, item.note);
}
for (const item of sleep.items) {
  if (item.hadith && item.text !== undefined) {
    const source = hadithText(`sleep ${item.id}`, item.hadith, sleepHadithSnapshot, "hadith.sleep.json");
    if (source !== null && !source.includes(bareLetters(item.text))) fail(`sleep ${item.id}: text is not the wording of hadith ${item.hadith}`);
  }
  if (item.note) checkNote(`sleep ${item.id} note`, item.note, sleepHadithSnapshot, "hadith.sleep.json");
}
for (const sura of tilawah.suwar) {
  sura.virtues.forEach((virtue, i) => checkNote(`tilawah ${sura.id} virtues[${i}]`, virtue, tilawahHadithSnapshot, "hadith.tilawah.json"));
}

// ---- Quoted scholars ----
const quoteText = text => text.normalize("NFC").replace(/\(\s+/g, "(").replace(/\s+\)/g, ")");
const adhkarById = new Map([...adhkar.periods.morning, ...adhkar.periods.evening].map(item => [item.id, item]));
for (const [i, quote] of quotes.entries()) {
  const where = `quotes.json quotes[${i}]`;
  if (!reviewEntries.has(quote.reviewRecord)) fail(`${where}: ${quote.reviewRecord} has no row in REVIEW.md`);
  if (!/^[a-z0-9.-]+$/.test(quote.source)) { fail(`${where}: source ${quote.source} is not a reference snapshot name`); continue; }
  const details = quote.items.map(id => adhkarById.get(id)?.details?.[quote.detail]);
  if (!details.length || details.some(detail => typeof detail !== "string")) { fail(`${where}: ${quote.items.join(", ")} lack detail ${quote.detail}`); continue; }
  if (details.some(detail => detail !== details[0])) fail(`${where}: ${quote.items.join(", ")} must share detail ${quote.detail}`);
  const [open, close] = [details[0].indexOf("«"), details[0].lastIndexOf("»")];
  if (open < 0 || close <= open + 1) { fail(`${where}: detail ${quote.detail} has no «…» quotation`); continue; }
  const transcript = readJSON(join(contentDir, "reference", `${quote.source}.json`)).transcript;
  if (!quoteText(transcript).includes(quoteText(details[0].slice(open + 1, close)))) fail(`${where}: the quotation in ${quote.items[0]} detail ${quote.detail} is not in ${quote.source}`);
}

if (errors.length) {
  for (const error of errors) console.error(`✗ ${error}`);
  console.error(`${errors.length} content error(s)`);
  process.exit(1);
}
const quranItems = [...adhkar.periods.morning, ...adhkar.periods.evening].filter(i => i.kind === "quran").length;
const ayahs = ruqyah.segments.reduce((n, s) => n + s.ayahs.length, 0);
const suwarAyahs = suwar.suwar.reduce((n, s) => n + s.pages.reduce((m, p) => m + p.ayahs.length, 0), 0);
const suwarPages = suwar.suwar.map(s => `${s.id} ${s.pages.length}`).join(", ");
console.log(`✓ content valid: adhkar ${adhkar.version} (${quranItems} quran items), ruqyah ${ruqyah.version} (${ayahs} ayahs), suwar ${suwar.version} (${suwarAyahs} ayahs; pages ${suwarPages}), salawat ${salawat.version} (${salawat.items.length} items), sleep ${sleep.version} (${sleep.items.length} items), tilawah ${tilawah.version} (${tilawah.suwar.map(s => `${s.id} ${s.ayahs.length} ayahs, ${s.pages.length} pages`).join("; ")}), ${usedExceptions.size} reviewed exception(s)`);
