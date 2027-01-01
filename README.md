# Doctrate Driving — v5.1.0

<p align="center">
  <img src="docs/screenshots/v5/title-sunset.png" alt="Doctrate Driving v5.1.0 Photorealistic Sunset Title" width="760" />
</p>

An original, completely offline Android 3D driving game built with **Godot 4.7.2** (GL Compatibility / OpenGL ES 3), featuring a **v5.0.0 photorealistic PBR graphics rebuild** and **v5.1.0 real recorded supercar audio + universal hardware-tier auto-tuning** on top of the **Dr. Driving 1.73** driving/mission/traffic/economy/save core port. Zero accounts, ads, in-app purchases, or internet permissions.

## Download APK

- **GitHub Release (v5.1.0):** [Releases / v5.1.0](https://github.com/CodeSorcerer-007/Doctrate-In-Driving/releases/tag/v5.1.0)
- **Android ARM64 (v5.1.0, versionCode 16, signed V3, `91.65 MiB` / `96,096,764` bytes):** [releases/Doctrate-Driving-v5.1.0.apk](releases/Doctrate-Driving-v5.1.0.apk)
  - SHA-256: `16b8d76bf8979cb0fab1736034716bf6bd642b41981fe5ad6a6973325e858c32`
- **Third-Party Asset & Audio Credits (CC0 1.0 / CC BY 3.0 / CC-BY 4.0 / MIT):** [notices/THIRD_PARTY_ASSETS.md](notices/THIRD_PARTY_ASSETS.md)
- **Previous GitHub Release (v4.4.0):** [Releases / v4.4.0](https://github.com/CodeSorcerer-007/Doctrate-In-Driving/releases/tag/v4.4.0)

## What's New in v5.1.0

### Real Recorded Supercar Audio (`game/motor.gd`, `assets/v5/audio/` — `1.68 MB`)

- **Replaced all procedural/synthetic engine & car SFX** with **36 real-world CC BY 3.0 / CC0 / Public Domain / MIT recordings** (24 kHz mono, high-pass filtered, loudness normalized):
  - **Multi-RPM ON/OFF Throttle Crossfade Engine Banks:** Porsche 911 GT3 RS flat-6 (`gt3rs`), Lamborghini Temerario Novitec V8 (`ferrari_458`), Lamborghini Aventador SVJ V12 (`super_hero`, low-pitched for trucks/buses), and McLaren 765LT twin-turbo V8 Fi Exhaust (`m4`, SUVs/vans/police).
  - **Real SFX:** Exhaust backfire pops on high-RPM lift-off & shifts (`backfire_1..3.wav`), real gear shifts (`shift_up.wav`, `shift_down.wav`), turbo spool whistle (`turbo_spool.wav`), road tire screech loop (`tire_screech.wav`), real car crash (`crash.wav`), CC0 car horn (`horn.wav`), Public Domain police siren (`police_siren.ogg`), and real rain (`rain_loop.ogg`).
- **Faster Startup:** Removing the 16-second background synthwave generation cut Pixel 3a XL cold launch from `1,298 ms` → **`1,106 ms`**, time-to-title from `9 s` → **`6 s`**, and `TOTAL PSS` from `533 MB` → **`505.7 MB`** (only `+0.45 MB` APK size!).

### Universal Device-Tier Auto-Tuner & Spec Locking (`game/device_tier.gd`)

- Automatically detects **GPU family/model, RAM, CPU cores, and panel refresh rate** on ANY Android, iOS, or Desktop device (Adreno, Mali, Immortalis, Xclipse, Apple A/M, PowerVR, RTX/GTX/RX/Arc/Iris) and adds a runtime frame-time governor for unknown chipsets:
  - **`LOW` (Tier 0 — e.g., Pixel 3a XL Adreno 615, Adreno 610–616/5xx, Mali-G31/G51, PowerVR, or `<4.3 GB` RAM):** Unlocked `LOW (0.58×)` only, `FPS LIMIT` locked to `30 / 40 FPS` (`MEDIUM+` and `60+ FPS` locked with device badge).
  - **`MEDIUM` (Tier 1 — e.g., Adreno 618–630, Mali-G52/G57/G610, `4.3–5.5 GB` RAM):** Unlocks `LOW` & `MEDIUM (0.72×)` and `30 / 40 / 60 FPS`.
  - **`HIGH` (Tier 2 — e.g., Adreno 640–655/710–720, Mali-G76/G77/G78/G710, Apple A12–A14):** Unlocks `LOW..HIGH (0.86× HDR Glow)` and up to `90 / 120 FPS` (gated to panel Hz).
  - **`ULTRA` (Tier 3 — e.g., Adreno 660+/730+/8xx, Immortalis-G715/G720+, Xclipse 920+, Apple A15+/M, Desktop GTX/RTX/RX/Arc):** Unlocks `ULTRA (1.0× HDR, 4-split shadows, 2-tile radius, MSAA 4× on desktop)` and `AUTO / 60 / 90 / 120 / 144 FPS`.

> Requires Android 7.0+ (arm64-v8a) with OpenGL ES 3. No internet permission requested. Export excludes `addons/*`, `raw_assets/*`, `tools/*`, `docs/*`, `tests/*`, `build/*`, `brag-output/*`, and `releases/*` (`0` addon entries, `notices/THIRD_PARTY_ASSETS.md` bundled). Signed with the same local dev keystore (`CN=Godot`, SHA-256 `6f0b686b...f1a4`) for seamless sideload upgrades.

## Screenshots (v5.0.0 — Desktop GTX 1650 `1280×720` & Pixel 3a XL `2160×1080`)

| Title Screen (Ferrari 458 Spider, Golden Sunset HDRI) | Highway Chase (Day, Scanned Asphalt & Oak Shadows) |
| :---: | :---: |
| ![v5 Title Sunset](docs/screenshots/v5/title-sunset.png) | ![v5 Highway Day](docs/screenshots/v5/highway-day.png) |

| Night Rain Hot Pursuit (Puddles & Mullioned Glass) | Garage — BMW M4 Competition (Day Boulevard) |
| :---: | :---: |
| ![v5 Night Rain Pursuit](docs/screenshots/v5/night-rain-pursuit.png) | ![v5 Garage M4](docs/screenshots/v5/garage-m4.png) |

| Garage — Porsche 911 GT3 RS 992 (Night Boulevard) | Live Pixel 3a XL — Highway (`23 FPS` @ `533 MB PSS`) |
| :---: | :---: |
| ![v5 Garage GT3 RS](docs/screenshots/v5/garage-gt3rs.png) | ![Pixel 3a XL Highway](docs/screenshots/v5/pixel3axl-highway.png) |

| Live Pixel 3a XL — Garage `ENV: RAIN` (Ferrari 458) | Highway Chase (Golden Sunset) |
| :---: | :---: |
| ![Pixel 3a XL Garage Rain](docs/screenshots/v5/pixel3axl-garage-rain.png) | ![v5 Highway Sunset](docs/screenshots/v5/highway-sunset.png) |

## What's New in v5.0.0

### Photorealistic PBR Graphics Rebuild

- **13 Real 3D Vehicles (Blender 4.5.10 LTS Pipeline, Grounded, Forward `-Z`):**
  - **4 Hero CC-BY 4.0 Supercars:** Ferrari 458 Spider (`vicent091036`), BMW M4 Competition (`TheRealSRT`), Porsche 911 GT3 RS 992 (`BlackSnow02`), and Khronos `CarConcept` (`super_hero.glb`, Eric Chadwick / Unity Fan) with clearcoat metallic paint, smoked glass, machined alloy rims, rotating/steering `Wheel_FL/FR/RL/RR` pivots, HDR emissive lamps, rear license plate backings, and contact AO decals.
  - **9 CC0 1.0 Street Traffic & Utility Vehicles (`mint.gg`):** `hatch`, `sedan`, `taxi`, `coupe`, `suv`, `police`, `van`, `truck`, and `bus` (calibrated matte rubber/clearcoat materials to eliminate sky glare on tires).
- **Real City Environment & HDRI Lighting:**
  - **5 Poly Haven CC0 HDRIs** (`1024×512`, lazy-loaded 1 active sky in mobile VRAM) driving `AMBIENT_SOURCE_SKY`, `REFLECTION_SOURCE_SKY`, ACES tonemapping, subtle HDR glow (desktop/mid+high), and soft directional PCF shadows.
  - **Scanned CC0 PBR Road Shader (`game/v5_road.gdshader`):** Real `Asphalt033` + `Concrete048` + `puddle_mask.png`, crisp thermoplastic markings, curb/median AO, rain puddle mirror reflections & ripples, cool-slate Canyon Dusk counter-tint, and restrained headlight/brake pools.
  - **6 Modular AAA Buildings (`bldg_*.glb`)** with window-pane-masked night emissive maps and dark mullioned retail podiums (`Mat_ShopGlass`), **branching botanical oak trees** (`tree_urban_a/b.glb`) with photographic leaf-spray alpha cards, curved LED `streetlamp.glb`, and scanned Poly Haven CC0 street props (`prop_barrier`, `prop_hydrant`, `prop_trashcan`, `prop_bench`).
- **Mobile Optimization (`ETC2/ASTC` + Batched Geometry):** Converted all 218 `assets/v5/` textures to hardware **ETC2/ASTC VRAM compression** (`1024` asphalt / `512` props & facades), batched 80 kerbs and 4 medians per tile down to 3 draw calls, removed triplanar mapping, disabled full-screen bloom on mobile `quality 0`, used orthogonal single-split mobile shadows (`1024px`), `2×` mobile aniso, and traffic shadow-decal offload.

### Renderer A/B Benchmark (`Pixel 3a XL`, Android 12, Adreno 615, `2160×1080`)

| Metric | v5.0 GLES 3.2 (Uncompressed) | **v5.0 GLES 3.2 (Shipped)** | v5.0 Vulkan 1.1 (`mobile`) |
| :--- | :---: | :---: | :---: |
| Cold launch (`am start -W`) | `2,209 ms` | **`1,298 ms`** | `771 ms` |
| Time-to-interactive title | `~30 s` | **`9 s`** | `39 s` |
| Live Highway FPS | `11 FPS` (`87.3 ms`) | **`23 FPS` (`43.9 ms`)** | `8 FPS` (`125.2 ms`) |
| Live Cockpit FPS | — | **`22 FPS` (`46.3 ms`)** | — |
| `TOTAL PSS` / `GL mtrack` | `868 MB` / `327 MB` | **`533 MB` / `147 MB`** | `603 MB` / `1 MB` (VK) |
| APK Size | `110.05 MB` | **`91.2 MB`** | `91.2 MB` |
| Logcat errors | `0` | **`0`** | `0` |

> **Honest Trade-Off:** v5.0.0 prioritizes real-world PBR assets, HDRI skies, branching trees, and modular architecture over v4.5.0's simpler procedural geometry (`42 FPS` / `369.6 MB PSS` / `27.4 MB APK` on Adreno 615). On newer mid/high-tier phones (Adreno 650+/7xx, Tensor, Apple/Snapdragon 8) and desktop GPUs, v5.0.0 targets smooth high frame rates at full fidelity.

## Previous Release (v4.5.0)

### Economy, Save Safety & Gameplay Fixes

- **Offline Gold Progression (Deadlock Fixed):** Added `DrEconomy.award_offline_gold()` so players can earn Gold completely offline via **3★ mission clears** (`+2 G` first clear, `+1 G` repeat), **Daily Drive** (`+2 G`), and **non-tie 2P Duel wins** (`+1 G` ranked `finish_multiplayer(..., false)` — also unlocking achievements `#19–#21` `"Duel / MP ..."` and advancing `RATING`). Added a one-time `v4.1.1 → v4.5.0` legacy star migration grant when no `drdriving_save.json` exists yet.
- **Corrupt Save Fallback & Caps:** Fixed `load_profile()` to validate `res["ok"]` before skipping `drdriving_save.json.bak`, and capped `record[7]` (`12000`) and `record[8]` (`10000`) on load in `dr_save.gd`.
- **All Modes & Settings Wired:** Wired `difficulty` (fuel consumption & traffic speed), `traffic_density` (wave counts), `weather_wet` (tire grip), `manual_gear` (1–6 caps/torque + HUD `+/-` buttons), `park_stage` (`Pull-In`, `Reverse in [R]`, `Tight Parallel`, persisted in `driver.cfg`), and live `cargo_hp` drain/fail in `Heavy Haul`.

### Mobile Performance, Startup & UX Polish

- **Fast-Mode Shaders & Hidden-Mirror Skip:** Added `fast_mode` paths to `city_prop.gdshader`, `enamel.gdshader`, and `road.gdshader` (keeping Desktop High visuals untouched), skipped `mirror` `SubViewport` rendering when all cockpit mirrors are closed, culled distant traffic-light bulbs (`155 m` mobile / `290 m` desktop), trimmed mobile foliage segments/curb bollards, and lowered mobile mirror resolution (`416×72` Low).
- **Non-Blocking Boot:** Moved heavy 16-second procedural audio loop synthesis onto a background `Thread` in `motor.gd` and lazy-loaded the Garage showroom (`Coast`) only when opening the Garage.
- **HUD & Visual Fixes:** Added `page_stack` navigation (`MISSIONS → PROFILE → DONE` returns to `MISSIONS`); eliminated top-center HUD overlap with dynamic `top_stack_y` and tucked `FPS COUNTER` beneath `CITY GPS`; hid desktop `[B]/[Z]/[X]/USE Q/E BLINKER` hints on mobile; redesigned `Broken Brake` pedal (`X` / `OUT`), angled cockpit rain wipers, Garage `EXCHANGE` banner + `100%` repair button, dynamic `Free Drive` biome tag, `Settings → Controls` 8-row layout (`MANUAL GEAR`, `HUD OPACITY`), clean floating `turn_arrow` badge (detached sticks removed), and toned down Garage `ENV: RAIN` headlight cone washout.

## Previous Release Highlights (v4.4.0)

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
  - **Highway** (`City Grid` — Dr. Driving straight run)
  - **City Turn** (`City Grid` — 4-way junctions, blinkers, `PERFECT TURN`, and dynamic rerouting)
  - **Lane Drive** (`City Grid` — 12× lane sub-missions)
  - **Parking** (`City Grid` — `Pull-In`, `Reverse in [R]`, and `Parallel` bays — shift to `P` to finish)
  - **Fuel Saver** (`Canyon Grid` — limited fuel; coast in `N` to conserve)
  - **Speed Rush** (`Night Grid` — fast junction sprint)
  - **Time Trial** (`Canyon Grid` — beat 45 s sprint with **personal-best Ghost Rival**)
  - **Heavy Haul** (`Canyon Grid` — heavy truck wide turns with live **Cargo HP**)
  - **Hot Pursuit** (`Night Grid` — shake the patrol interceptor across turns)
  - **VIP Escort** (`City Grid` — smooth turns & comfort meter)
  - **Free Drive** (Endless 2D City Grid with selectable biome & dynamic rain)
  - **2P Duel** (Pass-and-play ghost duel; non-tie Run 2 wins count toward `RATING`, Gold & `#19–#21`)
  - **Broken Brake** (`City Grid` — foot brake disabled; shift `N` & steer)
  - **Drift King** (`Night Grid` — drift > 40 m then finish)
- **4 Biomes + Dynamic Rain:** Sunset Coast, Metro Downtown, Night City, and Canyon Dusk with stormy sky, wet puddles, jittered raindrop ripples, 3D falling rain, and angled cockpit wipers.
- **28 Playable Garage Cars & 24 Achievements:** Full Dr. Driving car roster with stat bars, 6 upgrade tracks, repair damage tracking, Gold → Coin `EXCHANGE` tab, 8 paints, 4 rim finishes, 5 underglow colors, 8 license plates, racing stripe toggle, and `ENV` showroom switcher (`SUNSET`, `DAY`, `NIGHT`, `RAIN`).
- **Accessibility, Display Pacing & 6-Bus Audio:** Touch Wheel / Arrows / Tilt, Manual (`1–6`) or Auto gear, Left-Handed swap, HUD Opacity, Camera Shake scale, Reduce Flash, Colorblind Mode (`OFF`, `Protanopia`, `Deuteranopia`, `Tritanopia`), `FPS LIMIT` (`AUTO`/`60`/`90`/`120`/`144`/`40`), `VSYNC`, FPS Counter, and independent music/SFX mutes + 6-bus sliders.

## Measured Performance

### Android Hardware (`Pixel 3a XL`, Android 12, Adreno 615, `LOW 0.72×`, `2160×1080`)

| Metric / Scene | v4.4.0 (`33.0–34.5 °C`) | v4.5.0 (`37.0–38.3 °C`) | Delta |
| :--- | :---: | :---: | :---: |
| Cached cold launch (`TotalTime`) | `989 ms` | `595 ms` | **`-394 ms` (-40%)** |
| Peak `TOTAL PSS` / `Graphics` | `395.7 MB` / `205.3 MB` | `369.6 MB` / `192.7 MB` | **`-26.1 MB` / `-12.6 MB`** |
| Broken Brake Chase | — | `45 FPS` (`22.2 ms`) | — |
| Night Rain Hot Pursuit Chase | — | `43 FPS` (`23.4 ms`) | — |
| Highway Chase | `36 FPS` (`27.7 ms`) | `42 FPS` (`24.1 ms`) | **`+6 FPS`** |
| Canyon Dusk (Fuel Saver Chase) | — | `41 FPS` (`24.3 ms`) | — |
| Highway Cockpit (mirrors closed) | `31 FPS` (`32.0 ms`) | `38 FPS` (`26.6 ms`) | **`+7 FPS`** |
| Night Pursuit Cockpit | `30 FPS` (`33.8 ms`) | `37–40 FPS` (`25.2–26.7 ms`) | **`+7 to +10 FPS`** |
| Cockpit Rain (mirrors closed) | — | `33 FPS` (`30.1 ms`) | — |
| Runtime Godot logcat errors | `0` | `0` | — |

> Note: v4.5.0 significantly improves frame rate, boot time, and RAM over v4.4.0 (`30–36 → 37–45 FPS`, `369.6 MB PSS`, `595 ms` cold launch), though the expanded `140 × 140 m` Dr. Driving 1.73 tile grid remains heavier on Adreno 615 than historical v4.1.1's `72 × 72 m` grid (`55–60 FPS`).

### Desktop Reference (`NVIDIA GTX 1650`, OpenGL `3.3.0`, GL Compatibility, `1280×720`, `scaling_3d_scale=1.0`, `MSAA 4x`, v4.4.0 baseline)

| Scene | Pre-Realism (`med` / `p95`) | v4.4.0 (`med` / `p95`) | Draws | Primitives | VRAM |
| :--- | :---: | :---: | :---: | :---: | :---: |
| Dry Day City Chase | `6.53 ms` / `7.49 ms` | `7.11 ms` / `10.00 ms` | `374` → `372` | `112,482` → `134,078` | `65.8` → `70.2 MB` |
| Night + Rain City Chase | `7.26 ms` / `8.02 ms` | `7.09 ms` / `9.23 ms` | `448` → `445` | `115,422` → `136,986` | `66.0` → `70.4 MB` |

## Keyboard Controls (Desktop)

- `W/A/S/D` or Arrow Keys: Accelerate, Steer, Brake
- `Space`: Horn (or Play on Title) | `H`: Hazard Lights
- `1/2/3/4`: `P / R / N / D` | `G`: Cycle `P / R / N / D` | `[` / `]`: Manual Gear Down / Up
- `C`: Cycle Camera | `L`: Headlights | `Q` / `E`: Left / Right Turn Signal | `B` / `Z` / `X`: Rear / Left / Right Mirrors
- `M`: Missions | `P` / `Esc`: Pause / Back | `R`: Restart

## Development & Automated Tests

Open `project.godot` in **Godot 4.7.2** standard edition (GL Compatibility renderer), or run from the CLI:

```sh
godot --headless --import
godot --headless -s tests/compile_shaders.gd
godot --headless -s tests/dr_core.gd
godot --headless -s tests/driving.gd
godot --headless -s tests/city.gd
godot --headless -s tests/audit_fixes.gd
godot --audio-driver Dummy --resolution 1280x720 -s tests/play.gd -- --test
```

Latest verified test totals (v4.5.0): **8/8** shaders compiled • **2,690/2,690** `dr_core` checks • **77/77** driving sim checks • **26/26** city grid checks • **14/14** audit-fix checks • **109/109** interface checks (**0 failures**; `play.gd` reports a pre-existing non-fatal `WARNING: 41 ObjectDB instances were leaked at exit`).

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
