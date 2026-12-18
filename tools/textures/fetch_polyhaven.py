#!/usr/bin/env python3
"""Fetch CC0 2K Poly Haven HDRI skies and scanned PBR texture maps.

Usage:
    python3 tools/textures/fetch_polyhaven.py
"""

from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import requests

API_URL = "https://api.polyhaven.com/files/{asset_id}"
HEADERS = {"User-Agent": "GTA-HK-AssetFetcher/1.0"}

ROOT = Path(__file__).resolve().parents[2]
HDRI_DIR = ROOT / "game" / "assets" / "hdri"
PBR_DIR = ROOT / "game" / "assets" / "textures" / "polyhaven"

HDRI_ASSETS = [
    ("kloofendal_48d_partly_cloudy_puresky", "hk_sky_day.hdr"),
    ("kloppenheim_02_puresky", "hk_sky_sunset.hdr"),
    ("shanghai_bund", "hk_sky_night.hdr"),
]

PBR_ASSETS = [
    ("asphalt_02", "asphalt"),
    ("concrete_pavement", "paving"),
    ("concrete_floor_02", "plaza"),
    ("rock_06", "cliff"),
    ("forest_ground_04", "forest"),
]

MAP_SUFFIXES = [
    ("Diffuse", "albedo"),
    ("nor_gl", "normal"),
    ("Rough", "roughness"),
]


def download_file(url: str, dest: Path) -> str:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size > 1024:
        return f"cached: {dest.name} ({dest.stat().st_size} bytes)"
    last_err: Exception | None = None
    for _ in range(3):
        try:
            with requests.get(url, headers=HEADERS, timeout=60, stream=True) as resp:
                resp.raise_for_status()
                tmp = dest.with_suffix(dest.suffix + ".tmp")
                with tmp.open("wb") as f:
                    for chunk in resp.iter_content(chunk_size=131072):
                        if chunk:
                            f.write(chunk)
                tmp.replace(dest)
            return f"downloaded: {dest.name} ({dest.stat().st_size} bytes)"
        except Exception as exc:
            last_err = exc
    raise RuntimeError(f"Failed downloading {url}: {last_err}") from last_err


def main() -> None:
    jobs: list[tuple[str, Path]] = []

    for slug, out_name in HDRI_ASSETS:
        data = requests.get(API_URL.format(asset_id=slug), headers=HEADERS, timeout=20).json()
        url = data["hdri"]["2k"]["hdr"]["url"]
        jobs.append((url, HDRI_DIR / out_name))

    for slug, prefix in PBR_ASSETS:
        data = requests.get(API_URL.format(asset_id=slug), headers=HEADERS, timeout=20).json()
        for map_key, suffix in MAP_SUFFIXES:
            url = data[map_key]["2k"]["jpg"]["url"]
            jobs.append((url, PBR_DIR / f"{prefix}_{suffix}.jpg"))

    with ThreadPoolExecutor(max_workers=4) as pool:
        for msg in pool.map(lambda item: download_file(item[0], item[1]), jobs):
            print(msg)

    hdris = sorted(HDRI_DIR.glob("*.hdr"))
    pbrs = sorted(PBR_DIR.glob("*.jpg"))
    print(f"Done: {len(hdris)} HDRIs in {HDRI_DIR}, {len(pbrs)} PBR maps in {PBR_DIR}")


if __name__ == "__main__":
    main()
