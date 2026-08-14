"""Coarse autocorrelation tempo + fine comb-score refinement.

The coarse stage picks the right beat period to within ~1.5 BPM (the integer-lag
resolution at 172 fps). The refine stage maximises the beat-grid comb score over a
fine BPM grid, which is what actually removes phase drift across a long track.
"""

import glob
import os

import numpy as np

FPS = 22050 / 128
CACHE = os.path.dirname(os.path.abspath(__file__)) + "/env"
GLYPHS = " ▁▂▃▄▅▆▇█"
SEARCH_LO, SEARCH_HI = 110.0, 150.0


def flux(env):
    log_env = np.log(env + 1e-6)
    return np.maximum(np.diff(log_env, prepend=log_env[0]), 0.0)


def coarse_tempo(onset):
    x = onset - onset.mean()
    n = len(x)
    ac = np.correlate(x, x, mode="full")[n - 1:]
    ac /= ac[0] + 1e-12
    lags = np.arange(int(round(FPS * 60 / SEARCH_HI)), int(round(FPS * 60 / SEARCH_LO)) + 1)
    score = ac[lags].copy()
    for mult in (2, 3, 4):
        score += 0.5 * ac[np.clip(lags * mult, 0, len(ac) - 1)]
    return 60.0 * FPS / lags[int(np.argmax(score))]


def comb_score(onset, bpm, lo=0, hi=None):
    """Best phase for this tempo, and the onset energy it collects."""
    seg = onset[lo:hi]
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


def refine_tempo(onset, coarse, span=2.0, step=0.01):
    grid = np.arange(coarse - span, coarse + span + step, step)
    best_bpm, best_phase, best = coarse, 0.0, -1.0
    for bpm in grid:
        s, ph = comb_score(onset, bpm)
        if s > best:
            best, best_bpm, best_phase = s, bpm, ph
    return best_bpm, best_phase, best


def slip(onset, bpm):
    """Phase measured early vs late in the track, both converted to absolute time."""
    n = len(onset)
    period = 60.0 / bpm
    _, head = comb_score(onset, bpm, 0, n // 3)
    _, tail = comb_score(onset, bpm, 2 * n // 3, n)
    tail_absolute = (2 * n // 3) / FPS + tail
    return ((tail_absolute - head + period / 2) % period) - period / 2, period


def drive(kick, bpm, window_s=2.0, knee=0.25):
    lag = int(round(60.0 * FPS / bpm))
    win = int(window_s * FPS)
    loud = np.percentile(kick, 95)
    out = []
    for start in range(0, len(kick) - win + 1, win):
        seg = kick[start:start + win]
        seg_c = seg - seg.mean()
        denom = (seg_c ** 2).sum() + 1e-12
        ac = float((seg_c[:-lag] * seg_c[lag:]).sum() / denom) if len(seg_c) > lag else 0.0
        out.append(np.sqrt(np.clip(ac * 2, 0, 1)) * np.clip(seg.mean() / (loud + 1e-9) / knee, 0, 1))
    return np.array(out)


for path in sorted(glob.glob(f"{CACHE}/*.npz")):
    data = np.load(path)
    kick = data["kick"]
    onset = flux(kick)

    coarse = coarse_tempo(onset)
    fine, phase, _ = refine_tempo(onset, coarse)
    s_coarse, period = slip(onset, coarse)
    s_fine, _ = slip(onset, fine)
    d = drive(kick, fine)

    print(f"\n{data['name']}  ({len(kick) / FPS / 60:.1f} min)")
    print(f"  coarse {coarse:6.2f}  slip {s_coarse * 1000:+5.0f}ms ({s_coarse / period:+.2f} beat)")
    print(f"  fine   {fine:6.2f}  slip {s_fine * 1000:+5.0f}ms ({s_fine / period:+.2f} beat)   phase {phase * 1000:.0f}ms")
    print(f"  |{''.join(GLYPHS[min(int(v * 8), 8)] for v in d)}|")
