#!/usr/bin/env python3
"""Makes Fit One's notification chime: three rising bell notes (G5, C6, E6),
the last one ringing out. Pure Python (no numpy), so anyone can re-run it.

Usage: python3 tool/make_notification_sound.py
Writes the same WAV to:
  android/app/src/main/res/raw/fitone_chime.wav   (Android notification sound)
  ios/Runner/fitone_chime.wav                      (iOS notification sound)
"""
import math
import struct
import wave
from pathlib import Path

RATE = 44100
LENGTH = 1.25  # seconds

# (start s, frequency Hz, decay s, loudness)
NOTES = [
    (0.00, 783.99, 0.28, 0.80),   # G5
    (0.12, 1046.50, 0.30, 0.85),  # C6
    (0.24, 1318.51, 0.75, 1.00),  # E6, rings out
]

# Bell partials: (ratio to the note, relative level, decay factor).
# A touch of the inharmonic 2.76 partial makes it a bell, not a beep.
PARTIALS = [(1.0, 1.0, 1.0), (2.0, 0.32, 0.6), (2.76, 0.14, 0.45), (4.07, 0.05, 0.3)]


def sample(t: float) -> float:
    v = 0.0
    for start, freq, decay, level in NOTES:
        dt = t - start
        if dt < 0:
            continue
        attack = min(1.0, dt / 0.004)  # 4 ms, no click
        for ratio, rel, dfac in PARTIALS:
            env = math.exp(-dt / (decay * dfac))
            v += level * rel * attack * env * math.sin(2 * math.pi * freq * ratio * dt)
    return v


def main() -> None:
    n = int(RATE * LENGTH)
    raw = [sample(i / RATE) for i in range(n)]
    # Fade the tail to silence and normalise to -1 dBFS.
    fade = int(RATE * 0.15)
    for i in range(fade):
        raw[n - fade + i] *= 1 - i / fade
    peak = max(abs(x) for x in raw) or 1.0
    gain = (10 ** (-1 / 20)) / peak
    frames = b''.join(struct.pack('<h', int(max(-1, min(1, x * gain)) * 32767)) for x in raw)
    root = Path(__file__).resolve().parent.parent
    for out in (
        root / 'android/app/src/main/res/raw/fitone_chime.wav',
        root / 'ios/Runner/fitone_chime.wav',
    ):
        out.parent.mkdir(parents=True, exist_ok=True)
        with wave.open(str(out), 'wb') as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(frames)
        print(f'wrote {out.relative_to(root)} ({out.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main()
