# Player for Pryda lovers

## Quick Reference
- **Platform**: iOS 26+
- **Language**: Swift 6.0
- **UI Framework**: SwiftUI
- **Audio**: AVFoundation (AVQueuePlayer)
- **Architecture**: MVVM with @Observable
- **Package Manager**: Swift Package Manager
- **Personal use only** — runs from Xcode, no App Store distribution

## What This App Does
A personal music player for the Eric Prydz universe (Pryda, Cirez D, Tonja Holma, etc.). Reads audio files from an iCloud Drive folder. See `idea.md` for full product spec.

## Key Design Decisions
- Single iCloud Drive folder is the source of truth for tracks, covers, and organization
- Subfolders = playlists/categories
- Mixes (resume position) vs tracks (start fresh) — detected by folder + duration
- Filename-driven display with simple parsing
- Metadata (playback positions) stored in app-internal storage, not iCloud

## Coding Standards
- Use Swift 6 strict concurrency
- Prefer `@Observable` over `ObservableObject`
- Use `async/await` for all async operations
- Prefer `NavigationStack` over deprecated `NavigationView`
- Use `@Bindable` for bindings to @Observable objects
- Prefer value types (structs) over reference types (classes)
- Extract views when they exceed ~100 lines

## Build & Run
- Build: `mcp__xcodebuildmcp__build_sim_name_proj`
- Test: `mcp__xcodebuildmcp__test_sim_name_proj`
- Clean: `mcp__xcodebuildmcp__clean`

## Project generation
- Regenerate the Xcode project with `./scripts/generate-project.sh`, never `xcodegen generate` directly.
- Signing and target settings belong in `project.yml`. Do not hand-edit `project.pbxproj` — the next regeneration discards it.

## Project Docs
- Read `navigation.md` before wandering the repo blindly
- Update `navigation.md` whenever the file layout, ownership, or usual edit paths change
- If you notice mismatches between `navigation.md` and the actual project, fix them as part of the task instead of leaving future-you a small trap

## DO NOT
- Use UIKit when SwiftUI suffices
- Use force unwrapping without justification
- Over-engineer — this is a personal tool, not enterprise software
- Add features beyond what's specified in idea.md without asking

@import idea.md
