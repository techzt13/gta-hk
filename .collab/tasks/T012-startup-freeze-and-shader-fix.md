# T012 — Fix Startup Hang ("Not Responding") & Parallax Shader Tangent Warnings

- **ID:** T012
- **Status:** todo
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/world/world_streamer.gd`, `game/world/environment/hk_world_environment.tres`, `game/world/environment/time_of_day_controller.gd`, `game/shaders/parallax_interior.gdshader`, `game/ui/menus/menus_controller.gd`, `game/scenes/main.gd`
- **Depends On:** T011

## Root Causes Diagnosed
Profiling `builds/GTA_HK.app` (`sample` + `--verbose`) revealed two issues causing the 8–15s "Not Responding" startup freeze on macOS:
1. `hk_world_environment.tres` enables `sdfgi_enabled = true` (4 cascades, `0.4` cell size) + `volumetric_fog_enabled = true` on Frame 1 while `world_streamer.gd` simultaneously bursts all 65 chunks (`max_loads_per_frame = 4`, `max_in_flight_loads = 6`), blocking the main thread with Metal shader compilation, SDFGI voxelization, and `LOD0` physics mesh creation.
2. `game/shaders/parallax_interior.gdshader` uses `TANGENT` / `BINORMAL`, which triggers dozens of runtime warnings on chunk `.glb` meshes that lack `ARRAY_TANGENT`.

## Goal
1. **Frame-Budgeted Streaming (`world_streamer.gd`):**
   - Set `max_loads_per_frame = 1` and `max_in_flight_loads = 2`, and cap instantiation to at most `1` completed chunk per frame.
   - Sort queue strictly by distance so closest Central `LOD0` chunks load first, and defer distant `LOD2` chunks until after the first 10 rendered frames so the Title Screen appears and responds in **< 1 second**.
2. **Instant-Boot Default Graphics Preset (`hk_world_environment.tres` & `menus_controller.gd`):**
   - Default startup preset to `Medium` (`ssr_enabled = true`, `ssao_enabled = true`, `glow_enabled = true`, `sdfgi_enabled = false`, `volumetric_fog_enabled = false`) for instant 60 FPS startup on Apple Silicon M3; keep `High` (SDFGI + Volumetric Fog) selectable in the Graphics Preset toggle.
3. **Eliminate Tangent Warnings (`parallax_interior.gdshader` & `time_of_day_controller.gd`):**
   - Compute wall tangent/bitangent basis analytically in `parallax_interior.gdshader` from `NORMAL` (world/object triplanar wall basis) instead of reading vertex `TANGENT`/`BINORMAL`, and skip applying the parallax shader on distant `LOD2` chunks.
4. **Rebuild Mac Release Bundle:**
   - Run `./tools/build_mac.sh` so `builds/GTA_HK.app` and `builds/GTA_HK_macOS.dmg` include the fix.

## Acceptance Criteria
1. Launching `builds/GTA_HK.app` opens an interactive Title Screen in < 2 seconds with zero macOS "Not Responding" state.
2. `godot --headless --path game -- --verify-t007` and `--verify-t011` pass with **zero** `parallax_interior.gdshader` tangent warnings (`T012_STARTUP_FIX_OK`).
3. `./tools/build_mac.sh` completes cleanly.
