"""Decode once, cache the band envelopes, so metric experiments are instant."""

import hashlib
import os
import subprocess
import sys

import numpy as np
from scipy.signal import lfilter

SR = 22050
HOP = 128
FPS = SR / HOP
CACHE = os.path.dirname(os.path.abspath(__file__)) + "/env"


def biquad(x, cutoff, kind, q=0.707):
    w0 = 2 * np.pi * cutoff / SR
    alpha = np.sin(w0) / (2 * q)
    c = np.cos(w0)
    if kind == "low":
        b = np.array([(1 - c) / 2, 1 - c, (1 - c) / 2])
    else:
        b = np.array([(1 + c) / 2, -(1 + c), (1 + c) / 2])
    a = np.array([1 + alpha, -2 * c, 1 - alpha])
    return lfilter(b / a[0], a / a[0], x)


def rms(sig, frames):
    block = sig[: frames * HOP].reshape(frames, HOP)
    return np.sqrt((block ** 2).mean(axis=1) + 1e-12)


def build(path):
    key = hashlib.sha1(path.encode()).hexdigest()[:16]
    out = f"{CACHE}/{key}.npz"
    if os.path.exists(out):
        return np.load(out)

    raw = subprocess.run(
        # "file:" prefix: several filenames contain ":" and ffmpeg would read it as a protocol
        ["ffmpeg", "-v", "quiet", "-i", "file:" + path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
        capture_output=True, check=True,
    ).stdout
    x = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    frames = len(x) // HOP

    kick = biquad(biquad(x, 110.0, "low"), 110.0, "low")   # 4th order, kick band
    high = biquad(x, 2000.0, "high")                       # hats / transients
    os.makedirs(CACHE, exist_ok=True)
    np.savez(
        out,
        kick=rms(kick, frames),
        high=rms(high, frames),
        full=rms(x, frames),
        name=np.array(path.rsplit("/", 1)[-1]),
    )
    return np.load(out)


if __name__ == "__main__":
    for path in sys.argv[1:]:
        data = build(path)
        print(f"cached {data['name']} ({len(data['kick']) / FPS:.0f}s)")
