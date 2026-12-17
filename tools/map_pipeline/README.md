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
