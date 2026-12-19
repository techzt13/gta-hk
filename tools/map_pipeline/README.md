# GTA HK — Real Hong Kong Island Geospatial Map Pipeline

Generates `500m × 500m` multi-LOD `.glb` world chunks (`LOD0`, `LOD1`, `LOD2`), `chunk_manifest.json`, and `traffic_graph.json` in `game/world/` from real Hong Kong geospatial data:

- **Elevation (DEM):** AWS Mapzen/Terrarium `z13` elevation tiles (`tools/map_pipeline/dem.py`) with smooth road-corridor cut-and-fill carving.
- **Roads, Tramways & Coastline:** OpenStreetMap via Overpass API (`tools/map_pipeline/fetch_osm.py`).
- **3D Buildings:** HK Lands Department CSDI `csdi:Building` WFS GeoJSON (`tools/map_pipeline/fetch_csdi.py`) with automatic OSM building fallback.
- **Projection:** HK1980 Grid (`EPSG:2326`) tangent metric coordinates centered at Central Waterfront (`22.2810° N, 114.1580° E`, `+X = East`, `-Z = North`, `+Y = Up`).

## Usage

```bash
# Build Central -> Causeway Bay + Victoria Peak (~7x5 km urban core)
tools/map_pipeline/.venv/bin/python tools/map_pipeline/build_hk_map.py --region central

# Build entire Hong Kong Island (~13.5 x 9.5 km)
tools/map_pipeline/.venv/bin/python tools/map_pipeline/build_hk_map.py --region island
```

Raw downloaded tiles and API responses are cached under `tools/map_pipeline/raw_cache/` (gitignored and `.stignore`d).

## Open3Dhk buildings and procedural fallback (T020)

`tools/map_pipeline/.venv/bin/python tools/map_pipeline/fetch_open3dhk.py` checks the
[individualised](https://data.gov.hk/en-data/dataset/hk-landsd-openmap-3d-visualisation-map-individualised-models)
and [tile-based](https://data.gov.hk/en-data/dataset/hk-landsd-openmap-3d-visualisation-map-tile-based-models)
LandsD catalogues. Both currently list a download portal, not direct model files.
The Central release uses CSDI footprints and heights, not aerial photo textures.
Podia, recessed arcades, piers, setbacks, mechanical rooms, cooling stacks and
marked helipads are deterministic interpretations, not surveyed details. The
simpler distance meshes are retained, except where separate named landmarks
already represent a building. The traffic graph is independent of the models.

To use authorized individual buildings, run `build_hk_map.py --region central
--open3dhk-index /path/to/index.json`. Example placement schema (illustrative values):

```json
{"buildings":[{"building_id":"CSDI BuildingCSUID here","file":"model.glb",
 "origin_hk1980":[834000,815000,4.2],"axes":"east-up-south","yaw_deg":0}]}
```

Use the pipeline footprint ID (multipart IDs have an `_0`, `_1`, … suffix).
`file` is relative to the index: GLB, local glTF/OBJ with companion files, or a
single-building b3dm v1 containing GLB. Alternatively `url` accepts a public
LandsD HTTPS GLB/b3dm, cached under `raw_cache/open3dhk` (128 MiB limit).
Use only trusted, licensed assets; confirm redistribution and attribution before
packaging. Never put credentials in the index. Models must be in metres with
`east-up-south` or `east-north-up` axes. Provide the final model origin as
EPSG:2326 **easting, northing**, then elevation in the game's sea-level datum;
yaw is right-handed about world Y. For b3dm, account for parent tileset
transforms and RTC offsets in this placement. No implicit tileset traversal,
ECEF conversion or automatic segmentation of terrain/road scans is attempted.
Only validated, textured, spatially matched models replace the corresponding
LOD0 footprint. An absent, untextured or mismatched asset falls back per building.

Use `--dry-run` with either region to check extents and cache selection. Island
and custom queries use separate WFS caches. Builds stage output before replacing
live chunks; use `--output-dir` to keep both regions side by side. Run offline
fixtures with `cd tools/map_pipeline && .venv/bin/python -m unittest test_open3dhk`.
