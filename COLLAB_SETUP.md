# GTA HK — Cross-Mac Collaboration Setup

This repo is shared between two Macs via **Syncthing** and **GitHub** (`techzt13/gta-hk`), with automatic alerts when either AI agent edits files.

* **Zack's Mac (Antigravity):** `/Users/zacktudor/gta-hk`
* **Collaborator's Mac (Codex):** `/Applications/Github/gta-hk`

---

## 1. Zack's Mac (Already Configured)
- `.agents/hooks.json` is active: every new Antigravity chat automatically checks `.collab/events/` + `.collab/locks/` on startup and before tool turns, tracks modified files during turns, and announces completed edits when a turn finishes.
- The macOS LaunchAgent watcher (`com.gtahk.collab-watcher`) is installed and sends desktop notifications whenever Codex announces changes or Syncthing delivers new files.

To start working in a fresh Antigravity chat, open `/Users/zacktudor/gta-hk` as the workspace.

---

## 2. Collaborator's Mac (`/Applications/Github/gta-hk`) — 2-Minute Setup

1. **Sync `.stignore` (Syncthing does not sync `.stignore` automatically):**
   Make sure `/Applications/Github/gta-hk/.stignore` has the exact ignore rules from the repo:
   ```text
   .git
   .godot
   __pycache__
   *.pyc
   .venv
   venv
   .DS_Store
   *.tmp
   .collab/.local_state
   builds
   tools/map_pipeline/raw_cache
   *.blend1
   *.blend2
   ```

2. **Install the Automatic macOS Alert Watcher:**
   ```bash
   cd /Applications/Github/gta-hk
   ./tools/collab/install_watcher.sh
   ```
   Verify it is running:
   ```bash
   ./tools/collab/install_watcher.sh --status
   python3 tools/collab/collab.py status
   ```
   You will now get macOS desktop notifications whenever Antigravity updates files or a Syncthing conflict appears.

3. **(Recommended) Enable Automatic Outbound Alerts from Codex:**
   Add this line to `~/.codex/config.toml` on the collaborator's Mac:
   ```toml
   notify = ["python3", "/Applications/Github/gta-hk/tools/collab/codex_notify_hook.py"]
   ```
   *(If `~/.codex/config.toml` is not used or you prefer manual control, Codex also follows `AGENTS.md` and can run `python3 tools/collab/collab.py announce --summary "..."` directly.)*

---

## 3. Onboarding & Tool Setup Prompts (Run First)

Paste these into each AI first so both agents familiarize themselves with the plan, verify Syncthing/alerting, and download the required local tools (Godot 4, Blender, and Python map-pipeline dependencies) before touching game code.

### Prompt for Zack (New Antigravity Chat at `/Users/zacktudor/gta-hk`)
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

### Prompt for Collaborator (Codex at `/Applications/Github/gta-hk`)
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

## 4. Ready-to-Paste Task Delegation Prompts

### Prompt for Zack's New Antigravity Chat (Track A — Map & Engine Core)
> Read `AGENTS.md`, `docs/INTERFACES.md`, and `.collab/tasks/T001-godot-project-bootstrap.md` + `T002-hk-map-pipeline.md`. Claim locks for `T001` and `T002`, bootstrap the Godot 4 Metal 3 project in `game/`, and start building the real Hong Kong Island map pipeline in `tools/map_pipeline/`.

### Prompt for Collaborator's Codex (Track B — Blender Vehicles & Landmarks)
> Read `AGENTS.md`, `docs/INTERFACES.md`, and `.collab/tasks/T004-blender-hk-vehicles.md` + `T005-blender-hero-landmarks.md`. First run `python3 tools/collab/collab.py inbox` and `python3 tools/collab/collab.py lock --task T004 --paths tools/blender_assets game/assets/vehicles`, then build headless Blender Python (`bpy`) generators for our Red HK Urban Taxi, Green Minibus, JDM Street Tuner, and HK Police Cruiser exported to `.glb` matching `docs/INTERFACES.md`. Announce and unlock when finished.
