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

## 3. Ready-to-Paste First Delegation Prompts

### Prompt for Zack's New Antigravity Chat (Track A — Map & Engine Core)
> Read `AGENTS.md`, `docs/INTERFACES.md`, and `.collab/tasks/T001-godot-project-bootstrap.md` + `T002-hk-map-pipeline.md`. Claim locks for `T001` and `T002`, install Godot 4 + Blender via Homebrew if missing, bootstrap the Godot 4 Metal 3 project in `game/`, and start building the real Hong Kong Island map pipeline in `tools/map_pipeline/`.

### Prompt for Collaborator's Codex (Track B — Blender Vehicles & Landmarks)
> Read `AGENTS.md`, `docs/INTERFACES.md`, and `.collab/tasks/T004-blender-hk-vehicles.md` + `T005-blender-hero-landmarks.md`. First run `python3 tools/collab/collab.py inbox` and `python3 tools/collab/collab.py lock --task T004 --paths tools/blender_assets game/assets/vehicles`, then build headless Blender Python (`bpy`) generators for our Red HK Urban Taxi, Green Minibus, JDM Street Tuner, and HK Police Cruiser exported to `.glb` matching `docs/INTERFACES.md`. Announce and unlock when finished.
