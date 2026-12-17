# T015 — Dense HK Street Dressing, Victoria Peak Forest Canopy & Neon Corridors

- **ID:** T015
- **Status:** todo
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/blender_assets/props/`, `game/assets/props/`, `game/world/street_dressing.gd`, `game/world/landmark_spawner.gd`
- **Depends On:** T012

## Goal
Transform bare hills and empty streets into lush Hong Kong Island hillsides and dense Cantonese neon corridors at 60 FPS using `MultiMeshInstance3D`:
1. **Headless Blender Prop Generator (`tools/blender_assets/props/build_props.py`):**
   - Export lightweight `.glb` props into `game/assets/props/`: subtropical banyan/palm tree, hillside forest canopy cluster, curved HK streetlamp, traffic light pole, HK metal pedestrian guardrail, bus shelter, and bamboo scaffolding frame.
2. **Rich Cantonese Neon Signage Textures (`tools/blender_assets/props/generate_neon_textures.py`):**
   - Generate glowing high-contrast magenta, cyan, amber-gold, and jade Cantonese neon sign textures via Pillow for overhanging street signs.
3. **High-Density MultiMesh Street & Forest Dressing (`game/world/street_dressing.gd` + `landmark_spawner.gd`):**
   - Scatter **1,500+** hillside trees & forest clusters across Victoria Peak, Mid-Levels, and green slopes (sampling terrain height/slope and avoiding roads/water).
   - Scatter **300+** curved HK streetlamps, **200+** pedestrian guardrails, **80+** street palms, and **120+** dense overhanging Cantonese neon signs along Central, Wan Chai, and Causeway Bay roads from `traffic_graph.json`.
   - Maintain a pooled ring of **10** real `OmniLight3D` light pools tracking the nearest streetlamps & neon clusters around the active player/vehicle at dusk/night so wet roads and cars catch vivid gold/cyan/magenta reflections!

## Acceptance Criteria
1. Blender prop & neon texture generators export all `.glb` and `.png` assets cleanly.
2. `godot --headless --path game -- --verify-t015` confirms `MultiMeshInstance3D` counts (`trees >= 1000`, `streetlamps >= 200`, `neons >= 100`, active `OmniLight3D` pool) with zero errors (`T015_STREET_DRESSING_OK`).
