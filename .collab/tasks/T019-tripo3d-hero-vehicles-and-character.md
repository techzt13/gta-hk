# T019 — Replace Cars & Protagonist with Tripo Studio Web Pro Models (`incoming_tripo/`)

- **ID:** T019
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/blender_assets/tripo_postprocess.py`, `game/assets/vehicles/`, `game/assets/characters/`, `game/entities/player/`, `game/entities/vehicles/`
- **Depends On:** T018

## Goal
Replace the blocky primitive-built vehicles and protagonist using sculpted, PBR-textured `.glb` exports downloaded from **Tripo Studio Web Pro** into `incoming_tripo/` (**zero paid Tripo API MCP calls**).

### 1. Headless Blender Post-Processor (`tools/blender_assets/tripo_postprocess.py`)
Scan `incoming_tripo/*.glb` and process any matching assets (`HK_Urban_Taxi.glb`, `Green_Minibus.glb`, `JDM_Street_Tuner.glb`, `HK_Police_Cruiser.glb`, `hk_protagonist.glb`):
- **Incremental:** Only overwrite target `.glb`s in `game/assets/vehicles/` or `game/assets/characters/` for filenames actually present in `incoming_tripo/` (leave existing models untouched for any files not dropped yet).
- **Scale & Orientation Normalization (`docs/INTERFACES.md`):**
  - Align longest horizontal vehicle dimension along `-Z` forward (front bumper at `-Z`, `+Y` up, bottom-center pivot `Y = 0.0`).
  - Scale to realistic Hong Kong dimensions: `HK_Urban_Taxi` `4.6 m`, `Green_Minibus` `6.8 m`, `JDM_Street_Tuner` `4.5 m`, `HK_Police_Cruiser` `4.7 m`, `hk_protagonist` `1.78 m` height.
- **Mesh Budget, Texture Compression & PBR Preservation:**
  - All 5 source `.glb` models are staged in `incoming_tripo/` (the 4 vehicles are `164–179 MB` raw; protagonist is `8.3 MB`).
  - Preserve all Tripo PBR albedo/normal/roughness/metallic textures cleanly.
  - Decimate meshes safely down to `<= 30,000` triangles per vehicle and `<= 25,000` triangles for `hk_protagonist` while preserving UVs and PBR materials.
  - Downscale embedded textures to max `2048×2048` albedo / `1024×1024` normal & ORM and export glTF with `export_image_format='JPEG'` (`export_image_quality=85`) so each processed game-ready `.glb` in `game/assets/` is `< 15 MB` (60 FPS on Apple Silicon M3 + GitHub 100 MB limit friendly).
- **Vehicle Anchors (`Chassis`, Wheels, Lights, RHD `DriverSeat`):**
  - Attach required child nodes (`Chassis`, `Wheel_FL`, `Wheel_FR`, `Wheel_RL`, `Wheel_RR`, `Headlight_L`, `Headlight_R`, `Taillight_L`, `Taillight_R`, and right-hand-drive Hong Kong `DriverSeat` inside cabin) computed accurately from the vehicle's bounding box so `DriftVehicleController` works out of the box.
- **Rigged Protagonist (`hk_protagonist.glb`):**
  - Preserve Tripo's `Skeleton3D` / armature if rigged; wire smooth idle/walk/sprint/jump/drive bone or root motion in `game/entities/player/player.tscn` and `player_controller.gd` (with graceful fallback if unrigged).

### 2. Godot Re-Import, Verification & Mac Rebuild
- Run `godot --headless --path game --import --quit`.
- Add `--verify-t019` check verifying all vehicles in `game/assets/vehicles/` and `hk_protagonist.glb` load cleanly with valid `DriverSeat` / wheel / light anchors and printing `T019_TRIPO_ASSETS_OK`.
- Rebuild `builds/GTA_HK.app` + `builds/GTA_HK_macOS.dmg` via `./tools/build_mac.sh`.

## Acceptance Criteria
1. `blender --background --python tools/blender_assets/tripo_postprocess.py` processes all files in `incoming_tripo/` cleanly without destroying PBR materials or armature bones.
2. `godot --headless --path game -- --verify-t019` prints `T019_TRIPO_ASSETS_OK` with zero errors, and `./tools/build_mac.sh` succeeds cleanly.
