# T001 — Godot 4 Metal 3 Project Bootstrap

- **ID:** T001
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/project.godot`, `game/autoloads/`, `game/scenes/`

## Goal
Initialize the `game/` Godot 4 (4.4+) project configured for native Apple Silicon Metal 3 Forward+ rendering, physics collision layers 1–8, `EventBus` + `GameState` autoloads, and the main world root scene.

## Acceptance Criteria
1. `game/project.godot` uses Forward+ (`rendering/renderer/rendering_method="forward_plus"`) with Apple Silicon Metal driver and physics layers 1–8 named exactly per `docs/INTERFACES.md`.
2. `game/autoloads/event_bus.gd` and `game/autoloads/game_state.gd` implement all required signals and state fields.
3. `game/scenes/main.tscn` loads cleanly via `godot --headless --quit` with zero script or scene parse errors.
