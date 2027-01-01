import json
import os
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path("e:/Doctrate-In-Driving/raw_assets")
PBR_DIR = ROOT / "pbr"
HDRI_DIR = ROOT / "hdri"
MODELS_DIR = ROOT / "models"
CARS_DIR = ROOT / "cars"

for d in (PBR_DIR, HDRI_DIR, MODELS_DIR, CARS_DIR):
    d.mkdir(parents=True, exist_ok=True)

HEADERS = {"User-Agent": "DoctrateDrivingBuild/5.0"}

def fetch(url: str, dest: Path) -> bool:
    if dest.exists() and dest.stat().st_size > 1024:
        print(f"  [skip] {dest.name} ({dest.stat().st_size:,} B)")
        return True
    print(f"  [get]  {url} -> {dest.name}")
    req = urllib.request.Request(url, headers=HEADERS)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
        dest.write_bytes(data)
        print(f"         saved {len(data):,} B")
        return True
    except Exception as e:
        print(f"  [ERR]  {url}: {e}")
        return False

def download_ambientcg(asset_id: str, res: str = "1K-JPG"):
    out_dir = PBR_DIR / asset_id
    if out_dir.exists() and any(out_dir.iterdir()):
        print(f"  [skip] ambientCG {asset_id}")
        return
    meta_url = f"https://ambientcg.com/api/v2/full_json?id={asset_id}&include=downloadData"
    req = urllib.request.Request(meta_url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=20) as r:
        meta = json.loads(r.read().decode("utf-8"))
    assets = meta.get("foundAssets", [])
    if not assets:
        print(f"  [MISS] {asset_id}")
        return
    dls = assets[0].get("downloadFolders", {}).get("default", {}).get("downloadFiletypeCategories", {}).get("zip", {}).get("downloads", [])
    pick = next((x for x in dls if x.get("attribute") == res), None)
    if not pick:
        pick = next((x for x in dls if "1K" in str(x.get("attribute", ""))), None)
    if not pick:
        print(f"  [MISS res] {asset_id} available={[x.get('attribute') for x in dls]}")
        return
    zip_path = PBR_DIR / f"{asset_id}_{pick['attribute']}.zip"
    if fetch(pick["downloadLink"], zip_path):
        out_dir.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(zip_path, "r") as zf:
            zf.extractall(out_dir)
        zip_path.unlink(missing_ok=True)

def download_polyhaven_hdri(asset_id: str, res: str = "2k"):
    dest = HDRI_DIR / f"{asset_id}_{res}.hdr"
    if dest.exists() and dest.stat().st_size > 10000:
        print(f"  [skip] HDRI {dest.name}")
        return
    url = f"https://api.polyhaven.com/files/{asset_id}"
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=20) as r:
        meta = json.loads(r.read().decode("utf-8"))
    hdri_info = meta.get("hdri", {}).get(res, {}).get("hdr", {})
    dl = hdri_info.get("url")
    if not dl:
        hdri_info = meta.get("hdri", {}).get("1k", {}).get("hdr", {})
        dl = hdri_info.get("url")
    if dl:
        fetch(dl, dest)
    else:
        print(f"  [MISS HDRI] {asset_id}")

def download_polyhaven_model_gltf(asset_id: str, res: str = "1k"):
    out_dir = MODELS_DIR / asset_id
    if out_dir.exists() and any(out_dir.glob("*.gltf")):
        print(f"  [skip] model {asset_id}")
        return
    url = f"https://api.polyhaven.com/files/{asset_id}"
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=20) as r:
        meta = json.loads(r.read().decode("utf-8"))
    g = meta.get("gltf", {}).get(res, {}).get("gltf", {})
    if not g:
        print(f"  [MISS model] {asset_id}")
        return
    out_dir.mkdir(parents=True, exist_ok=True)
    main_url = g["url"]
    fetch(main_url, out_dir / Path(main_url).name)
    for rel, info in g.get("include", {}).items():
        sub = out_dir / rel
        sub.parent.mkdir(parents=True, exist_ok=True)
        fetch(info["url"], sub)

print("=== 1. ambientCG CC0 PBR Materials ===")
for aid, res in [
    ("Asphalt033", "2K-JPG"),
    ("Asphalt031", "1K-JPG"),
    ("Concrete048", "1K-JPG"),
    ("Concrete047A", "1K-JPG"),
    ("PavingStones152", "1K-JPG"),
    ("Facade021A", "1K-JPG"),
    ("Facade022A", "1K-JPG"),
    ("Facade023A", "1K-JPG"),
    ("Facade024A", "1K-JPG"),
    ("Facade025A", "1K-JPG"),
    ("Bricks097", "1K-JPG"),
    ("Bricks105", "1K-JPG"),
    ("Bark012", "1K-JPG"),
    ("Rock058", "1K-JPG"),
    ("Metal063", "1K-JPG"),
    ("Fabric004", "1K-JPG"),
    ("TactilePaving003", "1K-JPG"),
]:
    download_ambientcg(aid, res)

print("\n=== 2. Poly Haven CC0 HDRIs ===")
for hid, res in [
    ("evening_road_01_puresky", "2k"),
    ("kloofendal_48d_partly_cloudy_puresky", "2k"),
    ("belfast_sunset_puresky", "2k"),
    ("blaubeuren_night", "2k"),
    ("farmland_overcast", "2k"),
]:
    try:
        download_polyhaven_hdri(hid, res)
    except Exception as e:
        print(f"  [ERR HDRI] {hid}: {e}")

print("\n=== 3. Poly Haven CC0 Street Props ===")
for mid in ["concrete_road_barrier", "fire_hydrant", "metal_trash_can", "modular_street_seating"]:
    try:
        download_polyhaven_model_gltf(mid, "1k")
    except Exception as e:
        print(f"  [ERR model] {mid}: {e}")

print("\n=== 4. Khronos CarConcept (CC-BY 4.0) ===")
fetch(
    "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/CarConcept/glTF-Binary/CarConcept.glb",
    CARS_DIR / "CarConcept.glb",
)

print("\nALL DONE")
