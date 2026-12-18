# GTA HK — Copy-Paste AI Prompts

Ready-to-paste prompts for **Zack's Antigravity** (`/Users/zacktudor/gta-hk`) and **Collaborator's Codex** (`/Applications/Github/gta-hk`).

---

## Wave 4 — Real Assets, Tripo 3D Pro & Car-Exit Fix (`T018`–`T020`)

> **Recommended Execution Order (Antigravity):**
> 1. Run **`T018`** first — fixes the `W`-backwards car-exit bug and upgrades skies & roads to real 2K Poly Haven photographed HDRIs + scanned PBR textures.
> 2. Run **`T019`** next — uses your installed **Tripo 3D Pro** plugin (`tripo-3d_tripo`) to replace the blocky cars and protagonist with sculpted `.glb` models (the agent will ask your credit confirmation before running Tripo jobs).
> 3. Run **`T020`** last — upgrades Central/Wan Chai buildings using official Hong Kong Lands Dept 3D Visualisation Map (`Open3Dhk`) textured meshes / multi-tier tower geometry and builds the final `.dmg`.

### `T018` — Fix Car-Exit `W`-Backwards Bug & Install Real 2K Poly Haven HDRI Skies + Scanned PBR *(Run First!)*
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T018-car-exit-fix-and-polyhaven-pbr.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T018 (`python3 tools/collab/collab.py lock --task T018 --paths game/entities/player/player_controller.gd tools/textures/fetch_polyhaven.py game/assets/hdri game/assets/textures/polyhaven game/world/environment game/shaders/wet_asphalt.gdshader game/shaders/hk_sidewalk.gdshader game/shaders/hk_terrain.gdshader`), and mark `.collab/tasks/T018-car-exit-fix-and-polyhaven-pbr.md` `in_progress` / `antigravity`.

Fix the W-backwards car-exit bug and upgrade skies + ground textures from synthetic shaders to real CC0 photographed Poly Haven assets:
1. Fix `W` walking backwards on car exit (`game/entities/player/player_controller.gd`):
   - In `exit_vehicle()`, keep the `Player` node rotation zeroed (`global_rotation = Vector3.ZERO`), transfer the vehicle heading into `_yaw = vehicle.global_rotation.y`, update `camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)`, and set `visuals.rotation = Vector3(0.0, _yaw, 0.0)`.
   - In `_physics_process()`, compute movement strictly from `camera_pivot.global_transform.basis` flattened onto the XZ plane so `W` ALWAYS moves forward in the camera direction regardless of vehicle heading.
2. Fetch real CC0 2K Poly Haven assets (`tools/textures/fetch_polyhaven.py` using `https://api.polyhaven.com/files/<id>`):
   - Download 3 real 2K HDR/EXR skies (day, sunset, urban night/dusk) into `game/assets/hdri/` and wire `PanoramaSkyMaterial` into `time_of_day_controller.gd` + `hk_world_environment.tres` (refreshing `ReflectionProbe`).
   - Download 2K scanned PBR texture sets (asphalt, concrete paving tiles, weathered concrete, granite rock, forest ground) into `game/assets/textures/polyhaven/` and wire them into `wet_asphalt.gdshader`, `hk_sidewalk.gdshader`, and `hk_terrain.gdshader`.
3. Run `./tools/build_mac.sh` to rebuild `GTA_HK.app` & `GTA_HK_macOS.dmg`.

Verify via `godot --headless --path game -- --verify-t018` (must test entering/exiting a 180-deg rotated car and pressing W forward + HDRI/PBR loads, printing `T018_CAR_EXIT_AND_PBR_OK`), mark T018 `done`, unlock, and announce.
```

### `T019` — Replace Cars & Protagonist with Tripo 3D Pro Sculpted Models
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T019-tripo3d-hero-vehicles-and-character.md.
Read `/Users/zacktudor/.gemini/config/plugins/tripo-3d/skills/tripo-3d/SKILL.md` carefully BEFORE calling any Tripo tool.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T019 (`python3 tools/collab/collab.py lock --task T019 --paths tools/blender_assets/tripo_postprocess.py game/assets/vehicles game/assets/characters game/entities/player game/entities/vehicles`), and mark `.collab/tasks/T019-tripo3d-hero-vehicles-and-character.md` `in_progress` / `antigravity`.

Replace the blocky primitive vehicles and protagonist using my installed Tripo 3D Pro plugin (`tripo-3d_tripo`):
1. First check `tripo_balance`, then follow the Tripo 3D skill workflow strictly (plan with `tripo_plan`, disclose credits, get my explicit confirmation before every paid Tripo call, and ask me whether to preview concept images or generate directly with PBR enabled) for:
   - `HK_Urban_Taxi.glb` (red-and-silver Toyota Crown Comfort Hong Kong taxi with roof TAXI sign)
   - `Green_Minibus.glb` (cream-and-green Hong Kong 19-seat Public Light Bus)
   - `JDM_Street_Tuner.glb` (sleek 90s/2000s JDM street drift coupe)
   - `HK_Police_Cruiser.glb` (Hong Kong Police Force white/blue/red patrol sedan with roof lightbar)
   - `hk_protagonist.glb` (Hong Kong streetwear protagonist in T-pose, rigged via `tripo_rig` v3.0)
2. Write `tools/blender_assets/tripo_postprocess.py` (headless Blender) to normalize each downloaded Tripo `.glb` to `docs/INTERFACES.md` (`1.0 = 1m`, `-Z` forward, `+Y` up, `Y = 0` bottom-center pivot), attach required vehicle child nodes (`Chassis`, `Wheel_FL/FR/RL/RR`, `Headlight_L/R`, `Taillight_L/R`, `DriverSeat`), and mount the rigged `hk_protagonist.glb` in `player.tscn` / `player_controller.gd`.
3. Rebuild `builds/GTA_HK.app` + `builds/GTA_HK_macOS.dmg` via `./tools/build_mac.sh`.

Verify via `godot --headless --path game -- --verify-t019` (`T019_TRIPO_ASSETS_OK`) and reconcile credits via `tripo_usage`, then mark T019 `done`, unlock, and announce.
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
