# Third-Party Asset Credits & Licenses (v5.0 Photoreal Pipeline)

All third-party assets bundled into **Doctrate Driving v5.0** are legally licensed under **CC0 1.0 (Public Domain)** or **CC-BY 4.0** (zero copyrighted game rips, zero unverified assets).

## 3D Vehicles (`assets/v5/cars/`)
- **Khronos `CarConcept.glb` (`super_hero.glb`)** — **CC-BY 4.0**
  - Original public domain (CC0) model by **Unity Fan**; cleaned, optimized, and textured by **Eric Chadwick** (© 2024 Darmstadt Graphics Group GmbH).
  - Source: https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CarConcept
  - Modifications: decimated body/interior for mobile, kept smooth wheel geometry, split FL/FR/RL/RR wheel pivots, resized textures to 512 px.
- **Ferrari 458 Spider (`ferrari_458.glb`)** — **CC-BY 4.0**
  - Author: **vicent091036** (via `mrdoob/three.js` official examples `models/gltf/ferrari.glb`).
  - Modifications: decompressed Draco, decimated to ~25k tris keeping wheel silhouettes smooth, split FL/FR/RL/RR wheel pivots, normalized scale/orientation, semantic material naming for live PBR clearcoat/emission.
- **Porsche 911 GT3 RS (992) (`gt3rs.glb`)** — **CC-BY 4.0**
  - Author: **Black Snow** (https://sketchfab.com/BlackSnow02), obtained via `nightforgeio/veloce` (CC-BY 4.0).
  - Modifications: decompressed Draco, decimated to ~25k tris, resized textures to 512 px, normalized scale/orientation.
- **BMW M4 Competition M Package (`m4.glb`)** — **CC-BY 4.0**
  - Author: **SRT Performance** (https://sketchfab.com/TheRealSRT — https://sketchfab.com/3d-models/bmw-m4-competition-m-package-5c0a2dafb1ad408d9fc9eeef9aee531b), obtained via `nightforgeio/veloce` (CC-BY 4.0).
  - Modifications: decompressed Draco, decimated to ~25k tris, resized textures to 512 px, normalized scale/orientation.
- **Street Traffic & Utility Vehicles (`hatch.glb`, `sedan.glb`, `taxi.glb`, `coupe.glb`, `suv.glb`, `police.glb`, `van.glb`, `truck.glb`, `bus.glb`)** — **CC0 1.0 Universal (Public Domain)**
  - Source: **Mint Free 3D Models** (https://mint.gg/free-3d-models): `blue-hatchback-car`, `silver-sedan-car`, `yellow-taxi-cab`, `red-sports-car`, `black-suv`, `black-and-white-police-car`, `white-delivery-van`, `white-box-truck`, `city-transit-bus`.
  - License: CC0 1.0 Universal — commercial use permitted, no attribution required (credited voluntarily).
  - Modifications: scaled to real-world meters, grounded at y=0, decimated to ~6.5–7.5k tris, textures resized to 512 px JPEG.

## 3D City Kit & Street Props (`assets/v5/city/`)
- **Scanned Street Props (`prop_barrier.glb`, `prop_hydrant.glb`, `prop_trashcan.glb`, `prop_bench.glb`)** — **CC0 1.0 Universal**
  - Source: **Poly Haven** (https://polyhaven.com/models): `concrete_road_barrier`, `fire_hydrant`, `metal_trash_can`, `modular_street_seating`.
  - Modifications: decimated to ~650–1,080 tris, textures resized to 512 px.
- **Modular Buildings, Curved LED Streetlamp & Urban Trees (`bldg_*.glb`, `streetlamp.glb`, `tree_urban_a/b.glb`)**
  - Original Blender 4.5.10 LTS geometry authored for Doctrate Driving, textured with ambientCG & Poly Haven CC0 maps.

## PBR Texture Sets (`assets/v5/pbr/` & `assets/v5/foliage/`)
- **ambientCG** — **CC0 1.0 Universal** (https://ambientcg.com/): `Asphalt033`, `Asphalt031`, `Concrete048`, `Concrete047A`, `PavingStones152`, `TactilePaving003`, `Facade021A`–`Facade025A`, `Bricks097`, `Bricks105`, `Bark012`, `Rock058`, `Metal063`, `Fabric004`.
- **Poly Haven Foliage Leaves** — **CC0 1.0 Universal** (https://polyhaven.com/models/island_tree_01): `island_tree_01_leaves_diff_1k.jpg` composited into `broadleaf_branch.png`.

## HDRI Skies (`assets/v5/hdri/`)
- **Poly Haven HDRIs** — **CC0 1.0 Universal** (https://polyhaven.com/hdris): `evening_road_01_puresky`, `kloofendal_48d_partly_cloudy_puresky`, `belfast_sunset_puresky`, `blaubeuren_night`, `farmland_overcast`.

## Real Recorded Car Audio & Sound Effects (`assets/v5/audio/`)
- **Engine & Exhaust Multi-RPM Sample Banks (`engines/gt3rs/`, `engines/temerario/`, `engines/svj/`, `engines/765lt/`)** — **CC BY 3.0**
  - Curated & loop-flattened from Wikimedia Commons recordings via **`justinagaudelli-eng/supercar-engine-sound`** (MIT tooling, CC BY 3.0 audio).
  - **Porsche 911 GT3 RS (`gt3rs`):** Supercars67 (`1t2wz1iLHJ4`), NEW CARS 2015 Official (`hpwTF8TXcaA`), Automotion Media (`otznJ2rBoks`) — Wikimedia Commons, CC BY 3.0.
  - **Lamborghini Temerario Novitec Exhaust (`temerario`):** NOVITEC (`iSInroGsLfU`) — Wikimedia Commons, CC BY 3.0.
  - **Lamborghini Aventador SVJ V12 (`svj`):** Super Cars for you (`oMKxhIcSmZs`), Erwin Lindsen (`qll6WBfaXvM`), ePic eXhaust (`zqv9zLtHsUM`) — Wikimedia Commons, CC BY 3.0.
  - **McLaren 765LT / 600LT / 720S Exhaust (`765lt`):** Hungarian Supercar Spotters (`5oSRv66QFW0`), FiExhaust (`RXj9PUkF0gk`), Supercars67 (`XfgP-gX7KNg`) — Wikimedia Commons, CC BY 3.0.
  - Modifications: resampled to 24 kHz mono 16-bit PCM WAV, high-pass filtered (35 Hz), loudness normalized (-16 LUFS).
- **Exhaust Backfires, Gear Shifts, Road Skid & Turbo Whistle (`backfire_1..3.wav`, `shift_up.wav`, `shift_down.wav`, `tire_screech.wav`, `turbo_spool.wav`)** — **MIT License**
  - Source: **`LeonManiora/bungee-engine-audio`** (https://github.com/LeonManiora/bungee-engine-audio).
- **Car Crash Impact (`crash.wav`)** — **MIT License**
  - Source: **`kakoiihito/Shift`** (`addons/shift/car/demos/e30/sounds/crash.wav`, https://github.com/kakoiihito/Shift).
- **Car Horn (`horn.wav`)** — **CC0 1.0 Universal**
  - Author: **15HPanska_Ruttner_Jan**, Wikimedia Commons `File:Car Horn.wav`.
- **Police Siren (`police_siren.ogg`) & Rain Bed (`rain_loop.ogg`)** — **Public Domain**
  - Wikimedia Commons: `File:American police siren i.ogg`, `File:Rain (1).ogg` (trimmed/faded/resampled to 24 kHz mono Ogg Vorbis).
