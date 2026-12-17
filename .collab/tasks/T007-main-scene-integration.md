# T007 — Main Scene Integration (Playable GTA HK v1)

- **ID:** T007
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/scenes/main.tscn`, `game/scenes/main.gd`, `game/world/landmark_spawner.gd`
- **Depends On:** T001, T002, T003, T004, T005, T006

## Goal
Wire all completed Wave 1 modules into `game/scenes/main.tscn` so launching Godot opens directly into playable **GTA HK** on the real Hong Kong Island map:
1. Mount `res://world/environment/hk_environment_rig.tscn` (Day/Sunset/Night cycle, rain particles centered above the active player/vehicle, and 24 km Victoria Harbour ocean).
2. Mount `WorldStreamer` (`res://world/world_streamer.gd`), targeting the active player/vehicle (updating dynamically when entering/exiting vehicles), and verify `LOD0` terrain/road/building colliders on Physics Layers 1 (`WorldTerrain`) and 2 (`WorldBuildings`) so characters and cars never fall through terrain.
3. Build `game/world/landmark_spawner.gd` to load `res://assets/landmarks/landmarks_manifest.json` (all 6 hero landmarks at `local_pos` + `rotation_y_deg`) and scatter overhanging Cantonese neon signs (`Neon_Sign_Arch_Gold.glb`, `Neon_Sign_Corner_Cyan.glb`, `Neon_Sign_Vertical_Pink.glb`) along Central, Wan Chai, and Causeway Bay street corridors; connect `EventBus.time_of_day_changed` to modulate `Mat_NightWindows` / `Mat_NeonAccent` emissive strength at sunset/night.
4. Spawn `Player` (`res://entities/player/player.tscn`) and 4 drivable HK vehicles (`HK_Urban_Taxi`, `JDM_Street_Tuner`, `Green_Minibus`, `HK_Police_Cruiser` via `res://entities/vehicles/vehicle_base.tscn`) grounded on Central road elevation near origin `(0, 0, 0)` (using `traffic_graph.json` + downward terrain raycast after initial chunks finish loading).
5. Mount `PolicePursuitManager` and `GameHUD` (`res://ui/game_hud.tscn`), disable the bootstrap `OverviewCamera`, and add playtest hotkeys (`T` cycle time-of-day, `R` toggle rain, `F5` safe road respawn, `K` add +1 wanted star).

## Acceptance Criteria
1. `godot --headless --path game -- --verify-t007` boots `main.tscn`, streams Central chunks, spawns all 6 landmarks + player + 4 grounded vehicles + HUD + environment rig with zero errors, and prints `T007_INTEGRATION_OK`.
2. Launching `godot --path game` opens directly into a smooth third-person playable Central Hong Kong Island world where you can walk, hijack any of the 4 HK cars with `F`, drift with `Space`, and trigger police chases.
