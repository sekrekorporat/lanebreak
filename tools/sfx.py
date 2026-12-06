#!/usr/bin/env python3
"""LANEBREAK own one-shot cues rendered offline (round 10 SIDE A 3 item 2, AUDIO 7 / carried AUDIO 5 item 3).
usage: python3 tools/sfx.py [out dir = assets/audio] [--check]
Writes end_win.wav and end_lose.wav (3.0 s, 44.1 kHz, 16-bit mono): own end stingers on the v3c horn of
tools/music.py (horn_note: 12 partials at 1/k^1.15 through tanh, 0.4 % vibrato at 5.2 Hz, 0.07 s attack, 0.7 Hz
swell), each note doubled an octave down like the calm-stem melody.
  win:  D minor -> D major resolve: A4 C5 -> D5 over D3 F3 A3, then D3 F#3 A3 with F#5 on top, D2 pedal, two soft
        taiko hits (110 -> 52 Hz) at 0 and 0.9 s.
  lose: falling D minor line A4 F4 E4 D4 over D2 + A2 + F3, one-pole low-pass that darkens as it falls, pitch sags
        30 cents over the last 0.9 s.
Peak-normalised to 0.8 (-1.9 dBFS); --check prints duration, sample peak and true peak (4x oversampled) and fails if
a file is < 2.5 s or its true peak is > -1 dBFS. Rendered offline because the same voices in GDScript cost ~13 s of
startup on this machine. Own work, no samples (CREDITS.md)."""
import sys, os, wave
import numpy as np

SR = 44100
LEN = 3.0
# [start s, length s, MIDI, gain, release s]
WIN = [[0.0, 0.45, 69, 1.0, 0.10], [0.45, 0.45, 72, 1.0, 0.10], [0.9, 2.05, 74, 1.0, 0.7], [1.5, 1.45, 78, 0.55, 0.7],
       [0.0, 0.9, 50, 0.4, 0.12], [0.0, 0.9, 53, 0.36, 0.12], [0.0, 0.9, 57, 0.36, 0.12],
       [0.9, 2.05, 50, 0.4, 0.8], [0.9, 2.05, 54, 0.36, 0.8], [0.9, 2.05, 57, 0.36, 0.8], [0.0, 2.95, 38, 0.42, 0.9]]
LOSE = [[0.0, 0.6, 69, 1.0, 0.12], [0.6, 0.6, 65, 1.0, 0.12], [1.2, 0.6, 64, 1.0, 0.12], [1.8, 1.15, 62, 1.0, 0.7],
        [0.0, 2.95, 38, 0.45, 0.9], [0.0, 2.95, 45, 0.38, 0.9], [0.3, 2.65, 53, 0.3, 0.9]]


def midi(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def horn_wave(ph):   # ph in radians
    return sum(np.sin(k * ph) / k ** 1.15 for k in range(1, 13))


def horn_notes(notes, bend=None):
    n = int(LEN * SR); t = np.arange(n) / SR; out = np.zeros(n)
    for st, ln, m, g, rel in notes:
        i0, i1 = int(st * SR), min(n, int((st + ln) * SR))
        x = t[i0:i1] - st
        f = midi(m) * (1 + 0.004 * np.sin(2 * np.pi * 5.2 * x) * np.minimum(1, x / 0.4))
        if bend is not None: f = f * bend[i0:i1]
        ph = 2 * np.pi * np.cumsum(f) / SR
        w = horn_wave(ph) + 0.5 * horn_wave(ph * 0.5)
        e = np.minimum(1, x / 0.07) * np.clip((ln - x) / rel, 0, 1) * (0.85 + 0.15 * np.sin(2 * np.pi * 0.7 * x))
        out[i0:i1] += np.tanh(w * 0.9) * e * 0.35 * g
    return out


def taiko(at, n):
    t = np.arange(n) / SR; s = np.zeros(n)
    x = t - at; on = (x >= 0) & (x < 0.6); xx = x[on]
    cyc = np.where(xx < 0.25, 110 * xx - 116 * xx * xx, 20.25 + 52 * (xx - 0.25))
    s[on] = np.sin(2 * np.pi * cyc) * np.exp(-xx * 7) * 0.5
    return s


def end_win():
    n = int(LEN * SR)
    return horn_notes(WIN) + taiko(0.0, n) + taiko(0.9, n)


def end_lose():
    n = int(LEN * SR); t = np.arange(n) / SR
    ss = np.clip((t - (LEN - 0.9)) / 0.9, 0, 1); ss = ss * ss * (3 - 2 * ss)
    s = horn_notes(LOSE, bend=2 ** (-0.3 / 12 * ss))
    k = 0.16 + (0.035 - 0.16) * t / LEN
    y = np.zeros(n); acc = 0.0
    for i in range(n):
        acc += (s[i] - acc) * k[i]; y[i] = acc
    return y * 2.2


def norm(a, cap=0.8):
    p = np.max(np.abs(a)); a = a * (cap / p if p > cap else 1.0)
    fade = int(0.01 * SR); a[-fade:] *= np.linspace(1, 0, fade)
    return a


def write(path, a):
    w = wave.open(path, "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((np.clip(a, -1, 1) * 32767).astype(np.int16).tobytes()); w.close()


def check(path):
    w = wave.open(path); sr = w.getframerate(); a = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16) / 32768.0
    dur = len(a) / sr
    from numpy.fft import rfft, irfft
    N = len(a); A = rfft(a); up = np.zeros(N * 2 + 1, dtype=complex); up[:len(A)] = A
    tp = np.max(np.abs(irfft(up, n=N * 4) * 4))
    sp = 20 * np.log10(np.max(np.abs(a))); tpd = 20 * np.log10(tp)
    ok = dur >= 2.5 and tpd <= -1.0
    print(f"{os.path.basename(path)}: {dur:.2f} s {sr} Hz, sample peak {sp:.2f} dBFS, true peak {tpd:.2f} dBFS  {'PASS' if ok else 'FAIL'}")
    return ok


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out = args[0] if args else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
    ok = True
    for name, fn in (("end_win", end_win), ("end_lose", end_lose)):
        p = os.path.join(out, name + ".wav")
        if "--check" not in sys.argv:
            write(p, norm(fn()))
        ok = check(p) and ok
    sys.exit(0 if ok else 1)
