# T030 — Investigate signage, mountain rendering and pause menu

- **ID:** T030
- **Status:** blocked
- **Blocker:** Source repairs verified. Exact historical sign, ridge and brown driving surface still need a route, saved position or unpaused location reference.
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/world/street_dressing.gd`, `game/world/landmark_spawner.gd`, `game/world/street_supports.json`, `game/world/chunks`, `game/world/environment/time_of_day_controller.gd`, `game/shaders/hk_terrain.gdshader`, `game/assets/textures/polyhaven/{forest,cliff,plaza}_*.jpg.import`, `tools/map_pipeline/mesh_builder.py`, `tools/map_pipeline/build_hk_map.py`, `tools/map_pipeline/frontages.py`, `game/ui/menus/menus_root.tscn`, `docs/research/T030-signs-terrain.md`, `.collab/tasks/T030-signs-terrain.md`

Local screenshot references on Zack’s Mac only (do not commit): `/Users/zacktudor/.gemini/antigravity/brain/93e73952-56a5-49e3-8136-d71c5c8e1e93/.user_uploaded/` — `media_1797676731367_b205c6a1.jpg` (sign/hills), `media_1797676853348_c3f9baa0.jpg` (paused, not an unobstructed driving view). Inspect originals. These are investigation leads, not confirmed diagnoses. Lock only required files, expand before other edits.

1. Match the sign to the actual instance, inspect geometry, UVs, emission and mounting. Neon boxes currently sampled from curbs do not require walls. Require plausible storefront supports, clearance, correct text orientation and visibility. Skip unsupported placements. Distinguish neon from markers.
2. Compare mountain silhouette and surfaces at all three LODs (65, 17, 7 samples per 500 m side). Inspect seams, stretched slope textures, unnatural elevation spikes and transitions. Preserve natural ridgelines, repaired street elevations, roads and traffic. Test any regenerated outputs in isolation first.
3. Screenshot 2 shows the pause menu (“PAUSED — HONG KONG ISLAND”, “Resume [Esc]”). It predates the T029 help text. Compare the paused and resumed views from the same position; inspect legibility, centering and readability over the game. Do not infer a camera fault from the overlay or edit the chase camera without separate evidence.
4. Record matched street-level before/after renders, a moving camera across a chunk boundary, performance impact, and regression checks T007/T011/T018/T019/T020. Keep any unreproduced issue open. Preserve T025 M1 candidate.

## Source handoff · 19 December 2026

[Shared investigation](../../docs/research/T030-signs-terrain.md) · [Local matched Metal captures](file:///Users/zacktudor/.gemini/antigravity/brain/fe64f00f-efa0-4658-a5b0-e17418a59a1a/t030-verification.md)

- Inspected both originals. Reproduced the gold sign crop on Central batch 3 instance 0, not a unique match among 190. Corrected atlas UVs, emission, mount clearance and both viewing directions. Verified 681 supports, including 18 landmark signs. No marker edits.
- Rebuilt the two coarse terrain levels in isolation. Measured zero height mismatch on 112 borders × 9 level pairs after repair. LOD0, graph, manifest and all non-terrain mesh geometry preserved. 9,525/9,525 road probes hit. Anchored hillside trees at their actual terrain positions. Isolated far ridge mean error 15.18 → 2.14 px; some distant color change remains. Matched 281-frame sweep across X=500: median 49.14 → 33.32 ms (single M3 pair, not M1).
- Improved pause panel contrast, spacing and current help. Esc tested stationary and driving through Central at 64.96 km/h. Same paused pose between builds, unchanged over ten draws, no panel after resume. No independent chase-camera defect reproduced. T007/T011/T013/T015/T017/T018/T019/T020 passed. No shared build or publication.
- Second pass: a mesh-ID render traced brown striping beside the Central taxi to exposed terrain. Added missing terrain normals to all 195 GLBs, unchanged positions/faces across 1,121 meshes relative to seam fix. Enabled mipmaps for nine ground maps and reduced forest repetition. Replayed the same Metal and regression tests. Largest mean channel difference across the near/far ridge crop fell from 45 to 10/255. Independent visual recheck of remaining tiling and faceting unavailable.
- Open: original locations, older brown ground and any obstruction persisting after resume. Recheck with coordinates or a route; do not infer a camera fault.
