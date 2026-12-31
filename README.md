# Doctrate Driving — v4.4.0

<p align="center">
  <img src="docs/media/brag.gif" alt="Doctrate Driving Launch Brag" width="760" />
</p>

An original, completely offline Android 3D driving game built with **Godot 4.7.2** (GL Compatibility / OpenGL ES 3), featuring a full **Dr. Driving 1.73** driving/mission/traffic/economy/save core port and a **Game Realism Director** visual alignment pass. Zero accounts, ads, in-app purchases, or internet permissions.

## Download APK

- **GitHub Release (v4.4.0):** [Releases / v4.4.0](https://github.com/CodeSorcerer-007/Doctrate-In-Driving/releases/tag/v4.4.0)
- **Android ARM64 (v4.4.0, versionCode 13, signed v2+v3, `27.42 MiB` / `28,752,554` bytes):** [releases/Doctrate-Driving-v4.4.0.apk](releases/Doctrate-Driving-v4.4.0.apk)
- **Full launch video (with audio, 1280×640 30 fps):** [brag-output/brag.mp4](brag-output/brag.mp4)

> Requires Android 7.0+ (arm64-v8a) with OpenGL ES 3. No internet permission requested. Export excludes `addons/*`, `docs/*`, `tests/*`, `build/*`, `brag-output/*`, and `releases/*` (`0` addon entries, only `libc++_shared.so` and `libgodot_android.so`). Signed with the same local dev keystore (`CN=Godot`, SHA-256 `6f0b686b...f1a4`) as v4.2.0–v4.3.1 for seamless sideload upgrades; supply your own production keystore via `GODOT_ANDROID_KEYSTORE_RELEASE_*` env vars before Play Store submission.

## Screenshots (v4.4.0 Desktop GTX 1650 `1280×720`)

| Title Screen (140 m City Grid Live View) | Garage 2.0 (28 Cars, `ENV: RAIN`) |
| :---: | :---: |
| ![Title Screen](docs/screenshots/title.png) | ![Garage Rain Showroom](docs/screenshots/garage-rain.png) |

| 4-Way City Turn (Fixed 140 m Gutter/Median AO & Kerbs) | Broken Brake (Runaway `D`, Shift `N`) |
| :---: | :---: |
| ![City Turn](docs/screenshots/city-turn.png) | ![Broken Brake City Mode](docs/screenshots/broken-brake.png) |

| Night City Hot Pursuit (Aligned Streetlamp Pools) | Night City Drift King (Rain Puddles & Restrained Brake Sheen) |
| :---: | :---: |
| ![Night City Hot Pursuit](docs/screenshots/night-pursuit.png) | ![Night City Drift King](docs/screenshots/drift-king.png) |

| Parking Approach (Exact 140 m Grid) | Canyon Dusk Free Drive (Sandstone Sidewalks & Strata) |
| :---: | :---: |
| ![City Parking Approach](docs/screenshots/parking-city.png) | ![Canyon Dusk](docs/screenshots/canyon-dusk.png) |

| Cockpit Rain View (All 3 Live Mirrors + Gauges) | 14-Mode Missions Grid (`7×2`) |
| :---: | :---: |
| ![Cockpit Rain View](docs/screenshots/cockpit-rain.png) | ![Missions Grid](docs/screenshots/missions.png) |

| Profile & 24 Achievements | Tabbed Settings (`FPS LIMIT`, `VSYNC`, `COLORBLIND`) |
| :---: | :---: |
| ![Profile and Achievements](docs/screenshots/badges.png) | ![Tabbed Settings](docs/screenshots/settings.png) |

## What's New in v4.4.0

### Game Realism Director Pass (`city_prop.gdshader`, `city_world.gd`, `enamel.gdshader`, `vehicle.gd`)

- **Fixed `140 m` City Shader Alignment:** Replaced the stale pre-port `72 m` block / `7.2 m` road-half math in `game/city_prop.gdshader` with parameterized `grid_pitch = 140.0` and `road_half = 10.0` uniforms fed from `game/city_world.gd`, eliminating the hard dark phantom stripe cutting across all 6 driving lanes.
- **Grounded Gutters, Medians, Lamps & Sidewalks:** Added soft curb gutter AO (`±10 m`), center-median AO (`±0.22 m`), subtle 3-lane wheel-track wear, aligned warm streetlamp pools under actual luminaires (`±9.0, ±26/±52`) on both N–S and E–W arms, added matching E–W streetlamps, mid-block avenue trees, and curb bollards baked directly into the single tile `ArrayMesh` (**+0 draw calls**), and aligned tree/podium sidewalk AO.
- **Kerb, Facade, Headlight & Brake Fixes:** Fixed the `wp.y < 0.20` knife-edge threshold (`→ 0.19`) that caused zebra-flickering white kerb tops; aligned facade building IDs (`bid`) to the `140 m` cell, quadrant, and inner/outer slot (`±41.5 m`) to remove mid-wall color/window seams; narrowed and asphalt-textured night/rain headlight cones so dashed lines stay sharp; restrained rear brake-glow pools into tight wet reflections; and added `canyon_amt` sandstone sidewalks and stratified matte rock walls in Canyon Dusk.
- **Car Paint & Tire Contact:** Rebalanced `game/enamel.gdshader` with energy-conserving Fresnel clearcoat, paint-tinted metallic base reflections, and sharper smoked glass; strengthened tire contact patches and chassis penumbra in `game/vehicle.gd`.
- **Lean Export Guarantee:** Added `addons/*` to `exclude_filter` in `export_presets.cfg` so local editor plugins and desktop GDExtensions never leak into the Android APK.

### Dr. Driving 1.73 Core Port (`5f773c0`)

- **Exact `140 × 140 m` Core Simulation (`game/dr_*.gd`):** Ported deterministic math/RNG (`dr_math.gd`, `dr_rng.gd`), 30-car catalogue (`dr_cars.gd`, 28 playable/garage cars + traffic), mission rules (`dr_mission.gd`), traffic AI (`dr_traffic.gd`), authoritative city/collision/physics world (`dr_world.gd`), run state/timers/ending/success cameras (`dr_session.gd`), and autopilot (`dr_autopilot.gd`).
- **Economy, Save Format & Achievements (`dr_economy.gd`, `dr_save.gd`):** Added atomic JSON save persistence (`user://drdriving_save.json` v1.0 format + `.bak`), coin/gold economy, car ownership/rental fallback, 6 upgrade tracks, repair damage tracking, and **24 achievements**, while keeping display/audio/control preferences in `user://driver.cfg` (`SAVE_VER = 4`).
- **HUD, Mirrors & Audio (`hud.gd`, `main.gd`, `motor.gd`):** Updated 28-car Garage UI, 24-achievement Profile screen, 3 live rear/wing mirrors with proper chase/cockpit offsets, non-overlapping cockpit `TIME` bar, and independent `music_muted` / `sfx_muted` toggles preserving volume sliders.

## Previous Release Highlights (v4.3.0–v4.3.1)

- **v4.3.1:** Core collision cooldowns, corridor pursuit AI, red-light and lane compliance, runaway Broken Brake `D` mode, Parking Stage 0–2 bay spacing, `sync_career_to_city()`, and edge-triggered hotkeys/blinkers.
- **v4.3.0:** Grounded night/rain lighting, seamless re-baked `512×512` `facade_v4.png`, `512×256` equirectangular `env_*.png` maps, ribbed `skid_mark.png`, bus/van rear clusters, and storm-occluded sun/moon disc.
- **v4.2.0:** Shared 6 traffic-light bulb materials, dual-zone chassis + tire shadows, stationary recessed brake calipers, MSAA 4× on desktop High (`MSAA_DISABLED` on mobile), and lean APK filtering.

## Highlights

- **14 Game Modes (3-Star Progression + Daily Drive):**
  - **Highway** (`Sunset Coast` — 1000 m traffic weave with speed cameras & slipstream)
  - **City Turn** (`Metro City Grid` — 4-way junctions, blinkers, `PERFECT TURN`, and dynamic rerouting)
  - **Lane Drive** (`Metro City Grid` — precision lane mastery through turns)
  - **Parking** (`City Grid` — Pull-In, Reverse w/ `R`, and Curb Parallel bays — shift to `P` to finish)
  - **Fuel Saver** (`Canyon Grid` — coast in `N` to conserve fuel)
  - **Speed Rush** (`Night City Grid` — hold high speed with Nitro & speed cameras)
  - **Time Trial** (`Canyon Dusk` — sprint under par time with checkpoints & **personal-best Ghost Rival**)
  - **Heavy Haul** (`Canyon Grid` — wide-turn cargo delivery with live **Cargo HP**)
  - **Hot Pursuit** (`Night City Grid` — outrun the patrol interceptor across sharp junctions)
  - **VIP Escort** (`Metro City Grid` — smooth turns & stops with live **Comfort** meter)
  - **Free Drive** (Open 2D City Grid with selectable biome & dynamic rain)
  - **2P Duel** (Equal stock pass-and-play duel with **P1 Ghost Replay** on run 2)
  - **Broken Brake** (`Metro City Grid` — foot brake disabled; shift `N`, coast, and dodge barricades)
  - **Drift King** (`Night City Grid` — handbrake-drift corners to target distance)
- **4 Biomes + Dynamic Rain:** Sunset Coast, Metro Downtown, Night City, and Canyon Dusk with stormy sky, wet puddles, jittered raindrop ripples, 3D falling rain, and spray tails.
- **28 Playable Garage Cars & 24 Achievements:** Full Dr. Driving car roster with stat bars, 6 upgrade tracks, repair damage tracking, 8 paints, 4 rim finishes, 5 underglow colors, 8 license plates, racing stripe toggle, and `ENV` showroom switcher (`SUNSET`, `DAY`, `NIGHT`, `RAIN`).
- **Accessibility, Display Pacing & 6-Bus Audio:** Touch Wheel / Arrows / Tilt, Manual or Auto gear, Left-Handed swap, HUD Opacity slider, Camera Shake scale, Reduce Flash, Colorblind Mode (`OFF`, `Protanopia`, `Deuteranopia`, `Tritanopia`), `FPS LIMIT` (`AUTO`/`60`/`90`/`120`/`144`/`40`), `VSYNC`, FPS Counter, and independent music/SFX mutes + 6-bus sliders.

## Measured Performance

### v4.4.0 Desktop (`NVIDIA GTX 1650`, OpenGL `3.3.0`, GL Compatibility, `1280×720`, `scaling_3d_scale=1.0`, `MSAA 4x`, 20 warmup / 60 sample frames)

| Scene | Pre-Realism Baseline (`med` / `p95`) | v4.4.0 (`med` / `p95`) | Draws | Primitives | VRAM |
| :--- | :---: | :---: | :---: | :---: | :---: |
| Dry Day City Chase | `6.53 ms` / `7.49 ms` | `7.11 ms` / `10.00 ms` | `374` → `372` | `112,482` → `134,078` | `65.8` → `70.2 MB` |
| Night + Rain City Chase | `7.26 ms` / `8.02 ms` | `7.09 ms` / `9.23 ms` | `448` → `445` | `115,422` → `136,986` | `66.0` → `70.4 MB` |

### Historical v4.1.1 Android Baseline (Google Pixel 3a XL, Adreno 615, `LOW 0.72×`)

> Note: v4.2.0–v4.4.0 have not yet been re-benchmarked on physical Android hardware (no device attached during verification).

| Metric | Value |
| :--- | :--- |
| Cold launch (`TotalTime`) | `601–721 ms` (first post-install boot `998 ms`) |
| City Turn / Broken Brake | `59–60 FPS` (`16.7–17.4 ms`) |
| Hot Pursuit (Night City Grid) | `58 FPS` (`17.5 ms`) |
| Drift King (Night City Grid) | `55 FPS` (`18.8 ms`) |
| Canyon Dusk (Time Trial) | `41 FPS` (`24.1 ms`) |
| Sunset Coast (Highway) | `38 FPS` (`26.7 ms`) |
| Multi-mode peak `TOTAL PSS` / Temp | `375.9 MB` / `34.3 °C` |
| Runtime Godot logcat errors | `0` |

## Keyboard Controls (Desktop)

- `W/A/S/D` or Arrow Keys: Accelerate, Steer, Brake
- `Space`: Brake | `H`: Handbrake | `Shift`: Nitro
- `1/2/3/4`: City `P / R / N / D` | `G`: Cycle gear / Shift D↔R | `[` / `]`: Manual Gear Down / Up
- `C`: Cycle Camera | `L`: Headlights | `Q` / `E`: Left / Right Turn Signal | `B`: Horn
- `M`: Missions | `P` / `Esc`: Pause / Back | `R`: Restart

## Development & Automated Tests

Open `project.godot` in **Godot 4.7.2** standard edition (GL Compatibility renderer), or run from the CLI:

```sh
godot --headless --import
godot --headless -s tests/compile_shaders.gd
godot --headless -s tests/dr_core.gd
godot --headless -s tests/driving.gd
godot --headless -s tests/city.gd
godot --audio-driver Dummy --resolution 1280x720 -s tests/play.gd -- --test
```

Latest verified test totals (v4.4.0): **8/8** shaders compiled • **2,690/2,690** `dr_core` checks • **77/77** highway sim checks • **26/26** city grid checks • **102/102** interface checks (**0 failures**; `play.gd` reports a pre-existing non-fatal `ObjectDB instances were leaked at exit` warning).

### Android ARM64 Export

```sh
mkdir -p build
GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/path/to/release.keystore \
GODOT_ANDROID_KEYSTORE_RELEASE_USER=your_alias \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=your_password \
  godot --headless --export-release Android build/Doctrate-Driving.apk
apksigner verify --print-certs build/Doctrate-Driving.apk
adb install -r build/Doctrate-Driving.apk
```

- Package: `org.doctrate.driving` (ARM64, Android 7.0+, OpenGL ES 3, no internet permission).
- Profile storage: `user://drdriving_save.json` (Dr. Driving v1.0 JSON schema + `.bak`) and `user://driver.cfg` (schema v4 display/audio/controls + `.bak`).

## Credits

- Fonts: Barlow & Barlow Condensed (SIL Open Font License — see `assets/*-OFL.txt`).
- Launch brag video music: Sascha Ende, [ende.app](https://ende.app/en) (*Happy Beats / Business Moves Vol. 10*, CC BY 4.0); SFX by [Kenney](https://kenney.nl/) (CC0).
- In-game audio, 3D geometry, shaders, textures, and UI: 100% original procedural assets.
