# GTA HK — Technical Architecture

## 1. Engine Selection: Godot 4 (Forward+ / Apple Silicon Metal 3)

**Godot 4 (4.4+)** is selected as the core runtime and macOS build system:
- **Native Apple Silicon Metal 3 Backend:** Renders directly via Metal on M-series Macs without translation overhead.
- **100% Text-Based Project Graph:** Scenes (`.tscn`), materials/environments (`.tres`), shaders (`.gdshader`), and gameplay scripts (`.gd`) are clean plain text—allowing AI agents to author, diff, refactor, and test the entire game autonomously without manual binary editor work.
- **Headless CLI Export:** Exports standalone signed/ad-hoc macOS `.app` and `.dmg` packages directly from terminal scripts.

---

## 2. 3D Graphics & Look-Dev Stack

To achieve high-craft, atmospheric modern 3D visuals on Apple M3:

### Lighting, Sky & Dynamic Cycle
- **Full Dynamic Day / Sunset / Night Cycle:**
  - Driven by a central `TimeOfDayController` updating sun/moon elevation, directional light color/temperature, `ProceduralSkyMaterial` Rayleigh/Mie scattering, ambient sky energy, and building/neon emissive curves.
  - **Dynamic Weather State:** Transitions smoothly between clear humid air, golden harbour haze, and rain showers (animated screen/world rain streaks + wet road roughness boost).
- **Post-Processing (`WorldEnvironment`):**
  - **Tonemapping:** `AgX` filmic tone curve for rich highlight rolloff on neon signs and headlights without blown-out colors.
  - **Reflections:** **SSR (Screen-Space Reflections)** tuned for rain-slicked asphalt puddles, car clearcoat paint, and harbourfront glass, paired with reflection probes for rough surfaces.
  - **Ambient Occlusion & GI:** **SSAO** for crisp vehicle/curb contact shadows + balanced **SDFGI** cascades (validated across Metal 3 and Vulkan MoltenVK fallback during look-dev).
  - **Bloom & Volumetric Fog:** Subtle glow on neon tubes, brake lights, and streetlamps; distance-layered atmospheric mist across Victoria Harbour.

### Custom Shaders (`game/shaders/`)
1. **Parallax Interior Building Shader:** Renders fake 3D lit office/apartment rooms behind skyscraper glass facades at near-zero geometry cost, transforming the skyline at dusk and night.
2. **Wet Asphalt & Puddle Shader:** Blends dry asphalt albedo/roughness with world-space rain puddles (low roughness, high reflectivity, subtle ripple normals during rain).
3. **Victoria Harbour Ocean Shader:** Multi-wave normal animation, depth-based water absorption, shoreline foam near seawalls/piers, and fresnel sky/skyline reflection.
4. **HK Neon Sign Shader:** Flickering emissive tube tubes, view-angle rim glow, and rain-wet halo modulation.

---

## 3. World Streaming & Physics Architecture

- **ChunkStreamer (`WorldStreamer.gd`):** Tracks player world position `(x, z)` and asynchronously loads/unloads `500m × 500m` chunk scenes (`LOD0` within 450m, `LOD1` within 1500m, `LOD2` beyond) via `ResourceLoader.load_threaded_request`.
- **Collision Layering:**
  - Only active `LOD0` chunks instantiate static `CollisionShape3D` (`ConcavePolygonShape3D` for terrain/roads, simplified `BoxShape3D` colliders for buildings) to keep Jolt/Godot Physics fast.
- **Vehicle Physics:**
  - Custom tuned `VehicleBody3D` / raycast-suspension chassis controller with lateral tire friction curves so drifting around corners feels responsive, controllable, and predictable at high speed.

---

## 4. 100% AI Asset & Audio Pipeline

### 3D Modeling (`tools/blender_assets/`)
- Driven headlessly via `blender --background --python <script>.py`.
- Procedural/parametric scripts generate:
  - Detailed stylized vehicle bodies + separate wheel/door/light meshes with PBR materials (clearcoat paint, glass, chrome, emissive headlights/taillights).
  - Hero Hong Kong landmarks (Bank of China Tower, Two IFC, HSBC, HKCEC, Peak Tower, Star Ferry Pier).
  - Rigged humanoid character + procedural/keyframed animations (idle, run, sprint, vault, punch/kick, enter/exit car, driving pose).
  - Street props (neon signs, streetlamps, traffic lights, barriers, bamboo scaffolding).

### 2D Art & Textures
- Generated via Cloud AI (`image-generator`), then tiled/packed into PBR texture sets (albedo, normal, roughness/metallic, emission masks) for building facades, neon billboards, road surfaces, UI portraits, and the macOS `.icns` app icon.

### Audio & Voice
- **SFX & Ambience:** Python DSP synthesis + layered procedural audio (engine RPM pitch/filter modulation, tire skid synthesis, rain noise, collision impacts, police sirens).
- **Voice & Radio:** AI-generated synth music tracks and police radio dispatch clips (`district`, `star_level`, `vehicle_type` dynamic callouts).

---

## 5. Performance Targets (Apple Silicon M3)

| Metric | Target |
| :--- | :--- |
| **Frame Rate** | 60 FPS @ 1080p / 1440p scaled (Forward+ Metal 3) |
| **Draw Calls** | < 1,500 visible draw calls via `MultiMeshInstance3D` for props/traffic & merged chunk meshes |
| **Streaming Hitching** | < 2 ms frame spike during chunk swaps (threaded GLB loading + pre-warmed shader pipeline) |
| **Memory Budget** | < 4 GB RAM footprint for active chunks, vehicles, and audio |

---

## 6. macOS Build & Distribution Pipeline

- Automated build script (`tools/build_mac.sh`) invokes Godot 4 headless export (`--export-release "macOS"`) to produce:
  - `builds/GTA_HK.app` (Apple Silicon `arm64` / Universal macOS bundle with custom `Info.plist` & `.icns`).
  - `builds/GTA_HK_macOS.dmg` (clean drag-to-Applications disk image ready for GitHub Releases download).
