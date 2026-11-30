# Searching the adhkar

The iOS app searches the text of the adhkar it bundles: the morning and evening adhkar, «أذكار النوم», «الصلاة على النبي ﷺ»
and the ruqyah segments (`plans/reference-app-adoption.md`, slice E). The PWA has no search yet; these rules are written
so it can follow. AthkarCore's `ArabicSearch` implements them, and `ArabicSearchTests` holds the cases.

## Normalising

The query and every searched text are normalised the same way, so a reader types plain letters:

- Dropped: tashkeel and the Quranic marks (U+0610–U+061A, U+064B–U+065F, the superscript alef U+0670, U+06D6–U+06ED),
  tatweel (U+0640) and a bare hamza (U+0621).
- Folded: the alef forms أ إ آ ٱ ٲ ٳ to ا; ى and ی to ي; ة to ه; ؤ to و; ئ to ي.
- Arabic-Indic and Extended Arabic-Indic digits become 0–9. Latin letters are lower-cased.
- Punctuation, symbols and any white space become one space; leading and trailing spaces go.

So «ٱللَّهُ لَآ إِلَٰهَ إِلَّا هُوَ» and «الله لا اله الا هو» read the same.

## Matching

A query is split into words after normalising. An item matches when every word appears somewhere in its normalised
text (its title, prefix and text, and for a ruqyah segment its sura and ayahs), in any order, as part of a word or a
whole one. A query with no words matches nothing.

The Uthmani spelling of some words still differs from the plain one after normalising (ٱلصَّلَوٰةَ reads «الصلوه», not
«الصلاه»), so a query typed in plain spelling can miss a Quran passage that uses such a word.

## Results

Results keep the decks' order (morning, evening, sleep, salawat, ruqyah), and within a deck the cards' order. Each shows
its deck, its card number and the start of its text. Opening one shows the whole card read-only, with its source; it
opens the card in its deck only when the deck lets the reader move there (the adhkar deck waits for each card to be read
before the next).
