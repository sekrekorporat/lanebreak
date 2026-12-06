#!/usr/bin/env python3
# LANEBREAK procedural music v3 (round 5). William (owner) on v2, 6 Dec 2026 msg 38120: "too calmy mellow music, make
# more like battlefield kind of music more battle more intense". Our own composition rendered in numpy: no samples,
# no downloads, no melody or motif from any other score.
#   140 BPM, D minor (harmonic minor: A major as the dominant), 64 bars (~109.7 s). Two stems of the same length that
#   loop seamlessly and play in sync (audio.gd starts both and crossfades them in 1.5 s, so each is a full mix):
#   fight = taiko/tom ensemble + kick/snare backbeat + distorted saw-bass 16th ostinato + off-beat brass stabs +
#           spiccato string ostinato + horn motif + 8-bar risers / snare rolls into crash + taiko hits
#   calm  = the same bass line as 8ths in a round low voice (v3b, William msg 38342 "too stringy at the first": the
#           distorted 16th saw bass read as sawing strings) + kick on 1/3 + toms + hats (no stabs, no pads)
# Sections (bars 1-64): 1-8 drive, 9-16 drive + horn, 17-24 breakdown, 25-32 build, 33-40 drive, 41-48 drive + horn,
# 49-56 half-time, 57-64 build. Everything is rendered CIRCULARLY (overruns wrap to the start, filters work on the
# whole loop), then rotated to start on a bar line inside a steady section, so the last sample flows into the first.
# Loudness: fight -16.3 LUFS, calm -18.6 LUFS (ffmpeg ebur128), look-ahead limiter at -2.6 dBFS sample peak.
# v3c (William 6 Dec msg 38352 "too much beats make it slower and the calm part need more melody instead of just
#   bass"): 120 BPM (was 140), fewer drum hits in both stems (hats 8ths, fewer taiko/toms, fills only every 8 bars,
#   shorter snare rolls, bass + strings 8ths), and a horn melody (own) over the calm stem in every section, doubled
#   an octave down; the fight stem carries the same melody quieter outside its horn sections.
# usage: python3 tools/music.py <out_dir> [--ogg]   -> music_loop.wav + music_fight.wav (+ .ogg, libvorbis q4)
import sys, os, re, subprocess, tempfile
import numpy as np
from scipy.ndimage import maximum_filter1d, minimum_filter1d, uniform_filter1d

SR = 44100
BPM = 120   # v3c (William msg 38352 "too much beats make it slower"): was 140
BEAT = 60.0 / BPM
S16 = BEAT / 4
BAR = BEAT * 4
BARS = 64
L = int(round(SR * BAR * BARS))
KEY = "D minor (harmonic minor)"
rng = np.random.default_rng(140)

def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)

def add(buf, start, sig):
    """circular add (wraps past the end to the start); buf is (L,) or (L,2), sig likewise"""
    n = len(sig); st = int(start) % L
    first = min(n, L - st)
    buf[st:st + first] += sig[:first]
    rest = n - first; pos = first
    while rest > 0:
        k = min(rest, L)
        buf[:k] += sig[pos:pos + k]
        pos += k; rest -= k

def pan2(sig, p):
    """mono -> (n,2), p in -1..1, constant power"""
    a = (p + 1) * np.pi / 4
    return np.stack([sig * np.cos(a), sig * np.sin(a)], 1) * 1.41

def bl_saw(f, x, maxh=24, phase=0.0):
    h = max(1, min(maxh, int(18000 / max(f, 1))))
    return sum(np.sin(2 * np.pi * f * k * x + phase * k) / k for k in range(1, h + 1))

def fft_filter(x, lo=None, hi=None, order=2, bp=None):
    """circular (seamless) filters on a mono or stereo bus"""
    if x.ndim == 2:
        return np.stack([fft_filter(x[:, i], lo, hi, order, bp) for i in range(x.shape[1])], 1)
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo: g *= 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    if hi: g *= 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    if bp:  # (centre Hz, gain dB, width octaves) bell
        c, db, w = bp
        oc = np.log2(np.maximum(f, 1.0) / c)
        g *= 10 ** (db * np.exp(-0.5 * (oc / (w / 2.355)) ** 2) / 20)
    return np.fft.irfft(X * g, len(x))

def os_filter(sig, lo=None, hi=None, order=2):
    """filter a one-shot (non-circular, zero padded)"""
    n = len(sig); pad = np.concatenate([sig, np.zeros(n)])
    X = np.fft.rfft(pad); f = np.fft.rfftfreq(len(pad), 1 / SR)
    g = np.ones_like(f)
    if lo: g *= 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    if hi: g *= 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(X * g, len(pad))[:n]

# ---------------- harmony and form ----------------
# chord per bar: (bass root MIDI, chord tones as semitones above the root)
DM, BB, AM, GM, CM, FM = (38, (0, 3, 7)), (34, (0, 4, 7)), (33, (0, 4, 7)), (31, (0, 3, 7)), (36, (0, 4, 7)), (41, (0, 4, 7))
DRIVE8 = [DM, DM, BB, AM, DM, GM, BB, AM]
BREAK8 = [DM, DM, CM, CM, BB, BB, AM, AM]
HALF8 = [DM, BB, GM, AM, DM, BB, FM, AM]
SECT = ["drive"] * 8 + ["horn"] * 8 + ["break"] * 8 + ["build"] * 8 + ["drive"] * 8 + ["horn"] * 8 + ["half"] * 8 + ["build"] * 8
CHORDS = []
for b in range(BARS):
    s = SECT[b]; k = b % 8
    CHORDS.append(BREAK8[k] if s == "break" else HALF8[k] if s == "half" else DRIVE8[k])
assert len(SECT) == BARS and len(CHORDS) == BARS

def t16(bar, i):
    return int(round((bar * 16 + i) * S16 * SR))

# ---------------- instruments (one-shots, cached) ----------------
_cache = {}

def taiko(kind, var):
    key = ("taiko", kind, var)
    if key in _cache: return _cache[key]
    r = np.random.default_rng(1000 + var + (0 if kind == "big" else 50))
    if kind == "big":
        n = int(0.75 * SR); f0, f1, dec, nz = 118.0 + var * 4, 62.0 + var * 2, 5.0, 0.35
    else:
        n = int(0.35 * SR); f0, f1, dec, nz = 210.0 + var * 9, 128.0 + var * 6, 9.0, 0.3
    x = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-x * 30)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) + 0.35 * np.sin(2.3 * ph) * np.exp(-x * 18)
    skin = os_filter(r.uniform(-1, 1, n), lo=200, hi=2500) * np.exp(-x * 45) * nz
    sig = np.tanh(1.6 * (body * np.exp(-x * dec) + skin))
    _cache[key] = sig
    return sig

def kick():
    if "kick" in _cache: return _cache["kick"]
    n = int(0.32 * SR); x = np.arange(n) / SR
    f = 48 + 140 * np.exp(-x * 35)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-x * 9)
    click = os_filter(rng.uniform(-1, 1, n), lo=1500, hi=7000) * np.exp(-x * 300) * 0.5
    _cache["kick"] = np.tanh(2.0 * (body + click)) * 0.9
    return _cache["kick"]

def snare(var=0):
    key = ("snare", var)
    if key in _cache: return _cache[key]
    r = np.random.default_rng(2000 + var)
    n = int(0.24 * SR); x = np.arange(n) / SR
    nz = os_filter(r.uniform(-1, 1, n), lo=900, hi=7500) * np.exp(-x * 17) * 1.1
    tone = (np.sin(2 * np.pi * 185 * x) + 0.6 * np.sin(2 * np.pi * 330 * x)) * np.exp(-x * 28) * 0.6
    _cache[key] = np.tanh(1.5 * (nz + tone)) * 0.8
    return _cache[key]

def hat(var=0, open_=False):
    key = ("hat", var, open_)
    if key in _cache: return _cache[key]
    r = np.random.default_rng(3000 + var)
    n = int((0.22 if open_ else 0.05) * SR); x = np.arange(n) / SR
    _cache[key] = os_filter(r.uniform(-1, 1, n), lo=6500, hi=15000) * np.exp(-x * (14 if open_ else 75))
    return _cache[key]

def crash():
    if "crash" in _cache: return _cache["crash"]
    n = int(2.2 * SR); x = np.arange(n) / SR
    nz = os_filter(rng.uniform(-1, 1, n), lo=3200, hi=14000) * np.exp(-x * 2.2)
    ring = sum(np.sin(2 * np.pi * f * x) for f in (3170.0, 4630.0, 5310.0, 7020.0)) * np.exp(-x * 3.0) * 0.06
    att = np.minimum(1, x / 0.002)
    _cache["crash"] = (nz + ring) * att * 0.9
    return _cache["crash"]

def bass_note(m, length, vel):
    key = ("bass", m, round(length, 4))
    if key not in _cache:
        n = int(length * SR); x = np.arange(n) / SR
        f = midi(m)
        ph = (f * x) % 1.0
        sawn = 2 * ph - 1                                     # naive saw is fine at 30-90 Hz
        sub = np.sin(2 * np.pi * f * x)
        e = np.minimum(1, x / 0.003) * np.clip((length - x) / 0.012, 0, 1) * (0.55 + 0.45 * np.exp(-x * 14))
        _cache[key] = (np.tanh(3.2 * sawn) * 0.5 + sub * 0.9) * e
    return _cache[key] * vel

def bass_round(m, length, vel):
    """v3b calm bass (William 6 Dec msg 38342 "too stringy at the first"): sine + a little 2nd harmonic, soft
    saturation, no saw, so the opening bed is a low pulse under the drums instead of a sawing 16th ostinato"""
    key = ("bassr", m, round(length, 4))
    if key not in _cache:
        n = int(length * SR); x = np.arange(n) / SR
        f = midi(m)
        w = np.sin(2 * np.pi * f * x) + 0.18 * np.sin(4 * np.pi * f * x)
        e = np.minimum(1, x / 0.004) * np.clip((length - x) / 0.02, 0, 1) * (0.5 + 0.5 * np.exp(-x * 9))
        _cache[key] = np.tanh(1.3 * w) * e
    return _cache[key] * vel

def string_note(m, vel):
    key = ("str", m)
    if key not in _cache:
        n = int(S16 * 0.9 * SR); x = np.arange(n) / SR
        f = midi(m)
        w = bl_saw(f, x, 14, 0.3) + bl_saw(f * 1.004, x, 14, 1.1)
        e = np.minimum(1, x / 0.004) * np.exp(-x * 26)
        _cache[key] = os_filter(w * e, lo=180, hi=6000) * 0.5
    return _cache[key] * vel

def stab(root, tones, vel, length=0.16):
    key = ("stab", root, tones, round(length, 3))
    if key not in _cache:
        n = int(length * SR); x = np.arange(n) / SR
        e = np.minimum(1, x / 0.006) * np.exp(-x * 9) * np.clip((length - x) / 0.03, 0, 1)
        bright = 1 + 1.8 * np.exp(-x * 30)                    # brass "blat" on the attack
        w = 0
        for j, iv in enumerate((0,) + tuple(tones) + (12,)):
            f = midi(root + 24 + iv)
            w = w + bl_saw(f, x, 18, 0.4 * j) * (0.8 if j == 0 else 0.6)
        w = np.tanh(w * 0.6 * bright)
        _cache[key] = os_filter(w * e, lo=150, hi=7500) * 0.5
    return _cache[key] * vel

def horn_note(m, length):
    n = int(length * SR); x = np.arange(n) / SR
    f = midi(m) * (1 + 0.004 * np.sin(2 * np.pi * 5.2 * x) * np.minimum(1, x / 0.4))
    ph = 2 * np.pi * np.cumsum(f) / SR
    w = sum(np.sin(k * ph) / k ** 1.15 for k in range(1, 13))
    e = np.minimum(1, x / 0.07) * np.clip((length - x) / 0.12, 0, 1) * (0.85 + 0.15 * np.sin(2 * np.pi * 0.7 * x))
    return np.tanh(w * 0.9) * e * 0.35

def riser(length):
    n = int(length * SR); x = np.arange(n) / SR
    nz = rng.uniform(-1, 1, n)
    out = np.zeros(n); seg = int(0.05 * SR)
    for i in range(0, n, seg):                               # stepped band sweep 400 Hz -> 6 kHz
        c = 400 * (15 ** (i / n))
        out[i:i + seg] = os_filter(nz[i:i + seg], lo=c * 0.7, hi=c * 1.6)[: len(out[i:i + seg])]
    f = 110 * (4 ** (x / length))
    tone = bl_saw(110, x, 1) * 0 + np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.25
    return (out * 0.8 + tone) * (x / length) ** 2

# ---------------- score ----------------
BASS_PAT = [(0, 1.0), (0, .55), (12, .75), (0, .6), (0, .9), (0, .55), (12, .75), (0, .6),
            (0, 1.0), (0, .55), (12, .75), (0, .6), (0, .9), (7, .65), (12, .8), (7, .65)]
STR_PAT = [12, 12, 19, 12, 24, 12, 19, 12, 12, 12, 19, 12, 24, 19, 15, 19]
# horn motif (own): per bar of an 8-bar horn section: (start beat, beats, MIDI)
HORN = [[(0, 3, 69), (3, 1, 72)], [(0, 2, 74), (2, 2, 72)], [(0, 3, 70), (3, 1, 69)], [(0, 2, 69), (2, 2, 73)],
        [(0, 3, 74), (3, 1, 76)], [(0, 2, 77), (2, 2, 74)], [(0, 2, 72), (2, 2, 70)], [(0, 4, 69)]]

# v3c calm melody (own): per section type, 8 bars of (start beat, beats, MIDI)
MEL = {
    "A": [[(0, 2, 62), (2, 1, 65), (3, 1, 69)], [(0, 3, 74), (3, 1, 72)], [(0, 2, 70), (2, 2, 65)], [(0, 3, 69), (3, 1, 73)],
          [(0, 2, 74), (2, 1, 76), (3, 1, 77)], [(0, 3, 79), (3, 1, 77)], [(0, 2, 74), (2, 1, 72), (3, 1, 70)], [(0, 4, 69)]],
    "B": [[(0, 2, 69), (2, 2, 74)], [(0, 2, 77), (2, 1, 76), (3, 1, 74)], [(0, 3, 74), (3, 1, 72)], [(0, 2, 73), (2, 2, 76)],
          [(0, 3, 77), (3, 1, 74)], [(0, 2, 70), (2, 2, 74)], [(0, 2, 77), (2, 2, 74)], [(0, 2, 73), (2, 2, 69)]],
    "R": [[(0, 4, 69)], [(0, 2, 65), (2, 2, 62)], [(0, 4, 67)], [(0, 2, 64), (2, 2, 67)],
          [(0, 4, 65)], [(0, 2, 62), (2, 2, 70)], [(0, 4, 69)], [(0, 2, 73), (2, 2, 76)]],
    "H": [[(0, 4, 74)], [(0, 4, 70)], [(0, 4, 67)], [(0, 2, 69), (2, 2, 73)],
          [(0, 4, 74)], [(0, 2, 77), (2, 2, 74)], [(0, 4, 72)], [(0, 4, 73)]],
}
MEL_OF = {"drive": "A", "horn": "B", "build": "A", "break": "R", "half": "H"}

def render():
    Lz = lambda: np.zeros((L, 2))
    bus = {k: Lz() for k in ("bass", "bass_c", "kit_c", "taiko", "taiko_c", "kit", "hat_f", "hat_c", "str", "stab", "horn", "fx", "fx_c", "drone", "mel")}
    for b in range(BARS):
        sec = SECT[b]; k8 = b % 8; root, tones = CHORDS[b]
        build_amt = (k8 + 1) / 8.0 if sec == "build" else 1.0
        phrase_end = k8 in (3, 7)
        # --- bass ostinato (both stems): 16ths; breakdown = 8ths, quieter; half-time = 8ths
        for i in range(16):
            iv, v = BASS_PAT[i]
            if i % 2 and (sec in ("break", "half") or i < 13): continue   # v3c: 8ths, 16th pickup on beat 4 only
            if sec == "break": v *= 0.5; iv = 0 if i % 8 else iv
            if sec == "build": v *= 0.55 + 0.45 * build_amt
            ln = S16 * (1.85 if sec in ("break", "half") else 0.92)
            add(bus["bass"], t16(b, i), pan2(bass_note(root + iv, ln, v * 0.42), 0.0))
            # calm: 8ths only, held longer, round voice
            if i % 2 == 0:
                lc = S16 * (3.6 if sec in ("break", "half") else 1.8)
                add(bus["bass_c"], t16(b, i), pan2(bass_round(root + iv, lc, v * 0.5), 0.0))
        # --- low drone in the breakdown (both stems; dark, not a pad: distorted root, slow swell)
        if sec == "break":
            n = int(BAR * SR); x = np.arange(n) / SR
            d = np.tanh(2.5 * bl_saw(midi(root), x, 8)) * 0.05 * np.minimum(1, x / 0.3) * np.clip((BAR - x) / 0.2, 0, 1)
            add(bus["drone"], t16(b, 0), pan2(d, 0.0))
        # --- taiko ensemble (fight), lighter pattern (calm)
        if sec == "break":
            big_f = [0] if k8 % 2 == 0 else []; mid_f = []
            big_c = [0] if k8 % 2 == 0 else []; mid_c = []
        elif sec == "half":
            big_f = [0, 6, 8]; mid_f = [12, 14]
            big_c = [0, 8]; mid_c = [12]
        else:
            big_f = [0, 8]; mid_f = [6, 14]          # v3c: was big 0/6/10, mid 3/8/14
            big_c = [0, 8]; mid_c = [14]             # v3c: was mid 6/11/14
        if sec == "build" and k8 < 6: big_f = [0, 8]; mid_f = [4, 12]
        fill = k8 == 7 and sec != "break"          # v3c: one fill per 8 bars (was every 4)
        if fill:                                             # 16th tom fill over beat 4
            mid_f = [i for i in mid_f if i < 12] + [12, 14, 15]
            mid_c = [i for i in mid_c if i < 12] + [12, 14]
        for (bigs, mids, key, g) in ((big_f, mid_f, "taiko", 1.0), (big_c, mid_c, "taiko_c", 0.75)):
            for i in bigs:
                for lay, (dt, p) in enumerate(((0.0, -0.35), (0.009, 0.3), (0.017, 0.0))):
                    add(bus[key], t16(b, i) + int(dt * SR), pan2(taiko("big", lay) * 0.42 * g * build_amt ** 0.5, p))
            for j, i in enumerate(mids):
                var = (i + j) % 4
                p = -0.5 if j % 2 else 0.5
                vv = 0.30 + (0.05 * (i - 12) if fill and i >= 12 else 0)
                add(bus[key], t16(b, i), pan2(taiko("mid", var) * vv * g * build_amt ** 0.5, p))
        # --- kit (fight): rock backbeat; half-time: kick 1 + 3&, snare on 3
        if sec in ("drive", "horn") or (sec == "build" and k8 >= 4):
            kicks = [0, 8] if sec != "build" else [0, 8]   # v3c: was 0/8/10 and four-on-floor in builds
            for i in kicks: add(bus["kit"], t16(b, i), pan2(kick() * 0.55, 0.0))
            if sec != "build":
                for i in (4, 12): add(bus["kit"], t16(b, i), pan2(snare(i) * 0.42, 0.05))
        elif sec == "half":
            for i in (0, 10): add(bus["kit"], t16(b, i), pan2(kick() * 0.55, 0.0))
            add(bus["kit"], t16(b, 8), pan2(snare(8) * 0.5, 0.05))
        # calm kick: 1 and 3 (break: 1 only), so the bed is drum-led
        if sec != "break" or k8 >= 4:
            for i in ((0,) if sec != "break" or k8 % 2 == 0 else ()):   # v3c: beat 1 only (was 1 and 3)
                add(bus["kit_c"], t16(b, i), pan2(kick() * 0.5 * build_amt ** 0.5, 0.0))
        # snare roll in the last 2 bars of every build: 8ths -> 16ths -> 32nds, crescendo
        if sec == "build" and k8 >= 6:
            steps = 4 if k8 == 6 else 16                   # v3c: was 8 -> 32
            for i in range(steps):
                pos = b * 16 + i * (16 / steps)
                prog = ((k8 - 6) * 16 + i * (16 / steps)) / 32.0
                add(bus["kit"], int(round(pos * S16 * SR)), pan2(snare(i % 3) * (0.12 + 0.38 * prog), 0.1 * ((i % 2) * 2 - 1)))
        # --- hats: fight 16ths (accented 8ths) + open hat on the "&" of 4; calm 16ths, softer
        if sec != "break" or k8 >= 4:
            for i in range(16):
                acc = 1.0 if i % 4 == 2 else 0.6
                if i % 2 or (sec == "half" and i % 4): continue   # v3c: 8ths (half-time quarters), was 16ths
                add(bus["hat_f"], t16(b, i), pan2(hat(i % 3) * 0.16 * acc * build_amt, 0.35 if i % 4 in (1, 2) else -0.25))
                add(bus["hat_c"], t16(b, i), pan2(hat(i % 3) * 0.13 * acc * (0.5 if sec == "break" else 1.0), 0.3 if i % 4 in (1, 2) else -0.3))
            if sec in ("drive", "horn"):
                add(bus["hat_f"], t16(b, 14), pan2(hat(1, True) * 0.12, 0.4))
        # --- spiccato string ostinato (fight): 16ths; half-time 8ths; builds from bar 3
        if sec in ("drive", "horn", "half") or (sec == "build" and k8 >= 2):
            for i in range(16):
                if i % 2 or (sec == "half" and i % 4): continue   # v3c: 8ths, was 16ths
                iv = STR_PAT[i]
                m = root + 24 + (tones[1] + 12 if iv == 15 else iv)   # 15 = the chord third (minor or major)
                vel = (1.0 if i % 4 == 0 else 0.7) * (0.6 if sec == "build" else 1.0) * (0.5 + 0.5 * build_amt)
                add(bus["str"], t16(b, i), pan2(string_note(m, vel * 0.16), 0.45 if i % 2 else -0.45))
        # --- brass stabs (fight only): off-beats, the "a" of 2 and the "&" of 4 hit harder
        if sec in ("drive", "horn"):
            for i, v in ((2, 0.8), (6, 1.0), (10, 0.75), (14, 0.9)):
                if sec == "horn" and i in (10,): continue
                add(bus["stab"], t16(b, i), pan2(stab(root, tones, v * 0.30), -0.15 if i % 4 == 2 else 0.15))
        elif sec == "half":
            add(bus["stab"], t16(b, 0), pan2(stab(root, tones, 0.34, length=0.6), 0.0))
        # --- v3c melody (calm lead, fight under-layer): horn voice + octave below, build sections swell in
        for (sb, nb, m) in MEL[MEL_OF[sec]][k8]:
            st = int(round(b * BAR * SR + sb * BEAT * SR)); ln = nb * BEAT + 0.08
            w = horn_note(m, ln) + horn_note(m - 12, ln) * 0.55
            add(bus["mel"], st, pan2(w * 0.55 * (0.6 + 0.4 * build_amt), -0.1))
        # --- horn motif (fight) in horn sections
        if sec == "horn":
            for (sb, nb, m) in HORN[k8]:
                st = int(round(b * BAR * SR + sb * BEAT * SR)); ln = nb * BEAT
                w = horn_note(m, ln) + horn_note(m - 12, ln) * 0.7
                add(bus["horn"], st, pan2(w * 0.55, 0.1))
        # --- risers (fight) over the last 2 bars of each build and of the breakdown; calm gets a soft one
        if sec in ("build", "break") and k8 == 6:
            r = riser(2 * BAR)
            add(bus["fx"], t16(b, 0), pan2(r * (0.35 if sec == "build" else 0.22), 0.0))
            add(bus["fx_c"], t16(b, 0), pan2(r * 0.12, 0.0))
        # --- crash + ensemble hit on bar 1 of the section after a build or breakdown
        if k8 == 0 and b > 0 and SECT[b - 1] in ("build", "break") or (b == 0 and SECT[-1] == "build"):
            add(bus["fx"], t16(b, 0), pan2(crash() * 0.32, -0.2))
            add(bus["fx_c"], t16(b, 0), pan2(crash() * 0.14, -0.2))
    return bus

# ---------------- mix ----------------
# bus gains in dB (round 5 tuning with tools/music_measure.py: v3 first pass had the taiko 16 dB over the bass and the
# fight stem read low% 80 / mid% 2.6 / centroid 212 Hz; these put the bite (stabs, strings, snare) on top of the drums)
GF = dict(mel=-4.0, bass=4.0, drone=0.0, taiko=-12.0, kit=-7.0, hat=9.0, str=11.0, stab=10.0, horn=1.0, fx=4.0)
GC = dict(mel=5.0, bass=2.0, drone=0.0, taiko=-6.0, kit=-6.0, hat=6.0, fx=3.0)   # v3b: taiko +3, kick added, bass = round voice
db = lambda v: 10 ** (v / 20)

def mix(bus, fight):
    bass = fft_filter(bus["bass"], lo=32.0, hi=2600.0, order=2)
    drone = fft_filter(bus["drone"], lo=35.0, hi=1800.0)
    if fight:
        G = GF
        taiko = fft_filter(bus["taiko"], lo=40.0, bp=(2500.0, 3.0, 1.5))
        kit = fft_filter(bus["kit"], lo=35.0, bp=(3500.0, 2.0, 1.5))
        stabs = fft_filter(bus["stab"], bp=(1800.0, 3.0, 1.5))
        horn = fft_filter(bus["horn"], lo=120.0, bp=(1500.0, 2.0, 1.5))
        out = (bass * db(G["bass"]) + drone * db(G["drone"]) + taiko * db(G["taiko"]) + kit * db(G["kit"])
               + bus["hat_f"] * db(G["hat"]) + bus["str"] * db(G["str"]) + stabs * db(G["stab"]) + horn * db(G["horn"])
               + bus["fx"] * db(G["fx"]))
        melf = bus["mel"].copy()                           # v3c: fight melody rests where the horn motif plays
        for b in range(BARS):
            if SECT[b] == "horn": melf[t16(b, 0):t16(b + 1, 0)] = 0
        out = out + fft_filter(melf, lo=120.0, bp=(1500.0, 2.0, 1.5)) * db(G["mel"])
    else:
        G = GC
        taiko = fft_filter(bus["taiko_c"], lo=40.0)
        bass = fft_filter(bus["bass_c"], lo=32.0, hi=420.0, order=2)
        kitc = fft_filter(bus["kit_c"], lo=35.0, hi=6000.0)
        out = (bass * db(G["bass"]) + kitc * db(G["kit"]) + drone * db(G["drone"]) + taiko * db(G["taiko"]) + bus["hat_c"] * db(G["hat"])
               + bus["fx_c"] * db(G["fx"]) + fft_filter(bus["mel"], lo=110.0, hi=5000.0) * db(G["mel"]))
        # the calm bed drops 4 dB in the breakdown (50 ms ramps) so it breathes like the fight stem
        env = np.ones(L)
        for b in range(BARS):
            if SECT[b] == "break": env[t16(b, 0):t16(b + 1, 0)] = db(-4.0)
        env = uniform_filter1d(env, int(0.05 * SR), mode="wrap")
        out = out * env[:, None]
    return fft_filter(out, hi=15500.0)

def limit(x, ceil_db=-2.6):
    """look-ahead brickwall: sliding max 4 ms, gain = min(1, ceil/peak), min-filter + moving average (never above
    the needed gain at a peak), circular"""
    c = 10 ** (ceil_db / 20)
    a = np.abs(x).max(1)
    w = int(0.004 * SR)
    pk = maximum_filter1d(a, 2 * w + 1, mode="wrap")
    g = np.minimum(1.0, c / np.maximum(pk, 1e-9))
    g = minimum_filter1d(g, 2 * w + 1, mode="wrap")
    g = uniform_filter1d(g, 2 * w + 1, mode="wrap")
    y = x * g[:, None]
    return np.clip(y, -c, c)

def write_wav(path, x):
    import wave
    pcm = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())

def lufs(x):
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "m.wav"); write_wav(p, x)
        err = subprocess.run(["ffmpeg", "-nostats", "-i", p, "-af", "ebur128=peak=true", "-f", "null", "-"],
                             capture_output=True, text=True).stderr
    tail = err[err.rfind("Summary"):]
    g = lambda k: float((re.search(k + r":\s+(-?[\d.]+)", tail) or [None, "nan"])[1])
    return g("I"), g("LRA"), g("Peak")

def to_loudness(x, target):
    g = 10 ** ((target - lufs(x)[0]) / 20)
    for _ in range(4):
        y = limit(x * g)
        I = lufs(y)[0]
        if abs(I - target) < 0.15: break
        g *= 10 ** ((target - I) / 20)
    return y

def rms_db(v):
    return 20 * np.log10(np.sqrt((v ** 2).mean()) + 1e-12)

if __name__ == "__main__":
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out_dir, exist_ok=True)
    bus = render()
    fight = to_loudness(mix(bus, True), -16.3)
    calm = to_loudness(mix(bus, False), -18.6)
    # start on a bar line inside a drive/horn section where the 0.5 s before and after the loop point are closest
    # in level in both stems (the rotation keeps the loop seamless and the stems in sync)
    h = SR // 2
    mono = lambda x: x.mean(1)
    cm, fm = mono(calm), mono(fight)
    best = None
    for b in range(BARS):
        if SECT[b] not in ("drive", "horn") or b % 8 in (0, 7): continue
        for i in range(16):
            off = t16(b, i)
            sc = max(abs(rms_db(np.take(x, range(off - h, off), mode="wrap")) - rms_db(x[off:off + h])) for x in (cm, fm))
            if best is None or sc < best[0]: best = (sc, off, b + i / 16.0)
    sc, off, b0 = best
    calm = np.roll(calm, -off, axis=0); fight = np.roll(fight, -off, axis=0)
    write_wav(os.path.join(out_dir, "music_loop.wav"), calm)
    write_wav(os.path.join(out_dir, "music_fight.wav"), fight)
    if "--ogg" in sys.argv:
        for nm in ("music_loop", "music_fight"):
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", os.path.join(out_dir, nm + ".wav"), "-c:a", "libvorbis",
                            "-q:a", "4", os.path.join(out_dir, nm + ".ogg")], check=True)
    print(f"music v3c: {BPM} BPM, key {KEY}, {BARS} bars, {L / SR:.2f} s; file starts at bar {b0 + 1:.4g} "
          f"(seam level diff {sc:.2f} dB)")
    for nm, x in (("calm", calm), ("fight", fight)):
        I, LRA, P = lufs(x)
        print(f"  {nm:5s} I {I:.1f} LUFS  LRA {LRA:.1f} LU  peak {P:.1f} dBFS")
