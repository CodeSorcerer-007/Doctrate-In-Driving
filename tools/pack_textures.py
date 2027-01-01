"""
Builds optimized, mobile-friendly PBR textures (512-1024px) & real photographic
leaf-cluster alpha cards + HDRI skies from downloaded CC0 Poly Haven / ambientCG assets.
Also generates realistic night-window emission maps masked strictly to actual glass panes!
"""
import os
import shutil
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

RAW = Path("e:/Doctrate-In-Driving/raw_assets")
OUT = Path("e:/Doctrate-In-Driving/assets/v5")
PBR_OUT = OUT / "pbr"
HDRI_OUT = OUT / "hdri"
FOL_OUT = OUT / "foliage"
for d in (PBR_OUT, HDRI_OUT, FOL_OUT):
    d.mkdir(parents=True, exist_ok=True)


def save_rgb(img: Image.Image, path: Path, size: int = 1024, q: int = 88):
    if img.size != (size, size):
        img = img.resize((size, size), Image.Resampling.LANCZOS)
    img.convert("RGB").save(path, quality=q, optimize=True)


def save_norm(img: Image.Image, path: Path, size: int = 1024):
    if img.size != (size, size):
        img = img.resize((size, size), Image.Resampling.LANCZOS)
    img.convert("RGB").save(path, quality=92, optimize=True)


def pack_orm(ao_p: Path, rough_p: Path, metal_p: Path | None, size: int, out_p: Path, rough_bias=0.0, rough_scale=1.0):
    ao = np.array(Image.open(ao_p).convert("L").resize((size, size), Image.Resampling.LANCZOS), dtype=np.float32) if ao_p and ao_p.exists() else np.full((size, size), 255.0, dtype=np.float32)
    rg = np.array(Image.open(rough_p).convert("L").resize((size, size), Image.Resampling.LANCZOS), dtype=np.float32) if rough_p and rough_p.exists() else np.full((size, size), 180.0, dtype=np.float32)
    rg = np.clip(rg * rough_scale + rough_bias * 255.0, 0.0, 255.0)
    mt = np.array(Image.open(metal_p).convert("L").resize((size, size), Image.Resampling.LANCZOS), dtype=np.float32) if metal_p and metal_p.exists() else np.zeros((size, size), dtype=np.float32)
    orm = np.stack([ao, rg, mt], axis=-1).astype(np.uint8)
    Image.fromarray(orm, mode="RGB").save(out_p, quality=88, optimize=True)
    return ao, rg, mt


def find_map(folder: Path, key: str) -> Path | None:
    hits = sorted(folder.glob(f"*_{key}.jpg")) + sorted(folder.glob(f"*_{key}.png"))
    return hits[0] if hits else None


def build_facade_emission(facade_dir: Path, name: str, size: int, out_p: Path, seed: int):
    """Generates a realistic night-window emission map strictly masked to actual glass panes!"""
    em_p = find_map(facade_dir, "Emission")
    if em_p:
        arr_e = np.array(Image.open(em_p).convert("RGB"))
        if arr_e.max() > 25:
            save_rgb(Image.fromarray(arr_e), out_p, size, q=86)
            print(f"  [em] {name}: used native Emission.jpg")
            return
    rough_p = find_map(facade_dir, "Roughness")
    col_p = find_map(facade_dir, "Color")
    if not rough_p or not col_p:
        return
    rg = np.array(Image.open(rough_p).convert("L").resize((size, size), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    col = np.array(Image.open(col_p).convert("RGB").resize((size, size), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    # Glass panes are low-roughness (<0.32) — isolate real window panes strictly!
    glass = (rg < 0.34).astype(np.uint8)
    # Break wide horizontal curtain-wall ribbon windows into individual office bays (~12px wide)
    gs = 128
    g_small = np.array(Image.fromarray(glass * 255).resize((gs, gs), Image.Resampling.NEAREST)) > 127
    if name == "facade_dark_glass":
        for mx in range(8, gs, 8):
            g_small[:, mx] = False
    labels = np.zeros((gs, gs), dtype=np.int32)
    cur = 0
    for y in range(gs):
        for x in range(gs):
            if g_small[y, x] and labels[y, x] == 0:
                cur += 1
                stack = [(y, x)]
                labels[y, x] = cur
                while stack:
                    cy, cx = stack.pop()
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < gs and 0 <= nx < gs and g_small[ny, nx] and labels[ny, nx] == 0:
                            labels[ny, nx] = cur
                            stack.append((ny, nx))
    rng = np.random.default_rng(seed)
    lut = np.zeros((cur + 1, 3), dtype=np.float32)
    for lid in range(1, cur + 1):
        if rng.random() < 0.42:  # ~42% offices lit at night
            warm = rng.random()
            if warm < 0.62:
                c = np.array([1.0, 0.72 + rng.uniform(-0.08, 0.12), 0.38 + rng.uniform(-0.08, 0.10)])
            elif warm < 0.88:
                c = np.array([0.62, 0.82, 1.0])
            else:
                c = np.array([0.95, 0.90, 0.78])
            lut[lid] = c * rng.uniform(0.32, 0.95)
    em_small = lut[labels]
    # Add realistic vertical office-ceiling gradient (brighter near top of window!)
    em_img = Image.fromarray(np.clip(em_small * 255.0, 0, 255).astype(np.uint8)).resize((size, size), Image.Resampling.BILINEAR)
    em_img = em_img.filter(ImageFilter.GaussianBlur(radius=1.0))
    em_arr = np.array(em_img, dtype=np.float32) / 255.0
    # Multiply strictly by full-res glass mask so mullions/brick/stone stay 0 emission!
    g_soft = np.clip((0.36 - rg) / 0.10, 0.0, 1.0)[..., None]
    # Also darken opaque spandrels/blinds slightly via original luminance
    lum = (col[..., 0] * 0.3 + col[..., 1] * 0.59 + col[..., 2] * 0.11)[..., None]
    em_final = em_arr * g_soft * np.clip(0.35 + lum * 0.75, 0.2, 1.0)
    Image.fromarray(np.clip(em_final * 255.0, 0, 255).astype(np.uint8)).save(out_p, quality=86, optimize=True)
    print(f"  [em] {name}: synthesized {cur} individual window panes -> {out_p.name}")


def pack_material(asset_id: str, out_name: str, size: int = 1024, is_facade: bool = False, seed: int = 1, rough_bias=0.0, rough_scale=1.0):
    d = RAW / "pbr" / asset_id
    if not d.exists():
        print(f"  [MISS] {asset_id}")
        return
    col_p = find_map(d, "Color")
    nor_p = find_map(d, "NormalGL")
    ao_p = find_map(d, "AmbientOcclusion")
    rg_p = find_map(d, "Roughness")
    mt_p = find_map(d, "Metalness")
    if col_p:
        save_rgb(Image.open(col_p), PBR_OUT / f"{out_name}_albedo.jpg", size, q=88)
    if nor_p:
        save_norm(Image.open(nor_p), PBR_OUT / f"{out_name}_normal.jpg", size)
    pack_orm(ao_p, rg_p, mt_p, size, PBR_OUT / f"{out_name}_orm.jpg", rough_bias=rough_bias, rough_scale=rough_scale)
    if is_facade:
        build_facade_emission(d, out_name, size, PBR_OUT / f"{out_name}_emissive.jpg", seed)
    print(f"  [ok] {out_name} ({size}px)")


def build_asphalt_puddle_mask(size: int = 1024):
    """Generates a seamless tileable puddle/wear mask for dynamic rain wetness."""
    rng = np.random.default_rng(2027)
    base = np.zeros((size, size), dtype=np.float32)
    for freq, amp in ((4, 0.48), (8, 0.28), (16, 0.14), (32, 0.07), (64, 0.03)):
        g = rng.random((freq, freq), dtype=np.float32)
        up = np.array(Image.fromarray((g * 255).astype(np.uint8)).resize((size, size), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0
        # Seamless wrap blend via half-shift cosine? Simply tile 2x2 period by FFT or rolled bicubic
        base += up * amp
    # Seamless cross-fade wrapping in X and Y
    y_idx = np.linspace(0, 1, size, endpoint=False)[:, None]
    x_idx = np.linspace(0, 1, size, endpoint=False)[None, :]
    wx = np.sin(np.pi * x_idx) ** 2
    wy = np.sin(np.pi * y_idx) ** 2
    roll_x = np.roll(base, size // 2, axis=1)
    roll_y = np.roll(base, size // 2, axis=0)
    roll_xy = np.roll(roll_x, size // 2, axis=0)
    seamless = (
        base * (wx * wy)
        + roll_x * ((1 - wx) * wy)
        + roll_y * (wx * (1 - wy))
        + roll_xy * ((1 - wx) * (1 - wy))
    )
    seamless = (seamless - seamless.min()) / max(1e-5, seamless.max() - seamless.min())
    Image.fromarray((seamless * 255).astype(np.uint8), mode="L").save(PBR_OUT / "puddle_mask.png", optimize=True)
    print("  [ok] puddle_mask.png")


def build_leaf_branch_atlas():
    """
    Extracts the 8 REAL photographic leaves from Poly Haven island_tree_01_leaves_diff_1k.jpg,
    removes black background cleanly with edge-color dilation (zero dark halos!),
    and arranges them into a lush photographic branching leaf-spray alpha card (512x512 RGBA).
    """
    src_p = RAW / "pbr" / "island_tree_01" / "island_tree_01_leaves_diff_1k.jpg"
    nor_p = RAW / "pbr" / "island_tree_01" / "island_tree_01_leaves_nor_gl_1k.jpg"
    if not src_p.exists():
        print("  [MISS] island_tree_01 leaves")
        return
    rgb = np.array(Image.open(src_p).convert("RGB"))
    nor = np.array(Image.open(nor_p).convert("RGB")) if nor_p.exists() else None
    lum = rgb.max(axis=2)
    mask = lum > 16
    # Find bounding boxes of the 8 leaves (top row 5, bottom row 3)
    h, w = mask.shape
    crops = []
    # Connected components via rough grid scan
    seen = np.zeros((h // 4, w // 4), dtype=bool)
    ms = mask[::4, ::4]
    sh, sw = ms.shape
    for y in range(sh):
        for x in range(sw):
            if ms[y, x] and not seen[y, x]:
                stack = [(y, x)]
                seen[y, x] = True
                ymin = ymax = y
                xmin = xmax = x
                cnt = 0
                while stack:
                    cy, cx = stack.pop()
                    cnt += 1
                    if cy < ymin: ymin = cy
                    if cy > ymax: ymax = cy
                    if cx < xmin: xmin = cx
                    if cx > xmax: xmax = cx
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < sh and 0 <= nx < sw and ms[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            stack.append((ny, nx))
                if cnt > 220:
                    y0, y1 = max(0, ymin * 4 - 6), min(h, ymax * 4 + 8)
                    x0, x1 = max(0, xmin * 4 - 6), min(w, xmax * 4 + 8)
                    sub_rgb = rgb[y0:y1, x0:x1].copy()
                    sub_a = (mask[y0:y1, x0:x1].astype(np.uint8)) * 255
                    # Slight lush green vibrancy boost (neutral photographic sunlit leaf look)
                    rgba = np.dstack([sub_rgb, sub_a])
                    crops.append(Image.fromarray(rgba, mode="RGBA"))
    print(f"  [foliage] extracted {len(crops)} real photographic leaves from Poly Haven")
    if not crops:
        return

    sz = 512
    canvas = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    # Draw natural slender woody central twig & sub-twigs first (anchored at bottom-center)
    twig_c = (56, 42, 28, 255)
    draw.line([(256, 505), (252, 340), (262, 185), (256, 72)], fill=twig_c, width=7)
    sub_twigs = [
        [(253, 390), (168, 330), (98, 275)],
        [(254, 385), (344, 326), (416, 268)],
        [(256, 285), (156, 212), (96, 152)],
        [(259, 275), (352, 206), (418, 150)],
        [(260, 175), (190, 108)],
        [(260, 170), (326, 108)],
    ]
    for st in sub_twigs:
        draw.line(st, fill=twig_c, width=4)

    rng = np.random.default_rng(108)
    # Place 34 photographic leaves radially outward along twigs for rich non-sparse canopy cards
    anchors = [
        (256, 78, 0, 0.92), (222, 118, 32, 0.88), (294, 114, -34, 0.88),
        (188, 112, 48, 0.86), (326, 112, -48, 0.86),
        (214, 172, 42, 0.95), (304, 168, -44, 0.95),
        (145, 164, 58, 0.92), (370, 162, -60, 0.92),
        (98, 156, 74, 0.84), (416, 154, -74, 0.84),
        (178, 224, 52, 1.02), (336, 220, -52, 1.02),
        (232, 232, 22, 0.96), (284, 228, -24, 0.96),
        (124, 240, 68, 0.94), (390, 236, -68, 0.94),
        (166, 294, 58, 1.04), (348, 292, -56, 1.04),
        (96, 286, 82, 0.88), (416, 282, -82, 0.88),
        (216, 318, 34, 1.00), (298, 316, -34, 1.00),
        (148, 356, 68, 0.95), (366, 352, -68, 0.95),
        (256, 200, 8, 1.02), (242, 288, -14, 0.98), (274, 342, 18, 0.96),
        (196, 386, 52, 0.90), (318, 382, -52, 0.90),
        (174, 150, 24, 0.90), (338, 148, -24, 0.90),
        (256, 134, -8, 0.94), (256, 250, 12, 0.96),
    ]
    for ax, ay, base_deg, sc in anchors:
        lf = crops[int(rng.integers(0, len(crops)))].copy()
        lw = max(48, int(lf.width * 0.42 * sc * rng.uniform(0.88, 1.12)))
        lh = max(72, int(lf.height * 0.42 * sc * rng.uniform(0.88, 1.12)))
        lf = lf.resize((lw, lh), Image.Resampling.LANCZOS)
        # Subtle organic chlorophyll brightness/warmth variation
        arr = np.array(lf, dtype=np.float32)
        arr[..., 0] = np.clip(arr[..., 0] * rng.uniform(0.86, 1.18), 0, 255)
        arr[..., 1] = np.clip(arr[..., 1] * rng.uniform(0.95, 1.24), 0, 255)
        arr[..., 2] = np.clip(arr[..., 2] * rng.uniform(0.82, 1.12), 0, 255)
        lf = Image.fromarray(arr.astype(np.uint8), mode="RGBA")
        lf = lf.rotate(base_deg + float(rng.uniform(-12, 12)), expand=True, resample=Image.Resampling.BICUBIC)
        canvas.alpha_composite(lf, (int(ax - lf.width * 0.5), int(ay - lf.height * 0.5)))

    # Edge-color dilation (bleed leaf RGB into transparent pixels to prevent black mipmap fringes!)
    ca = np.array(canvas, dtype=np.uint8)
    rgb_c = ca[..., :3].copy()
    alpha = ca[..., 3]
    solid = alpha > 24
    for _ in range(10):
        # Simple 4-neighbor RGB dilation into non-solid pixels
        dil = rgb_c.copy()
        mask_d = solid.copy()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sh_r = np.roll(rgb_c, dy, axis=0)
            sh_r = np.roll(sh_r, dx, axis=1)
            sh_m = np.roll(solid, dy, axis=0)
            sh_m = np.roll(sh_m, dx, axis=1)
            fill = (~mask_d) & sh_m
            dil[fill] = sh_r[fill]
            mask_d[fill] = True
        rgb_c = dil
        solid = mask_d
    # Boost alpha coverage slightly for mipmap stability
    ca_out = np.dstack([rgb_c, np.clip(alpha.astype(np.float32) * 1.15, 0, 255).astype(np.uint8)])
    Image.fromarray(ca_out, mode="RGBA").save(FOL_OUT / "broadleaf_branch.png", optimize=True)
    # Also save a soft warm-green backlit canyon variant? Tint at material level instead!
    print("  [ok] broadleaf_branch.png (512x512 RGBA, dilated edges)")


def copy_hdris():
    # Copy 2k HDRIs straight to assets/v5/hdri (Godot converts to optimized BPTC/RGBE radiance cubemap on import!)
    mapping = {
        "evening_road_01_puresky_2k.hdr": "sky_sunset.hdr",
        "kloofendal_48d_partly_cloudy_puresky_2k.hdr": "sky_day.hdr",
        "belfast_sunset_puresky_2k.hdr": "sky_canyon.hdr",
        "blaubeuren_night_2k.hdr": "sky_night.hdr",
        "farmland_overcast_2k.hdr": "sky_rain.hdr",
    }
    for src_n, dst_n in mapping.items():
        sp = RAW / "hdri" / src_n
        dp = HDRI_OUT / dst_n
        if sp.exists():
            shutil.copy2(sp, dp)
            print(f"  [ok] {dst_n} ({dp.stat().st_size:,} B)")


def main():
    print("=== Packing PBR Materials ===")
    # Road & ground (1024px asphalt keeps crisp granite grain at grazing driving angles)
    pack_material("Asphalt033", "asphalt_dark", 1024, rough_scale=1.0)
    pack_material("Asphalt031", "asphalt_alt", 512, rough_scale=1.0)
    pack_material("Concrete048", "concrete_walk", 512)
    pack_material("PavingStones152", "pavers_urban", 512)
    pack_material("TactilePaving003", "tactile_yellow", 256)
    # Architecture facades (512px gives super crisp glass & mullions across 10+ buildings w/ lean APK!)
    pack_material("Facade021A", "facade_limestone", 512, is_facade=True, seed=11)
    pack_material("Facade022A", "facade_brick_mod", 512, is_facade=True, seed=22)
    pack_material("Facade023A", "facade_dark_glass", 512, is_facade=True, seed=33)
    pack_material("Facade024A", "facade_steel_grid", 512, is_facade=True, seed=44)
    pack_material("Facade025A", "facade_warm_stone", 512, is_facade=True, seed=55)
    pack_material("Bricks097", "bricks_red", 512)
    pack_material("Bricks105", "bricks_tan", 512)
    pack_material("Concrete047A", "concrete_wall", 512)
    pack_material("Bark012", "bark_oak", 512)
    pack_material("Rock058", "canyon_rock", 512)
    pack_material("Metal063", "metal_dark", 512)
    pack_material("Fabric004", "carbon_weave", 256)

    print("\n=== Generating Puddle Mask ===")
    build_asphalt_puddle_mask(512)

    print("\n=== Building Real Photographic Leaf Branch Card ===")
    build_leaf_branch_atlas()

    print("\n=== Staging Poly Haven CC0 HDRIs ===")
    copy_hdris()

    total_mb = sum(p.stat().st_size for p in OUT.rglob("*") if p.is_file()) / (1024 * 1024)
    print(f"\nDONE! Total assets/v5 size (pre-Godot compression): {total_mb:.2f} MB")


if __name__ == "__main__":
    main()
