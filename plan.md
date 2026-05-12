# Pryda Player — MVP Implementation Plan

## Step 0: Xcode Project Skeleton

Create the Xcode project and get a blank app running on a device.

- Create new project: App, SwiftUI, Swift, bundle ID `com.5hrp.pryda-player`
- Deployment target iOS 26.0
- Add Background Modes capability: "Audio, AirPlay, and Picture in Picture"
- Add iCloud capability (document picker access, not CloudKit container)
- Build and run on device to confirm blank app launches

## Step 1: iCloud Drive Folder Access

Let the user pick an iCloud Drive folder and persist access via security-scoped bookmark.

- `FolderAccess.swift` — wraps `UIDocumentPickerViewController` in SwiftUI, stores security-scoped bookmark in UserDefaults, resolves bookmark on launch
- `ContentView.swift` — no folder selected → "Choose Folder" button; otherwise show folder path
- Use `.startAccessingSecurityScopedResource()` / `.stopAccessingSecurityScopedResource()` correctly

**Deliverable:** App can pick an iCloud Drive folder and remember it across launches.

## Step 2: File Scanner + Content Model

Scan the chosen folder recursively and build the content model.

- `Models/AudioFile.swift` — struct: url, filename, displayName, isMix, parentFolder, duration (optional)
- `Models/Folder.swift` — struct: name, url, subfolders, files
- `FileScanner.swift` — `@Observable` class, walks folder tree with `FileManager`, filters `.m4a`/`.mp3`, builds `Folder` tree
- Mix detection: files under any `Mixes/` path segment → mix
- Filename parsing: `Artist - Title` vs `Source/TrackNum - Name` vs fallback (whole filename minus extension)

**Deliverable:** App shows a list of folders and files from iCloud Drive.

## Step 3: Basic Playback

Play a single file when tapped.

- `AudioEngine.swift` — `@Observable` class wrapping `AVPlayer`
  - `play(url:)`, `pause()`, `resume()`, `seek(to:)`
  - Published state: `isPlaying`, `currentTime`, `duration`, `currentFile`
  - `AVAudioSession` category `.playback` for background audio
- Must call `url.startAccessingSecurityScopedResource()` before creating `AVPlayerItem`

**Deliverable:** Tap a file, it plays. Audio continues in background.

## Step 4: Now Playing UI + Transport Controls

- `NowPlayingView.swift` — track name, play/pause, seek bar, skip ±15s for mixes
- `MiniPlayerView.swift` — small bar at bottom of browse view, current track + play/pause
- Tap mini player → full NowPlayingView

**Deliverable:** Functional player UI with seek and transport controls.

## Step 5: Lock Screen + Control Center

Update `AudioEngine.swift`:
- `MPNowPlayingInfoCenter.default().nowPlayingInfo` — title, artist, duration, elapsed, rate
- `MPRemoteCommandCenter` — play, pause, toggle, skip fwd/back, change position
- Periodic time observer to update now playing info

**Deliverable:** Lock screen shows track info, headphone/Control Center controls work.

## Step 6: Mix Resume + Playback State

Mixes resume from last position; tracks always start from 0.

- `PlaybackState.swift` — stores last position per file URL (JSON file in app documents)
- Duration-based mix detection: >20 min and not already classified → mix
- Save position periodically (every 10s) and on `applicationWillResignActive`

**Deliverable:** Close app mid-mix, reopen, resumes where you left off. Tracks restart.

## Step 7: Gapless Playback

Replace `AVPlayer` with `AVQueuePlayer`.

- When playing from a folder, enqueue all tracks in that folder
- KVO on `currentItem` to detect track changes
- AVQueuePlayer handles preloading automatically

**Deliverable:** Playing through a folder of tracks has no gaps.

## Step 8: Cover Art

- `FileScanner` looks for `cover.jpg`/`cover.png` in root folder
- Crop to square, resize to 600x600, cache in app documents
- Show in `NowPlayingView`, `MiniPlayerView`, and lock screen (`MPMediaItemPropertyArtwork`)
- Gradient placeholder if no cover found

**Deliverable:** Cover art in app and on lock screen.

## Step 9: Browse UI Polish

- `BrowseView.swift` — `NavigationStack`, folder list → tap to push file list
- File count per folder, visual distinction between mixes and tracks
- Alphabetical sort within folders
- Pull-to-refresh to rescan

**Deliverable:** Clean, navigable folder browser.

## Step 10: Edge Cases + Polish

- Handle iCloud files not yet downloaded (check download status, trigger download)
- Handle bookmark invalidation (prompt to re-select folder)
- Handle audio interruptions (phone calls) via `AVAudioSession` interruption notification
- App icon placeholder
- Test on device with real library

**Deliverable:** Robust enough for daily use.

---

## File Structure

```
PrydaPlayer/
├── PrydaPlayerApp.swift
├── ContentView.swift
├── Models/
│   ├── AudioFile.swift
│   └── Folder.swift
├── Services/
│   ├── FolderAccess.swift
│   ├── FileScanner.swift
│   ├── AudioEngine.swift
│   └── PlaybackState.swift
└── Views/
    ├── BrowseView.swift
    ├── NowPlayingView.swift
    └── MiniPlayerView.swift
```
