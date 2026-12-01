# Pryda Player

A personal iOS music player for the Eric Prydz universe: Pryda, Cirez D, Eric Prydz, Tonja Holma, and the IDs that still don't have a proper name.

Point it at a folder in iCloud Drive and play your own collection of tracks, radio-show rips, and long mixes in a native SwiftUI interface. Built for personal use and run from Xcode, with no App Store distribution.

<p>
  <img src="screenshots/library.png" alt="Pryda Player library" width="260">
  <img src="screenshots/player.png" alt="Pryda Player Now Playing screen" width="260">
</p>

## Why it exists

A collection like this has its own logic: aliases, episode numbers, live recordings, unreleased IDs, and hour-long mixes sitting alongside individual tracks. Pryda Player is built around that library and the way it's listened to.

The files stay manageable in Finder. Folder names and filenames provide the organization, mixes remember where you stopped, and the player keeps browsing and seeking close at hand.

## Key features

- **Your files, in iCloud Drive.** Recursively scans a selected folder for M4A and MP3 files. Downloaded audio can play offline.
- **Performance-inspired visuals.** A dark, sphere-centered Now Playing screen inspired by Eric's live performances, with animated visuals that move with the music.
- **Ease of use and convenience.** Browse by name or episode, filter released tracks, and use amplitude histograms to find breakdowns and drops. Mixes remember where you stopped; individual tracks start fresh. Queue playback, shuffle, a mini player, background audio, and lock screen controls keep listening simple, while the app remembers your library and playback session between launches.
- **Listening stats.** Listening totals, top tracks, most-skipped tracks, and listening activity by hour, with selectable time periods.

## Run it

Requires iOS 26 or later and Xcode with the corresponding iOS SDK.

1. Open `PrydaPlayer.xcodeproj` in Xcode.
2. Configure your development team in `project.yml` if needed, then regenerate the project using the script below.
3. Select the `PrydaPlayer` scheme and run on your iPhone or an iOS simulator.
4. Choose your library folder in the app. Download audio in advance for offline listening.

To regenerate the Xcode project, install XcodeGen and run:

```sh
./scripts/generate-project.sh
```

Signing and target settings belong in `project.yml`. Always use the script for regeneration; it also applies and verifies project fixes needed for tests and device signing.

## Under the hood

Swift 6 with strict concurrency, SwiftUI, an MVVM-style structure using `@Observable`, and AVFoundation's `AVQueuePlayer`. Audio analysis uses Accelerate, and listening statistics use SQLite.

See [navigation.md](navigation.md) for the code map and usual edit paths, and [idea.md](idea.md) for product intent and scope. The product notes include planned behavior as well as implemented features.

## License

Original project code and documentation are available under the [MIT License](LICENSE).
This is an unofficial fan project, with no affiliation with or endorsement by Eric Prydz or his labels. No music is included; supply audio and cover art you have the right to use. See [third-party notices](THIRD_PARTY_NOTICES.md) for asset and dependency terms.
