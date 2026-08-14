# TODO

Open work on the beat-driven sphere. Written 2026-08-14.

## 1. Section detection uses the wrong signal — blocker for everything else

The tempo and beat grid are solid. Deciding *where a section starts* is not.

The current metric is periodic energy below 110 Hz. That answers "is there a steady low pulse",
which is not the same question as "has the drop happened". An intro with a filtered kick or a
pulsing bassline satisfies it while the listener still hears a melodic intro.

Evidence:

- `ER30:1 - Core LA 2026` — detected BEAT from 0s to 188s. The beat actually arrives at 67s.
- `ER32:2 - 2005 ID` — correct: 19.16s / 49.62s against hand-timed 18.90s / 49.53s.

So it is right when the intro is genuinely quiet and wrong when the intro has low-end movement.
Boundary refinement (sliding the edge to the nearest beat where kick energy crosses over) was
tried and does not help: the section was never detected, so there is no edge to refine.

Next attempt should detect the drop from full-band features, not kick-band periodicity:

- broadband energy step across the boundary
- spectral brightness opening up (hats/leads entering)
- bass arriving as a *sustained* level change, distinct from the kick

Do not tune thresholds blind. Collect hand-timed drop positions for 3–4 tracks first, the way
`2005 ID` was done, and validate against them before building anything into the app. That is the
process that made the tempo detection trustworthy.

`scripts/beat-analysis/` holds the Python prototype used so far — decode and cache band envelopes
(`cache_env.py`), then tempo/phase/drive experiments (`refine.py`, `phase_fix.py`). Iterating there
is far faster than rebuilding in Swift, and the algorithm ports across cleanly.

## 2. Unverified on device

Both are built and untested against real playback:

- Half-beat visual lag. `AudioEngine.syncPlaybackClock` subtracts `AVAudioSession.outputLatency`,
  on the theory that `player.currentTime()` reports decoded position rather than audible position.
  Plausible magnitude, never measured. If the sphere still trails, measure it rather than guess.
- Rotation now targets the *next* beat and decelerates to rest as it lands, instead of starting to
  move after it passed.

## 3. Not built yet

- **Job split.** Beat analysis should be its own queue entry, ordered ahead of all histogram work,
  with the current track's entries jumping the queue the moment it starts. Beats first, not in
  parallel, and with their own progress shown as a background fill like the histogram's.
  Today one decode produces both artifacts, and a provisional grid is published from the first 100s.
- **Slow-down into melodic sections.** A couple of progressively slower, smoother rotations easing
  out of stepped motion, beginning about one beat before the melodic section starts. Needs
  reliable section boundaries first (see 1), since it has to know when the section actually begins.

## 4. Cache behaviour to keep an eye on

`loadOrGenerateAnalysis` skips the decode only when *both* the histogram and the beat map are
cached. A missing beat cache therefore re-decodes the whole file even though the histogram is
already on disk — which is what made the whole library appear to rebuild on every launch while the
beat format was still changing.

`TrackBeatMap.version` is at 4 and each bump wipes `<media-root>/.app/beats/` and forces a full
re-decode of the library. Treat further bumps as expensive.
