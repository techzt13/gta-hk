# GTA HK — Development Roadmap

## Step 0 — Plan, Visual Targets & GitHub Repo *(Current Milestone)*
- [x] Define game design, real Hong Kong Island map spec, and Godot 4 Metal 3 architecture
- [x] Generate AI visual-target concept art (`Central Midnight` & `HK Island Sunset`)
- [x] Publish full plan & documentation to `github.com/techzt13/gta-hk`

**Done Looks Like:** Clean public/private GitHub repo containing complete planning docs and concept art renders before writing game code.

---

## Step 1 — Tooling Setup & Real Hong Kong Island 3D Map Pipeline
- [ ] Install **Godot 4** (4.4+ with Metal 3) and **Blender** via Homebrew
- [ ] Build Python geospatial pipeline (`tools/map_pipeline/`) to fetch and align:
  - Hong Kong Island DEM elevation grid
  - OpenStreetMap road networks, coastlines, tramways, and piers
  - HK Lands Department CSDI (`3D-BIT00`) / OSM building footprints & heights
- [ ] Carve smooth road corridors, generate `500m × 500m` LOD chunks (`LOD0`/`LOD1`/`LOD2`), and export traffic lane graph + vector minimap data
- [ ] Initialize `game/` Godot 4 project and render a flyable/drivable greybox of **the real Hong Kong Island** surrounded by Victoria Harbour water

**Done Looks Like:** Launch the Godot app on macOS and drive from Central up to Victoria Peak and out to Causeway Bay on real Hong Kong Island geography.

---

## Step 2 — Look-Dev, Dynamic Day/Sunset/Night & Hero Landmarks
- [ ] Implement full **Day / Sunset / Night cycle** + rain/wet-road weather controller
- [ ] Configure **AgX**, **SSR**, **SSAO**, **SDFGI**, bloom, and harbour atmospheric fog
- [ ] Write custom shaders: parallax skyscraper interior windows, wet puddle asphalt, Victoria Harbour animated ocean water, and glowing HK neon signs
- [ ] Script headless Blender generators (`tools/blender_assets/`) for **Bank of China Tower**, **Two IFC**, **HSBC**, **HKCEC**, **Peak Tower**, and **Star Ferry Pier**, plus Kowloon horizon skyline
- [ ] Populate North Shore streets with instanced hanging Cantonese neon signs, streetlamps, traffic lights, and bamboo scaffolding

**Done Looks Like:** Real-time screenshot/video captures across noon, golden sunset, and rainy neon midnight matching our concept art vibe at 60 FPS on Apple M3.

---

## Step 3 — Playable GTA Core (v1)
- [ ] Build third-person character controller (walk, sprint, vault, melee/gadgets, camera orbit)
- [ ] Build raycast arcade-sim driving & handbrake drift controller
- [ ] Model & rig core **Hong Kong vehicle fleet**: Red HK Urban Taxi, Green Minibus, JDM Street Tuner, Supercar, HK Police Cruiser, PTU Tactical Van, Double-Decker Tram
- [ ] Implement seamless `F` vehicle entry/hijack + vehicle damage & nitro boost
- [ ] Build **OSM-lane AI traffic** and **1-to-5 Star HK Police Wanted System** (cruisers, roadblocks, pursuit helicopter with searchlight)
- [ ] Implement real **Hong Kong Island GPS Minimap** with live route navigation

**Done Looks Like:** Hijack a red taxi in Central, drift onto Connaught Road, trigger a 4-star police chase with roadblocks and a chopper overhead, and escape toward Aberdeen.

---

## Step 4 — Addictive Loop, Heists, Audio & Living City
- [ ] Implement **District Heists & Street Contracts** (Central Armored Convoy, Causeway Bay Smash & Grab, Peak Midnight Drift, Aberdeen Dock Smuggling, Repulse Bay Villa Heist)
- [ ] Add **Push-Your-Luck Cash Banking**, **Safehouse Garage** (vehicle tuning, armor, paint, gadgets), and **District Takeover** progression
- [ ] Add sidewalk pedestrians & crowd panic reactions
- [ ] Generate & integrate **AI audio suite**: engine/drift SFX, rain & city ambiance, synth city radio stations, and AI police dispatch voice callouts
- [ ] Full UI/HUD polish (title screen, pause/map screen, mission prompts, garage menu)

**Done Looks Like:** Complete playable game loop from street heist → 5-star escape → safehouse banking → car upgrades → next district unlock.

---

## Step 5 — Native macOS Packaging & Release
- [ ] Generate custom macOS app icon (`.icns`) and key art
- [ ] Automate headless `arm64`/Universal `.app` export + `.dmg` disk image builder (`tools/build_mac.sh`)
- [ ] End-to-end launch, gameplay, and performance verification from the standalone `.app` outside Godot
- [ ] Tag `v1.0` release and attach downloadable `.dmg` to GitHub Releases

**Done Looks Like:** Anyone on an Apple Silicon Mac can download `GTA_HK_macOS.dmg` from GitHub, drag to Applications, and play immediately.
