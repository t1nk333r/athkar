# Audio

The iOS app bundles both files at its root for «صوت الأذان» in «تنبيهات الصلاة» (`AdhanSound`, spec/schema.md
`adhan_sound`). Both come from one recording of the adhan by Sheikh Nasser Al-Qatami (ناصر القطامي).

| File | What | Format | SHA-256 |
|------|------|--------|---------|
| `adhan-takbeer.caf` | The opening takbeer: the notification's sound for «التكبير» and «الأذان كاملًا» | IMA4, mono, 22.05 kHz, 27.0 s | `feca96a64a992d6ac5d7e6934d07c4ea4ee7e0bd6d7828b3648d5330f64b446d` |
| `adhan-full.m4a` | The whole adhan, which the app plays for «الأذان كاملًا» | AAC, stereo, 96 kbit/s, 132.6 s | `46f1cf85d96ab819ef278b7b435f8cc88ffcb6b405684b3f678bac66b91c0e70` |

## Source

`athan.mp3` from https://archive.org/details/AthanQatami, uploaded 2010-05-23 (ID3 date 2009), SHA-256
`c10b5055dde3470d932da650e8c6bd96b9a7496a04830ab773b953fc5b68649a`, 132.6 s.

- `adhan-takbeer.caf` is cut from 0 s and fades out in the pause before «أشهد أن لا إله إلا الله». iOS plays a
  notification sound only if it is under 30 seconds, and plays the default sound instead of a longer file.
- `adhan-full.m4a` is the whole file, re-encoded without cuts.

The recording is the regular adhan, without «الصلاة خير من النوم». Fajr therefore gets only the takbeer, never the
whole adhan.

## Licence

No licence is stated for the recording. On 2026-12-02 the owner chose to keep it in the App Store build too, because
the other adhan apps carry the same recording (plans/app-store-release.md, "Decided on 2026-12-02").

Do not re-encode the files. Their hashes are recorded above.
