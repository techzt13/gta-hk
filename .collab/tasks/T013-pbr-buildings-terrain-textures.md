# T013 — PBR Buildings, Ground-Floor Shopfronts, Roof Masking & Multi-Layer Terrain

- **ID:** T013
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/textures/`, `game/assets/textures/`, `game/shaders/hk_building_facade.gdshader`, `game/shaders/hk_terrain.gdshader`, `game/shaders/hk_sidewalk.gdshader`, `game/shaders/parallax_interior.gdshader`, `game/world/environment/materials/`, `game/world/environment/time_of_day_controller.gd`
- **Depends On:** T012

## Goal
Eliminate all flat untextured solid-color GIS blocks and roofs-with-windows bugs across Hong Kong Island:
1. **Generate 1024×1024 PBR Texture Packs (`tools/textures/generate_pbr_textures.py` -> `game/assets/textures/`):**
   - Python + Pillow + NumPy generator producing tileable albedo, normal, and roughness maps for:
     - HK mosaic concrete apartment tiles (`hk_mosaic_*`)
     - Glass curtain wall mullions & spandrels (`hk_glass_*`)
     - Ground-floor Cantonese shopfront bays (`hk_shopfront_*`)
     - Weathered dark tar/gravel roofs + rooftop HVAC vents (`hk_roof_*`)
     - HK sidewalk paving bricks (`hk_paving_*`)
     - Urban granite plaza concrete (`hk_plaza_*`)
     - Subtropical mountain jungle moss/foliage (`hk_jungle_*`)
     - Granite cliff rock (`hk_cliff_*`)
     - Harbour seawall stone (`hk_seawall_*`)
2. **Fix Roof Masking Across All Building Shaders:**
   - Using world-space normal (`abs(world_normal.y) > 0.7`), ensure horizontal roofs render as weathered dark tar/concrete with rooftop equipment detail — **never** windows or glass rooms!
3. **Upgrade All 4 Building Archetypes (`time_of_day_controller.gd::apply_lookdev_materials()`):**
   - Apply upgraded materials across `LOD0` and `LOD1` (and clean dark-tinted PBR on `LOD2`):
     - `Mat_Building_GlassTower` → upgraded `parallax_interior.gdshader` with world-seeded per-tower tint variation, crisp mullions/spandrels, deep lit night rooms, and roof masking.
     - `Mat_Building_Highrise` → `hk_building_facade.gdshader` with PBR mosaic tiles, recessed apartment windows, dark AC unit boxes, warm/cool night glow, and illuminated ground-floor shopfront arcade (`uv.y < 1.6`).
     - `Mat_Building_Podium` → commercial stone + illuminated retail storefront bays.
     - `Mat_Building_Lowrise` → weathered HK *tong lau* plaster/terracotta/pastel facades with glowing ground-floor shops.
4. **Upgrade Terrain, Sidewalks & Seawalls (`hk_terrain.gdshader` & `hk_sidewalk.gdshader`):**
   - `Mat_Terrain_Land` → multi-layer triplanar `hk_terrain.gdshader`: urban plaza concrete on low flat North Shore (`Y < 22 m`, flat slope — no flat green grass under Central skyscrapers!), lush textured subtropical jungle on Victoria Peak/Mid-Levels hills (`Y >= 22 m`), granite cliff rock on steep slopes, and wet stone near sea level.
   - `Mat_Sidewalk` & `Mat_Seawall` → `hk_sidewalk.gdshader` with HK brick pavers, granite curbs, wet rain puddles, and seawall stone texture.

## Acceptance Criteria
1. `python3 tools/textures/generate_pbr_textures.py` runs cleanly and writes all PBR texture maps into `game/assets/textures/`.
2. `godot --headless --path game -- --verify-t013` verifies all 4 building archetypes + terrain + sidewalk/seawall materials upgrade cleanly with zero shader or tangent warnings (`T013_PBR_WORLD_OK`).
