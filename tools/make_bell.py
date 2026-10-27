#!/usr/bin/env python3
"""Synthesise the wind-chime bell: python3 tools/make_bell.py assets/bell.wav

16 kHz, 16-bit, mono, 2.0 s. Three slightly inharmonic partials with
exponential decay, a 5 ms linear attack and a 50 ms linear release, so the
tail ends at silence rather than a click. Deterministic.
"""
import math
import struct
import sys
import wave

RATE = 16000
SECONDS = 2.0
F0 = 784.0
PARTIALS = ((1.0, 1.0, 0.9), (2.76, 0.45, 0.45), (5.40, 0.2, 0.2))  # ratio, amp, tau
ATTACK = 0.005
RELEASE = 0.050
PEAK = 0.7


def main(path):
    n = int(RATE * SECONDS)
    release = RELEASE * RATE  # samples; the last one is silent
    raw = []
    for i in range(n):
        t = i / RATE
        s = sum(a * math.exp(-t / tau) * math.sin(2 * math.pi * F0 * r * t)
                for r, a, tau in PARTIALS)
        raw.append(s * min(1.0, t / ATTACK) * min(1.0, (n - 1 - i) / release))
    scale = PEAK * 32767 / max(abs(s) for s in raw)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", round(s * scale)) for s in raw))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "assets/bell.wav")
