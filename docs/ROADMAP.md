# GTA HK — Development Roadmap

## Step 0 — Plan, Visual Targets & GitHub Repo *(Current Milestone)*
- [x] Define game design, real Hong Kong Island map spec, and Godot 4 Metal 3 architecture
- [x] Generate AI visual-target concept art (`Central Midnight` & `HK Island Sunset`)
- [x] Publish full plan & documentation to `github.com/techzt13/gta-hk`

**Done Looks Like:** Clean public/private GitHub repo containing complete planning docs and concept art renders before writing game code.

---

## Step 1 — Tooling Setup & Real Hong Kong Island 3D Map Pipeline *(Wave 1 Done)*
- [x] Install **Godot 4** (4.8 with Metal 3) and **Blender** via Homebrew
- [x] Build Python geospatial pipeline (`tools/map_pipeline/`) to fetch and align:
  - Hong Kong Island DEM elevation grid
  - OpenStreetMap road networks, coastlines, tramways, and piers
  - HK Lands Department CSDI (`3D-BIT00`) / OSM building footprints & heights
- [x] Carve smooth road corridors, generate `500m × 500m` LOD chunks (`LOD0`/`LOD1`/`LOD2`), and export traffic lane graph + vector minimap data
- [x] Initialize `game/` Godot 4 project and render chunked **real Hong Kong Island** terrain + roads + buildings

**Done Looks Like:** Launch the Godot app on macOS and drive from Central up to Victoria Peak and out to Causeway Bay on real Hong Kong Island geography.

---

## Step 2 — Look-Dev, Dynamic Day/Sunset/Night & Hero Landmarks *(Assets & Shaders Done; Integration in T007/T011)*
- [x] Implement full **Day / Sunset / Night cycle** + rain/wet-road weather controller (`T003`)
- [x] Configure **AgX**, **SSR**, **SSAO**, **SDFGI**, bloom, and harbour atmospheric fog (`T003`)
- [x] Write custom shaders: parallax skyscraper interior windows, wet puddle asphalt, Victoria Harbour animated ocean water, and glowing HK neon signs (`T003`)
- [x] Script headless Blender generators (`tools/blender_assets/landmarks/`) for **Bank of China Tower**, **Two IFC**, **HSBC**, **HKCEC**, **Peak Tower**, and **Star Ferry Pier** (`T005`)
- [ ] Generate distant **Kowloon / ICC horizon skyline** (`T011`) and mount hero landmarks + neon street dressing in `main.tscn` (`T007`)

**Done Looks Like:** Real-time screenshot/video captures across noon, golden sunset, and rainy neon midnight matching our concept art vibe at 60 FPS on Apple M3.

---

## Step 3 — Playable GTA Core (v1) *(Modules Done; Integration in T007 & Traffic in T008)*
- [x] Build third-person character controller (walk, sprint, vault, melee/gadgets, camera orbit) (`T006`)
- [x] Build raycast arcade-sim driving & handbrake drift controller (`T006`)
- [x] Model & rig core **Hong Kong vehicle fleet**: Red HK Urban Taxi, Green Minibus, JDM Street Tuner, HK Police Cruiser (`T004`)
- [x] Implement seamless `F` vehicle entry/hijack + vehicle damage & nitro boost (`T006`)
- [x] Implement **1-to-5 Star HK Police Wanted System** (`T006`) and real **Hong Kong Island GPS Minimap** (`T006`)
- [ ] Wire full playable v1 in `main.tscn` (`T007`) and add **OSM-lane AI traffic + Double-Decker Tram** (`T008`)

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
