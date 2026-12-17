# GTA HK — Copy-Paste AI Prompts

Ready-to-paste prompts for **Zack's Antigravity** (`/Users/zacktudor/gta-hk`) and **Collaborator's Codex** (`/Applications/Github/gta-hk`).

---

## Wave 2 — Playable v1 to macOS `.dmg` Release (`T007`–`T011`)

> **Recommended Execution Order (Antigravity):**
> 1. Run **`T007`** first (wires Wave 1 into playable `main.tscn` — launch Godot afterwards to test driving & chasing!).
> 2. Run **`T008`**, **`T009`**, and **`T010`** next (non-overlapping paths — run sequentially or across separate chats).
> 3. Run **`T011`** last to add the Kowloon skyline horizon, menus, icon, and export the standalone macOS `.app` / `.dmg`.

### `T007` — Main Scene Integration (Playable GTA HK v1) *(Run First!)*
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T007-main-scene-integration.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, then lock T007 (`python3 tools/collab/collab.py lock --task T007 --paths game/scenes/main.tscn game/scenes/main.gd game/world/landmark_spawner.gd`) and update `.collab/tasks/T007-main-scene-integration.md` to `in_progress` / `antigravity`.

Wire all completed Wave 1 modules into `game/scenes/main.tscn` so launching Godot opens directly into playable GTA HK on real Hong Kong Island:
1. Mount `res://world/environment/hk_environment_rig.tscn` (keep `RainParticles` centered above active player/vehicle).
2. Mount `WorldStreamer` (`res://world/world_streamer.gd`), dynamically updating its target when entering/exiting vehicles, and ensure loaded `LOD0` chunks have ground/building collision on Layers 1 (`WorldTerrain`) and 2 (`WorldBuildings`).
3. Create `game/world/landmark_spawner.gd` loading `res://assets/landmarks/landmarks_manifest.json` (all 6 hero landmarks at `local_pos` + `rotation_y_deg`) and scattering overhanging neon signs (`Neon_Sign_Arch_Gold.glb`, `Neon_Sign_Corner_Cyan.glb`, `Neon_Sign_Vertical_Pink.glb`) along Central, Wan Chai, and Causeway Bay streets; connect `EventBus.time_of_day_changed` to modulate `Mat_NightWindows` / `Mat_NeonAccent` emissive strength at sunset/night.
4. Spawn `Player` (`res://entities/player/player.tscn`) and 4 drivable HK vehicles (`HK_Urban_Taxi`, `JDM_Street_Tuner`, `Green_Minibus`, `HK_Police_Cruiser` via `res://entities/vehicles/vehicle_base.tscn`) grounded on Central road elevation near `(0, 0, 0)` after initial chunks load.
5. Mount `PolicePursuitManager` and `GameHUD` (`res://ui/game_hud.tscn`), disable bootstrap `OverviewCamera`, and add playtest hotkeys (`T` cycle time-of-day, `R` toggle rain, `F5` safe road respawn, `K` add +1 wanted star).

Verify cleanly via `godot --headless --path game -- --verify-t007` (must print `T007_INTEGRATION_OK` with zero errors), mark T007 `done`, unlock, and announce.
```

### `T008` — Living City: OSM Traffic, North Shore Trams & Pedestrians
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T008-living-city-traffic-trams-peds.md.
Check `collab.py inbox` and `locks`, lock T008 (`python3 tools/collab/collab.py lock --task T008 --paths game/world/traffic game/entities/pedestrians`), and mark `.collab/tasks/T008-living-city-traffic-trams-peds.md` `in_progress` / `antigravity`.

Bring Hong Kong Island to life using `res://world/traffic_graph.json`:
1. Build `TrafficManager` (`game/world/traffic/traffic_manager.gd`) pooling 25–40 civilian HK vehicles (`HK_Urban_Taxi`, `Green_Minibus`, `JDM_Street_Tuner`) around the active player/vehicle, following real OSM edges/intersections with obstacle braking, siren yielding, and seamless `F` hijacking into a player-drivable `DriftVehicleController`.
2. Build North Shore Double-Decker Tram (`game/world/traffic/hk_tram.gd` + procedural/Blender tram mesh) gliding along the Des Voeux / Hennessy / King's Road corridor with tram bell chime.
3. Build `PedestrianManager` (`game/entities/pedestrians/pedestrian_manager.gd`) pooling sidewalk NPCs near the player that stroll along sidewalk offsets and flee when cars speed nearby or wanted stars >= 1.
4. Mount cleanly inside `main.tscn` via a `LivingCityRoot` node/scene without breaking `--verify-t007`.

Verify via `godot --headless --path game -- --verify-t008` (printing `T008_LIVING_CITY_OK`), mark T008 `done`, unlock, and announce.
```

### `T009` — Heists, Safehouse Garage & District Takeover Loop
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T009-heists-safehouse-district-loop.md.
Check `collab.py inbox` and `locks`, lock T009 (`python3 tools/collab/collab.py lock --task T009 --paths game/systems/heists game/systems/safehouse game/ui/heist_overlay.gd game/ui/safehouse_menu.tscn`), and mark `.collab/tasks/T009-heists-safehouse-district-loop.md` `in_progress` / `antigravity`.

Implement the addictive GTA HK core progression loop:
1. Build `HeistManager` (`game/systems/heists/heist_manager.gd`) with 5 real HK Island jobs: Central Armored Convoy, Causeway Bay Smash & Grab, Victoria Peak Midnight Drift, Aberdeen Dock Smuggling, and Repulse Bay Villa Heist — with 3D world beacons, automatic GPS routing via `GameHUD.minimap.set_gps_target(...)`, push-your-luck unbanked cash + chain multiplier, wanted-star escalation, and busted/wrecked forfeiture.
2. Build Safehouse Garage (`game/systems/safehouse/` + `game/ui/safehouse_menu.tscn`): enter at 0 wanted stars to bank cash, repair vehicle, buy upgrades (Engine/Top Speed, Drift Grip, Nitro Capacity, Armor, Paint), and raise District Control across HK Island.
3. Persist progress in `user://gta_hk_save.json` and mount cleanly in `main.tscn`.

Verify via `godot --headless --path game -- --verify-t009` (printing `T009_HEIST_LOOP_OK`), mark T009 `done`, unlock, and announce.
```

### `T010` — Procedural Audio, City Radio & Police Dispatch Voices
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T010-audio-radio-police-dispatch.md.
Check `collab.py inbox` and `locks`, lock T010 (`python3 tools/collab/collab.py lock --task T010 --paths tools/audio game/audio game/assets/audio`), and mark `.collab/tasks/T010-audio-radio-police-dispatch.md` `in_progress` / `antigravity`.

Build the 100% AI/procedural audio suite for GTA HK:
1. Create `tools/audio/generate_audio.py` (Python DSP) generating `.wav` files in `game/assets/audio/`: engine loop, drift tire screech, nitro whoosh, collision impact, HK two-tone police siren, rain & Victoria Harbour ambiance, UI/cash-bank chimes, and 2–3 switchable procedural Hong Kong synth/outrun radio tracks.
2. Generate radio-filtered police dispatch voice clips via macOS `say` + `ffmpeg` bandpass/static filter (1–5 star escalations and Central, Wan Chai, Causeway Bay, and Victoria Peak district callouts).
3. Build `AudioManager` (`game/audio/audio_manager.gd`) wired to `EventBus` signals + live speed/RPM/drift state, with radio cycling (`B`) and mute toggle (`M`).

Run `python3 tools/audio/generate_audio.py`, verify via `godot --headless --path game -- --verify-t010` (printing `T010_AUDIO_OK`), mark T010 `done`, unlock, and announce.
```

### `T011` — Kowloon Horizon Skyline, Menus & macOS `.app`/`.dmg` Release *(Run Last)*
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T011-kowloon-skyline-menus-mac-release.md.
Check `collab.py inbox` and `locks`, lock T011 (`python3 tools/collab/collab.py lock --task T011 --paths tools/blender_assets/skyline game/assets/skyline game/ui/menus tools/build_mac.sh`), and mark `.collab/tasks/T011-kowloon-skyline-menus-mac-release.md` `in_progress` / `antigravity`.

Finish visual polish, menus, and standalone macOS packaging:
1. Generate a distant illuminated Kowloon / Tsim Sha Tsui / ICC skyline silhouette `.glb` positioned across Victoria Harbour (`Z < -1200 m`) and mount it in `main.tscn`.
2. Build Title Screen (`Play`, `Continue`, `Graphics Preset`, `Quit`) and Pause Menu (`Esc` — Resume, Controls Cheat-Sheet, Low/Med/High Graphics, Time/Weather Controls, Quit).
3. Generate custom macOS app icon (`game/assets/icon/GTA_HK.icns`).
4. Create `tools/build_mac.sh` to verify/download Godot 4 macOS export templates if needed, export `builds/GTA_HK.app` (Apple Silicon `arm64`), ad-hoc codesign it, and package `builds/GTA_HK_macOS.dmg` via `hdiutil`.

Verify headless smoke (`--verify-t011` -> `T011_RELEASE_OK`), run `./tools/build_mac.sh`, confirm `builds/GTA_HK.app` & `builds/GTA_HK_macOS.dmg` exist, mark T011 `done`, unlock, and announce.
```

---

## Wave 1 — Foundation (`T001`–`T006`) `[DONE]`

- [x] **T001** — Godot 4 Metal 3 Project Bootstrap (`antigravity`)
- [x] **T002** — Real Hong Kong Island 3D Map Pipeline (`antigravity`)
- [x] **T003** — Graphics Look-Dev, Dynamic Day/Sunset/Night & Custom Shaders (`antigravity`)
- [x] **T004** — Headless Blender Hong Kong Vehicle Fleet (`codex`)
- [x] **T005** — Headless Blender Hero Hong Kong Landmarks (`antigravity`)
- [x] **T006** — Third-Person Player, Drift Driving & Wanted/Minimap HUD (`antigravity`)

*(Onboarding prompts for fresh machines are preserved in [COLLAB_SETUP.md](COLLAB_SETUP.md).)*
