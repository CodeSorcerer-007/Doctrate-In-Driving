# Doctrate Driving — v2.0

<p align="center">
  <img src="docs/media/brag.gif" alt="Doctrate Driving v2.0 Launch Brag" width="760" />
</p>

An original, completely offline Android 3D driving game built with **Godot 4.7.2** (GL Compatibility / OpenGL ES 3.2), tuned and verified on a **Google Pixel 3a XL** (Qualcomm Adreno 615). Zero accounts, ads, in-app purchases, or internet permissions.

## Download APK

- **Android ARM64 (v2.0.0, versionCode 3, signed v2+v3, ~27.4 MB):** [releases/Doctrate-Driving-v2.0.0.apk](releases/Doctrate-Driving-v2.0.0.apk)
- **Full launch video (with audio, 1280×640 30 fps):** [brag-output/brag.mp4](brag-output/brag.mp4)

> Requires Android 7.0+ (arm64-v8a) with OpenGL ES 3. No internet permission requested.

## Screenshots (Google Pixel 3a XL)

| Title & Open Sunset Boulevard | Garage 2.0 (`ENV: RAIN` + 6 Cars) |
| :---: | :---: |
| ![Title Screen](docs/screenshots/title.png) | ![Garage Rain Showroom](docs/screenshots/garage-rain.png) |

| Cockpit 2.0 + Live Top-Right GPS | Night Expressway Hot Pursuit |
| :---: | :---: |
| ![Cockpit GPS View](docs/screenshots/cockpit-gps.png) | ![Night Hot Pursuit](docs/screenshots/night-pursuit.png) |

| Canyon Dusk Heavy Haul (`Titan Freight`) | Metro Downtown Parking Approach |
| :---: | :---: |
| ![Canyon Truck Heavy Haul](docs/screenshots/canyon-truck.png) | ![Downtown Parking Bay](docs/screenshots/parking-downtown.png) |

| 12-Mode Missions Grid | Unlockable Badges (12 Total) |
| :---: | :---: |
| ![Missions Grid](docs/screenshots/missions.png) | ![Badges Modal](docs/screenshots/badges.png) |

![Tabbed Settings](docs/screenshots/settings.png)

## Highlights

- **12 Game Modes (3-Star Progression + Daily Drive):**
  - **Coastal Run** (`Sunset Coast` — 1000 m traffic overtake run with speed cameras & slipstream)
  - **Downtown** (`Metro Downtown` — 900 m with 4-way intersections, glowing traffic lights, and cross-traffic)
  - **Lane Drive** (`Sunset Coast` — 600 m precision centre-lane mastery through sweeping bends)
  - **Parking** (`Metro Downtown` — 3 selectable bays: Pull-In, Reverse, and Curb Parallel with top-down alignment radar, tumble-able bay cones, and proximity beeper)
  - **Economy** (`Canyon Dusk` — 850 m fuel-efficiency challenge)
  - **Speed Rush** (`Night Expressway` — 1150 m, hold 130+ km/h for 7 seconds with Nitro & speed cameras)
  - **Time Trial** (`Canyon Dusk` — 900 m sprint under 29 s with checkpoints & **personal-best Ghost Rival**)
  - **Heavy Haul** (`Canyon Dusk` — 700 m delivering cargo in the Titan Haul truck with live **Cargo HP**)
  - **Hot Pursuit** (`Night Expressway` — 1050 m escape from a visible patrol interceptor, roadblock cones, flashing lightbars, and siren)
  - **Taxi Fare** (`Metro Downtown` — 780 m VIP passenger ride with live **Comfort** meter)
  - **Free Drive** (Endless seamless 1.28 km loop with selectable biome & dynamic rain)
  - **2P / Pass & Play** (Equal stock Azure GT turn-taking duel on one device with **P1 Ghost Replay** on run 2)
- **4 Detailed Biomes + Dynamic Rain:**
  - **Sunset Coast:** Golden sandy beach, beach umbrellas, bobbing sailboats, palms, ocean water shader, boardwalk.
  - **Metro Downtown:** Closer intersections (`95 m` first light), glowing signal halos, live cross-traffic, bus stop shelters, curtain-wall skyscrapers.
  - **Night Expressway:** Stars, moon, wet neon reflections, aviation tower spires, dynamic headlight cones & underglow pools.
  - **Canyon Dusk:** Sculpted tapered rock mesas, sandstone highway arch, twilight clouds, evergreens.
  - **Dynamic Rain Weather:** Overcast stormy sky, wet road puddles with raindrop ripples, 3D falling rain streaks, tire water spray rooster-tails, and animated cockpit windshield wipers + droplets.
- **6 Playable Vehicles (Live 3D Garage Showroom w/ Environment Switcher):**
  - `Azure GT` (Sport Coupe — Starter)
  - `Solara RS` (Agile Compact — 250 CR)
  - `Kodiak X` (Luxury SUV — 450 CR)
  - `Titan Haul` (Cab-Over Cargo Truck — 550 CR / free in Heavy Haul)
  - `Spectre PD` (Patrol Interceptor — 680 CR, working push-bar & flashing lightbar)
  - `Vortex GT-R` (Hyper Coupe — 850 CR)
- **Garage 2.0 Customization, Tuning & Maintenance:**
  - Drag to orbit the live 3D car showroom + **ENV switcher** (`SUNSET`, `DAY`, `NIGHT`, `RAIN`).
  - Stat comparison bars (`SPD`, `ACC`, `GRP`, `ARM`), 8 metallic flake clearcoat paints, 4 rim finishes, **5 neon underglow colors**, **8 custom license plates**, and racing stripe toggle.
  - 4 upgrade tracks (Engine, Brakes, Tires/Grip, Nitro/Eco — Levels 0–3).
  - Multi-component damage (`Body`, `Engine`, `Tires`) with scuffing, hood smoke below 55%, and individual or discounted Full Service repairs.
- **12 Unlockable Badges & Daily Challenge:** Track achievements in the dedicated Badges screen; beat the offline daily featured mission for a `+120 CR` bonus.
- **Cameras, Controls, Accessibility & 6-Bus Procedural Audio:**
  - **3 Cameras:** Chase (spring follow + trauma-squared shake + hit-stop micro-freeze + FOV speed boost), **Cockpit 2.0** (analog/digital cluster, stalks, vents, **sweeping rain wipers & droplets**, side/rear mirrors), and Hood camera.
  - **Live GPS Minimap** placed top-right across all camera views showing road curvature, traffic dots, intersection light color, speed cameras, ghost rival, patrol dot, parking bay, and finish line.
  - **Controls:** Touch Wheel, Arrows, or Tilt (with calibration), **Auto or Manual Paddle Gearbox (`+`/`−`)**, **Left-Handed Layout Swap**, adjustable **HUD Opacity**, **Shake Strength**, **Reduce Flash**, **FPS Counter**, Turn Signals, Horn, Handbrake, Nitro, and First-Run Micro-Hints.
  - **6-Bus Audio (`Master`, `Music`, `Engine`, `SFX`, `Ambience`, `UI`):** Perceptual squared volume sliders, original 120 BPM coastal synthwave cruise loop with ducking, engine loop, rain loop, shoulder rumble strip audio, tire screech, wind, patrol siren, speed-cam shutter, cone bump, turbo blowoff, horn, chimes, and badge fanfare.

## Keyboard Controls (Desktop)

- `W/A/S/D` or Arrow Keys: Accelerate, Steer, Brake
- `Space`: Brake | `H`: Handbrake | `Shift`: Nitro
- `G`: Shift D/R (stopped) | `[` / `]`: Manual Gear Down / Up
- `C`: Cycle Camera | `L`: Headlights | `Q` / `E`: Left / Right Turn Signal | `B`: Horn
- `M`: Missions | `P` / `Esc`: Pause / Back | `R`: Restart

## Development & Automated Tests

Open `project.godot` in **Godot 4.7.2** standard edition (GL Compatibility renderer), or run from the CLI:

```sh
godot --headless --import
godot --headless -s tests/compile_shaders.gd
godot --headless -s tests/driving.gd
godot --audio-driver Dummy --resolution 1440x720 -s tests/play.gd -- --test
```

### Android ARM64 Export

```sh
mkdir -p build
godot --headless --export-debug Android build/Doctrate-Driving.apk
apksigner verify --verbose build/Doctrate-Driving.apk
adb install -r build/Doctrate-Driving.apk
```

- Package: `org.doctrate.driving` (ARM64, Android 7.0+, OpenGL ES 3, no internet permission).
- Profile storage: `user://driver.cfg` (version 3, atomic temp-file save).

## Credits

- Fonts: Barlow & Barlow Condensed (SIL Open Font License — see `assets/*-OFL.txt`).
- Launch brag video music: Sascha Ende, [ende.app](https://ende.app/en) (*Happy Beats / Business Moves Vol. 10*, CC BY 4.0); SFX by [Kenney](https://kenney.nl/) (CC0).
- In-game audio, 3D geometry, shaders, and UI: 100% original procedural assets.
