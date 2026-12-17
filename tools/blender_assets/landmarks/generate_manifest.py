#!/usr/bin/env python3
"""Generate game/assets/landmarks/landmarks_manifest.json using exact T002 HKProjection & DEM."""

from __future__ import annotations

import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
MAP_PIPELINE = REPO_ROOT / "tools" / "map_pipeline"
if str(MAP_PIPELINE) not in sys.path:
    sys.path.insert(0, str(MAP_PIPELINE))

from config import ORIGIN_LAT, ORIGIN_LON, REGION_BBOXES
from dem import TerrariumDEM
from projection import HKProjection

HERO_LANDMARKS = [
    {
        "id": "bank_of_china_tower",
        "name": "Bank of China Tower",
        "district": "Central",
        "glb_path": "res://assets/landmarks/Bank_of_China_Tower.glb",
        "lat": 22.2793,
        "lon": 114.1615,
        "rotation_y_deg": 0.0,
        "dimensions_m": [54.0, 367.4, 54.0],
        "clear_radius_m": 42.0,
    },
    {
        "id": "two_ifc",
        "name": "Two IFC",
        "district": "Central",
        "glb_path": "res://assets/landmarks/Two_IFC.glb",
        "lat": 22.2852,
        "lon": 114.1591,
        "rotation_y_deg": 12.0,
        "dimensions_m": [70.0, 412.0, 70.0],
        "clear_radius_m": 48.0,
    },
    {
        "id": "hsbc_main_building",
        "name": "HSBC Main Building",
        "district": "Central",
        "glb_path": "res://assets/landmarks/HSBC_Main_Building.glb",
        "lat": 22.2800,
        "lon": 114.1595,
        "rotation_y_deg": 8.0,
        "dimensions_m": [58.0, 186.0, 74.0],
        "clear_radius_m": 45.0,
    },
    {
        "id": "hkcec_wan_chai",
        "name": "Hong Kong Convention and Exhibition Centre",
        "district": "Wan Chai",
        "glb_path": "res://assets/landmarks/HKCEC_Wan_Chai.glb",
        "lat": 22.2833,
        "lon": 114.1731,
        "rotation_y_deg": -8.0,
        "dimensions_m": [210.0, 54.0, 110.0],
        "clear_radius_m": 115.0,
    },
    {
        "id": "the_peak_tower",
        "name": "The Peak Tower",
        "district": "Victoria Peak",
        "glb_path": "res://assets/landmarks/The_Peak_Tower.glb",
        "lat": 22.2712,
        "lon": 114.1499,
        "rotation_y_deg": 18.0,
        "dimensions_m": [65.4, 37.5, 35.4],
        "clear_radius_m": 40.0,
    },
    {
        "id": "star_ferry_pier_central",
        "name": "Central Star Ferry Pier",
        "district": "Central",
        "glb_path": "res://assets/landmarks/Star_Ferry_Pier_Central.glb",
        "lat": 22.2870,
        "lon": 114.1616,
        "rotation_y_deg": 0.0,
        "dimensions_m": [60.0, 26.2, 42.0],
        "clear_radius_m": 40.0,
    },
]

NEON_CLUSTERS = [
    {
        "district": "Wan Chai",
        "street": "Lockhart Road",
        "lat": 22.2784,
        "lon": 114.1742,
        "elevation_offset_m": 5.5,
        "glb_path": "res://assets/landmarks/Neon_Sign_Vertical_Pink.glb",
        "rotation_y_deg": 0.0,
    },
    {
        "district": "Wan Chai",
        "street": "Hennessy Road",
        "lat": 22.2777,
        "lon": 114.1758,
        "elevation_offset_m": 6.0,
        "glb_path": "res://assets/landmarks/Neon_Sign_Corner_Cyan.glb",
        "rotation_y_deg": 90.0,
    },
    {
        "district": "Causeway Bay",
        "street": "Percival Street",
        "lat": 22.2797,
        "lon": 114.1831,
        "elevation_offset_m": 5.8,
        "glb_path": "res://assets/landmarks/Neon_Sign_Arch_Gold.glb",
        "rotation_y_deg": 180.0,
    },
    {
        "district": "Causeway Bay",
        "street": "Russell Street",
        "lat": 22.2786,
        "lon": 114.1827,
        "elevation_offset_m": 6.2,
        "glb_path": "res://assets/landmarks/Neon_Sign_Vertical_Pink.glb",
        "rotation_y_deg": 90.0,
    },
    {
        "district": "Central",
        "street": "Des Voeux Road Central",
        "lat": 22.2830,
        "lon": 114.1558,
        "elevation_offset_m": 6.0,
        "glb_path": "res://assets/landmarks/Neon_Sign_Corner_Cyan.glb",
        "rotation_y_deg": 0.0,
    },
    {
        "district": "Central",
        "street": "Queen's Road Central",
        "lat": 22.2816,
        "lon": 114.1552,
        "elevation_offset_m": 5.6,
        "glb_path": "res://assets/landmarks/Neon_Sign_Arch_Gold.glb",
        "rotation_y_deg": 270.0,
    },
]


def main() -> int:
    proj = HKProjection(ORIGIN_LAT, ORIGIN_LON)
    cache_dir = MAP_PIPELINE / "raw_cache"
    dem = TerrariumDEM(bbox=REGION_BBOXES["central"], cache_dir=cache_dir, zoom=13)

    landmarks_out = []
    for item in HERO_LANDMARKS:
        x, z = proj.wgs84_to_local(item["lat"], item["lon"])
        ground_y = max(0.5, float(dem.sample_latlon(item["lat"], item["lon"])))
        landmarks_out.append(
            {
                "id": item["id"],
                "name": item["name"],
                "district": item["district"],
                "glb_path": item["glb_path"],
                "wgs84": {"lat": item["lat"], "lon": item["lon"]},
                "local_pos": [round(x, 2), round(ground_y, 2), round(z, 2)],
                "rotation_y_deg": item["rotation_y_deg"],
                "dimensions_m": item["dimensions_m"],
                "clear_radius_m": item["clear_radius_m"],
                "emissive_materials": ["Mat_NightWindows", "Mat_NeonAccent"],
            }
        )

    neon_out = []
    for sign in NEON_CLUSTERS:
        x, z = proj.wgs84_to_local(sign["lat"], sign["lon"])
        ground_y = max(0.5, float(dem.sample_latlon(sign["lat"], sign["lon"])))
        neon_out.append(
            {
                "district": sign["district"],
                "street": sign["street"],
                "glb_path": sign["glb_path"],
                "wgs84": {"lat": sign["lat"], "lon": sign["lon"]},
                "local_pos": [round(x, 2), round(ground_y + sign["elevation_offset_m"], 2), round(z, 2)],
                "rotation_y_deg": sign["rotation_y_deg"],
                "emissive_materials": ["Mat_NightWindows", "Mat_NeonAccent"],
            }
        )

    manifest = {
        "origin_lat": ORIGIN_LAT,
        "origin_lon": ORIGIN_LON,
        "coordinate_system": "godot_metric_right_handed_y_up_north_-Z",
        "landmarks": landmarks_out,
        "neon_sign_clusters": neon_out,
    }
    out_path = REPO_ROOT / "game" / "assets" / "landmarks" / "landmarks_manifest.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {out_path} ({len(landmarks_out)} landmarks, {len(neon_out)} neon anchors)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
