"""HK Lands Department CSDI WFS building footprint & height fetcher."""

from __future__ import annotations

import json
import math
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Any

import numpy as np
import requests
from shapely.geometry import MultiPolygon, Polygon, shape

from dem import TerrariumDEM
from fetch_osm import BuildingFootprint, fetch_osm_buildings
from projection import HKProjection

CSDI_WFS_URL = (
    "https://portal.csdi.gov.hk/server/services/common/"
    "landsd_rcd_1637211194312_35158/MapServer/WFSServer"
)
HEADERS = {
    "User-Agent": "GTA-HK-MapPipeline/1.0 (https://github.com/techzt13/gta-hk)",
    "Accept": "application/json",
}


def _classify_archetype(height_m: float, area_m2: float, block_type: str) -> str:
    btype = (block_type or "").lower()
    if height_m >= 80.0 or (btype == "tower" and height_m >= 55.0):
        return "glass_tower"
    if height_m >= 25.0:
        return "highrise"
    if btype == "podium" or (area_m2 >= 800.0 and height_m < 25.0):
        return "podium"
    return "lowrise"


def _fetch_csdi_tile_page(
    tile_bbox: tuple[float, float, float, float],
    start_index: int,
    count: int,
    cache_file: Path,
) -> dict[str, Any]:
    if cache_file.exists():
        text = cache_file.read_text(encoding="utf-8")
        if text.lstrip().startswith("{"):
            return json.loads(text)

    s, w, n, e = tile_bbox
    params = {
        "service": "WFS",
        "version": "2.0.0",
        "request": "GetFeature",
        "typeNames": "csdi:Building",
        "outputFormat": "GEOJSON",
        "srsName": "EPSG:4326",
        "bbox": f"{s:.6f},{w:.6f},{n:.6f},{e:.6f},urn:ogc:def:crs:EPSG::4326",
        "count": str(count),
        "startIndex": str(start_index),
    }

    last_err: Exception | None = None
    for attempt in range(3):
        try:
            resp = requests.get(CSDI_WFS_URL, params=params, headers=HEADERS, timeout=25)
            resp.raise_for_status()
            body = resp.text.strip()
            if not body.startswith("{"):
                raise ValueError(f"Non-JSON CSDI response: {body[:100]}")
            data = json.loads(body)
            cache_file.parent.mkdir(parents=True, exist_ok=True)
            cache_file.write_text(body, encoding="utf-8")
            return data
        except Exception as exc:
            last_err = exc
            time.sleep(0.8 * (attempt + 1))

    raise RuntimeError(f"CSDI WFS request failed for bbox {tile_bbox}: {last_err}")


def _fetch_tile_features(
    row: int,
    col: int,
    tile_bbox: tuple[float, float, float, float],
    cache_dir: Path,
) -> tuple[list[dict[str, Any]], bool]:
    """Return (features, ok). ok=False triggers OSM fallback for this tile."""
    features: list[dict[str, Any]] = []
    count = 1000
    start_index = 0
    try:
        while True:
            cf = cache_dir / "csdi" / f"tile_{row}_{col}_p{start_index}.json"
            data = _fetch_csdi_tile_page(tile_bbox, start_index, count, cf)
            batch = data.get("features", [])
            features.extend(batch)
            if len(batch) < count:
                break
            start_index += count
        return features, True
    except Exception:
        return [], False


def _convert_ring_to_ynorth(
    ring: list[list[float]], proj: HKProjection
) -> list[tuple[float, float]]:
    arr = np.asarray(ring, dtype=np.float64)
    if arr.ndim != 2 or arr.shape[0] < 3:
        return []
    lons = arr[:, 0]
    lats = arr[:, 1]
    xs, zs = proj.wgs84_arrays_to_local(lats, lons)
    return [(float(xs[i]), float(-zs[i])) for i in range(len(xs))]


def _extract_polygons(geom_dict: dict[str, Any], proj: HKProjection) -> list[Polygon]:
    gtype = geom_dict.get("type")
    coords = geom_dict.get("coordinates")
    if not coords:
        return []

    raw_polys: list[list[list[list[float]]]] = []
    if gtype == "Polygon":
        raw_polys = [coords]
    elif gtype == "MultiPolygon":
        raw_polys = coords
    else:
        return []

    out: list[Polygon] = []
    for poly_rings in raw_polys:
        if not poly_rings:
            continue
        ext = _convert_ring_to_ynorth(poly_rings[0], proj)
        if len(ext) < 3:
            continue
        holes = []
        for h_ring in poly_rings[1:]:
            h_pts = _convert_ring_to_ynorth(h_ring, proj)
            if len(h_pts) >= 3:
                holes.append(h_pts)
        poly = Polygon(ext, holes)
        if not poly.is_valid:
            poly = poly.buffer(0)
        if poly.is_empty:
            continue
        if isinstance(poly, Polygon):
            if poly.area >= 8.0:
                out.append(poly)
        elif isinstance(poly, MultiPolygon):
            for sub in poly.geoms:
                if sub.area >= 8.0:
                    out.append(sub)
    return out


def fetch_csdi_buildings(
    bbox: tuple[float, float, float, float],
    cache_dir: Path,
    proj: HKProjection,
    dem: TerrariumDEM,
    use_csdi: bool = True,
) -> list[BuildingFootprint]:
    """Fetch HK Lands Dept CSDI buildings (with OSM fallback per failed tile)."""
    s, w, n, e = bbox
    step = 0.015
    lat_edges = np.arange(s, n + 1e-6, step)
    if lat_edges[-1] < n:
        lat_edges = np.append(lat_edges, n)
    lon_edges = np.arange(w, e + 1e-6, step)
    if lon_edges[-1] < e:
        lon_edges = np.append(lon_edges, e)

    tiles: list[tuple[int, int, tuple[float, float, float, float]]] = []
    for r in range(len(lat_edges) - 1):
        for c in range(len(lon_edges) - 1):
            tb = (float(lat_edges[r]), float(lon_edges[c]), float(lat_edges[r + 1]), float(lon_edges[c + 1]))
            tiles.append((r, c, tb))

    if not use_csdi:
        return fetch_osm_buildings(bbox, cache_dir, proj)

    raw_features: list[dict[str, Any]] = []
    failed_tiles: list[tuple[float, float, float, float]] = []

    with ThreadPoolExecutor(max_workers=4) as pool:
        results = list(
            pool.map(lambda t: (t[2], _fetch_tile_features(t[0], t[1], t[2], cache_dir)), tiles)
        )

    for tb, (feats, ok) in results:
        if ok:
            raw_features.extend(feats)
        else:
            failed_tiles.append(tb)

    # Deduplicate features across tile borders
    seen_ids: set[str] = set()
    buildings: list[BuildingFootprint] = []

    # Pre-collect centroids to sample DEM in one vectorized pass
    parsed_candidates: list[tuple[str, Polygon, dict[str, Any]]] = []
    for feat in raw_features:
        props = feat.get("properties") or {}
        if props.get("Status") not in (None, "Active", ""):
            continue
        uid = str(
            props.get("BuildingCSUID")
            or props.get("OBJECTID")
            or props.get("GmlID")
            or len(seen_ids)
        )
        if uid in seen_ids:
            continue
        seen_ids.add(uid)
        geom = feat.get("geometry")
        if not geom:
            continue
        polys = _extract_polygons(geom, proj)
        for idx, poly in enumerate(polys):
            bid = uid if len(polys) == 1 else f"{uid}_{idx}"
            parsed_candidates.append((bid, poly, props))

    if parsed_candidates:
        cx_arr = np.array([p[1].centroid.x for p in parsed_candidates], dtype=np.float64)
        cz_arr = np.array([-p[1].centroid.y for p in parsed_candidates], dtype=np.float64)
        dem.fit_urban_ground(cx_arr, cz_arr, [p[2].get("BaseHeight") for p in parsed_candidates], proj)
        ground_ys = dem.sample_local(cx_arr, cz_arr, proj)

        for idx, (bid, poly, props) in enumerate(parsed_candidates):
            ground_y = max(0.5, float(ground_ys[idx]))
            top_raw = props.get("TopHeight")
            base_raw = props.get("BaseHeight")
            storeys_raw = props.get("Storeys")

            # Anchor foundation slightly below terrain slope so buildings never float
            base_y = max(0.25, ground_y - 2.0)
            if base_raw is not None:
                try:
                    base_y = max(0.25, min(base_y, float(base_raw)))
                except (TypeError, ValueError):
                    pass

            top_y: float
            if top_raw is not None:
                try:
                    top_val = float(top_raw)
                    if top_val > ground_y + 2.5:
                        top_y = top_val
                    else:
                        top_y = ground_y + 12.0
                except (TypeError, ValueError):
                    top_y = ground_y + 12.0
            elif storeys_raw is not None:
                try:
                    top_y = ground_y + max(1, int(storeys_raw)) * 3.4
                except (TypeError, ValueError):
                    top_y = ground_y + 12.0
            else:
                top_y = ground_y + 12.0

            height_m = max(3.5, top_y - ground_y)
            archetype = _classify_archetype(height_m, poly.area, str(props.get("BuildingBlockType") or ""))
            name = str(props.get("BuildingNameEN") or props.get("BuildingNameTC") or "")

            buildings.append(
                BuildingFootprint(
                    building_id=bid,
                    archetype=archetype,
                    polygon_xz=poly,
                    base_y=base_y,
                    top_y=top_y,
                    height_m=height_m,
                    name=name,
                )
            )

    if failed_tiles or not buildings:
        fallback_bboxes = failed_tiles if buildings else [bbox]
        for fb in fallback_bboxes:
            buildings.extend(fetch_osm_buildings(fb, cache_dir, proj))

    return buildings
