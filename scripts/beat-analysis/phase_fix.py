"""Phase from kick-band energy (the kick is on the beat) rather than broadband flux."""
import glob, os
import numpy as np
from refine import flux, coarse_tempo, FPS, CACHE, GLYPHS, drive

def comb(signal, bpm, lo=0, hi=None):
    seg = signal[lo:hi]
    period = 60.0 * FPS / bpm
    beats = np.arange(0, len(seg) - period, period)
    best_phase, best = 0.0, -1.0
    for offset in range(int(np.ceil(period))):
        idx = np.round(beats + offset).astype(int)
        idx = idx[idx < len(seg)]
        s = float(seg[idx].sum()) / max(len(idx), 1)
        if s > best:
            best, best_phase = s, float(offset)
    return best, best_phase / FPS

def refine(signal, coarse, span=2.0, step=0.01):
    best_bpm, best_ph, best = coarse, 0.0, -1.0
    for bpm in np.arange(coarse - span, coarse + span + step, step):
        s, ph = comb(signal, bpm)
        if s > best:
            best, best_bpm, best_ph = s, bpm, ph
    return best_bpm, best_ph

for path in sorted(glob.glob(f"{CACHE}/*.npz")):
    d = np.load(path); kick = d["kick"]
    onset = flux(kick)
    # kick energy above its own median: emphasises the thump, ignores sustained bass
    thump = np.maximum(kick - np.median(kick), 0)
    bpm, phase = refine(thump, coarse_tempo(onset))
    n = len(thump); period = 60.0 / bpm
    _, head = comb(thump, bpm, 0, n // 3)
    _, tail = comb(thump, bpm, 2 * n // 3, n)
    tail_abs = (2 * n // 3) / FPS + tail
    slip = ((tail_abs - head + period / 2) % period) - period / 2
    print(f"{str(d['name'])[:44]:46} {bpm:6.2f} BPM  phase {phase*1000:4.0f}ms  slip {slip*1000:+5.0f}ms ({slip/period:+.2f} beat)")
