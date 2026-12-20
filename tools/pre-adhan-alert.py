#!/usr/bin/env python3
"""Synthesizes the samples of `audio/pre-adhan-alert.caf`: the soft alert «منبّه» rings for a prayer reminder before
the adhan («قبل الأذان بـ…»), never the adhan's takbeer or the iPhone's Clock alarm sound.

Writes 16-bit little-endian mono PCM at 48 kHz to standard output. Pipe it into ffmpeg as audio/README.md shows:

    python3 tools/pre-adhan-alert.py | ffmpeg -f s16le -ar 48000 -ac 1 -i - -c:a pcm_s16le \
      -fflags +bitexact -map_metadata -1 -f caf audio/pre-adhan-alert.caf

The alert is two pairs of identical soft beeps, 0.15 s each at 740 Hz, then silence. Every beep is the same single
pure tone with a soft attack and release: a plain alert signal, with no melody, notes or harmony, so nothing
musical. The output is deterministic: the same script and command produce the same bytes, whose SHA-256
audio/README.md records.
"""

import math
import struct
import sys

RATE = 48_000
SECONDS = 1.5
FREQUENCY = 740.0  # Hz, one neutral tone; both beeps are the same pitch
BEEPS = [(0.00, 0.15), (0.22, 0.15), (0.72, 0.15), (0.94, 0.15)]  # (start s, length s): beep-beep, beep-beep
ATTACK = 0.010  # s, raised-cosine attack, no click
RELEASE = 0.060  # s, raised-cosine release, a soft end
PEAK = 0.55  # -5.2 dBFS: gentle, yet audible at alarm volume


def alert() -> list[float]:
    total = int(RATE * SECONDS)
    samples = [0.0] * total
    attack = int(ATTACK * RATE)
    release = int(RELEASE * RATE)
    for start, length in BEEPS:
        first = int(start * RATE)
        count = int(length * RATE)
        for n in range(count):
            envelope = 1.0
            if n < attack:
                envelope = 0.5 - 0.5 * math.cos(math.pi * n / attack)
            remaining = count - 1 - n
            if remaining < release:
                envelope *= 0.5 - 0.5 * math.cos(math.pi * remaining / release)
            samples[first + n] += PEAK * envelope * math.sin(2 * math.pi * FREQUENCY * n / RATE)
    return samples


def main() -> None:
    out = sys.stdout.buffer
    for x in alert():
        out.write(struct.pack("<h", max(-32768, min(32767, round(x * 32767)))))


if __name__ == "__main__":
    main()
