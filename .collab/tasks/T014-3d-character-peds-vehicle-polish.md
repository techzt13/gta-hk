# T014 — Articulated 3D Protagonist, Varied HK Pedestrians & Vehicle Visual Polish

- **ID:** T014
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/blender_assets/characters/`, `game/assets/characters/`, `game/entities/player/`, `game/entities/pedestrians/`, `game/entities/vehicles/`
- **Depends On:** T012

## Goal
Replace the primitive capsule/sphere player and basic pedestrians with articulated 3D Blender models, and polish HK vehicle lighting & motion visuals:
1. **Headless Blender Character Generator (`tools/blender_assets/characters/build_characters.py`):**
   - Export `game/assets/characters/hk_protagonist.glb` (~1.78 m stylized-realistic protagonist: hair, sunglasses, leather bomber jacket, jeans, sneakers, with articulated named child limbs `Hips`, `Torso`, `Head`, `Arm_L`, `Arm_R`, `Leg_L`, `Leg_R`).
   - Export 3 varied Hong Kong pedestrian `.glb`s (`hk_ped_suit.glb`, `hk_ped_casual.glb`, `hk_ped_streetwear.glb`) plus an optional umbrella node/mesh visible during rain.
2. **Player Visuals & Procedural Limb Animation (`game/entities/player/player.tscn` & `player_controller.gd`):**
   - Mount `hk_protagonist.glb` in `player.tscn` (removing the primitive `CapsuleMesh`/`SphereMesh`).
   - Animate limbs cleanly for Idle breathing, Walk, Sprint, Jump/Vault, Attack punch, and seated Driving pose (aligning hands/torso cleanly inside `DriverSeat`).
3. **Varied Animated Pedestrians (`game/entities/pedestrians/pedestrian_manager.gd`):**
   - Spawn the 3 varied HK pedestrian `.glb`s with animated walk/run stride cycles and rain umbrellas when `rain_intensity > 0.2`.
4. **Vehicle Visual & Lighting Polish (`game/entities/vehicles/drift_vehicle_controller.gd` & `vehicle_base.tscn`):**
   - Add real `SpotLight3D` headlight beams projecting forward at dusk/night (toggled with `L`), glowing brake/tail-light bloom, visible spinning & front-steering wheels, glowing red/amber HK Urban Taxi roof sign, flashing red/blue `OmniLight3D` lightbar on Police Cruisers, and drift tire-smoke `GPUParticles3D`.

## Acceptance Criteria
1. `blender --background --python tools/blender_assets/characters/build_characters.py` exports all 4 character `.glb` files cleanly.
2. `godot --headless --path game -- --verify-t014` verifies protagonist + 3 pedestrian models + vehicle headlight/smoke/wheel polish with zero errors (`T014_CHARACTERS_VEHICLES_OK`).
