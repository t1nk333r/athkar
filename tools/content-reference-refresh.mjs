// Re-fetches the frozen Quran reference snapshots in content/reference/ for every ayah the packs use.
// Run only as a deliberate commit that records why the upstream text was refreshed (NATIVE_APP_PLAN.md 5.3.2).
//   node tools/content-reference-refresh.mjs
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { contentDir, readJSON } from "./content-lib.mjs";

const adhkar = readJSON(join(contentDir, "adhkar.v1.json"));
const ruqyah = readJSON(join(contentDir, "ruqyah.v1.json"));
const suwar = readJSON(join(contentDir, "suwar.v1.json"));
const salawat = readJSON(join(contentDir, "salawat.v1.json"));
const sleep = readJSON(join(contentDir, "sleep.v1.json"));
const tilawah = readJSON(join(contentDir, "tilawah.v1.json"));

const wanted = new Map(); // surah -> Set(ayah)
const want = (surah, ayah) => (wanted.get(surah) ?? wanted.set(surah, new Set()).get(surah)).add(ayah);
for (const item of [...adhkar.periods.morning, ...adhkar.periods.evening]) {
  if (item.kind !== "quran") continue;
  for (let a = item.ayahFrom; a <= item.ayahTo; a++) want(item.surah, a);
}
for (const segment of ruqyah.segments) for (const ayah of segment.ayahs) want(segment.surahNumber, ayah.number);
for (const sura of suwar.suwar) for (const page of sura.pages) for (const ayah of page.ayahs) want(sura.surahNumber, ayah.number);
for (let a = salawat.quran.ayahFrom; a <= salawat.quran.ayahTo; a++) want(salawat.quran.surah, a);
for (const passage of sleep.items.flatMap(item => item.quran ?? [])) {
  for (let a = passage.ayahFrom; a <= passage.ayahTo; a++) want(passage.surah, a);
}
for (const sura of tilawah.suwar) for (const ayah of sura.ayahs) want(sura.surahNumber, ayah.number);
// The tilawah page's mushaf structure: page, juz' and rub' al-hizb of every ayah of its suras, from both sources.
const laidOut = new Set(tilawah.suwar.map(sura => sura.surahNumber));

async function getJSON(url) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`${url}: HTTP ${response.status}`);
  return response.json();
}

const retrieved = new Date().toISOString().slice(0, 10);
const snapshots = {
  "alquran-cloud.quran-uthmani": { source: "https://api.alquran.cloud/v1 edition quran-uthmani", verses: {} },
  "alquran-cloud.quran-simple": { source: "https://api.alquran.cloud/v1 edition quran-simple", verses: {} },
  "quran-com.v4.uthmani": { source: "https://api.quran.com/api/v4 field text_uthmani", verses: {} },
  "quran-com.v4.imlaei": { source: "https://api.quran.com/api/v4 field text_imlaei", verses: {} }
};
// Madani mushaf layout (604 pages) per ayah, by the ayah's first word: { page, juz, quarter } (quarter = rub' al-hizb 1…240).
const layouts = {
  "alquran-cloud.layout": { source: "https://api.alquran.cloud/v1 edition quran-uthmani fields page, juz, hizbQuarter", verses: {} },
  "quran-com.v4.layout": { source: "https://api.quran.com/api/v4 fields page_number, juz_number, rub_el_hizb_number", verses: {} }
};

for (const surah of [...wanted.keys()].sort((a, b) => a - b)) {
  const ayahs = wanted.get(surah);
  const aqc = await getJSON(`https://api.alquran.cloud/v1/surah/${surah}/editions/quran-uthmani,quran-simple`);
  for (const edition of aqc.data) {
    const target = snapshots[`alquran-cloud.${edition.edition.identifier}`];
    target.upstreamVersion ??= `${edition.edition.identifier} (${edition.edition.source ?? "tanzil"})`;
    for (const ayah of edition.ayahs) if (ayahs.has(ayah.numberInSurah)) target.verses[`${surah}:${ayah.numberInSurah}`] = ayah.text;
    if (laidOut.has(surah) && edition.edition.identifier === "quran-uthmani") {
      for (const ayah of edition.ayahs) layouts["alquran-cloud.layout"].verses[`${surah}:${ayah.numberInSurah}`] = { page: ayah.page, juz: ayah.juz, quarter: ayah.hizbQuarter };
    }
  }
  const qc = await getJSON(`https://api.quran.com/api/v4/verses/by_chapter/${surah}?fields=text_uthmani,text_imlaei&per_page=300`);
  for (const verse of qc.verses) {
    if (!ayahs.has(verse.verse_number)) continue;
    snapshots["quran-com.v4.uthmani"].verses[verse.verse_key] = verse.text_uthmani;
    snapshots["quran-com.v4.imlaei"].verses[verse.verse_key] = verse.text_imlaei;
  }
  if (laidOut.has(surah)) {
    for (const verse of qc.verses) layouts["quran-com.v4.layout"].verses[verse.verse_key] = { page: verse.page_number, juz: verse.juz_number, quarter: verse.rub_el_hizb_number };
  }
}

for (const [name, snapshot] of Object.entries(snapshots)) {
  const count = Object.keys(snapshot.verses).length;
  const expected = [...wanted.values()].reduce((n, s) => n + s.size, 0);
  if (count !== expected) throw new Error(`${name}: got ${count} verses, expected ${expected}`);
  writeFileSync(join(contentDir, "reference", `${name}.json`), `${JSON.stringify({ retrieved, ...snapshot }, null, 2)}\n`);
  console.log(`${name}: ${count} verses`);
}
for (const [name, layout] of Object.entries(layouts)) {
  const count = Object.keys(layout.verses).length;
  const expected = tilawah.suwar.reduce((n, sura) => n + sura.ayahs.length, 0);
  if (count !== expected) throw new Error(`${name}: got ${count} verses, expected ${expected}`);
  writeFileSync(join(contentDir, "reference", `${name}.json`), `${JSON.stringify({ retrieved, ...layout }, null, 2)}\n`);
  console.log(`${name}: ${count} verses`);
}
