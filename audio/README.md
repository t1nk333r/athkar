# Audio

The iOS app bundles these files at its root for «صوت الأذان» in «تنبيهات الصلاة» (`AdhanSound`, spec/schema.md
`adhan_sound`). The adhan files come from one recording of the adhan by Sheikh Nasser Al-Qatami (ناصر القطامي);
`pre-adhan-chime.caf` and `silence.caf` are synthesized, not recorded.

| File | What | Format | SHA-256 |
|------|------|--------|---------|
| `adhan-takbeer.caf` | The opening takbeer: the notification's sound for «التكبير» and «الأذان كاملًا» | IMA4, mono, 22.05 kHz, 27.0 s | `feca96a64a992d6ac5d7e6934d07c4ea4ee7e0bd6d7828b3648d5330f64b446d` |
| `adhan-takbeer-alarm.caf` | The same takbeer for «منبّه»'s alarms at the adhan (AlarmKit, iOS 26 and later) | Linear PCM, 16-bit, mono, 48 kHz, 27.0 s | `9e7883c8029a277f55f0d192712d08e6e6bd82ac18be073a1e023492b41e9bf1` |
| `pre-adhan-chime.caf` | A gentle chime for «منبّه»'s alarms before the adhan («قبل الأذان بـ…») | Linear PCM, 16-bit, mono, 48 kHz, 3.0 s | `0f2e56823e97e1b26a396c9f42ca9f86a4198d2881633e79a98d6c52c3903d1e` |
| `adhan-full.m4a` | The whole adhan, which the app plays for «الأذان كاملًا» | AAC, stereo, 96 kbit/s, 132.6 s | `46f1cf85d96ab819ef278b7b435f8cc88ffcb6b405684b3f678bac66b91c0e70` |
| `silence.caf` | The alert iOS requires of a scheduled Live Activity («عدّاد الصلاة»), which should not sound beside the prayer's own reminder | Linear PCM, 16-bit, mono, 48 kHz, 0.5 s | `b93a7775f0691f2ef44e2882e910e1aa9a9973b9b02dd456bd1b3d2709570336` |

## Source

`athan.mp3` from https://archive.org/details/AthanQatami, uploaded 2010-05-23 (ID3 date 2009), SHA-256
`c10b5055dde3470d932da650e8c6bd96b9a7496a04830ab773b953fc5b68649a`, 132.6 s.

- `adhan-takbeer.caf` is cut from 0 s and fades out in the pause before «أشهد أن لا إله إلا الله». iOS plays a
  notification sound only if it is under 30 seconds, and plays the default sound instead of a longer file.
- `adhan-takbeer-alarm.caf` is the same cut from `athan.mp3`, faded over its last 0.8 s (26.2–27.0 s):

  ```sh
  ffmpeg -i athan.mp3 -t 27 -af "afade=t=out:st=26.2:d=0.8" -ac 1 -ar 48000 -c:a pcm_s16le \
    -fflags +bitexact -map_metadata -1 -f caf adhan-takbeer-alarm.caf
  ```

  AlarmKit's alert sound (the prayer reminders' «منبّه», `AlarmKitReminderScheduler`) rings this copy. In 1.24 the
  alarm was given the notification's `adhan-takbeer.caf` (IMA4 at 22.05 kHz), and it rang the system's own alarm
  sound instead of the takbeer.
- `pre-adhan-chime.caf` is not from the recording: `tools/pre-adhan-chime.py` synthesizes a gentle bell chime (a
  rising C5–E5–G5–C6 arpeggio a fifth of a second apart, the peak at -3 dBFS, fading to silence by 3 s), and ffmpeg
  packs the samples:

  ```sh
  python3 tools/pre-adhan-chime.py | ffmpeg -f s16le -ar 48000 -ac 1 -i - -c:a pcm_s16le \
    -fflags +bitexact -map_metadata -1 -f caf audio/pre-adhan-chime.caf
  ```

  AlarmKit's alert sound (the prayer reminders' «منبّه», `AlarmKitReminderScheduler`) rings it for the reminders
  before the adhan («قبل الأذان بـ…»), whatever «صوت الأذان» says; the reminder at the adhan rings the takbeer or
  the system's alarm sound. Before it, a pre-adhan alarm rang the iPhone's own Clock alarm sound.
- `silence.caf` is half a second of silence:

  ```sh
  ffmpeg -f lavfi -i anullsrc=r=48000:cl=mono -t 0.5 -c:a pcm_s16le \
    -fflags +bitexact -map_metadata -1 -f caf audio/silence.caf
  ```
- `adhan-full.m4a` is the whole file, re-encoded without cuts.

The recording is the regular adhan, without «الصلاة خير من النوم». Fajr therefore gets only the takbeer, never the
whole adhan.

## Licence

No licence is stated for the recording. On 2026-12-02 the owner chose to keep it in the App Store build too, because
the other adhan apps carry the same recording (plans/app-store-release.md, "Decided on 2026-12-02").

Do not re-encode `adhan-takbeer.caf` or `adhan-full.m4a`; their hashes are recorded above. Should the alarm copy ever
need regenerating, cut it from `athan.mp3` as shown, not from `adhan-takbeer.caf`.
