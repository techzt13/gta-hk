"""OpenStreetMap Overpass fetcher & parser for roads, tramways, coastlines, and fallback buildings."""

from __future__ import annotations

import hashlib
import json
import re
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
import requests
from shapely.geometry import Polygon

from config import ROAD_SPECS
from projection import HKProjection

OVERPASS_ENDPOINTS = [
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
    "https://overpass-api.de/api/interpreter",
]

HEADERS = {
    "User-Agent": "GTA-HK-MapPipeline/1.0 (https://github.com/techzt13/gta-hk)",
    "Accept": "application/json",
}

HIGHWAY_REGEX = "^(motorway|trunk|primary|secondary|tertiary|unclassified|residential|service|motorway_link|trunk_link|primary_link|secondary_link)$"


@dataclass
class RoadWay:
    osm_id: int
    road_class: str
    width_m: float
    lanes: int
    speed_limit_kph: int
    oneway: bool
    is_arterial: bool
    is_bridge: bool
    is_tunnel: bool
    node_ids: list[int]
    points_xz: np.ndarray  # shape (N, 2)


@dataclass
class PolylineFeature:
    osm_id: int
    kind: str  # "tram" | "coastline" | "pier"
    points_xz: np.ndarray


@dataclass
class BuildingFootprint:
    building_id: str
    archetype: str  # "glass_tower" | "highrise" | "podium" | "lowrise"
    polygon_xz: Polygon  # 2D in (x, y_north = -z)
    base_y: float
    top_y: float
    height_m: float
    name: str


def _overpass_query(query: str, cache_path: Path) -> dict[str, Any]:
    if cache_path.exists():
        text = cache_path.read_text(encoding="utf-8")
        if text.lstrip().startswith("{"):
            cached = json.loads(text)
            if cached.get("elements"):
                return cached

    cache_path.parent.mkdir(parents=True, exist_ok=True)
    last_error = ""
    for attempt in range(3):
        for ep in OVERPASS_ENDPOINTS:
            try:
                resp = requests.post(ep, data={"data": query}, headers=HEADERS, timeout=60)
                body = resp.text.strip()
                if resp.status_code == 200 and body.startswith("{"):
                    data = json.loads(body)
                    if data.get("elements"):
                        cache_path.write_text(body, encoding="utf-8")
                        return data
                    last_error = f"{ep} -> HTTP 200 with 0 elements"
                    continue
                last_error = f"{ep} -> HTTP {resp.status_code} ({body[:80]})"
            except Exception as exc:
                last_error = f"{ep} -> {type(exc).__name__}: {exc}"
        time.sleep(1.5 * (attempt + 1))

    raise RuntimeError(f"Overpass query failed across all endpoints: {last_error}")


def _parse_int_tag(val: str | None, default: int) -> int:
    if not val:
        return default
    m = re.search(r"\d+", str(val))
    return int(m.group(0)) if m else default


def _parse_speed(val: str | None, default: int) -> int:
    if not val:
        return default
    m = re.search(r"\d+", str(val))
    if not m:
        return default
    spd = int(m.group(0))
    return max(15, min(110, spd))


def _bbox_hash(bbox: tuple[float, float, float, float], suffix: str) -> str:
    raw = f"{bbox[0]:.5f},{bbox[1]:.5f},{bbox[2]:.5f},{bbox[3]:.5f}:{suffix}"
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()[:12]


def fetch_osm_network(
    bbox: tuple[float, float, float, float],
    cache_dir: Path,
    proj: HKProjection,
) -> tuple[list[RoadWay], list[PolylineFeature], list[PolylineFeature]]:
    """Fetch & parse OSM roads, tramways, and coastlines/piers for bbox."""
    s, w, n, e = bbox
    query = (
        f"[out:json][timeout:60];"
        f"("
        f'way["highway"~"{HIGHWAY_REGEX}"]({s},{w},{n},{e});'
        f'way["railway"="tram"]({s},{w},{n},{e});'
        f'way["natural"="coastline"]({s},{w},{n},{e});'
        f'way["man_made"="pier"]({s},{w},{n},{e});'
        f");"
        f"out body;>;out skel qt;"
    )
    cache_path = cache_dir / "osm" / f"osm_{_bbox_hash(bbox, 'net')}.json"
    data = _overpass_query(query, cache_path)

    nodes_latlon: dict[int, tuple[float, float]] = {}
    for el in data.get("elements", []):
        if el.get("type") == "node":
            nodes_latlon[int(el["id"])] = (float(el["lat"]), float(el["lon"]))

    # Vectorized projection for all referenced nodes
    node_ids_all = list(nodes_latlon.keys())
    if node_ids_all:
        lats = [nodes_latlon[nid][0] for nid in node_ids_all]
        lons = [nodes_latlon[nid][1] for nid in node_ids_all]
        xs, zs = proj.wgs84_arrays_to_local(lats, lons)
        nodes_xz = {nid: (float(xs[i]), float(zs[i])) for i, nid in enumerate(node_ids_all)}
    else:
        nodes_xz = {}

    roads: list[RoadWay] = []
    trams: list[PolylineFeature] = []
    coastlines: list[PolylineFeature] = []

    for el in data.get("elements", []):
        if el.get("type") != "way":
            continue
        tags = el.get("tags", {})
        nds = [int(nid) for nid in el.get("nodes", []) if int(nid) in nodes_xz]
        if len(nds) < 2:
            continue
        pts = np.asarray([nodes_xz[nid] for nid in nds], dtype=np.float64)

        hw = tags.get("highway")
        if hw in ROAD_SPECS:
            width_m, def_lanes, def_speed, is_arterial = ROAD_SPECS[hw]
            lanes = max(1, _parse_int_tag(tags.get("lanes"), def_lanes))
            speed = _parse_speed(tags.get("maxspeed"), def_speed)
            oneway = tags.get("oneway", "no").lower() in {"yes", "true", "1"} or hw in {
                "motorway",
                "motorway_link",
            }
            is_bridge = tags.get("bridge", "no").lower() not in {"no", "false", "0"}
            is_tunnel = tags.get("tunnel", "no").lower() not in {"no", "false", "0"}
            roads.append(
                RoadWay(
                    osm_id=int(el["id"]),
                    road_class=hw,
                    width_m=width_m,
                    lanes=lanes,
                    speed_limit_kph=speed,
                    oneway=oneway,
                    is_arterial=is_arterial,
                    is_bridge=is_bridge,
                    is_tunnel=is_tunnel,
                    node_ids=nds,
                    points_xz=pts,
                )
            )
        elif tags.get("railway") == "tram":
            trams.append(PolylineFeature(osm_id=int(el["id"]), kind="tram", points_xz=pts))
        elif tags.get("natural") == "coastline" or tags.get("man_made") == "pier":
            kind = "pier" if tags.get("man_made") == "pier" else "coastline"
            coastlines.append(PolylineFeature(osm_id=int(el["id"]), kind=kind, points_xz=pts))

    return roads, trams, coastlines


def fetch_osm_buildings(
    bbox: tuple[float, float, float, float],
    cache_dir: Path,
    proj: HKProjection,
) -> list[BuildingFootprint]:
    """Fallback building extractor from OSM when CSDI WFS is unavailable."""
    s, w, n, e = bbox
    query = (
        f"[out:json][timeout:60];"
        f'way["building"]({s},{w},{n},{e});'
        f"out body;>;out skel qt;"
    )
    cache_path = cache_dir / "osm" / f"osm_{_bbox_hash(bbox, 'bld')}.json"
    data = _overpass_query(query, cache_path)

    nodes_latlon: dict[int, tuple[float, float]] = {}
    for el in data.get("elements", []):
        if el.get("type") == "node":
            nodes_latlon[int(el["id"])] = (float(el["lat"]), float(el["lon"]))

    node_ids_all = list(nodes_latlon.keys())
    if not node_ids_all:
        return []
    lats = [nodes_latlon[nid][0] for nid in node_ids_all]
    lons = [nodes_latlon[nid][1] for nid in node_ids_all]
    xs, zs = proj.wgs84_arrays_to_local(lats, lons)
    nodes_ynorth = {nid: (float(xs[i]), -float(zs[i])) for i, nid in enumerate(node_ids_all)}

    buildings: list[BuildingFootprint] = []
    for el in data.get("elements", []):
        if el.get("type") != "way":
            continue
        nds = [int(nid) for nid in el.get("nodes", []) if int(nid) in nodes_ynorth]
        if len(nds) < 4:
            continue
        coords = [nodes_ynorth[nid] for nid in nds]
        poly = Polygon(coords)
        if not poly.is_valid:
            poly = poly.buffer(0)
        if poly.is_empty or not isinstance(poly, Polygon) or poly.area < 8.0:
            continue
        tags = el.get("tags", {})
        h_raw = tags.get("height")
        levels_raw = tags.get("building:levels")
        height = 18.0
        if h_raw:
            m = re.search(r"[\d.]+", str(h_raw))
            if m:
                height = max(4.0, float(m.group(0)))
        elif levels_raw:
            lv = _parse_int_tag(levels_raw, 5)
            height = max(4.0, lv * 3.4)

        archetype = "glass_tower" if height >= 80.0 else ("highrise" if height >= 25.0 else "lowrise")
        buildings.append(
            BuildingFootprint(
                building_id=f"osm_{el['id']}",
                archetype=archetype,
                polygon_xz=poly,
                base_y=0.5,
                top_y=0.5 + height,
                height_m=height,
                name=str(tags.get("name:en") or tags.get("name") or ""),
            )
        )
    return buildings
