# T019 — Replace Roblox Cars & Protagonist with Tripo 3D Pro Sculpted Models

- **ID:** T019
- **Status:** todo
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/blender_assets/tripo_postprocess.py`, `game/assets/vehicles/`, `game/assets/characters/`, `game/entities/player/`, `game/entities/vehicles/`
- **Depends On:** T018

## Goal
Replace the blocky primitive-built vehicles and protagonist with sculpted, PBR-textured **Tripo 3D Pro** `.glb` models using the installed `tripo-3d` plugin (`tripo-3d_tripo` MCP server).

### Mandatory Tripo 3D Workflow
- Read `/Users/zacktudor/.gemini/config/plugins/tripo-3d/skills/tripo-3d/SKILL.md` before calling any Tripo tool.
- Always call `tripo_plan`, disclose credits/parameters, and obtain Zack's **explicit confirmation** before every paid Tripo step (start worded prompts with `tripo_generate_image` unless Zack explicitly asks to skip concept images; explicitly pass `pbr: true` only when confirmed).
- Reconcile actual credit usage via `tripo_usage`.

### Hero Asset Batch
1. `HK_Urban_Taxi.glb` — Iconic red-and-silver Toyota Crown Comfort Hong Kong Urban Taxi with roof "TAXI" sign.
2. `Green_Minibus.glb` — Iconic cream-and-green Hong Kong 19-seat Public Light Bus.
3. `JDM_Street_Tuner.glb` — Sleek 1990s/2000s JDM midnight street-drift coupe.
4. `HK_Police_Cruiser.glb` — Hong Kong Police Force white/blue/red patrol sedan with roof lightbar.
5. `hk_protagonist.glb` — Realistic-stylized Hong Kong streetwear protagonist (`t_pose` + `tripo_rig` `"v3.0"` + animations if confirmed).

### Blender Normalization & Godot Integration (`tools/blender_assets/tripo_postprocess.py`)
- Normalize every downloaded Tripo `.glb` to `docs/INTERFACES.md`: `1.0 = 1m`, `-Z` forward, `+Y` up, bottom-center pivot `Y = 0`.
- Attach required vehicle child anchors (`Chassis`, `Wheel_FL`, `Wheel_FR`, `Wheel_RL`, `Wheel_RR`, `Headlight_L`, `Headlight_R`, `Taillight_L`, `Taillight_R`, `DriverSeat`) so `DriftVehicleController` drives and seats seamlessly.
- Mount `hk_protagonist.glb` into `game/entities/player/player.tscn` and `player_controller.gd`.
- Rebuild `builds/GTA_HK.app` + `builds/GTA_HK_macOS.dmg` via `./tools/build_mac.sh`.

## Acceptance Criteria
1. Tripo credits reconciled via `tripo_usage`; all normalized `.glb`s load cleanly in Godot via `--verify-t019` (`T019_TRIPO_ASSETS_OK`) with intact `DriverSeat` / wheel / light anchors.
2. `./tools/build_mac.sh` succeeds cleanly.
