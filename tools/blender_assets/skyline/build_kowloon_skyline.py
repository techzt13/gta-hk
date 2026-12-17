"""Headless Blender generator for the illuminated Kowloon / Tsim Sha Tsui / ICC skyline silhouette."""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy

REPO_ROOT = Path(__file__).resolve().parents[3]
LANDMARKS_DIR = REPO_ROOT / "tools" / "blender_assets" / "landmarks"
if str(LANDMARKS_DIR) not in sys.path:
    sys.path.insert(0, str(LANDMARKS_DIR))

from mesh_kit import Part, export_glb_deterministic, make_material, make_node

OUTPUT_GLB = REPO_ROOT / "game" / "assets" / "skyline" / "Kowloon_Horizon_Skyline.glb"


def build_skyline(out_path: Path) -> Path:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1.0

    root = make_node("Kowloon_Horizon_Skyline")

    m_seawall = make_material("Mat_Kowloon_Seawall", "2b3038", metal=0.05, rough=0.82)
    m_ridge = make_material("Mat_Kowloon_Ridge", "18221e", metal=0.0, rough=0.95)
    m_tower = make_material("Mat_Kowloon_Tower", "222c38", metal=0.35, rough=0.38)
    m_icc = make_material("Mat_ICC_Glass", "365878", metal=0.52, rough=0.18, coat=0.7)
    m_win = make_material(
        "Mat_NightWindows",
        "d2e6ff",
        metal=0.25,
        rough=0.20,
        emission_strength=1.5,
        emission_hex="ffdfb0",
    )
    m_neon = make_material(
        "Mat_NeonAccent",
        "44e8ff",
        metal=0.1,
        rough=0.22,
        emission_strength=3.6,
        emission_hex="5ae6ff",
    )

    p = Part()

    # 1. Tsim Sha Tsui / West Kowloon waterfront seawall apron (~4.4 km East-West)
    p.box(m_seawall, (0.0, -180.0, 1.5), (4400.0, 560.0, 3.0))
    p.box(m_neon, (0.0, -455.0, 3.4), (4200.0, 2.5, 0.8))

    # 2. Lion Rock / Kowloon Peak dark mountain ridge backdrop (Y = -850..-1400 in Blender -> North in Godot)
    # Wait: Kowloon sits at Z = -1850 in Godot; Blender +Y = Godot -Z (further North), Blender -Y = Godot +Z (toward HK Island)
    # So waterfront seawall is at Y = -180 (closer to HK Island), mountain ridge is at Y = +480 (further North)!
    p.box(m_seawall, (0.0, 160.0, 1.5), (4400.0, 620.0, 3.0))
    ridge_peaks = [
        (-1800.0, 140.0),
        (-1100.0, 240.0),
        (-350.0, 360.0),
        (250.0, 495.0),  # Lion Rock silhouette
        (950.0, 380.0),
        (1700.0, 260.0),
    ]
    for rx, rh in ridge_peaks:
        p.loft(
            m_ridge,
            [
                [(rx + 520.0, 680.0, 0.0), (rx - 520.0, 680.0, 0.0), (rx - 520.0, 180.0, 0.0), (rx + 520.0, 180.0, 0.0)],
                [(rx + 140.0, 500.0, rh), (rx - 140.0, 500.0, rh), (rx - 140.0, 380.0, rh * 0.85), (rx + 140.0, 380.0, rh * 0.85)],
            ],
            caps=True,
        )

    # 3. ICC (International Commerce Centre) — West Kowloon 484m supertall anchor (x = -1050)
    icc_x, icc_y = -1050.0, -40.0
    p.chamfer_box(m_icc, (icc_x, icc_y, 18.0), (96.0, 96.0, 36.0), 10.0)
    p.chamfer_box(m_icc, (icc_x, icc_y, 200.0), (74.0, 74.0, 330.0), 10.0)
    p.chamfer_box(m_icc, (icc_x, icc_y, 420.0), (62.0, 62.0, 128.0), 8.0)
    p.add_window_bands(m_win, 74.0, 74.0, 44.0, 360.0, 14.0, 6.5, outset=1.1, center_xy=(icc_x, icc_y))
    p.add_window_bands(m_win, 62.0, 62.0, 366.0, 476.0, 14.0, 6.5, outset=1.1, center_xy=(icc_x, icc_y))
    # Glowing ICC LED media facade strips & crown
    for sx in (-34.0, 0.0, 34.0):
        p.box(m_neon, (icc_x + sx, icc_y - 38.0, 260.0), (2.4, 1.4, 420.0))
    p.box(m_neon, (icc_x, icc_y, 482.0), (65.0, 65.0, 5.0))

    # 4. Tsim Sha Tsui & Hung Hom clustered waterfront skyscrapers (deterministic seed)
    rng = random.Random(852)
    for i in range(38):
        tx = -1900.0 + i * 105.0 + rng.uniform(-22.0, 22.0)
        if abs(tx - icc_x) < 120.0:
            continue
        ty = rng.uniform(-140.0, 110.0)
        w = rng.uniform(44.0, 78.0)
        d = rng.uniform(42.0, 72.0)
        h = rng.uniform(75.0, 265.0)
        # Cluster taller TST towers near x in [-300, 650]
        if -350.0 < tx < 700.0:
            h *= 1.18
        p.box(m_tower, (tx, ty, h * 0.5), (w, d, h))
        p.add_window_bands(m_win, w, d, 18.0, h - 10.0, 16.0, 7.0, outset=0.9, center_xy=(tx, ty))
        if i % 3 == 0:
            p.box(m_neon, (tx, ty - d * 0.5 - 0.8, h - 6.0), (w * 0.82, 1.2, 3.2))
        if i % 5 == 0:
            p.box(m_neon, (tx - w * 0.42, ty - d * 0.5 - 0.8, h * 0.55), (2.2, 1.2, h * 0.72))

    # Waterfront Kowloon neon harbourfront billboard strip
    for bx in range(-1400, 1600, 280):
        p.box(m_neon, (float(bx), -190.0, 24.0), (68.0, 2.0, 14.0))

    p.finish("Kowloon_Skyline_Mass", root)
    export_glb_deterministic(out_path)
    return out_path


if __name__ == "__main__":
    out_target = Path(sys.argv[sys.argv.index("--") + 1]).resolve() if "--" in sys.argv else OUTPUT_GLB
    res = build_skyline(out_target)
    print(f"Exported {res.name} ({res.stat().st_size} bytes)")
