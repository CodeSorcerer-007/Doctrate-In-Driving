# Brag Plan: Doctrate Driving v4.1.1

## What is this app?
Doctrate Driving is a completely free, offline Android 3D arcade driving game built with Godot 4.7.2 and tuned on a Google Pixel 3a XL — zero ads, zero accounts, zero internet permission.

## The angle
Mobile driving games are usually buried in pop-up ads, stamina bars, and forced logins. Doctrate Driving v4.1.1 ships a streaming 2D city grid (real 4-way junctions, PRND shifter, traffic lights, turn arrows), 14 modes, 6 vehicles, dynamic rain, 120/144 Hz display pacing, and 6-bus procedural audio in a single ~41 MiB offline APK.

## Hook (first 2-3 seconds)
Open sunset boulevard screenshot (`title.png`) from the real Pixel 3a XL with `Barlow Condensed ExtraBold Italic` slamming in: **DOCTRATE DRIVING** / *Zero ads. Zero accounts. 100% offline.*

## Key moments (the middle)
- **14 Modes**: Real `missions.png` `7×2` grid highlighting City Turn, Broken Brake, Drift King, Hot Pursuit, Parking bays, Heavy Haul, VIP Escort, Free Drive, and 2P Duel.
- **Garage 2.0**: Real `garage-rain.png` live showroom with 6 cars, stat bars, cyan underglow, license plates, and 3D rain.
- **Action Montage**: Three live Pixel 3a XL shots — 4-Way City Turn at `60 FPS` (`city-turn.png`), Night City Grid Hot Pursuit (`night-pursuit.png`), and Canyon Dusk Time Trial (`canyon-dusk.png`).

## Outro / punchline
Sharp brand end-card on `#0a0f17` with lime accent glow, app icon (`icon.svg`), **DOCTRATE DRIVING v4.1**, `Godot 4.7 · 120/144 Hz Ready · Pixel 3a XL (60 FPS City)`, and `FREE & OFFLINE — APK IN REPO`.

## User flow worth showing
Title launch → Pick one of 12 modes → Customize in live rain Garage 2.0 → Drive from Cockpit/Chase/Truck across 4 biomes.

## Tone
- Preset: `cinematic`
- Creative direction: Sleek arcade-racer launch reel with punchy holds and zero fluff
- Interpretation: Fast crisp transitions with settled readable holds so every headline and real Pixel 3a XL screenshot shines.

## Format: landscape — 1280x720 (30 fps)
## Duration: 19.0 seconds

## Visual identity (from the project)
- Background: `#0a0f17`
- Surface: `#0b111c`
- Accent: `#c2ff49` (Volt Lime), secondary `#38bdf8` (Cyan), `#fbbf24` (Amber)
- Text: `#ffffff`, muted `#9fb1c2`
- Display font: `Barlow Condensed` ExtraBold Italic (`assets/BarlowCondensed-ExtraBoldItalic.ttf`)
- Body font: `Barlow` SemiBold (`assets/Barlow-SemiBold.ttf`)
- Strongest visual element: High-contrast Volt Lime racing HUD accents over real Sunset Coast / Night Expressway / Canyon Dusk Adreno 615 renders.

## Share copy (draft)
Built Doctrate Driving v4.1.1 — a completely offline Android 3D driving game in Godot 4.7 with a streaming 2D city grid (real 4-way junctions, PRND shifter, traffic lights, turn arrows), 14 modes, Broken Brake, Drift King, 6 cars, dynamic rain, 120/144 Hz support, and 6-bus procedural audio. Zero ads, zero accounts, one ~41 MiB APK running at 55–60 FPS in city mode on a Pixel 3a XL.

## Audio direction
- Role: Punchy upbeat bed with restrained SFX on scene arrivals and logo payoff
- Music: `happy-beats-business-moves-vol-10-by-ende-dot-app.mp3` (109.96 BPM, compact energetic loop; CC BY 4.0 by Sascha Ende, ende.app)
- Music treatment: Volume `0.34`, short `0.25s` fade-in, smooth fade-out from `17.5s` to `19.0s`
- Music cue guidance: Precomputed cue preset (`assets/music/cues/happy-beats-business-moves-vol-10-by-ende-dot-app.music-cues.md`); strong cues at `15.82s` (0.96) and `18.01s` (0.97); beat grid around `3.01s`, `6.82s`, `10.93s`, `12.56s`, `14.20s`, `15.82s`
- Audio-reactive treatment: none (clean deterministic GSAP composition using real screenshots)
- SFX posture: Sparse, low/medium HF-risk picks (`impactSoft_medium_001.ogg`, `click_003.ogg`, `impactBell_heavy_000.ogg`)

## Storyboard

### Scene 1 — Hook — 3.0s (`0.00–3.00s`)
Full-bleed `title.png` slowly pushing from `scale 1.04 → 1.00` with subtle dark bottom-left scrim. Giant display headline slams in (`0.25s`): `DOCTRATE DRIVING` with `DRIVING` in Volt Lime `#c2ff49`, sub-line: `Zero ads. Zero accounts. 100% offline.`
Sequential/interaction: none
Audio intent: Confident arrival hit
Audio-coupled idea: Soft impact at `0.18s`
Music: Upbeat bed starts cleanly
Transition mood: Clean whip/dip → Scene 2 at `3.01s` (beat-grid)

### Scene 2 — 12 Modes — 3.8s (`3.00–6.80s`)
Real `missions.png` framed neatly with subtle perspective settle. Top-left badge pill + headline: `12 MODES. ONE POCKET ROAD.` Four mode chips stagger in cleanly along the bottom edge: `HOT PURSUIT`, `TAXI FARE`, `HEAVY HAUL`, `2P DUEL`, holding full set >1.5s.
Sequential/interaction: 4 mode pills arrive sequentially
Audio intent: Crisp UI clicks on chips
Audio-coupled idea: Light button clicks aligned near beats
Transition mood: Smooth slide → Scene 3 at `6.82s` (beat-grid)

### Scene 3 — Garage 2.0 — 4.1s (`6.80–10.90s`)
Real `garage-rain.png` slow lateral drift with crisp header: `6 CARS. RAIN & NEON.` Stat highlight chips: `Spectre PD`, `Vortex GT-R`, `Titan Haul`, `Underglow & Plates`.
Sequential/interaction: 4 highlight chips arrive smoothly
Audio intent: Soft reveal thud
Audio-coupled idea: Medium soft thud on entry
Transition mood: Crisp cut → Scene 4 at `10.93s` (beat-grid)

### Scene 4 — Action Montage — 4.9s (`10.90–15.80s`)
Three sharp back-to-back live Pixel 3a XL driving frames with clean bottom-left Volt Lime label cards:
- `10.90–12.55s`: `cockpit-gps.png` — `COCKPIT 2.0 + LIVE GPS`
- `12.55–14.20s`: `night-pursuit.png` — `OUTRUN THE INTERCEPTOR`
- `14.20–15.80s`: `canyon-truck.png` — `CANYON HEAVY HAUL`
Sequential/interaction: 3 rapid driving cuts snapped to beat grid
Audio intent: Energetic rhythm shifts
Audio-coupled idea: Soft click/whoosh on each cut
Transition mood: Dramatic dip cut → Scene 5 at `15.82s` (strongCue lock!)

### Scene 5 — Outro & CTA — 3.2s (`15.80–19.00s`)
Deep `#0a0f17` card with subtle centered lime radial glow, real `icon.svg` emblem, bold headline `DOCTRATE DRIVING v2.0`, grounded spec line `Godot 4.7 · Android ARM64 · Pixel 3a XL`, and pill `FREE & OFFLINE · APK IN REPO`. Holds dead-still for >2.2s so the final frame is crisp and shareable.
Sequential/interaction: none
Audio intent: Resonant bell payoff, music fades cleanly
Audio-coupled idea: `impactBell_heavy_000.ogg` at `15.82s` (strongCue)
Transition mood: Clean fade/hold to end

**Music mood for this video:** upbeat
**Audio summary:** Tight 109.96 BPM upbeat groove enters on frame 1, punctuates the 12-mode grid, rain garage, and 3-shot driving montage, lands a resonant bell on the `15.82s` strong cue outro card, and fades cleanly.
