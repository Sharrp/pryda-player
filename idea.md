# Player for Pryda lovers
A personal iOS music player fine-tuned for the Eric Prydz universe (Pryda, Cirez D, Eric Prydz, Tonja Holma, and other aliases).

## Core Principles
- Native iOS app, SwiftUI + AVFoundation
- Personal tool — runs from Xcode, no distribution
- Single iCloud Drive folder as the source of truth for everything: tracks, metadata, playlists, covers
- Everything is editable from Finder on Mac

## UI
Some key aspects: easy navigation, stress-free scribbing, minimalistic, fresh (comparing to mainstream behemotes).

## Audio
- Formats: M4A and MP3
- Gapless playback via AVQueuePlayer
- Background playback with lock screen / Control Center integration (MPNowPlayingInfoCenter, MPRemoteCommandCenter)
- Full offline support

## Content Model

### Mixes vs Tracks
- **Mixes:** resume from last position on next play, show tracklist (using 1001tracklist format)
- **Tracks:** always start from the beginning
- Detection: files in a `Mixes/` subfolder are mixes; files >20 min outside that folder are also treated as mixes; everything else is a track

### Track Identity
- Filename is the primary display name (minus extension)
- Simple parsing to extract structure from filenames (source, track number, name vs artist/title) — exact rules to be derived from the actual file library
- Two known patterns so far:
  - Released: `Pryda - Choo.m4a`
  - ID/rip: `ER28/10 - Echostage NYE ID2.m4a`

### Album Art
- Single default `cover.jpg` in the root folder for MVP
- App crops and resizes on first read, caches internally

## Organization

- Nested folder structure in iCloud Drive — subfolders act as playlists/categories
- Folder and filename based — no in-app editing of metadata for v1

## Tech Details

- iCloud Drive folder access (no app-internal container)
- Metadata (playback positions, etc.) stored in app-internal database, not in the iCloud folder
- SwiftUI for UI
- AVFoundation for audio engine

## Histograms
- Histograms are a seeking aid only. Playback, queueing, and scrubbing must work even when no histogram exists.
- V1 histogram data is simple amplitude-derived data, not a sophisticated perceptual loudness or musical-intensity analysis.
- Store presentation-independent zoom-resolution buckets; default view is calculated in memory from zoom buckets for the current render width.
- Target zoom resolution: one bucket per `0.25s` of audio.
- Each bucket stores normalized `peak` and `rms` `Float` values. Rendering can use either or blend them later.
- Generate histograms lazily: current playing track first, visible/nearby tracks opportunistically, wider library indexing only when idle and playback is stopped.
- Do not trigger bulk iCloud downloads just to build histograms. Generate only when a file is already local or already being downloaded for playback.
- Playback has absolute priority. Histogram jobs must be cancellable/chunked/yielding, and non-current jobs should throttle or pause during playback.
- If playback switches to a track with no histogram, promote that track's job, but keep it off the main thread and below audio playback priority.
- While the current track histogram is being calculated, the seek UI shows `Loading histogram...`; no synthetic skeleton bars.
- If generation fails, log the error, mark the histogram as failed for retry later, and show `Histogram unavailable` without disrupting playback.
- Cache histograms under `<media-root>/.app/histograms/`.
- Cache lookup should include a stable hash of the track's relative path plus a content checksum. Invalidation is based on checksum changes.
- Compute the checksum during the same decode/scan pass used to calculate amplitudes; avoid a separate full-file read.
- V1 accuracy bar: good enough to see loud/quiet sections, drops, and breakdowns approximately. No sample-accurate waveform promise, because we are not accidentally shipping a DAW.
