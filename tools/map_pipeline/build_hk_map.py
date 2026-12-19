#!/usr/bin/env python3
"""End-to-end CLI building real Hong Kong Island chunked .glb meshes and traffic_graph.json."""

from __future__ import annotations

import argparse
import json
import math
from tempfile import TemporaryDirectory
import sys
import time
from pathlib import Path

# Allow running directly as `python tools/map_pipeline/build_hk_map.py`
PIPELINE_DIR = Path(__file__).resolve().parent
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

from config import CHUNK_SIZE_M, ORIGIN_LAT, ORIGIN_LON, REGION_BBOXES
from dem import TerrariumDEM
from fetch_csdi import fetch_csdi_buildings
from fetch_open3dhk import fetch_open3dhk
from fetch_osm import fetch_osm_network
from frontages import bake_supports
from mesh_builder import build_all_chunks, prepare_polylines, prepare_roads
from projection import HKProjection
from profiles import fit_streets
from traffic_graph import audit_grades, build_traffic_graph, save_traffic_graph


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Build GTA HK 3D map chunks & traffic graph")
    parser.add_argument(
        "--region",
        choices=sorted(REGION_BBOXES.keys()),
        default="central",
        help="Named bounding box preset (default: central)",
    )
    parser.add_argument(
        "--bbox",
        default=None,
        help="Custom WGS84 bbox: south,west,north,east",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=PIPELINE_DIR.parents[1] / "game" / "world",
        help="Output world directory (default: game/world)",
    )
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=PIPELINE_DIR / "raw_cache",
        help="Raw download cache directory",
    )
    parser.add_argument(
        "--no-csdi",
        action="store_true",
        help="Skip HK Lands Dept CSDI WFS and use OSM buildings only",
    )
    parser.add_argument('--open3dhk-index', type=Path, help='Authorized per-building model placement JSON')
    parser.add_argument('--dry-run', action='store_true', help='Print projected chunk range and region cache without downloading')
    return parser.parse_args()


def main() -> int:
    t0 = time.time()
    args = parse_args()
    if args.bbox:
        parts = [float(x.strip()) for x in args.bbox.split(",")]
        if len(parts) != 4:
            raise SystemExit("Error: --bbox must be south,west,north,east")
        bbox = (parts[0], parts[1], parts[2], parts[3])
    else:
        bbox = REGION_BBOXES[args.region]

    south, west, north, east = bbox
    if not (-90 < south < north < 90 and -180 < west < east < 180):
        raise SystemExit('Invalid bounding box')
    proj = HKProjection(ORIGIN_LAT, ORIGIN_LON)
    cache_dir = args.cache_dir.resolve()
    # WFS filenames use row/column within a query. Preserve the existing Central
    # cache but never reuse those pages for island or a custom bounding box.
    if bbox != REGION_BBOXES['central']:
        cache_dir = cache_dir / 'regions' / '_'.join(format(v, '.6f') for v in bbox)
    if args.dry_run:
        sw = proj.chunk_index(*proj.wgs84_to_local(south, west))
        ne = proj.chunk_index(*proj.wgs84_to_local(north, east))
        print(f'bbox={bbox} chunks={sw}..{ne} cache={cache_dir}')
        return 0
    destination = args.output_dir.resolve()
    destination.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=destination, prefix='.map-build-') as tmp:
        stage = Path(tmp)
        build(args, bbox, proj, cache_dir, stage, t0)
        dest_chunks = destination / 'chunks'
        dest_chunks.mkdir(exist_ok=True)
        stale = set(dest_chunks.glob('chunk_*.glb'))
        for mesh in (stage / 'chunks').glob('chunk_*.glb'):
            target = dest_chunks / mesh.name
            stale.discard(target)
            mesh.replace(target)
        for name in ('traffic_graph.json', 'chunk_manifest.json', 'street_supports.json'):
            (stage / name).replace(destination / name)
        for old in stale:
            old.unlink()
    return 0


def build(args, bbox, proj, cache_dir: Path, out_dir: Path, t0: float) -> None:
    chunks_dir = out_dir / 'chunks'
    print(f"[1/5] Loading Terrarium DEM z13 for bbox={bbox}...")
    dem = TerrariumDEM(bbox=bbox, cache_dir=cache_dir, zoom=13)

    print("[2/5] Fetching OpenStreetMap roads, tramways & coastlines...")
    roads, trams, coastlines = fetch_osm_network(bbox=bbox, cache_dir=cache_dir, proj=proj)
    print(f"      Parsed {len(roads)} roads, {len(trams)} tramways, {len(coastlines)} coastlines/piers")

    print("[3/5] Fetching HK Lands Dept CSDI buildings...")
    buildings = fetch_csdi_buildings(
        bbox=bbox, cache_dir=cache_dir, proj=proj, dem=dem, use_csdi=not args.no_csdi
    )
    print(f"      Parsed {len(buildings)} building footprints")

    # Hero meshes already supply these surveyed towers and their colliders.
    # Match by name AND location; leave other nearby buildings and podia alone.
    landmarks = PIPELINE_DIR.parents[1] / 'game/assets/landmarks/landmarks_manifest.json'
    heroes = json.loads(landmarks.read_text())['landmarks']
    names = {lm['name'].casefold(): lm for lm in heroes}
    names['two international finance centre'] = names['two ifc']

    def has_hero(b):
        lm = names.get(b.name.casefold())
        if not lm:
            return False
        x, _, z = lm['local_pos']
        p = b.polygon_xz.centroid
        return math.hypot(p.x - x, p.y + z) <= lm['clear_radius_m']

    buildings = [b for b in buildings if not has_hero(b)]
    models = fetch_open3dhk(args.open3dhk_index, buildings, proj, cache_dir)
    print(f'      Matched {len(models)} textured Open3Dhk buildings; using surveyed envelopes elsewhere')
    print("[4/5] Building traffic_graph.json...")
    heights = fit_streets(roads, dem, proj)
    graph = build_traffic_graph(roads, heights)
    audit_grades(graph)
    save_traffic_graph(graph, out_dir / "traffic_graph.json")
    print(f"      Exported {len(graph['nodes'])} nodes, {len(graph['edges'])} edges")

    print("[5/5] Generating chunked LOD0/LOD1/LOD2 .glb meshes...")
    prep_roads = prepare_roads(roads, heights)
    prep_trams = prepare_polylines(trams, dem, proj, y_offset=0.19)
    prep_coast = prepare_polylines(coastlines, dem, proj, clamp_water_edge=True)

    manifest_chunks = build_all_chunks(
        bbox=bbox,
        dem=dem,
        proj=proj,
        roads=prep_roads,
        trams=prep_trams,
        coastlines=prep_coast,
        buildings=buildings,
        chunks_dir=chunks_dir,
        models=models,
    )

    if not manifest_chunks:
        raise RuntimeError("No active chunks; refusing to replace the existing world")
    bake_supports(out_dir, graph)
    manifest = {
        "origin_lat": ORIGIN_LAT,
        "origin_lon": ORIGIN_LON,
        "chunk_size_m": int(CHUNK_SIZE_M),
        "chunks": manifest_chunks,
    }
    manifest_path = out_dir / "chunk_manifest.json"
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    with manifest_path.open("w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")

    total_bytes = sum(p.stat().st_size for p in chunks_dir.glob("chunk_*.glb"))
    elapsed = time.time() - t0
    print(
        f"Done in {elapsed:.1f}s: {len(manifest_chunks)} active chunks "
        f"({len(manifest_chunks) * 3} GLBs, {total_bytes / (1024 * 1024):.2f} MB)"
    )


if __name__ == "__main__":
    raise SystemExit(main())
