# Hyperframes Composition Brief: Doctrate Driving v2.0

## Objective
Create a 19.0-second landscape (1280×720, 30 fps) launch-style brag video for **Doctrate Driving v2.0** using real Pixel 3a XL screenshots and project fonts/icon, then extract a high-quality looping GIF for `README.md`.

## Output
- Composition directory: `e:/Doctrate-In-Driving/brag-output/composition/`
- Rendered video: `e:/Doctrate-In-Driving/brag-output/brag.mp4`
- Poster frame: `e:/Doctrate-In-Driving/brag-output/brag.jpg`
- README GIF: `e:/Doctrate-In-Driving/docs/media/brag.gif`
- Format: landscape — 1280×720, 30 fps
- Duration: 19.0 seconds

## Source Material
- Project root: `e:/Doctrate-In-Driving`
- Primary files read: `README.md`, `game/hud.gd`, `project.godot`, `export_presets.cfg`, `assets/icon.svg`
- Screenshots (Pixel 3a XL captures in `docs/screenshots/`): `title.png`, `missions.png`, `garage-rain.png`, `cockpit-gps.png`, `night-pursuit.png`, `canyon-truck.png`
- Fonts copied locally: `BarlowCondensed-ExtraBoldItalic.ttf`, `Barlow-SemiBold.ttf`
- Copy that must appear verbatim:
  - `DOCTRATE DRIVING`
  - `Zero ads. Zero accounts. 100% offline.`
  - `12 MODES. ONE POCKET ROAD.`
  - `6 CARS. RAIN & NEON.`
  - `COCKPIT 2.0 + LIVE GPS`
  - `OUTRUN THE INTERCEPTOR`
  - `CANYON HEAVY HAUL`
  - `Godot 4.7 · Android ARM64 · Pixel 3a XL`
  - `FREE & OFFLINE · APK IN REPO`

## Creative Direction
- Tone preset: `cinematic`
- Creative direction: Sleek arcade-racer launch reel with crisp holds
- Visual identity: `#0a0f17` ground, `#0b111c` glass panels, `#c2ff49` Volt Lime accent, `#38bdf8` cyan, `#fbbf24` amber, `#ffffff` ink, `#9fb1c2` muted text, Barlow Condensed ExtraBold Italic display + Barlow SemiBold body.
- Avoid: Generic SaaS claims, invented metrics, ungrounded features, text overflow, illegible low contrast, or muddy crossfades between busy screenshots.

## Audio
- Music: `assets/music/happy-beats-business-moves-vol-10-by-ende-dot-app.mp3` (data-volume `0.34`, fade-in `0.25s`, fade-out `1.5s`)
- Music cues: `brag/assets/music/cues/happy-beats-business-moves-vol-10-by-ende-dot-app.music-cues.json` (strong cue at `15.82s`; beat grid cuts at `3.01s`, `6.82s`, `10.93s`, `12.56s`, `14.20s`, `15.82s`)
- SFX (safe low/medium HF risk picks from Kenney CC0):
  - `assets/sfx/impact/impactSoft_medium_001.ogg` on scene reveals (`0.18s`, `6.80s`)
  - `assets/sfx/interface/click_003.ogg` on montage cuts (`10.90s`, `12.55s`, `14.20s`)
  - `assets/sfx/impact/impactBell_heavy_000.ogg` on strong-cue outro reveal (`15.82s`)

## Hyperframes Instructions
- Build one self-contained root `index.html` mounting 5 crisp scenes or cleanly timed `.clip` layers with GSAP paused timeline registered at `window.__timelines["main"]`.
- Use real local screenshots (`assets/img/*.png`), real icon (`assets/img/icon.svg`), and real fonts (`@font-face` pointing to `assets/fonts/*.ttf`).
- Validate with `hyperframes check --json` before rendering.
- Keep creation and rendering local.
