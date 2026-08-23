# TODO

Open work on the beat-driven sphere. Written 2026-08-14, analysis pipeline section
updated 2026-08-23.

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

- **Background processing when nothing is playing.** Indexing now runs through playback (audio
  background mode keeps the app alive) and holds a `beginBackgroundTask` assertion for the short
  window after backgrounding while paused. It still stops when iOS suspends a paused, backgrounded
  app. A `BGProcessingTaskRequest` would cover an overnight rebuild; it needs
  `BGTaskSchedulerPermittedIdentifiers` plus the `processing` background mode, and only runs when
  the device is charging and idle.
- **Slow-down into melodic sections.** A couple of progressively slower, smoother rotations easing
  out of stepped motion, beginning about one beat before the melodic section starts. Needs
  reliable section boundaries first (see 1), since it has to know when the section actually begins.

## 4. Cache behaviour to keep an eye on

**Fixed 2026-08-23.** A missing beat cache used to re-decode the whole file even when the histogram
was already on disk, so every `TrackBeatMap.version` bump rebuilt the entire library. The kick
envelope is now cached too (`<media-root>/.app/envelopes/`), and `TrackAnalysisWorker` re-runs beat
detection over the cached envelope instead of touching the audio.

What that costs: ~400 KB per track in iCloud, and the envelope cache carries its own version
(`AnalysisCache.envelopeVersion`) which is tied to the *decode and filter*, not the beat algorithm.
Bumping `TrackBeatMap.version` is now cheap. Bumping `AnalysisCache.envelopeVersion` or
`TrackHistogram.version` is still a full library re-decode — those are the expensive ones.

Also worth knowing: `URL` caches resource values for the lifetime of the URL, and an `AudioFile`'s
URL outlives every scan. `AnalysisCache.sourceStamp` flushes that cache before stamping, otherwise
a track edited on disk keeps serving its stale analysis forever.
