# Questions / Assumptions

I kept moving and made the following calls so the app could exist in this century:

Resolved:

1. iCloud capability
No app-owned iCloud container is needed. The app should keep using iCloud Drive folder selection plus bookmark persistence only.

2. Filename parsing
Implemented support for the current real-world formats:
- `Phantom 2024 ID.m4a` => title only
- `Escape 2018 Intro @ 20 Years of Pryda, Concourse.m4a` => title only
- `ER28/01 - Pryda – Day Before Miami.m4a` => numeric prefix removed, artist + title parsed
- `ER28/10 - Echostage NYE ID2.m4a` => numeric prefix removed, title only
- `Cirez D – On Off (Pryda Remix).m4a` => artist + title parsed

4. Cover art
Implemented a single root-level `cover.jpg` / `cover.jpeg` / `cover.png`, cropped square and cached to app storage, as described in `idea.md`.
Question: if you want per-folder art later, that needs one more pass through the scanner and player context.

5. App icon
I left the asset catalog with a placeholder `AppIcon` slot but no actual icon artwork.
Answer: there is no app icon image in the project root.
Follow-up: once the actual icon source file/location exists, it can be imported into `Assets.xcassets/AppIcon.appiconset`.
