# Searching the adhkar

The iOS app searches the text of the adhkar it bundles: the morning and evening adhkar, «أذكار النوم», «الصلاة على النبي ﷺ»
and every ruqyah segment, whichever sura the ruqyah shows (`plans/reference-app-adoption.md`, slice E). The PWA has no
search yet; these rules are written so it can follow. AthkarCore's `ArabicSearch` implements them, and
`fixtures/search.json` holds the cases (`ArabicSearchTests` reads them).

## Normalising

The query and every searched text are normalised the same way, so a reader types plain letters:

- Dropped: tashkeel and the Quranic marks (U+0610–U+061A, U+064B–U+065F, U+06D6–U+06ED), the superscript alef U+0670
  (but see "Mushaf spelling"), tatweel (U+0640), a bare hamza (U+0621) and format characters (Unicode category Cf,
  such as the direction marks U+200E, U+200F and U+061C a pasted query may carry).
- Folded: the alef forms أ إ آ ٱ ٲ ٳ to ا; ى and ی to ي; ة to ه; ؤ to و; ئ to ي.
- Arabic-Indic and Extended Arabic-Indic digits become 0–9. Latin letters are lower-cased.
- Punctuation, symbols and any white space become one space; leading and trailing spaces go. A letter-like sign such as
  ﷺ (U+FDFA, category Lo) is kept.

So «ٱللَّهُ لَآ إِلَٰهَ إِلَّا هُوَ» and «الله لا اله الا هو» read the same.

## Mushaf spelling

The mushaf writes some long a's as a superscript alef where the common spelling writes an alef: ٱلسَّمَٰوَٰتِ is
«السماوات», ٱلصَّٰلِحَٰتِ «الصالحات»; on a waw it stands for the alef, ٱلصَّلَوٰةَ «الصلاة». Elsewhere the common spelling
drops it too: إِلَٰهَ «إله», ٱلرَّحْمَٰنِ «الرحمن», ذَٰلِكَ «ذلك». So mushaf text (the adhkar's Quran items, the reading
decks' passages, the ruqyah's ayahs) is searched in two readings: with the superscript alef dropped, and with it read as
an alef (taking the place of a waw it sits on). A query matches either. Against the imla'i reference text
(`content/reference/quran-com.v4.imlaei.json`), the two readings find 97.7% of the bundled passages' words as commonly
spelled. What they still miss are other spelling differences: a hamza with no seat in the mushaf (شيئا, يسألونك,
أرأيتم), «الليل» written with one lam, and ى with a superscript alef before a suffix (هواه, أحصاها). The plan's route,
searching the imla'i text itself, would close them, and needs each card's ayah numbers in the app.

## Matching

A query is split into words after normalising; one-letter words are left out, since they match nearly every text. An item
matches when every word appears somewhere in its searchable text, in any order, as part of a word or a whole one: its
title and prefix, its text, its count label, its source lines and notes, and for a ruqyah segment its sura, range and
ayahs. A query with no words matches nothing.

## Results

Results keep the decks' order (morning, evening, sleep, salawat, ruqyah by sura), and within a deck the cards' numbers
(the content's order, which «ترتيب الأذكار الطويلة» does not change). Each shows its deck (and the ruqyah's sura), its
card number (within its sura for the ruqyah) and the start of its text.
Opening one shows the whole card read-only, mushaf text in the mushaf face, with its sources. «افتح البطاقة» closes the
search and then opens the card in its deck, only when the deck lets the reader move there (the adhkar deck waits for each
card to be read before the next); a ruqyah segment opens its sura, at the segment when the lock allows. A day that rolled
over while the search was open leaves the deck where the new day starts it.
