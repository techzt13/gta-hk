# GTA HK — Copy-Paste AI Prompts

Ready-to-paste prompts for **Zack's Antigravity** (`/Users/zacktudor/gta-hk`) and **Collaborator's Codex** (`/Applications/Github/gta-hk`).

---

## Wave 4 — Real Assets, Tripo Web Pro & City Upgrade (`T019`–`T020`)

> **Recommended Execution Order (Antigravity):**
> 1. Download your Tripo Studio Web Pro `.glb` models into `/Users/zacktudor/gta-hk/incoming_tripo/` (see [incoming_tripo/README.md](incoming_tripo/README.md) for exact filenames & prompts).
> 2. Run **`T019`** below — normalizes your Tripo `.glb`s in Blender, wires wheels/lights/HK right-hand seats/rigging into Godot, and rebuilds `GTA_HK.app`.
> 3. Run **`T020`** last — upgrades Central/Wan Chai buildings using official Hong Kong Lands Dept 3D Visualisation Map (`Open3Dhk`) textured meshes / multi-tier tower geometry and builds the final `.dmg`.

### `T019` — Import & Rig Tripo Studio Web Pro Models (`incoming_tripo/`) *(Zero Extra API Spend)*
```text
Follow AGENTS.md, docs/INTERFACES.md, incoming_tripo/README.md, and .collab/tasks/T019-tripo3d-hero-vehicles-and-character.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T019 (`python3 tools/collab/collab.py lock --task T019 --paths tools/blender_assets/tripo_postprocess.py game/assets/vehicles game/assets/characters game/entities/player game/entities/vehicles`), and mark `.collab/tasks/T019-tripo3d-hero-vehicles-and-character.md` `in_progress` / `antigravity`.

Do NOT call any Tripo MCP API tools — all 5 Tripo Studio Web Pro `.glb` models are already staged in `incoming_tripo/` (`HK_Urban_Taxi.glb` 178M, `Green_Minibus.glb` 164M, `JDM_Street_Tuner.glb` 178M, `HK_Police_Cruiser.glb` 179M, `hk_protagonist.glb` 8.3M):
1. Write `tools/blender_assets/tripo_postprocess.py` (headless Blender Python) to process all 5 `.glb` files from `incoming_tripo/` into `game/assets/vehicles/` and `game/assets/characters/`:
   - Normalize scale and orientation to `docs/INTERFACES.md`: `1.0 = 1m`, `-Z` forward (auto-detect front/longest horizontal car axis aligned along `-Z`), `+Y` up, bottom-center pivot `Y = 0.0`, scaled to real HK sizes (`HK_Urban_Taxi` 4.6m, `Green_Minibus` 6.8m, `JDM_Street_Tuner` 4.5m, `HK_Police_Cruiser` 4.7m, `hk_protagonist` 1.78m height).
   - Preserve Tripo PBR textures/materials cleanly, decimate meshes safely down to `<= 30,000` triangles per vehicle (`<= 25,000` for protagonist) preserving UVs, downscale embedded textures to max `2048x2048` albedo / `1024x1024` normal & ORM, and export glTF with `export_image_format='JPEG'` (`export_image_quality=85`) so every game-ready `.glb` in `game/assets/` is `< 15 MB`.
   - For vehicles: attach `Chassis`, `Wheel_FL/FR/RL/RR`, `Headlight_L/R`, `Taillight_L/R`, and right-hand-drive `DriverSeat` anchors so `DriftVehicleController` works seamlessly.
   - For `hk_protagonist.glb`: preserve Tripo's `Skeleton3D` / armature if rigged and update `game/entities/player/player.tscn` + `player_controller.gd` so both rigged animations/bones and graceful fallback work cleanly.
2. Run `blender --background --python tools/blender_assets/tripo_postprocess.py`, confirm every output `.glb` is `< 15 MB`, re-import in Godot (`godot --headless --path game --import --quit`), verify `--verify-t019` (`T019_TRIPO_ASSETS_OK`) + `--verify-t007`, and rebuild `builds/GTA_HK.app` + `builds/GTA_HK_macOS.dmg` via `./tools/build_mac.sh`.

Mark T019 `done`, unlock, and announce.
```

### `T020` — Official Hong Kong Textured 3D City Upgrade (`Open3Dhk`) & Final Release
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T020-real-hk-3d-city-and-release.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T020 (`python3 tools/collab/collab.py lock --task T020 --paths tools/map_pipeline game/world/chunks game/assets/landmarks`), and mark `.collab/tasks/T020-real-hk-3d-city-and-release.md` `in_progress` / `antigravity`.

Upgrade Central & Wan Chai city buildings from simple extruded footprints to real Hong Kong architectural detail:
1. Build `tools/map_pipeline/fetch_open3dhk.py` to fetch and convert official Hong Kong Lands Department 3D Visualisation Map / Open3Dhk textured 3D tiles (`portal.csdi.gov.hk` / `data.gov.hk` Cesium 3D Tiles or glTF/OBJ tiles) for the Central–Admiralty–Wan Chai core into our `500m × 500m` `LOD0` chunks. Where any tile isn't directly downloadable over open HTTP, upgrade `mesh_builder.py` building geometry with stepped tower setbacks, podium overhangs, rooftop penthouses/cooling towers/helipads, and recessed ground-floor arcades.
2. Ensure `--region island` remains cleanly supported in `build_hk_map.py`.
3. Run the full verification suite (`--verify-t007`, `--verify-t018`, `--verify-t019`, `--verify-t020` -> `T020_REAL_HK_RELEASE_OK`) and rebuild `builds/GTA_HK.app` + `builds/GTA_HK_macOS.dmg` via `./tools/build_mac.sh`.

Mark T020 `done`, unlock, and announce.
```

---

## Completed Milestones `[DONE]`

### Wave 4 Progress (`T018`) `[DONE]`
- [x] **T018** — Fix Car-Exit `W`-Backwards Bug & Upgrade to Real 2K/4K Poly Haven HDRI Skies + Scanned PBR (`antigravity`)

### Visual Hotfix (`T017`) `[DONE]`
- [x] **T017** — Fix Road/Sidewalk Geometry, Giant Beacons, Blown-Out Neon & Streetlamp Clearance (`antigravity`)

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
