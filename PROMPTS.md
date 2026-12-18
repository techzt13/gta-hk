# GTA HK — Copy-Paste AI Prompts

Ready-to-paste prompts for **Zack's Antigravity** (`/Users/zacktudor/gta-hk`) and **Collaborator's Codex** (`/Applications/Github/gta-hk`).

---

## Hotfix / Visual Polish (`T017`)

### `T017` — Fix Floating Roads, Crossing Sidewalks, Giant Sky Beacons & Blown-Out Neon
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T017-road-geometry-beacon-neon-fix.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T017 (`python3 tools/collab/collab.py lock --task T017 --paths tools/map_pipeline game/world/chunks game/shaders/wet_asphalt.gdshader game/shaders/hk_sidewalk.gdshader game/systems/heists game/systems/safehouse game/world/street_dressing.gd tools/blender_assets/props`), and mark `.collab/tasks/T017-road-geometry-beacon-neon-fix.md` `in_progress` / `antigravity`.

Fix all 4 visual defects from the Wave 3 playtest screenshot:
1. Fix floating/skewed roads, sidewalks cutting across junctions & giant yellow stripes:
   - In `tools/map_pipeline/mesh_builder.py` & `dem.py`: raise LOD0 terrain grid resolution from 26 to 65 (~7.8m) and strengthen road carving; add solid -1.5m downward edge skirts along road & sidewalk ribbons so sloped roads never float; lower sidewalk `y_bias` below asphalt (`sidewalk=0.01`, `road=0.06`, trim sidewalk ends 5m from tips) so sidewalks NEVER cut across intersections; stagger road `y_bias` slightly by road hierarchy to stop Z-fighting.
   - In `game/shaders/wet_asphalt.gdshader`: replace thick bright-yellow edge bars with crisp narrow HK lane markings (white dashed center + subtle curb edge) and darker realistic tarmac.
   - In `game/shaders/hk_sidewalk.gdshader`: switch to world-space XZ UVs (`world_pos.xz * 0.45`) with clean neutral HK light-grey granite paving tiles (no smeared red streaks).
   - Re-run `tools/map_pipeline/.venv/bin/python tools/map_pipeline/build_hk_map.py --region central` to regenerate all 65 chunks.
2. Replace giant sky-blocking heist/safehouse domes (`game/systems/heists/heist_manager.gd`, `game/systems/safehouse/safehouse_manager.gd`): replace the huge 3.4m x 16m yellow and 4.2m x 18m green CylinderMesh pillars with sleek ground-level glowing TorusMesh rings (radius 2.6m, tube 0.14m) plus a slim 0.25m vertical beam that fades out completely within 25m of the camera.
3. Fix blown-out white neon signs & road-fork streetlamps (`tools/blender_assets/props/generate_neon_textures.py`, `game/world/street_dressing.gd`): enforce dark charcoal sign backgrounds (`#0B0D14`) with crisp colorful neon tube strokes, lower `emission_energy_multiplier` to 1.15–1.35 tinted by `spec["color"]`, and check `_is_clear_of_roads()` so streetlamps/props never spawn inside intersecting road forks.
4. Rebuild the Mac app via `./tools/build_mac.sh`.

Verify `--verify-t007`, `--verify-t013`, `--verify-t015`, `--verify-t016`, and `--verify-t017` (`T017_ROAD_VISUAL_FIX_OK`) all pass cleanly with zero warnings, mark T017 `done`, unlock, and announce.
```

---

## Completed Milestones `[DONE]`

### Wave 3 — Graphics & Visual Overhaul (`T013`–`T016`) `[DONE]`
- [x] **T013** — PBR Buildings, Ground-Floor Shopfronts, Roof Masking & Multi-Layer Terrain (`antigravity`)
- [x] **T014** — Articulated 3D Protagonist, Varied HK Pedestrians & Vehicle Visual Polish (`antigravity`)
- [x] **T015** — Dense HK Street Dressing, Victoria Peak Forest Canopy & Neon Corridors (`antigravity`)
- [x] **T016** — Cinematic Sky Clouds, Dynamic Reflections, Dusk Mood & Final Release Rebuild (`antigravity`)

### Hotfix (`T012`) `[DONE]`
- [x] **T012** — Fix macOS Startup "Not Responding" Freeze & Parallax Shader Tangent Warnings (`antigravity`)

### Wave 2 — Playable v1 to macOS `.dmg` Release (`T007`–`T011`) `[DONE]`
- [x] **T007** — Main Scene Integration (Playable GTA HK v1) (`antigravity`)
- [x] **T008** — Living City: OSM Traffic, North Shore Trams & Pedestrians (`antigravity`)
- [x] **T009** — Heists, Safehouse Garage & District Takeover Loop (`antigravity`)
- [x] **T010** — Procedural Audio, City Radio & Police Dispatch Voices (`antigravity`)
- [x] **T011** — Kowloon Horizon Skyline, Menus & macOS `.app`/`.dmg` Release (`antigravity`)

### Wave 1 — Foundation (`T001`–`T006`) `[DONE]`
- [x] **T001** — Godot 4 Metal 3 Project Bootstrap (`antigravity`)
- [x] **T002** — Real Hong Kong Island 3D Map Pipeline (`antigravity`)
- [x] **T003** — Graphics Look-Dev, Dynamic Day/Sunset/Night & Custom Shaders (`antigravity`)
- [x] **T004** — Headless Blender Hong Kong Vehicle Fleet (`codex`)
- [x] **T005** — Headless Blender Hero Hong Kong Landmarks (`antigravity`)
- [x] **T006** — Third-Person Player, Drift Driving & Wanted/Minimap HUD (`antigravity`)

*(Onboarding prompts for fresh machines are preserved in [COLLAB_SETUP.md](COLLAB_SETUP.md).)*
