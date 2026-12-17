# T002 — Real Hong Kong Island 3D Map Pipeline

- **ID:** T002
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/map_pipeline/`, `game/world/`

## Goal
Build the Python geospatial pipeline that fetches real Hong Kong Island elevation (DEM), OpenStreetMap road splines/coastline/tramways, and HK Lands Department CSDI (`3D-BIT00`) / OSM building footprints & heights, then outputs `500m × 500m` `LOD0`/`LOD1`/`LOD2` `.glb` chunks, `chunk_manifest.json`, and `traffic_graph.json`.

## Acceptance Criteria
1. Pipeline projects WGS84 / HK1980 cleanly to Godot metric coordinates centered at Central (`22.2810° N, 114.1580° E`) per `docs/INTERFACES.md`.
2. Generates chunked terrain with carved/smoothed road corridors, road ribbons, coastlines, and extruded buildings.
3. Produces valid `game/world/chunk_manifest.json` and `game/world/traffic_graph.json` plus a Godot chunk streamer script (`game/world/world_streamer.gd`).
