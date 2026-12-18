# T020 — Official Hong Kong Textured 3D City Upgrade (Open3Dhk / CSDI) & Final Release

- **ID:** T020
- **Status:** todo
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/map_pipeline/fetch_open3dhk.py`, `tools/map_pipeline/mesh_builder.py`, `game/world/chunks/`, `game/assets/landmarks/`
- **Depends On:** T018, T019

## Goal
Upgrade Central & Wan Chai city buildings from flat extruded footprints to real Hong Kong architectural detail and produce the final macOS release:
1. **Ingest Official Hong Kong Textured 3D City Data (`tools/map_pipeline/fetch_open3dhk.py`):**
   - Query Hong Kong Lands Department **3D Visualisation Map / Open3Dhk** (`portal.csdi.gov.hk` / `data.gov.hk` Cesium 3D Tiles `b3dm`/`glb` or OBJ/glTF tile downloads) for Central–Admiralty–Wan Chai, converting and merging textured meshes into our `500m × 500m` `LOD0` chunks.
   - Where Open3Dhk endpoints require fallback, upgrade `mesh_builder.py` building extrusions with real stepped tower setbacks, podium overhangs, rooftop penthouses/cooling towers/helipads, and recessed ground-floor arcades so buildings have real 3D silhouettes rather than single flat boxes.
2. **Optional Full-Island Mode:** Support `--region island` cleanly so Zack can build either the Central showcase or the entire Hong Kong Island.
3. **Full Verification & Mac Release:**
   - Verify `--verify-t007`, `--verify-t018`, `--verify-t019`, and `--verify-t020` (`T020_REAL_HK_RELEASE_OK`) pass cleanly, and rebuild `builds/GTA_HK.app` + `builds/GTA_HK_macOS.dmg` via `./tools/build_mac.sh`.

## Acceptance Criteria
1. Central–Wan Chai chunks show real Open3Dhk textured geometry or rich stepped multi-tier HK architectural geometry with zero shader/mesh errors (`T020_REAL_HK_RELEASE_OK`).
2. `./tools/build_mac.sh` outputs a clean standalone `builds/GTA_HK.app` and `builds/GTA_HK_macOS.dmg`.
