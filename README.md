# Doctrate Driving — v4.2.0

<p align="center">
  <img src="docs/media/brag.gif" alt="Doctrate Driving v4.1 Launch Brag" width="760" />
</p>

An original, completely offline Android 3D driving game built with **Godot 4.7.2** (GL Compatibility / OpenGL ES 3), tuned and verified on a **Google Pixel 3a XL** (Qualcomm Adreno 615). Zero accounts, ads, in-app purchases, or internet permissions.

## Download APK

- **Android ARM64 (v4.2.0, versionCode 10, signed v2+v3, ~27.3 MiB / 28.6 MB):** [releases/Doctrate-Driving-v4.2.0.apk](releases/Doctrate-Driving-v4.2.0.apk)
- **Full launch video (with audio, 1280×640 30 fps):** [brag-output/brag.mp4](brag-output/brag.mp4)

> Requires Android 7.0+ (arm64-v8a) with OpenGL ES 3. No internet permission requested. Sideload APK is signed with a local dev keystore; supply your own production keystore via `GODOT_ANDROID_KEYSTORE_RELEASE_*` env vars before Play Store submission.

## Screenshots (v4.2.0 Desktop GTX 1650 `1280×720`, UI modals from v4.1.1)

| Title & Sunset Coast (v4.2.0 Reflections & Contact AO) | Garage 2.0 (`ENV: RAIN` + Recessed Calipers) |
| :---: | :---: |
| ![Title Screen](docs/screenshots/title.png) | ![Garage Rain Showroom](docs/screenshots/garage-rain.png) |

| 4-Way City Turn (`PRND`, 3D Arrow, Clean Kerbs) | Broken Brake (Shift `N` & Dodge) |
| :---: | :---: |
| ![City Turn](docs/screenshots/city-turn.png) | ![Broken Brake City Mode](docs/screenshots/broken-brake.png) |

| Night City Hot Pursuit (Multi-Pane Storefronts) | Night City Drift King (Rain Puddles & Ripples) |
| :---: | :---: |
| ![Night City Hot Pursuit](docs/screenshots/night-pursuit.png) | ![Night City Drift King](docs/screenshots/drift-king.png) |

| Parking Bay Approach (`CITY GPS` + `P` Lock) | Canyon Dusk Time Trial (Natural Sandstone Arch) |
| :---: | :---: |
| ![City Parking Approach](docs/screenshots/parking-city.png) | ![Canyon Dusk](docs/screenshots/canyon-dusk.png) |

| 14-Mode Missions Grid (`7×2`) | Sunset Coast Highway (Cobalt Ocean & Headlands) |
| :---: | :---: |
| ![Missions Grid](docs/screenshots/missions.png) | ![Sunset Coast Highway](docs/screenshots/sunset-highway.png) |

| Unlockable Badges (12 Total) | Tabbed Settings (`FPS LIMIT`, `VSYNC`, `COLORBLIND`) |
| :---: | :---: |
| ![Badges Modal](docs/screenshots/badges.png) | ![Tabbed Settings](docs/screenshots/settings.png) |

## What's New in v4.2.0 (Realism & Rendering Pass)

- **Grounded Lighting & Contact AO:** Fixed hard-cutoff red brake-light carpets behind vehicles with smooth twin-taillight Gaussian envelopes (`road.gdshader`, `city_prop.gdshader`), upgraded dual-zone chassis + 4-tire contact shadows (`vehicle.gd`), shifted underglow outward along side sills, and added zero-extra-draw gutter/tree/wall AO.
- **Automotive Detail & Seam-Free Reflections:** Separated brake calipers onto the stationary steering `hub` tucked inside concave rim barrels (eliminating protruding spinning calipers), regenerated clean seamless `512×256` equirectangular IBL maps (`env_*.png`) with roughness-filtered `textureLod()` sampling (removing the rear-glass wrap seam and diagonal bands), gated rain beads strictly to live `rain_amt`, and added bus/van trim, pillars, louvers, and taillight bezels.
- **City Grid Architecture & Z-Fighting Fixes:** Built non-overlapping roadbed cross quads and inset sidewalks behind proud corner kerbs, grounded awnings with support poles, upgraded street trees to asymmetric broadleaf canopies, added a distant skyline ring, regenerated `512×512` `facade_v4.png` with multi-pane storefronts and cell-hashed night windows (zero hollow border halos), replaced magenta puddle blotches with slate-indigo/sodium reflections, and shared **6 immutable traffic-light bulb materials** across all streamed tiles (cutting city frame time ~20% on desktop).
- **Coast, Canyon & Leaner APK:** Calibrated charcoal asphalt contrast with dry-vs-wet puddle gating, deepened Sunset Coast ocean optics with distance-filtered waves and a tight golden sun path, sculpted rolling coastal headlands and a curved sandstone canyon arch with 4-tier pines, regenerated `clouds_v4.png` (`512×512`), `palm_shadow.png` (`256×256`), and `parking_pad.png` (`256×256`), raised desktop High preset to `MSAA_4X` (mobile stays `MSAA_DISABLED`), and excluded `docs/`, `brag-output/`, and `releases/` from the Android APK export (~27.3 MiB vs 41.2 MiB in v4.1.1).

## What's New in v4.x (Summary)

- **Streaming 2D City Grid (`72 × 72 m` blocks):** Real 4-way intersections with 90° left/right turns, zebra crosswalks, stop bars, double-yellow medians, dashed lanes, corner red/white kerbs, sculpted multi-tier trees, 4 building archetypes per block corner, cantilevered traffic-light gantries synced per axis, red-light AI traffic, construction barricades, and upright opaque 3D intersection arrows.
- **4-Position `P / R / N / D` Shifter:** `P` locks/completes parking bays, `R` backs into Reverse Bays, `N` free-wheel coasts (essential for **Fuel Saver** & **Broken Brake**), `D` drives forward (`1`/`2`/`3`/`4` keys on desktop).
- **Junction Gameplay & Side Submissions:** Dynamic turn routes, blinker + speed `PERFECT TURN` bonuses, missed-turn dynamic rerouting, red-light violation tracking, and live bonus side goals (blinker, drift, clean lane).
- **14 Missions (`7×2` Grid):** Added **Broken Brake** (foot brake disabled — shift `N` & dodge barricades) and **Drift King** (handbrake corner drifts to `120 m` in Night City).
- **High-Refresh Display Pacing (120 / 144 Hz / Uncapped):** `run/max_fps=0`, `FPS LIMIT` (`AUTO`, `60`, `90`, `120`, `144`, `40`), `VSYNC` toggle, and sub-tick physics interpolation (`Engine.get_physics_interpolation_fraction()`). Measured `144.1 FPS` locked and `159.9 FPS` uncapped on desktop GTX 1650; Pixel 3a XL runs on a hardware `60 Hz` panel.
- **v4 Shaders & Pre-Baked Mipmapped Assets:** Dedicated [game/city_prop.gdshader](game/city_prop.gdshader) (curtain-wall glass, lit night interiors, heading-aware twin headlights, brake bleed, underglow, wet puddles & ripples), equirectangular clearcoat `env_map` reflections on vehicles, mipmapped `asphalt_v4.png` / `facade_v4.png` / `clouds_v4.png` / `parking_pad.png`, deeper cobalt-to-teal Sunset Coast ocean, Colorblind Mode (4 presets), 6-bus audio sliders + `MUTE ALL`, and atomic `.bak` save migration.

## Highlights

- **14 Game Modes (3-Star Progression + Daily Drive):**
  - **Highway** (`Sunset Coast` — 1000 m traffic weave with speed cameras & slipstream)
  - **City Turn** (`Metro City Grid` — 4-way junctions, blinkers, `PERFECT TURN`, and dynamic rerouting)
  - **Lane Drive** (`Metro City Grid` — precision lane mastery through turns)
  - **Parking** (`City Grid` — Pull-In, Reverse w/ `R`, and Curb Parallel bays — shift to `P` to finish)
  - **Fuel Saver** (`Canyon Grid` — coast in `N` to conserve fuel)
  - **Speed Rush** (`Night Expressway` — hold 130+ km/h for 7 seconds with Nitro & speed cameras)
  - **Time Trial** (`Canyon Dusk` — 900 m sprint under 29 s with checkpoints & **personal-best Ghost Rival**)
  - **Heavy Haul** (`Canyon Grid` — wide-turn cargo delivery with live **Cargo HP**)
  - **Hot Pursuit** (`Night City Grid` — outrun the patrol interceptor across sharp junctions)
  - **VIP Escort** (`Metro City Grid` — smooth turns & stops with live **Comfort** meter)
  - **Free Drive** (Open 2D City Grid or Sunset Coast loop with selectable biome & dynamic rain)
  - **2P Duel** (Equal stock Azure GT pass-and-play duel with **P1 Ghost Replay** on run 2)
  - **Broken Brake** (`Metro City Grid` — foot brake disabled; shift `N`, coast, and dodge barricades)
  - **Drift King** (`Night City Grid` — handbrake-drift corners to `120 m`)
- **4 Detailed Biomes + Dynamic Rain:** Sunset Coast, Metro Downtown/City Grid, Night Expressway/Night Grid, Canyon Dusk/Canyon Grid, plus stormy rain sky, wet puddles, raindrop ripples, 3D falling rain, spray tails, and animated cockpit wipers.
- **6 Playable Vehicles (Garage 2.0 Showroom):** `Azure GT`, `Solara RS`, `Kodiak X`, `Titan Haul`, `Spectre PD`, and `Vortex GT-R` with stat bars, 8 metallic paints, 4 rim finishes, 5 underglow colors, 8 license plates, racing stripe toggle, `ENV` switcher (`SUNSET`, `DAY`, `NIGHT`, `RAIN`), 4 upgrade tracks (Lv 0–3), and per-component repairs.
- **12 Badges, Accessibility & 6-Bus Audio:** Touch Wheel / Arrows / Tilt, Manual or Auto gear, Left-Handed swap, HUD Opacity slider, Camera Shake scale, Reduce Flash, Colorblind Mode (`OFF`, `Protanopia`, `Deuteranopia`, `Tritanopia`), FPS Counter, and `Master`/`Music`/`Engine`/`SFX`/`Ambience`/`UI` sliders + `MUTE ALL`.

## Measured Performance

### v4.2.0 Desktop (`NVIDIA GTX 1650`, `1280×720`, GL Compatibility, warmed-up 90-frame capture)

| Scene | v4.1.1 Baseline (median / p95) | v4.2.0 (median / p95) | Change |
| :--- | :---: | :---: | :---: |
| Sunset Coast (`HIGH`, MSAA 4× in v4.2) | `6.88 ms` / `7.91 ms` | `6.50 ms` / `7.26 ms` | **-5.5%** median |
| City Turn (`HIGH`, shared bulb mats) | `10.55 ms` / `11.88 ms` | `8.41 ms` / `8.88 ms` | **-20.3%** median |
| Night Pursuit (`HIGH`) | `10.44 ms` / `11.25 ms` | `9.01 ms` / `10.40 ms` | **-13.7%** median |
| Canyon Dusk (`HIGH`) | `6.91 ms` / `8.69 ms` | `6.66 ms` / `8.47 ms` | **-3.6%** median |
| Garage Rain (`HIGH`) | `8.61 ms` / `9.65 ms` | `7.70 ms` / `8.91 ms` | **-10.6%** median |
| Sunset Coast (`LOW` preset) | `6.93 ms` / `7.69 ms` | `6.54 ms` / `7.75 ms` | **-5.6%** median |

### Historical v4.1.1 Android Baseline (Google Pixel 3a XL, Adreno 615, `LOW 0.72×`)

> Note: v4.2.0 has not yet been re-benchmarked on physical Android hardware.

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
godot --headless -s tests/driving.gd
godot --headless -s tests/city.gd
godot --audio-driver Dummy --resolution 1440x720 -s tests/play.gd -- --test
```

Latest verified test totals: **8/8** shaders compiled • **73/73** highway sim checks • **23/23** city grid checks • **112/112** UI checks (**0 failures**).

### Android ARM64 Export

```sh
mkdir -p build
godot --headless --export-release Android build/Doctrate-Driving.apk
apksigner verify --print-certs build/Doctrate-Driving.apk
adb install -r build/Doctrate-Driving.apk
```

- Package: `org.doctrate.driving` (ARM64, Android 7.0+, OpenGL ES 3, no internet permission).
- Profile storage: `user://driver.cfg` (schema v3, atomic `.tmp`/`.bak` save migration).

## Credits

- Fonts: Barlow & Barlow Condensed (SIL Open Font License — see `assets/*-OFL.txt`).
- Launch brag video music: Sascha Ende, [ende.app](https://ende.app/en) (*Happy Beats / Business Moves Vol. 10*, CC BY 4.0); SFX by [Kenney](https://kenney.nl/) (CC0).
- In-game audio, 3D geometry, shaders, textures, and UI: 100% original procedural assets.
