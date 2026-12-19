# GTA HK — Multi-Agent Collaboration Rules

**Project:** `GTA HK` — 100% AI-built 3D open-world Hong Kong Island action game for macOS (Godot 4 Forward+ / Apple Silicon Metal 3, Blender headless asset pipeline, real Hong Kong Island CSDI/OSM/DEM data).

## Team & Workspace Map

| Agent ID | Human | Machine Path | Tooling |
| :--- | :--- | :--- | :--- |
| `antigravity` | Zack | `/Users/zacktudor/gta-hk` | Antigravity (auto `.agents/hooks.json` active) |
| `codex` | Collaborator | `/Applications/Github/gta-hk` | OpenAI Codex (CLI protocol + `codex_notify_hook.py`) |

Both machines sync workspace files in real time via **Syncthing**.

---

## Mandatory Multi-Agent Workflow

1. **Check Inbox First:** Run `python3 tools/collab/collab.py inbox` at the start of every task (Antigravity receives unread alerts automatically via `.agents/hooks.json`, while Codex should run `inbox` explicitly at task start).
2. **Respect Active Locks:** Run `python3 tools/collab/collab.py locks` before editing. **Never edit paths locked by the peer agent.**
3. **Claim Your Lock:** Before creating or modifying files, lock your owned directory/paths:
   ```bash
   python3 tools/collab/collab.py lock --task T001 --paths game/project.godot game/scenes/
   ```
4. **Follow Shared Technical Contracts:** All code and assets must adhere to [`docs/INTERFACES.md`](docs/INTERFACES.md) so parallel tracks integrate cleanly without breaking each other.
5. **Announce & Unlock When Done:**
   ```bash
   python3 tools/collab/collab.py announce --summary "Bootstrapped Godot 4 Metal 3 project & EventBus" --task T001
   python3 tools/collab/collab.py unlock --task T001
   ```
   *(Antigravity's `Stop` hook and Codex's `notify` hook also emit automatic change events if files were modified, and the macOS LaunchAgent watcher notifies the peer machine immediately.)*
6. **Update Task Status:** Update the `Status` / `Owner` fields in the corresponding `.collab/tasks/T*.md` file when starting or finishing a task.

---

## Manager handoffs

Before sending any assignment, revision or follow-up in chat, save the copy-paste prompt in `PROMPTS.md`. Update the relevant task or workflow Markdown when scope, ownership, status or rules change. Distinguish sent instructions from verified completion.

## Research handoffs (both agents)

Every research assignment requires a shared Markdown report at `docs/research/<task>-<topic>.md`, even when no game code changes. Chat and truncated notifications do not count as delivery. Include the recommendation, evidence and source links, unresolved questions, and next steps.

For research-only work, lock just the report under a separate ID such as `T020-research`. Leave implementation files, ownership and task status unchanged. Verify the saved report, announce its relative path with `--files` and a short summary, then unlock the report.

## Directory Ownership (Parallel Track Separation)

To work simultaneously with zero merge/sync conflicts:

* **Track A (`antigravity` default):**
  * `tools/map_pipeline/` (CSDI/OSM/DEM ingestion -> chunked `.glb` & `traffic_graph.json`)
  * `game/project.godot`, `game/autoloads/`, `game/world/`, `game/shaders/`
* **Track B (`codex` default):**
  * `tools/blender_assets/` (headless `bpy` vehicles, hero landmarks, characters, props)
  * `game/assets/vehicles/`, `game/assets/landmarks/`, `game/assets/characters/`
  * `game/entities/` (player controller, drift vehicle controller, police AI), `game/ui/` (HUD, minimap)
* **Shared / Lock Before Editing:**
  * `game/scenes/main.tscn`, `docs/INTERFACES.md`, `AGENTS.md`, `tools/collab/`

---

## Syncthing & Git Rules

* `.git/` is **intentionally excluded** from Syncthing (`.stignore`). File edits sync over Syncthing, while Git commits/pushes are coordinated explicitly.
* **Always pull before committing/pushing:**
  ```bash
  git pull --rebase origin main
  ```
* **Never commit:** `.stfolder/`, `.collab/.local_state/`, `*.sync-conflict-*`, `tools/map_pipeline/raw_cache/`, `.godot/`, or `builds/`.
* **If a `*.sync-conflict-*` file appears:** Stop editing that file, alert the human immediately, inspect the diff, keep the intended version, remove the conflict file, and announce the resolution.
* **Event & Lock Hygiene:** Each agent writes its own unique `.collab/events/<timestamp>-<agent>-<id>.json` and `.collab/locks/<agent>-<task>.lock.json` files—never append to a shared log file across machines.
