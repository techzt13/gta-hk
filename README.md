# GTA HK

> **Working Project Name:** `GTA HK` *(working title during development; a non-trademarked release title will be chosen prior to any public storefront distribution)*  
> A 100% AI-built, native macOS 3D open-world crime & driving game set across the **real Hong Kong Island**.

![Central Hong Kong Midnight Concept](docs/assets/concept-central-night.jpg)

![Hong Kong Island Sunset Aerial Concept](docs/assets/concept-island-sunset.jpg)

## Vision

**GTA HK** brings classic third-person open-world action to an authentic, full-island 3D recreation of **Hong Kong Island** — surrounded on all sides by Victoria Harbour and the South China Sea, with the glowing Kowloon / ICC skyline across the water.

Built end-to-end by AI agents using open-source 3D tooling and official Hong Kong geospatial data, the game runs natively on Apple Silicon (`Metal 3`) as a downloadable macOS `.app` / `.dmg`.

### Core Highlights
- **Exact Real Hong Kong Island Map:** Real coastline, mountain elevation, OpenStreetMap road splines, and HK Lands Department 3D building footprints/heights — from Kennedy Town, Central, Wan Chai, and Causeway Bay to Victoria Peak, Aberdeen, Repulse Bay, Stanley, and Shek O.
- **Full Dynamic Day / Sunset / Night Cycle:** Sunny humid daytime, golden-hour Victoria Harbour sunsets, and rain-slicked neon midnight with wet asphalt reflections.
- **Seamless On-Foot & Arcade-Sim Driving:** Sprint, vault, brawl, deploy gadgets, hijack any vehicle, and drift red HK taxis, green minibuses, JDM street tuners, and supercars through dense streets and mountain switchbacks.
- **Escalating 1-to-5 Star HK Police Chases:** Patrol cruisers, highway interceptors, roadblocks, armored tactical vans, and searchlight pursuit helicopters.
- **Push-Your-Luck Heist & District Loop:** Pull off street contracts and heists, evade the heat back to your safehouse to bank cash, tune your garage, and take over Hong Kong Island district by district.

---

## 100% AI Tech Stack

| Layer | Technology / Source | Role |
| :--- | :--- | :--- |
| **Game Engine** | **Godot 4 (4.4+ Forward+ / Metal 3)** | Plain-text scenes/scripts (`.tscn`, `.tres`, `.gd`), native Apple Silicon rendering, CLI `.app`/`.dmg` exports |
| **3D Asset Pipeline** | **Blender (headless `bpy` scripts)** | Hero Hong Kong landmarks, HK vehicle fleet, street props, rigged character & animations exported to `.glb` |
| **Real Map Data** | **HK Lands Dept CSDI (`3D-BIT00`) + OpenStreetMap + DEM** | Automated Python pipeline generating chunked, LOD-streamed 3D terrain, road meshes, and buildings |
| **2D Art & Textures** | **Cloud AI Image Generation** | Neon signage art, PBR surface textures, billboards, HUD icons, key art, and macOS app icon |
| **Audio & Voice** | **Procedural DSP + AI Audio/TTS** | Engine/drift audio, rain & city ambiance, synth city radio, and AI police dispatch voice lines |

---

## Planned Repository Structure

```text
gta-hk/
├── README.md
├── docs/
│   ├── GAME_DESIGN.md              # Gameplay systems, vehicles, wanted system, heist loop
│   ├── HONG_KONG_MAP_SPEC.md       # Real HK Island bounds, CSDI/OSM/DEM pipeline, chunking & landmarks
│   ├── TECHNICAL_ARCHITECTURE.md   # Godot 4 Metal 3 rendering, shaders, asset pipeline, Mac export
│   ├── ROADMAP.md                  # Milestone checklist from Step 0 to macOS .dmg release
│   └── assets/                     # Concept art & visual targets
├── tools/
│   ├── map_pipeline/               # Python scripts: CSDI/OSM/DEM ingestion -> chunked .glb + nav/lane data
│   └── blender_assets/             # Headless Blender (bpy) generators for vehicles, landmarks & props
└── game/                           # Godot 4 project root (scenes, scripts, shaders, assets, UI)
```

---

## Planning Documentation

- [**Game Design Document**](docs/GAME_DESIGN.md) — Core loop, controls, Hong Kong vehicle roster, 1-to-5 star police escalation, heists, and district takeover.
- [**Hong Kong Map Specification**](docs/HONG_KONG_MAP_SPEC.md) — Real Hong Kong Island geography, data sources, projection math, chunk streaming, and hero landmarks.
- [**Technical Architecture**](docs/TECHNICAL_ARCHITECTURE.md) — Godot 4 Forward+ Metal 3 look-dev stack (AgX, SSR, SSAO, SDFGI, parallax interiors, harbour water) and macOS packaging.
- [**Development Roadmap**](docs/ROADMAP.md) — Step-by-step build milestones and verification gates.
<!-- sync test -->
