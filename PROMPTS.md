# GTA HK — Copy-Paste AI Prompts

Ready-to-paste prompts for onboarding both Macs and delegating parallel work between **Zack's Antigravity** (`/Users/zacktudor/gta-hk`) and **Collaborator's Codex** (`/Applications/Github/gta-hk`).

---

## 1. Onboarding & Tool Setup Prompts (Run First)

### Zack — New Antigravity Chat (`/Users/zacktudor/gta-hk`)
```text
Familiarize yourself with the GTA HK project and prepare this Mac for Track A development (do NOT write game code yet):
1. Read README.md, AGENTS.md, docs/GAME_DESIGN.md, docs/HONG_KONG_MAP_SPEC.md, docs/TECHNICAL_ARCHITECTURE.md, docs/INTERFACES.md, docs/ROADMAP.md, and list .collab/tasks/.
2. Verify Syncthing & multi-agent alerts are healthy: run `python3 tools/collab/collab.py status`, `./tools/collab/install_watcher.sh --status`, and `python3 tools/collab/collab.py inbox`.
3. Install missing required tools on this Apple Silicon Mac via Homebrew: Godot 4 (`brew install --cask godot`) and Blender (`brew install --cask blender`). Ensure `godot` and `blender` are runnable from CLI (create symlinks in `/opt/homebrew/bin` if needed), and verify `python3`, `git`, and `gh`.
4. Create a local Python virtual environment at `tools/map_pipeline/.venv` (already gitignored and `.stignore`d) and install geospatial & 3D mesh packages: `requests`, `numpy`, `shapely`, `pyproj`, `trimesh`, `Pillow`.
5. Send a live readiness ping so the collaborator's Mac gets a test alert:
   `python3 tools/collab/collab.py announce --summary "Antigravity Mac onboarded and ready (Godot + Blender + Python venv)" --files`
6. Stop before modifying any game files. Summarize installed tool versions, collab/watcher status, and ask which Track A task (T001–T003) we should start.
```

### Collaborator — Codex (`/Applications/Github/gta-hk`)
```text
Familiarize yourself with the GTA HK project, finish local collaboration setup, and install required tools on this Mac (Syncthing is already running; do NOT write game code yet):
1. Read README.md, AGENTS.md, docs/GAME_DESIGN.md, docs/HONG_KONG_MAP_SPEC.md, docs/TECHNICAL_ARCHITECTURE.md, docs/INTERFACES.md, docs/ROADMAP.md, and list .collab/tasks/.
2. Complete local Mac collaboration setup:
   a) Ensure `/Applications/Github/gta-hk/.stignore` includes all rules from the repo `.stignore` (`.git`, `.godot`, `__pycache__`, `*.pyc`, `.venv`, `venv`, `.DS_Store`, `*.tmp`, `.collab/.local_state`, `builds`, `tools/map_pipeline/raw_cache`, `*.blend1`, `*.blend2`).
   b) Run `./tools/collab/install_watcher.sh` and verify it is running with `./tools/collab/install_watcher.sh --status`.
   c) Add `notify = ["python3", "/Applications/Github/gta-hk/tools/collab/codex_notify_hook.py"]` to `~/.codex/config.toml` (preserving any existing config).
   d) Run `python3 tools/collab/collab.py status` and `python3 tools/collab/collab.py inbox` to verify identity (`codex`, peer `antigravity`).
3. Install missing required 3D tools via Homebrew: Blender (`brew install --cask blender`) and Godot 4 (`brew install --cask godot`), and ensure `blender --version` and `godot --version` work from CLI (symlink in `/opt/homebrew/bin` or `/usr/local/bin` if needed).
4. Send a live readiness ping so Zack's Mac gets a real-time macOS notification:
   `python3 tools/collab/collab.py announce --summary "Codex Mac onboarded and ready (Blender + Godot + watcher active)" --files`
5. Stop before modifying any game files. Summarize installed tool versions, collab/watcher status, and ask which Track B task (T004–T006) to start.
```

---

## 2. Task Delegation Prompts (Run After Onboarding)

### Track A — Antigravity (`/Users/zacktudor/gta-hk`)

#### T001 — Godot 4 Metal 3 Bootstrap
```text
Follow AGENTS.md and docs/INTERFACES.md. Claim lock for T001 (`python3 tools/collab/collab.py lock --task T001 --paths game/project.godot game/autoloads game/scenes`), update `.collab/tasks/T001-godot-project-bootstrap.md` to in_progress/antigravity, and implement T001: initialize the Godot 4 Forward+ Metal 3 project in `game/`, configure collision layers 1–8, implement `EventBus` and `GameState` autoloads, and verify `game/scenes/main.tscn` loads cleanly via `godot --headless --quit`. Mark T001 done, unlock, and announce when complete.
```

#### T002 — Real Hong Kong Island Map Pipeline
```text
Follow AGENTS.md and docs/INTERFACES.md. Check `collab.py inbox` and `collab.py locks`, claim lock for T002 (`python3 tools/collab/collab.py lock --task T002 --paths tools/map_pipeline game/world`), update `.collab/tasks/T002-hk-map-pipeline.md`, and build the Python geospatial pipeline fetching real Hong Kong Island elevation (DEM), OpenStreetMap roads/coastlines/tramways, and CSDI/OSM buildings to output `500m × 500m` LOD0/LOD1/LOD2 `.glb` chunks, `chunk_manifest.json`, `traffic_graph.json`, and `game/world/world_streamer.gd`. Verify chunk generation and headless Godot load, then update task status, unlock, and announce.
```

#### T003 — Look-Dev, Dynamic Day/Sunset/Night & Custom Shaders
```text
Follow AGENTS.md and docs/INTERFACES.md. Check `collab.py inbox` and `collab.py locks`, claim lock for T003 (`python3 tools/collab/collab.py lock --task T003 --paths game/shaders game/world/environment`), update `.collab/tasks/T003-lookdev-day-night-shaders.md`, and implement `TimeOfDayController` (Day/Sunset/Night + rain wetness), AgX/SSR/SSAO/SDFGI `WorldEnvironment`, and custom `.gdshader` files (Victoria Harbour water, parallax skyscraper interior windows, wet-asphalt puddles, HK neon signs). Verify shader compilation cleanly in Godot, then update task status, unlock, and announce.
```

---

### Track B — Reassigned: T005 & T006 to Antigravity (`/Users/zacktudor/gta-hk`)
*(Note: `T004` was completed by `codex`; `T005` and `T006` are currently assigned to Zack's `antigravity` while the collaborator is away.)*

#### T004 — Headless Blender Hong Kong Vehicle Fleet *(Done by Codex)*
```text
Follow AGENTS.md and docs/INTERFACES.md. First run `python3 tools/collab/collab.py inbox` and `python3 tools/collab/collab.py lock --task T004 --paths tools/blender_assets/vehicles game/assets/vehicles`, update `.collab/tasks/T004-blender-hk-vehicles.md` to in_progress/codex, and write deterministic headless Blender (`bpy`) generators exporting `.glb` models into `game/assets/vehicles/` for: Red/Silver HK Urban Taxi, Green Minibus, JDM Street Tuner, and HK Police Cruiser (exact 1m scale, -Z forward, Y=0 pivot, and required Chassis/Wheel_*/Headlight_*/Taillight_*/DriverSeat child nodes). Verify all `.glb` exports headlessly, then mark T004 done, unlock, and announce.
```

#### T005 — Headless Blender Hero Hong Kong Landmarks *(Assigned to Antigravity)*
```text
Follow AGENTS.md and docs/INTERFACES.md. First run `python3 tools/collab/collab.py inbox` and `python3 tools/collab/collab.py lock --task T005 --paths tools/blender_assets/landmarks game/assets/landmarks`, update `.collab/tasks/T005-blender-hero-landmarks.md` to in_progress/antigravity, and write deterministic headless Blender (`bpy`) generators for Bank of China Tower, Two IFC, HSBC Main Building, HKCEC (Wan Chai), The Peak Tower, Star Ferry Pier, and hanging vertical neon signs with `Mat_NightWindows` / `Mat_NeonAccent` slots plus `game/assets/landmarks/landmarks_manifest.json`. Verify all `.glb` exports, then mark T005 done, unlock, and announce.
```

#### T006 — Third-Person Player, Drift Driving & Wanted/Minimap HUD *(Assigned to Antigravity)*
```text
Follow AGENTS.md and docs/INTERFACES.md. First run `python3 tools/collab/collab.py inbox` and `python3 tools/collab/collab.py lock --task T006 --paths game/entities game/ui`, update `.collab/tasks/T006-player-and-drift-driving.md` to in_progress/antigravity, and build the third-person on-foot controller (walk, sprint, vault, combat/gadgets, `F` hijack), raycast handbrake-drift vehicle controller, 1-to-5 star HK Police pursuit prototype, and HUD + real HK Island GPS minimap wired to `EventBus` and `GameState`. Verify cleanly in Godot headless, then mark T006 done, unlock, and announce.
```
