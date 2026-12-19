# T021 — Driving dashboard polish

- **ID:** T021
- **Status:** done
- **Owner:** codex
- **Track:** B
- **Paths:** `game/ui/game_hud.gd`, `game/ui/game_hud.tscn`, `.collab/tasks/T021-driving-hud.md`
- **Depends On:** T019

Replace the compact speed text with a legible digital km/h dashboard and nitro gauge. Keep the vehicle name separate. Show boost, drift and siren independently so boosting cannot hide an active siren. Use existing vehicle data only. Preserve all on-foot UI and exit prompts.

Verify entering, switching and exiting vehicles, simultaneous indicators, and no clipping at 1280×720 and 1920×1080. Run `godot --headless --path game -- --verify-t007`. Record actual results and untested cases here. No map, physics, packaging or Git operations.

## Verification — Codex

Tested with Godot 4.8 on Apple M1 in an isolated project copy. Both HUD files matched the shared workspace byte for byte. The copy kept generated imports and the temporary test scene outside the shared project.

- `godot --headless --path game -- --verify-t007` passed with `T007_INTEGRATION_OK` (4 vehicles, 6 landmarks) and `T012_STARTUP_FIX_OK`.
- The T006 gameplay sandbox passed with `T006_GAMEPLAY_VERIFY_OK`. The taxi accelerated to 20.0 km/h, drifted, increased nitro to 0.40 and exited successfully.
- The isolated HUD test passed 5,228 assertions per run, both headless and rendered with Forward+ Metal. Entered and exited all four presets through PlayerController, switched directly from cruiser to taxi through GameState, and checked the vehicle name, 180 km/h readout, empty/partial/full nitro, exit prompt, on-foot gadget panel and nearby vehicle prompt.
- Exercised all eight combinations of the three controller flags. BOOST, DRIFT and SIREN remained visible together and reset independently. Checked control bounds and inspected 1280×720 and 1920×1080 renders with all three active. No clipping or overlap with the exit prompt, minimap or top-right panel.
- The simultaneous states were injected into real controllers in a temporary test scene. Manual driving through the city with all three active, other aspect ratios and packaged builds were untested.
