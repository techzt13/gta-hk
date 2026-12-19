# T020 — Official Hong Kong Textured 3D City Upgrade (Open3Dhk / CSDI) & Final Release

- **ID:** T020
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/map_pipeline/`, `game/world/chunks/`, `game/world/chunk_manifest.json`, `game/world/world_streamer.gd`, `game/assets/landmarks/`, `game/export_presets.cfg`, `builds/`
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

## Implementation and validation

- The two DATA.GOV.HK resource lists returned portal links, not direct textured files. This build uses **zero Open3Dhk photo models**. The optional placement index and limits are documented in `tools/map_pipeline/README.md`. Synthetic textured GLB and b3dm fixtures verified conversion, coordinate placement, material retention and per-building replacement without duplicate LOD0 shells.
- Central showcase: 65 × 500 m chunks, 195 GLBs across three LODs. 8,576 procedural CSDI buildings; 1,435 setbacks, 446 crowns, 3,422 arcades, 7,210 penthouses, 1,484 cooling towers and 18 helipads. Excluded name-and-position matches for separate hero landmarks. Traffic graph unchanged. All building batches export explicit normals.
- Both region dry runs passed. An offline island smoke build exercised three distant synthetic sites and all nine LOD outputs, not a full live island download.
- Local Godot import and T007/T018/T019/T020 passed headlessly. T020 inspected 47,254 imported building triangles in Central, Admiralty and Wan Chai. No interactive visual or frame-rate test was performed.
- macOS arm64 export: ad-hoc signature valid, app 282 MiB, DMG 233 MiB, verified CRC32 312A03E5. Packaged T007/T018/T019/T020 passed without shader or mesh errors.
