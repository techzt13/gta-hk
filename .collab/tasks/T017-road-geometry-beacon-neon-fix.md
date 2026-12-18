# T017 — Fix Road/Sidewalk Geometry, Giant Beacons, Blown-Out Neon & Streetlamp Clearance

- **ID:** T017
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/map_pipeline/mesh_builder.py`, `tools/map_pipeline/dem.py`, `game/world/chunks/`, `game/shaders/wet_asphalt.gdshader`, `game/shaders/hk_sidewalk.gdshader`, `game/systems/heists/heist_manager.gd`, `game/systems/safehouse/safehouse_manager.gd`, `game/world/street_dressing.gd`, `tools/blender_assets/props/generate_neon_textures.py`
- **Depends On:** T016

## Goal
Fix all 4 glaring visual defects observed in the Wave 3 playtest screenshot:

1. **Fix Floating/Skewed Roads, Sidewalks Cutting Across Junctions & Giant Yellow Stripes (`mesh_builder.py`, `dem.py`, `wet_asphalt.gdshader`, `hk_sidewalk.gdshader`):**
   - Increase `LOD0` terrain grid resolution (`26` → `65`, ~7.8 m spacing) and strengthen `carve_roads_into_grid` so terrain conforms tightly beneath roads without poking through asphalt or leaving floating ramps on slopes.
   - Add solid downward **edge skirts** (`-1.5 m` vertical drop along left & right road and sidewalk edges) so sloped hillside roads never appear as floating paper strips.
   - Lower sidewalk `y_bias` slightly below road asphalt (`sidewalk y_bias = 0.01`, `road y_bias = 0.06`, and trim sidewalk ends `5 m` from polyline tips) so sidewalks **never** slice across intersections over the asphalt.
   - Offset road `y_bias` slightly by hierarchy (`motorway/trunk > primary > secondary > tertiary > residential/service` by `0.01 m` steps) to stop Z-fighting at overlapping junctions.
   - In `game/shaders/wet_asphalt.gdshader`: replace the thick bright-yellow edge bars (`abs(UV.x - 0.06)`) with crisp narrow Hong Kong lane markings (`0.12 m` white dashed center line + subtle `0.08 m` muted curb lines) and darker realistic tarmac.
   - In `game/shaders/hk_sidewalk.gdshader`: use **world-space XZ UVs** (`world_pos.xz * 0.45`) with clean neutral Hong Kong light-grey concrete/granite paving tiles (eliminating stretched dark-red smeared stripes).
   - Regenerate all 65 chunks via `tools/map_pipeline/.venv/bin/python tools/map_pipeline/build_hk_map.py --region central`.

2. **Replace Giant Translucent Yellow/Green Sky-Blocking Beacons (`heist_manager.gd`, `safehouse_manager.gd`):**
   - Replace the massive `3.4m × 16m` yellow and `4.2m × 18m` green `CylinderMesh` pillars with sleek **GTA-style ground-level glowing rings** (`TorusMesh` lying flat on the road, radius `2.6 m`, tube `0.14 m`) plus a slim `0.25 m`-wide vertical marker beam that **fades out completely** within `25 m` of the camera/player so it never fills the sky.

3. **Fix Blinding Solid-White Neon Signs & Streetlamps Inside Roads (`generate_neon_textures.py`, `street_dressing.gd`):**
   - Ensure neon sign textures use a dark charcoal metallic background (`#0B0D14`) with crisp, legible colorful neon tube strokes (magenta/cyan/gold/jade — never filled solid white).
   - Lower `emission_energy_multiplier` in `street_dressing.gd` from `2.6` to `1.15–1.35` and set `mat.emission = spec["color"]` so AgX + bloom keeps Cantonese neon signage sharp and colorful instead of clipping into white rectangles.
   - Check `_is_clear_of_roads()` clearance for streetlamps, guardrails, traffic lights, and bus shelters against *other* intersecting roads so no streetlamp spawns inside a road fork.

4. **Rebuild Mac Release Bundle:**
   - Run `./tools/build_mac.sh` so `builds/GTA_HK.app` and `builds/GTA_HK_macOS.dmg` contain all fixes.

## Acceptance Criteria
1. `build_hk_map.py --region central` regenerates all 65 chunks cleanly with skirted roads, `65×65` LOD0 terrain, and non-crossing sidewalks.
2. `godot --headless --path game -- --verify-t007`, `--verify-t013`, `--verify-t015`, `--verify-t016`, and `--verify-t017` (`T017_ROAD_VISUAL_FIX_OK`) all pass with zero warnings.
3. `./tools/build_mac.sh` succeeds cleanly.
