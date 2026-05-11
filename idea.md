# Pryda Player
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
