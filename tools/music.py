#!/usr/bin/env python3
# LANEBREAK procedural music v2 (round 3, AUDIO 1 item 4): original composition, numpy only.
# Two stems of EQUAL length that loop seamlessly and play in sync (audio.gd crossfades them):
#   calm  = pads (detuned +-7 cents L/R, 12 ms Haas) + bass (high-passed at 40 Hz) + soft mid pluck lead + light hats
#   fight = calm + kick / snare from the first bar + a 16th-note arp in 250-2000 Hz
# 64 bars at 104 BPM (~147.7 s). Everything is rendered CIRCULARLY (notes that overrun the end wrap to the start,
# echo / filters are done on the whole loop), so the last sample flows into the first one.
# usage: python3 tools/music.py <out_dir>   -> music_loop.wav + music_fight.wav (encode with ffmpeg -q:a 5)
import sys, os
import numpy as np

SR = 44100
BPM = 104
BEAT = 60.0 / BPM
BAR = BEAT * 4
BARS = 64
L = int(round(SR * BAR * BARS))
rng = np.random.default_rng(104)

def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)

def add(buf, start, sig):
    """circular add (wraps past the end to the start)"""
    n = len(sig); st = int(start) % L
    first = min(n, L - st)
    buf[st:st + first] += sig[:first]
    rest = n - first
    while rest > 0:
        k = min(rest, L)
        buf[:k] += sig[first:first + k]
        first += k; rest -= k

def env(n, a, d_end=0.05, curve=None):
    x = np.arange(n) / SR
    e = np.minimum(1.0, x / max(a, 1e-4))
    tail = np.minimum(1.0, (n / SR - x) / max(d_end, 1e-4))
    e = e * np.clip(tail, 0, 1)
    if curve is not None:
        e = e * np.exp(-x / curve)
    return e

def saw(f, x, harm=7, phase=0.0):
    return sum(np.sin(2 * np.pi * f * k * x + phase * k) / k for k in range(1, harm + 1))

# chord roots (MIDI, octave 3) and quality; 2 bars per chord, 32 chords = 64 bars
A = [(57, 'm'), (53, 'M'), (48, 'M'), (55, 'M')]          # Am F C G
B = [(53, 'M'), (55, 'M'), (57, 'm'), (57, 'm')]          # F G Am Am
C = [(50, 'm'), (57, 'm'), (53, 'M'), (52, 'M')]          # Dm Am F E
PROG = A + A + B + C + A + A + B + [(50, 'm'), (53, 'M'), (52, 'M'), (52, 'M')]
assert len(PROG) * 2 == BARS

def chord_tones(root, q):
    return [root, root + (3 if q == 'm' else 4), root + 7, root + 12]

def render():
    pad_l = np.zeros(L); pad_r = np.zeros(L)
    bass = np.zeros(L)
    lead_l = np.zeros(L); lead_r = np.zeros(L)
    hat_l = np.zeros(L); hat_r = np.zeros(L)
    kick = np.zeros(L); snare_l = np.zeros(L); snare_r = np.zeros(L)
    arp_l = np.zeros(L); arp_r = np.zeros(L)
    cl = 2 ** (-7 / 1200.0); cr = 2 ** (7 / 1200.0)
    chord_len = BAR * 2
    for ci, (root, q) in enumerate(PROG):
        s = int(round(ci * chord_len * SR))
        # --- pad: 2 bars + 0.5 s overlap (wraps at the end)
        n = int((chord_len + 0.5) * SR); x = np.arange(n) / SR
        e = env(n, 0.45, 0.5)
        for j, nt in enumerate(chord_tones(root, q)):
            f = midi(nt + (12 if j in (1, 2) else 0))   # 3rd and 5th an octave up: pads sit in 250-700 Hz
            ph = rng.uniform(0, 6.28)
            pad_l += 0  # (kept for clarity)
            add(pad_l, s, saw(f * cl, x, 6, ph) * e * 0.030)
            add(pad_r, s, saw(f * cr, x, 6, ph + 0.7) * e * 0.030)
        # --- bass: 8th notes, root (octave up on the 4th and 8th 8th)
        for k in range(16):
            ps = s + int(round(k * BEAT / 2 * SR)); m = int(BEAT / 2 * SR * 0.92); xx = np.arange(m) / SR
            f = midi(root - 12 + (12 if k % 8 in (3, 7) else 0))
            w = np.tanh(2.2 * np.sin(2 * np.pi * f * xx)) * 0.10 * env(m, 0.004, 0.02, 0.22)
            add(bass, ps, w)
        # --- soft pluck lead (mid range, 250-1000 Hz): a 4-note motif per chord, panned
        motif = [12, 15 if q == 'm' else 16, 19, 15 if q == 'm' else 16] if ci % 4 != 3 else [19, 17 if q == 'm' else 16, 12, 7]
        for k, iv in enumerate(motif):
            ps = s + int(round((k * 2 + (1 if ci % 2 else 0)) * BEAT * SR)); m = int(BEAT * SR * 1.6); xx = np.arange(m) / SR
            f = midi(root + iv)
            w = (np.sin(2 * np.pi * f * xx) * 0.7 + np.sin(2 * np.pi * f * 2 * xx) * 0.2) * env(m, 0.005, 0.05, 0.35) * 0.10
            pan = 0.35 if k % 2 else -0.35
            add(lead_l, ps, w * (1 - pan)); add(lead_r, ps, w * (1 + pan))
        # --- hats: every 8th, light (both stems), alternating pan
        for k in range(16):
            ps = s + int(round(k * BEAT / 2 * SR)); m = int(0.04 * SR)
            hh = rng.uniform(-1, 1, m) * np.exp(-np.arange(m) / SR * 90) * (0.035 if k % 2 else 0.022)
            hh = np.diff(np.concatenate([[0.0], hh])) * 2.5
            pan = 0.4 if k % 4 in (1, 2) else -0.4
            add(hat_l, ps, hh * (1 - pan)); add(hat_r, ps, hh * (1 + pan))
        # --- fight layer: kick on every beat, snare on 2 and 4, from the first bar
        for k in range(8):
            ps = s + int(round(k * BEAT * SR)); m = int(0.28 * SR); xx = np.arange(m) / SR
            kk = np.sin(2 * np.pi * (48 * xx + 110 / 28.0 * (1 - np.exp(-xx * 28)))) * np.exp(-xx * 8.5) * 0.30
            add(kick, ps, kk)
            if k % 2 == 1:
                m2 = int(0.2 * SR); xx2 = np.arange(m2) / SR
                sn = (rng.uniform(-1, 1, m2) * 0.8 + np.sin(2 * np.pi * 190 * xx2) * 0.4) * np.exp(-xx2 * 20) * 0.16
                add(snare_l, ps, sn * 0.9); add(snare_r, ps, sn * 1.1)
        # --- fight layer: 16th arp (saw-ish, 300-1300 Hz), ping-pong pan
        arp = [0, 7, 12, (15 if q == 'm' else 16), 12, 7, 19, 12]
        for k in range(32):
            ps = s + int(round(k * BEAT / 4 * SR)); m = int(BEAT / 4 * SR * 0.85); xx = np.arange(m) / SR
            f = midi(root + 12 + arp[k % len(arp)])
            w = saw(f, xx, 5) * 0.045 * env(m, 0.003, 0.01, 0.09)
            pan = 0.55 if k % 2 else -0.55
            add(arp_l, ps, w * (1 - pan)); add(arp_r, ps, w * (1 + pan))
    return dict(pad_l=pad_l, pad_r=pad_r, bass=bass, lead_l=lead_l, lead_r=lead_r, hat_l=hat_l, hat_r=hat_r,
                kick=kick, snare_l=snare_l, snare_r=snare_r, arp_l=arp_l, arp_r=arp_r)

def circ_shift(x, ms):
    return np.roll(x, int(SR * ms / 1000.0))

def fft_filter(x, lo=None, hi=None, order=2):
    """circular (seamless) high/low pass with a smooth Butterworth-like magnitude"""
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo: g *= 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    if hi: g *= 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(X * g, len(x))

def echo(l, r, beats=0.75, fb=0.28):
    d = int(BEAT * beats * SR)
    # stereo ping-pong, circular
    el = np.roll(r, d) * fb; er = np.roll(l, d) * fb
    el += np.roll(er, d) * fb * 0.6; er += np.roll(el, d) * fb * 0.6
    return l + el, r + er

def mix(layers, fight):
    st = layers
    pad_r = circ_shift(st['pad_r'], 12.0)              # Haas 12 ms
    bass = fft_filter(st['bass'], lo=40.0, hi=900.0, order=3)
    ll, lr = echo(st['lead_l'], st['lead_r'])
    L_ = st['pad_l'] + bass + ll + st['hat_l']
    R_ = pad_r + bass + lr + st['hat_r']
    if fight:
        al, ar = echo(st['arp_l'], st['arp_r'], 0.5, 0.22)
        kick = fft_filter(st['kick'], lo=35.0, order=2)
        L_ = L_ + kick + st['snare_l'] + al
        R_ = R_ + kick + st['snare_r'] + ar
    out = np.stack([L_, R_], 1)
    out = fft_filter(out[:, 0], hi=14000.0), fft_filter(out[:, 1], hi=14000.0)
    return np.stack(out, 1)

def write_wav(path, x):
    import wave
    pcm = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())

if __name__ == '__main__':
    out_dir = sys.argv[1] if len(sys.argv) > 1 else '.'
    os.makedirs(out_dir, exist_ok=True)
    layers = render()
    calm = mix(layers, False)
    fight = mix(layers, True)
    peak_target = 10 ** (-1.5 / 20)                  # -1.5 dBFS
    g_f = peak_target / np.abs(fight).max()
    # calm a little quieter than fight, but never above the same peak
    g_c = min(peak_target / np.abs(calm).max(), g_f * 1.25)
    calm = calm * g_c; fight = fight * g_f
    # seam: start both stems (same offset, so they stay in sync) at the point in bar 1 where the 50 ms before and
    # after the loop point have the most similar loudness and the sample step is < 0.004 (no click, no level jump)
    n = int(0.05 * SR)
    r = lambda v: 20 * np.log10(np.sqrt((v ** 2).mean()) + 1e-12)
    best = None
    for off in range(n, int(SR * BAR), 44):
        sc = 0.0; ok = True
        for x in (calm, fight):
            sc = max(sc, abs(r(x[off:off + n]) - r(x[off - n:off])))
            if np.abs(x[off] - x[off - 1]).max() > 0.004: ok = False
        if ok and (best is None or sc < best[0]): best = (sc, off)
    off = best[1] if best else 0
    calm = np.roll(calm, -off, axis=0); fight = np.roll(fight, -off, axis=0)
    write_wav(os.path.join(out_dir, 'music_loop.wav'), calm)
    write_wav(os.path.join(out_dir, 'music_fight.wav'), fight)
    print(f"loop point {off / SR * 1000:.0f} ms into bar 1 (seam level diff {best[0] if best else -1:.2f} dB)")
    # encode: ffmpeg -i music_loop.wav -c:a libvorbis -q:a 4 assets/audio/music_loop.ogg (same for music_fight)
    print(f"{L / SR:.2f} s, {BARS} bars @ {BPM} BPM; gains calm {g_c:.3f} fight {g_f:.3f}")
