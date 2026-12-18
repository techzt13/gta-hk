# T018 — Fix Car-Exit `W`-Backwards Bug & Upgrade to Real 2K/4K Poly Haven HDRI Skies + Scanned PBR

- **ID:** T018
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/entities/player/player_controller.gd`, `tools/textures/fetch_polyhaven.py`, `game/assets/hdri/`, `game/assets/textures/polyhaven/`, `game/world/environment/`, `game/shaders/wet_asphalt.gdshader`, `game/shaders/hk_sidewalk.gdshader`, `game/shaders/hk_terrain.gdshader`
- **Depends On:** T017

## Goal
1. **Fix the `W`-Goes-Backwards Car-Exit Bug (`game/entities/player/player_controller.gd`):**
   - In `exit_vehicle()`: keep the `Player` node unrotated (`global_rotation = Vector3.ZERO`), transfer the car's heading into `_yaw = vehicle.global_rotation.y`, update `camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)`, and set `visuals.rotation = Vector3(0.0, _yaw, 0.0)`.
   - In `_physics_process()`: compute horizontal movement directly from `camera_pivot.global_transform.basis` flattened to XZ (`fwd = -camera_pivot.global_transform.basis.z` with `y = 0`, normalized; `right = camera_pivot.global_transform.basis.x` with `y = 0`, normalized) so pressing `W` **always** moves in the direction the camera faces, regardless of car rotation at exit.
2. **Replace Synthetic Skies & Ground Textures with Real CC0 Poly Haven Assets (`tools/textures/fetch_polyhaven.py`):**
   - Query Poly Haven's free open API (`https://api.polyhaven.com/files/<asset_id>`, zero login/API key required) to download:
     - 3 real photographed 2K EXR/HDR skies (bright day, golden sunset, urban night/dusk) into `game/assets/hdri/`.
     - Real 2K scanned PBR texture sets (asphalt, concrete paving tiles, weathered concrete, granite rock, forest ground) into `game/assets/textures/polyhaven/`.
   - Wire `PanoramaSkyMaterial` (blending/switching cleanly across Day/Sunset/Night in `time_of_day_controller.gd` + refreshing `ReflectionProbe`) so lighting and reflections come from real photographed HDR skies.
   - Wire the scanned Poly Haven PBR albedo/normal/roughness maps into `wet_asphalt.gdshader`, `hk_sidewalk.gdshader`, and `hk_terrain.gdshader`.
3. **Rebuild Mac App:** Run `./tools/build_mac.sh`.

## Acceptance Criteria
1. `godot --headless --path game -- --verify-t018` enters a car rotated 180° (`PI`), exits it, simulates pressing `W` (`move_forward`), asserts `dot(move_dir, camera_forward_xz) > 0.95`, and verifies all Poly Haven HDRIs & PBR textures load with zero errors (`T018_CAR_EXIT_AND_PBR_OK`).
2. `./tools/build_mac.sh` succeeds cleanly.
