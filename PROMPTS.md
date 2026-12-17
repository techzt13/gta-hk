# GTA HK — Copy-Paste AI Prompts

Ready-to-paste prompts for **Zack's Antigravity** (`/Users/zacktudor/gta-hk`) and **Collaborator's Codex** (`/Applications/Github/gta-hk`).

---

## Wave 3 — Graphics & Visual Overhaul (`T013`–`T016`)

> **Recommended Execution Order (Antigravity):**
> 1. **`T013`**, **`T014`**, and **`T015`** touch separate directories — run them sequentially or in parallel across separate Antigravity chats.
> 2. Run **`T016`** last to add the layered cloud sky, dynamic `ReflectionProbe`, Golden Neon Dusk default mood, and rebuild `GTA_HK.app` + `GTA_HK_macOS.dmg`.

### `T013` — PBR Buildings, Ground-Floor Shopfronts, Roof Masking & Multi-Layer Terrain
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T013-pbr-buildings-terrain-textures.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T013 (`python3 tools/collab/collab.py lock --task T013 --paths tools/textures game/assets/textures game/shaders game/world/environment/materials game/world/environment/time_of_day_controller.gd`), and mark `.collab/tasks/T013-pbr-buildings-terrain-textures.md` `in_progress` / `antigravity`.

Eliminate all flat untextured solid-color GIS blocks and roofs-with-windows bugs:
1. Build `tools/textures/generate_pbr_textures.py` (Python + Pillow + NumPy) generating tileable 1024x1024 PBR albedo/normal/roughness maps in `game/assets/textures/` for: HK mosaic apartment tiles, glass curtain mullions, ground-floor Cantonese shopfront bays, dark tar/gravel roofs, HK sidewalk brick pavers, urban plaza granite, subtropical mountain jungle, cliff rock, and harbour seawall stone.
2. Fix roof masking (`abs(world_normal.y) > 0.7`) across all building shaders so roofs render as dark weathered tar/concrete with rooftop HVAC/gravel detail — NEVER windows.
3. Upgrade ALL 4 building archetypes in `time_of_day_controller.gd::apply_lookdev_materials()` across `LOD0` and `LOD1` (and clean PBR on `LOD2`):
   - `Mat_Building_GlassTower` -> upgraded `parallax_interior.gdshader` with per-building world tint variation, crisp mullions, deep night rooms, and roof mask.
   - `Mat_Building_Highrise` -> `hk_building_facade.gdshader` with PBR mosaic concrete tiles, recessed apartment windows, dark AC units, lit night windows, and glowing ground-floor shopfront arcades.
   - `Mat_Building_Podium` -> commercial stone + illuminated retail storefront bays.
   - `Mat_Building_Lowrise` -> weathered HK tong lau facades with glowing ground-floor shops.
4. Upgrade `Mat_Terrain_Land` with multi-layer triplanar `hk_terrain.gdshader` (urban plaza granite under flat North Shore streets `Y < 22m`, lush subtropical jungle on hills `Y >= 22m`, cliff rock on steep slopes), and upgrade `Mat_Sidewalk` & `Mat_Seawall` with `hk_sidewalk.gdshader`.

Run `python3 tools/textures/generate_pbr_textures.py`, verify via `godot --headless --path game -- --verify-t013` (must print `T013_PBR_WORLD_OK` with zero shader/tangent warnings), mark T013 `done`, unlock, and announce.
```

### `T014` — Articulated 3D Protagonist, Varied HK Pedestrians & Vehicle Visual Polish
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T014-3d-character-peds-vehicle-polish.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T014 (`python3 tools/collab/collab.py lock --task T014 --paths tools/blender_assets/characters game/assets/characters game/entities/player game/entities/pedestrians game/entities/vehicles`), and mark `.collab/tasks/T014-3d-character-peds-vehicle-polish.md` `in_progress` / `antigravity`.

Replace the primitive capsule/sphere player & pedestrians and polish vehicle lighting/motion:
1. Build headless Blender generator `tools/blender_assets/characters/build_characters.py` exporting:
   - `game/assets/characters/hk_protagonist.glb` (~1.78m stylized-realistic protagonist: hair, sunglasses, bomber jacket, jeans, sneakers, named limbs `Hips`, `Torso`, `Head`, `Arm_L`, `Arm_R`, `Leg_L`, `Leg_R`).
   - 3 varied HK pedestrians (`hk_ped_suit.glb`, `hk_ped_casual.glb`, `hk_ped_streetwear.glb`) + rain umbrella mesh.
2. Mount `hk_protagonist.glb` in `game/entities/player/player.tscn` (removing CapsuleMesh/SphereMesh) and add procedural limb animation in `player_controller.gd` for Idle, Walk, Sprint, Jump/Vault, Attack, and seated Driving pose inside `DriverSeat`.
3. Update `pedestrian_manager.gd` to spawn the 3 varied HK pedestrian models with animated walk/run stride and rain umbrellas during rain.
4. Polish `drift_vehicle_controller.gd` & `vehicle_base.tscn`: real `SpotLight3D` headlight beams at night, glowing brake-light bloom, visible spinning/steering wheels, glowing HK Taxi roof sign, flashing red/blue `OmniLight3D` lightbar on Police Cruisers, and drift tire-smoke `GPUParticles3D`.

Run `blender --background --python tools/blender_assets/characters/build_characters.py`, verify via `godot --headless --path game -- --verify-t014` (`T014_CHARACTERS_VEHICLES_OK`), mark T014 `done`, unlock, and announce.
```

### `T015` — Dense HK Street Dressing, Victoria Peak Forest Canopy & Neon Corridors
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T015-dense-hk-streets-trees-neon.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T015 (`python3 tools/collab/collab.py lock --task T015 --paths tools/blender_assets/props game/assets/props game/world/street_dressing.gd game/world/landmark_spawner.gd`), and mark `.collab/tasks/T015-dense-hk-streets-trees-neon.md` `in_progress` / `antigravity`.

Populate bare hills and empty streets with lush Hong Kong hillsides and neon corridors at 60 FPS using `MultiMeshInstance3D`:
1. Build `tools/blender_assets/props/build_props.py` exporting lightweight `.glb` props into `game/assets/props/`: subtropical banyan/palm tree, hillside canopy cluster, curved HK streetlamp, traffic light pole, HK metal pedestrian guardrail, bus shelter, and bamboo scaffolding frame.
2. Build `tools/blender_assets/props/generate_neon_textures.py` (Pillow) generating rich glowing magenta/cyan/gold/jade Cantonese neon sign textures.
3. Build `game/world/street_dressing.gd` scattering via `MultiMeshInstance3D`:
   - 1,500+ hillside trees & forest clusters across Victoria Peak and green slopes (avoiding roads/water).
   - 300+ HK streetlamps, 200+ pedestrian guardrails, 80+ street palms, and 120+ dense overhanging Cantonese neon signs along Central, Wan Chai, and Causeway Bay roads from `traffic_graph.json`.
   - A dynamic pool of 10 `OmniLight3D` light pools tracking the nearest streetlamps & neon clusters around the active player/vehicle at dusk/night.

Generate all props/textures cleanly, verify via `godot --headless --path game -- --verify-t015` (`T015_STREET_DRESSING_OK`), mark T015 `done`, unlock, and announce.
```

### `T016` — Cinematic Sky Clouds, Dynamic Reflections, Dusk Mood & Final Release Rebuild *(Run Last)*
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T016-cinematic-sky-reflections-release.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T016 (`python3 tools/collab/collab.py lock --task T016 --paths game/shaders/hk_sky.gdshader game/world/environment/hk_world_environment.tres game/world/environment/hk_environment_rig.tscn game/scenes/main.gd game/scenes/main.tscn game/ui/menus/menus_controller.gd`), and mark `.collab/tasks/T016-cinematic-sky-reflections-release.md` `in_progress` / `antigravity`.

Tie the Wave 3 visual overhaul together and rebuild the downloadable Mac release:
1. Write `game/shaders/hk_sky.gdshader` with drifting layered Hong Kong coastal clouds (golden-pink backlit at sunset, bright humid noon, starry/neon horizon glow at night).
2. Add a throttled player-following `ReflectionProbe` in `hk_environment_rig.tscn` / `time_of_day_controller.gd` (updating when moving > 50m or when time-of-day shifts significantly) so glass towers, cars, and wet streets reflect real sky/city color.
3. Set default opening mood to 18:25 Golden Neon Dusk (`start_hour = 18.4`, `road_wetness = 0.35`) and tune `AgX` exposure/contrast/bloom + directional shadow bias cleanly.
4. Ensure `street_dressing.gd` and all `T013`–`T015` upgrades are mounted in `main.tscn`, run `--verify-t007`, `--verify-t013`, `--verify-t014`, `--verify-t015`, and `--verify-t016` (`T016_VISUAL_OVERHAUL_OK`) with zero warnings, and rebuild `builds/GTA_HK.app` & `builds/GTA_HK_macOS.dmg` via `./tools/build_mac.sh`.

Mark T016 `done`, unlock, and announce.
```

---

## Completed Milestones `[DONE]`

### Hotfix (`T012`)
- [x] **T012** — Fix macOS Startup "Not Responding" Freeze & Parallax Shader Tangent Warnings (`antigravity`)

### Wave 2 — Playable v1 to macOS `.dmg` Release (`T007`–`T011`)
- [x] **T007** — Main Scene Integration (Playable GTA HK v1) (`antigravity`)
- [x] **T008** — Living City: OSM Traffic, North Shore Trams & Pedestrians (`antigravity`)
- [x] **T009** — Heists, Safehouse Garage & District Takeover Loop (`antigravity`)
- [x] **T010** — Procedural Audio, City Radio & Police Dispatch Voices (`antigravity`)
- [x] **T011** — Kowloon Horizon Skyline, Menus & macOS `.app`/`.dmg` Release (`antigravity`)

### Wave 1 — Foundation (`T001`–`T006`)
- [x] **T001** — Godot 4 Metal 3 Project Bootstrap (`antigravity`)
- [x] **T002** — Real Hong Kong Island 3D Map Pipeline (`antigravity`)
- [x] **T003** — Graphics Look-Dev, Dynamic Day/Sunset/Night & Custom Shaders (`antigravity`)
- [x] **T004** — Headless Blender Hong Kong Vehicle Fleet (`codex`)
- [x] **T005** — Headless Blender Hero Hong Kong Landmarks (`antigravity`)
- [x] **T006** — Third-Person Player, Drift Driving & Wanted/Minimap HUD (`antigravity`)

*(Onboarding prompts for fresh machines are preserved in [COLLAB_SETUP.md](COLLAB_SETUP.md).)*
