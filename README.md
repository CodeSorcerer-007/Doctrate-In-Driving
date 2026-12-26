# Doctrate Driving

An original offline Android driving game built in Godot 4.7.2. This first playable build puts a fictional Azure coupe and a delivery truck on a sunset coastal boulevard. It uses arcade handling, a live rear view and short missions. No accounts, ads, purchases or internet permission.

## First drive

Install the ARM64 debug APK on a test device and hold it in landscape. The game opens on Coastal Run. The clock starts when you press the lime accelerator. The grey pedal brakes. Drag around the wheel to steer and release to straighten. Stop before tapping the D/R selector to change direction.

- Tap the flag at the top left for missions. Use **2P / Pass & Play** to compete on one device. Each driver gets the same 800 m route and stock car. The fastest time wins.
- Tap the camera to switch between chase and cockpit. The three cockpit mirrors share one panoramic rear camera.
- Pause to restart, change graphics quality or visit the garage. Solo finishes award credits. Paint is free. Service costs 50 credits and an engine upgrade costs 200. Condition affects top speed. Paint, condition, upgrades, credits, graphics quality and personal bests are stored locally in `user://driver.cfg`.
- For parking, steer into the green bay on the right. Use the overhead guide for the final metres. Straighten and stop with the vehicle centred. If you overshoot, brake, shift to R and back up.
- For Economy, cruise at moderate speed and lift off the accelerator to coast. For Lane Drive, make small corrections through bends. In Hot Pursuit, watch the gap to the patrol car.

| Mission | Objective |
| --- | --- |
| Coastal Run | Complete 900 m in traffic |
| Lane Drive | Stay in the centre lane for 500 m |
| Parking | Stop inside the bay at 135 m |
| Economy | Cover 700 m within the fuel budget |
| Speed Rush | Hold at least 120 km/h for eight consecutive seconds within 1 km |
| Time Trial | Finish 800 m within 32 seconds |
| Heavy Haul | Drive the truck for 600 m without a collision |
| Hot Pursuit | Reach 950 m before the patrol closes the gap |
| Free Drive | Cruise indefinitely on the repeating 1.28 km route |

## Development

Use Godot 4.7.2 standard edition. Open `project.godot` and press F5, or run from the project root.

```sh
godot --headless --import
godot
```

Use WASD or arrow keys, Space for braking, G to shift, C for camera, M for missions, P or Escape for pause and R to restart. A mouse can operate one touch control at a time.

```sh
godot --headless -s tests/driving.gd
godot --audio-driver Dummy --resolution 1440x720 -s tests/play.gd -- --test
```

The first suite replays steering and pedal inputs at 60 Hz, including wins and failures. The second needs a graphical display and sends synthetic touch events through the viewport. The `--test` argument isolates the real profile. On a supported Linux display, add `--rendering-driver opengl3_es` to exercise the GLES path.

### Android build

Install matching Godot export templates, a JDK, Android SDK platform tools and build tools 36.0.0. Set Java SDK Path and Android SDK Path under Editor Settings → Export → Android. The included preset uses Godot's APK template and debug signing. No custom Gradle build is needed.

```sh
mkdir -p build
godot --headless --import
godot --headless --export-debug Android build/Doctrate-Driving.apk
apksigner verify --verbose build/Doctrate-Driving.apk
adb install -r build/Doctrate-Driving.apk
```

The last command requires a connected, authorized Android phone. The package is `org.doctrate.driving` for ARM64, Android 7.0+ with OpenGL ES 3 support. A debug build is for testing. Use your own release key before distribution.

## Pixel 3a XL test plan

Low is the Android default. It targets 30 fps at 60% 3D resolution with full-resolution controls and a reduced mirror refresh rate. Medium targets 45 fps at 78% resolution. High targets 60 fps at native resolution with 2× MSAA. These are configured caps. Frame pacing, battery use and thermal performance still need device measurements.

1. Start in airplane mode. Accelerate and steer simultaneously, brake, shift, switch cameras and test Android Back and background/resume.
2. Drive through dense traffic for ten minutes on Low. Measure sustained frame time, heat and touch latency. Check 33.3 ms frame pacing before increasing resolution.
3. Complete a route, buy an upgrade, restart and confirm saved progress. Check that both local competitors start with identical vehicles.
4. Try parking from both cameras and verify mirror readability at device size.

## Scope and next milestones

This build uses procedural meshes, stylized shaders, simplified collisions and a single route. Damage is a condition value. Truck handling and police pursuit use arcade rules. Multiplayer is same-device turn-taking. Keep solo play completely offline.

1. Tune steering, traffic and graphics using phone measurements. Add remappable pedal and wheel placement.
2. Add intersection and parking layouts, richer vehicle interiors, material detail, improved lighting and visible body damage within the measured frame budget.
3. Expand vehicle maintenance and the garage. Explore optional local Wi-Fi races if simultaneous multiplayer is desired.

The Barlow fonts are bundled under the SIL Open Font License in `assets/`. Godot and third-party engine notices are in `notices/`.
