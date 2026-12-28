# Doctrate Driving — v4.3.1

<p align="center">
  <img src="docs/media/brag.gif" alt="Doctrate Driving v4.1 Launch Brag" width="760" />
</p>

An original, completely offline Android 3D driving game built with **Godot 4.7.2** (GL Compatibility / OpenGL ES 3), tuned and verified on a **Google Pixel 3a XL** (Qualcomm Adreno 615). Zero accounts, ads, in-app purchases, or internet permissions.

## Download APK

- **GitHub Release (v4.3.1):** [Releases / v4.3.1](https://github.com/CodeSorcerer-007/Doctrate-In-Driving/releases/tag/v4.3.1)
- **Android ARM64 (v4.3.1, versionCode 12, signed v2+v3, ~27.3 MiB / 28.7 MB):** [releases/Doctrate-Driving-v4.3.1.apk](releases/Doctrate-Driving-v4.3.1.apk)
- **Full launch video (with audio, 1280×640 30 fps):** [brag-output/brag.mp4](brag-output/brag.mp4)

> Requires Android 7.0+ (arm64-v8a) with OpenGL ES 3. No internet permission requested. Sideload APK is signed with the same local dev keystore (`CN=Godot`) as v4.2.0 and v4.3.0 for seamless upgrades; supply your own production keystore via `GODOT_ANDROID_KEYSTORE_RELEASE_*` env vars before Play Store submission.

## Screenshots (v4.3.0–v4.3.1 Desktop GTX 1650 `1280×720`, UI modals from v4.1.1)

| Title & Sunset Coast (Mounted Wing, Tapered Fin & Horizon) | Garage 2.0 (`ENV: RAIN` + Grounded Sill Glow) |
| :---: | :---: |
| ![Title Screen](docs/screenshots/title.png) | ![Garage Rain Showroom](docs/screenshots/garage-rain.png) |

| 4-Way City Turn (Neutral Facades, Lush Canopies, Visors) | Broken Brake (Grounded Barricade & Shift `N`) |
| :---: | :---: |
| ![City Turn](docs/screenshots/city-turn.png) | ![Broken Brake City Mode](docs/screenshots/broken-brake.png) |

| Night City Hot Pursuit (Clean Wet Asphalt, Flush Fascia Signs) | Night City Drift King (Jittered Puddle Ripples & Tread Skids) |
| :---: | :---: |
| ![Night City Hot Pursuit](docs/screenshots/night-pursuit.png) | ![Night City Drift King](docs/screenshots/drift-king.png) |

| Parking Bay Approach (Crisp Painted Stall + `P` Lock) | Canyon Dusk Time Trial (Seamless Arch, Bus/Van Detail) |
| :---: | :---: |
| ![City Parking Approach](docs/screenshots/parking-city.png) | ![Canyon Dusk](docs/screenshots/canyon-dusk.png) |

| Sunset Rain Braking (Storm-Occluded Sun & Brake Bloom) | Cockpit Rain View (Angled Wipers & Stalked Mirrors) |
| :---: | :---: |
| ![Sunset Rain Braking](docs/screenshots/sunset-rain-brake.png) | ![Cockpit Rain View](docs/screenshots/cockpit-rain.png) |

| 14-Mode Missions Grid (`7×2`) | Sunset Coast Highway (Warped Pacific Ocean & Glass Towers) |
| :---: | :---: |
| ![Missions Grid](docs/screenshots/missions.png) | ![Sunset Coast Highway](docs/screenshots/sunset-highway.png) |

| Unlockable Badges (12 Total) | Tabbed Settings (`FPS LIMIT`, `VSYNC`, `COLORBLIND`) |
| :---: | :---: |
| ![Badges Modal](docs/screenshots/badges.png) | ![Tabbed Settings](docs/screenshots/settings.png) |

## What's New in v4.3.1 (Core Logic & Gameplay Fix Pass)

- **City Grid Simulation & AI (`city_sim.gd`, `city_world.gd`):**
  - Added a `0.92s` hit cooldown to `_on_hit()` (fixes 60 Hz collision spam), fixed dead-center barricade separation (`signf(0) == 0`), spawned barricades perpendicular to the actual approach arm (clear of spawn by ≥ 22 m), and rotated barricade meshes to match `b.axis`.
  - Replaced diagonal pursuit AI (which cut through corner blocks) with street-grid corridor navigation and corner-block containment.
  - Added city traffic car-following, earlier red-light braking, barricade and player-ahead stopping, overlap-free recycling outside intersections, dimension-accurate collisions with normal push-apart, and gated near-misses.
  - Added real failure states for **VIP Escort** (`comfort <= 0`) and **Heavy Haul** (`cargo_hp <= 0`), enforced **Lane Drive** right-lane compliance (`wrong_way` detection + `off_lane_timer >= 2.2s`), cancelled `turn_in_progress` when reversing back out onto the entry arm, stopped wrong turns from counting toward `completed_turns`, expanded red-light checks to all intersections (including **Free Drive**), and allowed blinker activation inside the junction window.
  - Made **Broken Brake** feature runaway cruise in `D` (shifting to `N` is genuinely needed to slow) with reduced emergency handbrake, added idle fuel burn in `D` (saving fuel in `N`), moved Parking Stage 0/1 bays clear of the crosswalk and stop bar (`z = 20.0 / 22.0`), added Stage 2 right-turn gantry guidance, replaced the always-true `park_hold >= 0.0` 3-star bug with distance/time/violation grading, and added city `honk()`, `park_beep`, `shift_up/down()`, `manual_gear` caps, and smooth `rpm()`.
- **Highway Simulation & FX (`drive.gd`, `fx.gd`):**
  - Substituted a reachable coupe when launching **Speed Rush** with `Titan Haul`, prevented wrapped traffic overlaps, stopped AI traffic from swerving blindly into the player, added braking for a stopped player ahead, and collided perpendicular cross-traffic even when stopped in the crosswalk.
  - Fixed the `fx.gd` yaw sign (`(sin, -cos)`) so tire smoke, skidmarks, and nitro match `player.rotation.y = -yaw` during turns, and split `skid_timer` from `spray_timer`.
- **Dual-Sim Sync, Badges, HUD & Audio (`main.gd`, `hud.gd`, `motor.gd`):**
  - Added `sync_career_to_city()` so garage repairs, upgrades, vehicle swaps, weather, difficulty, traffic density, `manual_gear`, and profile resets persist immediately when resuming city missions (fixes repaired HP reverting to damaged values).
  - Cleared stale highway run fields when entering city modes, fixed **Broken Brake** (`slot 12`) and **Drift King** (`slot 13`) badge unlocking and `daily_mode()` eligibility (`SOLO_SLOTS`), interpolated city `patrol` with beacon updates, and handled city `horn`/`park_beep` audio cues.
  - Scoped driving hotkeys to active driving (`page == ""`), moved `KEY_1..4` to edge-triggered `_input()`, routed city horn and manual shifts to `city_sim`, moved manual `+`/`−` gear paddles above `PRND` with zero overlap, tightened wheel touch radius (`156 → 128`), updated `speed_panel()` and cockpit `dash()` for `P/R/N/D` and city telemetry, updated `Free Drive` card tags dynamically, skipped non-mission slots `10/11` in `next_mode`, fixed the **2P Duel** `< 0.05s` tie-breaker, and triggered turn-signal relay `sfx_tick` once per rising blink edge.

## What's New in v4.3.0 (Game Realism Director Pass)

- **Grounded Night & Rain Lighting (`road.gdshader`, `city_prop.gdshader`, `beam.gdshader`):** Eliminated neon-red brake-light carpets while cruising (crimson wash now blooms cleanly only when braking), gated dipped headlight ground cones and softened volumetric beam planes to prevent dusk/daytime white wedges, darkened rain-slick asphalt instead of milky puddles, replaced square-grid O-ring ripples with two staggered jittered soft ripple layers faded by distance, and tightened underglow strictly along side sills.
- **Re-Baked Seamless Textures (`assets/*.png`):** Regenerated neutral precast-concrete `facade_v4.png` (`512×512`, zero pastel patchwork), seamless `512×256` equirectangular `env_*.png` maps with smooth horizons and lower-hemisphere ground bounce (no staircase silhouettes or black lower doors), pinnate `palm_shadow.png` (`256×256` with mipmaps enabled), sharper `parking_pad.png`, and added ribbed `skid_mark.png` (`128×128`) replacing solid black rectangle skid marks in `fx.gd`.
- **Vehicles, Sky & Water (`vehicle.gd`, `enamel.gdshader`, `water.gdshader`, `horizon.gdshader`):** Mounted coupe rear spoiler on twin uprights with endplates and a third LED brake strip, tapered the aero shark-fin antenna, slimmed door handles and side mirror stalks, removed noisy rain speckle dots from glass/paint, upgraded traffic **bus** and **van** with multi-lamp taillight clusters/louvers/mudflaps/roof AC fairings, replaced zebra-stripe sine waves with domain-warped multi-directional Pacific swells, and occluded the solar/lunar disc behind heavy storm rainclouds.
- **City, Coast, Canyon & Cockpit (`city_world.gd`, `coast.gd`, `hud.gd`):** Mounted night storefront neon signs inside flush dark fascia frames, added black traffic-light backplates for axis legibility, grounded construction barricades on rubber feet with contact AO, rounded corner street tree canopies, slimmed coastal glass-tower floor slabs, sculpted tapered sailboats and gently curved 3-segment palm trunks, smoothed the Canyon sandstone arch to 12 uniform-stone segments so rock strata flows seamlessly, lowered Sunset Coast horizon headlands, refined cockpit wipers and stalked wing-mirror housings, cleared `HOLD GAS` overlap with `NITRO`, and replaced tiny blinker glyph prompts with `LEFT BLINKER` / `RIGHT BLINKER`.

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

### v4.3.0 Desktop (`NVIDIA GTX 1650`, `1280×720`, GL Compatibility, same warmed-up 90-frame harness)

| Scene | v4.2.0 Baseline (median / p95) | v4.3.0 (median / p95) | Change |
| :--- | :---: | :---: | :---: |
| Title Screen (`HIGH`) | `3.81 ms` / `4.75 ms` | `3.52 ms` / `4.12 ms` | **-7.6%** median |
| Sunset Coast (`HIGH`, MSAA 4×) | `6.83 ms` / `7.67 ms` | `6.35 ms` / `7.05 ms` | **-7.0%** median |
| Sunset Coast (`LOW` preset) | `6.26 ms` / `7.37 ms` | `6.08 ms` / `6.91 ms` | **-2.9%** median |
| City Turn (`HIGH`) | `7.91 ms` / `9.02 ms` | `8.02 ms` / `8.56 ms` | +1.4% median |
| Night Pursuit (`HIGH`) | `7.91 ms` / `8.87 ms` | `7.82 ms` / `8.78 ms` | **-1.1%** median |
| Drift King (`HIGH`, Rain) | `8.26 ms` / `10.35 ms` | `7.97 ms` / `8.80 ms` | **-3.5%** median |
| Broken Brake (`HIGH`) | `7.80 ms` / `8.72 ms` | `8.31 ms` / `9.99 ms` | +6.5% median |
| Parking City (`HIGH`) | `7.51 ms` / `8.37 ms` | `7.30 ms` / `8.01 ms` | **-2.8%** median |
| Canyon Dusk (`HIGH`) | `6.16 ms` / `6.90 ms` | `6.19 ms` / `6.98 ms` | +0.5% median |
| Garage Rain (`HIGH`) | `7.38 ms` / `8.24 ms` | `7.22 ms` / `7.86 ms` | **-2.2%** median |
| Sunset Rain Brake (`HIGH`) | `6.77 ms` / `7.77 ms` | `6.47 ms` / `7.25 ms` | **-4.4%** median |
| Cockpit Rain (`HIGH`) | `7.99 ms` / `13.78 ms` | `7.90 ms` / `8.46 ms` | **-1.1%** median |

### Historical v4.1.1 Android Baseline (Google Pixel 3a XL, Adreno 615, `LOW 0.72×`)

> Note: v4.2.0 and v4.3.0 have not yet been re-benchmarked on physical Android hardware (no device attached during v4.3.0 verification).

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

Latest verified test totals (v4.3.1): **8/8** shaders compiled • **77/77** highway sim checks • **41/41** city grid checks • **127/127** UI checks (**0 failures**).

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
