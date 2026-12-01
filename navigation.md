# Repo Navigation

Use this when you need to find something fast instead of pretending the folder tree explains itself.

## Top level

- `README.md`
  Project overview, motivation, current features, and run instructions.
- `screenshots/`
  Library and Now Playing screenshots displayed in the README.
- `LICENSE` / `THIRD_PARTY_NOTICES.md`
  MIT license for original project work and third-party asset/dependency terms.
- `PrydaPlayer/`
  Main app source.
- `PrydaPlayer.xcodeproj/`
  Generated Xcode project. Do not hand-edit; change `project.yml` and use the generation script.
- `PrydaPlayerTests/`
  Unit tests for focused app behavior: filename parsing, library listing, beat detection, and the analysis caches.
- `project.yml`
  XcodeGen source of truth for the project structure and target settings.
- `idea.md`
  Product intent / scope.
- `todo.md`
  Open work and blockers, with the evidence behind them. Read before picking up the beat/sphere work.
- `scripts/`
  Project generation (`generate-project.sh`), original app icon generation
  (`generate-icon.py`, requires Pillow), and the Python beat-detection prototype
  (`beat-analysis/`) used to validate tempo and section detection against real tracks.
- `icon.png`
  Ignored local icon artwork. Existing personal artwork is preserved; fresh clones
  get a geometric waveform from `scripts/generate-icon.py`.
- `prototypes/`
  Standalone HTML explorations for UI direction before committing to SwiftUI implementation.

## App source

- `PrydaPlayer/PrydaPlayerApp.swift`
  App entry point. Public-facing name: Player for Pryda lovers; internal project,
  scheme, and source paths remain `PrydaPlayer`.
- `PrydaPlayer/ContentView.swift`
  Root shell: empty state, picker presentation, browse screen, mini player, now playing sheet.
- `PrydaPlayer/Info.plist`
  App plist.
- `PrydaPlayer/PrydaPlayer.entitlements`
  Entitlements. Currently minimal.

## Models

- `PrydaPlayer/Models/AudioFile.swift`
  File-level content model, relative-path identity, and filename parsing rules.
- `PrydaPlayer/Models/Folder.swift`
  Recursive folder tree model, library-wide file traversal (`allFiles`), and file-by-ID lookup.
- `PrydaPlayer/Models/TrackBeatMap.swift`
  Beat grid (explicit beat times) plus a segmented beat/melodic value sampled every 4 beats, with no run shorter than a 16-beat phrase, with lookup helpers used by the player's sphere.
- `PrydaPlayer/Models/TrackHistogram.swift`
  Histogram bucket model plus render-width downsampling for the seek UI.
- `PrydaPlayer/Models/ReleasedManifest.swift`
  Parses `released.txt` at the library root (`# Artist` headers + bare track titles) and matches against parsed artist/title.
- `PrydaPlayer/Models/LibraryFilter.swift`
  Library filter struct (currently a release toggle); extend here to add more filter dimensions.
- `PrydaPlayer/Models/LibraryListing.swift`
  Single source of truth for on-screen ordering: `LibraryGrouping` (by name / by episode), section building, and the flat `orderedFiles` list that playback queues are built from. Change ordering here, not in the views.

## Services

- `PrydaPlayer/Services/FolderAccess.swift`
  Document picker, bookmark persistence, security-scoped folder access.
- `PrydaPlayer/Services/FileScanner.swift`
  Recursive iCloud folder scan, audio discovery, mix detection, cover-art caching.
- `PrydaPlayer/Services/AudioEngine.swift`
  Playback engine, queueing, remote controls, resume behavior, interruptions. Publishes `PlaybackClock`, the anchor the sphere extrapolates between once-a-second position updates.
- `PrydaPlayer/Services/PlaybackState.swift`
  Persisted resume positions for mixes plus launch/session state such as shuffle, current file, and whether Now Playing was open.
- `PrydaPlayer/Services/AppLogger.swift`
  Central `OSLog` categories for debugging.
- `PrydaPlayer/Services/BeatAnalyzer.swift`
  Tempo and beat detection: kick-band biquad + RMS envelope (`KickEnvelopeBuilder`, vectorised with `vDSP_biquadD`), then autocorrelation over 120–136 BPM, a fine comb-score refinement, and the segmented drive curve. No FFT. Validated against hand-timed section boundaries in ER32:2 (18.90s / 49.53s) to within one beat.
- `PrydaPlayer/Services/TrackDecoder.swift`
  The single decode pass. AVAssetReader to 16-bit PCM, then Accelerate for the histogram buckets and the kick envelope. Emits a partial envelope at ~100s so a provisional beat grid can be published mid-decode. Change decode performance here, not in `HistogramLibrary`.
- `PrydaPlayer/Services/AnalysisCache.swift`
  All three on-disk caches under `<media-root>/.app/`: `histograms/`, `beats/`, and `envelopes/`. Independent version stamps, so one can be rebuilt without discarding the others. The envelope cache is the important one — it lets a `TrackBeatMap.version` bump re-run detection from disk instead of re-decoding the library. Cache reads never throw: an unreadable file is a miss, never a failed job.
- `PrydaPlayer/Services/TrackAnalysisWorker.swift`
  Cache-or-decode decision for one track, and the iCloud-placeholder check. Stateless and `Sendable`, so several run concurrently.
- `PrydaPlayer/Services/HistogramLibrary.swift`
  Scheduling only: job priorities (current track → next in the playback queue → visible → rest of library), the concurrency limit (tighter during playback, never zero), retries for tracks iCloud has not downloaded yet, and a background-task assertion so a run survives the app being backgrounded. Publishes `IndexProgress` (phase, counts, decode fraction) for the seek band.
- `PrydaPlayer/Services/StatsStore.swift`
  SQLite (raw `sqlite3`) actor at `<media-root>/.app/stats.sqlite`. Records `play_attempt` rows and exposes queries for totals, top tracks, most skipped, and hour-of-day distribution. Holds the `StatsPeriod`, `TopTrackOrdering`, and reason enums used by the tracker and UI.
- `PrydaPlayer/Services/PlaybackStatsTracker.swift`
  @MainActor accumulator for the in-flight play attempt. Owned by `AudioEngine`; flushes finalized attempts to `StatsStore` via fire-and-forget Task.

## Views

- `PrydaPlayer/Views/BrowseView.swift`
  Track list. Renders the sections from `LibraryListing` and owns the header controls (Shuffle button, grouping + release menu).
- `PrydaPlayer/Views/NowPlayingView.swift`
  Full player UI. The seek band doubles as the single analysis indicator: it says "Detecting beats" first, then the library-wide histogram count, and keeps a hairline under a finished histogram while the run continues. The `...` control opens `TrackDetailsPopover`, a debug readout of how the parser and `released.txt` classified the current track.
- `PrydaPlayer/Views/SettingsView.swift`
  Settings sheet. Owns the selected library folder path display and folder-picker entrypoint, plus the NavigationLink into `StatsView` once a stats store is available.
- `PrydaPlayer/Views/StatsView.swift`
  Listening stats screen. Period picker (calendar + rolling), totals, top tracks, most skipped, and hour-of-day histogram. Reads from `StatsStore`.
- `PrydaPlayer/Views/MiniPlayerView.swift`
  Bottom mini player.
- `PrydaPlayer/Views/Formatting.swift`
  Small shared formatting helpers.
- `PrydaPlayer/Views/AutoScrollingText.swift`
  Shared marquee behavior for titles that exceed their available width.
- `PrydaPlayer/Views/PrydaTheme.swift`
  Shared dark holosphere palette plus reusable motion curve helpers used by the player, mini-player, browse, and empty states.

## Assets

- `PrydaPlayer/Resources/Assets.xcassets/`
  App assets.
- `.../AppIcon.appiconset/`
  Tracked asset manifest with ignored local icon PNGs.
- `.../AccentColor.colorset/`
  Accent color.

## Usual edit paths

- Filename parser changes:
  `PrydaPlayer/Models/AudioFile.swift` / parser model files, then `PrydaPlayerTests/FilenameParserTests.swift`.
- Folder picking broken on device:
  `FolderAccess.swift`, `ContentView.swift`, `SettingsView.swift`, then check logs via `AppLogger`.
- Scan finds nothing / iCloud weirdness:
  `FileScanner.swift`.
- Name formatting looks wrong:
  `AudioFile.swift`.
- Playback / lock screen / resume bugs:
  `AudioEngine.swift`, `PlaybackState.swift`.
- Launch restore / remembered player UI bugs:
  `ContentView.swift`, `AudioEngine.swift`, `PlaybackState.swift`, `Folder.swift`.
- App display name changes:
  `project.yml` (`CFBundleDisplayName` and its build-setting override), then
  regenerate with `scripts/generate-project.sh`; root navigation title in `ContentView.swift`.
- Browse or player UI changes:
  `BrowseView.swift`, `MiniPlayerView.swift`, `NowPlayingView.swift`, `PrydaTheme.swift`.
- Grouping, section order, or "which tracks end up in the queue":
  `LibraryListing.swift` (plus `LibraryFilter.swift`), then `BrowseView.swift` for rendering and `ContentView.swift` for the launch-restore queue.
- Sphere motion, beat sync, or the melodic/beat visual split:
  `BeatAnalyzer.swift` for detection, `TrackBeatMap.swift` for the stored shape, then `WireframePulseMotionState` / `AnimatedSphereView` in `NowPlayingView.swift` for the rendering. `PlaybackClock` in `AudioEngine.swift` supplies the timebase.
- Histogram generation / cache / seek-band behavior:
  `HistogramLibrary.swift`, `TrackHistogram.swift`, `NowPlayingView.swift`, then `ContentView.swift` / `BrowseView.swift` for scheduling behavior.
- Player UI concepting:
  `prototypes/v1/Pryda Player.html`, then translate the chosen direction into `NowPlayingView.swift`.
- Stats schema, queries, or tracker rules (ignore/qualified thresholds, end reasons):
  `StatsStore.swift` (schema + SQL), `PlaybackStatsTracker.swift` (accumulation), `AudioEngine.swift` (start/end attribution at play/restore/next/previous/natural advance), then `StatsView.swift` for display.

## Project maintenance

- After adding/removing source files, regenerate the project:
  `./scripts/generate-project.sh`
  Never run `xcodegen generate` directly. XcodeGen cannot express the xctest product file type, so a bare run reverts it and drops device signing — silently, until someone builds on hardware. The script reapplies it and fails loudly if signing did not survive.
- Main verification build used so far:
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project PrydaPlayer.xcodeproj -scheme PrydaPlayer -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.4.1' build`
