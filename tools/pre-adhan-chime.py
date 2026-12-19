#!/usr/bin/env python3
"""Synthesizes the samples of `audio/pre-adhan-chime.caf`: the gentle chime «منبّه» rings for a prayer reminder
before the adhan («قبل الأذان بـ…»), never the adhan's takbeer or the iPhone's Clock alarm sound.

Writes 16-bit little-endian mono PCM at 48 kHz to standard output. Pipe it into ffmpeg as audio/README.md shows:

    python3 tools/pre-adhan-chime.py | ffmpeg -f s16le -ar 48000 -ac 1 -i - -c:a pcm_s16le \
      -fflags +bitexact -map_metadata -1 -f caf audio/pre-adhan-chime.caf

The chime is two phrases of soft bell notes, a rising C major arpeggio (C5, E5, G5, C6) and its answer (E5, G5, C6)
three seconds later, each note a few decaying partials with a 10 ms soft attack. The output is deterministic: the
same script and command produce the same bytes, whose SHA-256 audio/README.md records.
"""

import math
import struct
import sys

RATE = 48_000
SECONDS = 10.0
PEAK = 0.70  # -3.1 dBFS: gentle, yet audible at alarm volume
FADE_OUT = 0.8  # s, the last 0.8 s fade to silence
ATTACK = 0.010  # s, raised-cosine attack on every note, no click

# (frequency Hz, start s, velocity)
NOTES = [
    (523.25, 0.00, 0.80),  # C5
    (659.25, 0.42, 0.78),  # E5
    (783.99, 0.84, 0.82),  # G5
    (1046.50, 1.26, 0.55),  # C6
    (659.25, 4.30, 0.60),  # E5
    (783.99, 4.72, 0.63),  # G5
    (1046.50, 5.14, 0.68),  # C6
]

# (ratio to the note's frequency, amplitude, decay factor). The slightly detuned twin of the fundamental gives the
# slow shimmer of a struck chime; 4.16 is an inharmonic bell partial; 0.5 adds a warm sub-octave.
PARTIALS = [
    (1.0, 1.00, 1.00),
    (1.0012, 0.30, 0.96),
    (2.0, 0.30, 0.55),
    (3.0, 0.10, 0.32),
    (4.16, 0.045, 0.18),
    (0.5, 0.15, 1.10),
]

DECAY = 1.5  # s, the fundamental's time constant
DECAY_SLOPE = 0.35  # higher notes decay a little faster


def chime() -> list[float]:
    total = int(RATE * SECONDS)
    samples = [0.0] * total
    for frequency, start, velocity in NOTES:
        tau = DECAY * (659.25 / frequency) ** DECAY_SLOPE
        first = int(start * RATE)
        attack = int(ATTACK * RATE)
        for ratio, amplitude, decay in PARTIALS:
            hz = frequency * ratio
            taper = tau * decay
            gain = velocity * amplitude
            for i in range(first, total):
                n = i - first
                envelope = math.exp(-n / (RATE * taper))
                if envelope < 1e-4:
                    break
                if n < attack:
                    envelope *= 0.5 - 0.5 * math.cos(math.pi * n / attack)
                samples[i] += gain * envelope * math.sin(2 * math.pi * hz * n / RATE)
    peak = max(abs(x) for x in samples)
    samples = [x * PEAK / peak for x in samples]
    fade = int(FADE_OUT * RATE)
    for i in range(total - fade, total):
        k = (total - 1 - i) / fade
        samples[i] *= 0.5 - 0.5 * math.cos(math.pi * k)
    return samples


def main() -> None:
    out = sys.stdout.buffer
    for x in chime():
        out.write(struct.pack("<h", max(-32768, min(32767, round(x * 32767)))))


if __name__ == "__main__":
    main()
