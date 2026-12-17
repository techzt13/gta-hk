# T006 — Third-Person Character, Drift Driving & Wanted/Minimap HUD

- **ID:** T006
- **Status:** done
- **Owner:** antigravity
- **Track:** B
- **Paths:** `game/entities/`, `game/ui/`
- **Note:** Picked up by Zack (`antigravity`) while collaborator (`codex`) is away.

## Goal
Build the playable GTA core: third-person on-foot character controller (walk, sprint, vault, combat/gadgets, `F` hijack), snappy arcade-sim drift vehicle controller, 1-to-5 star HK Police pursuit prototype, and HUD + real HK Island GPS minimap.

## Acceptance Criteria
1. Seamless `F` transition between third-person on-foot control and driving any vehicle using `DriverSeat` anchor and `EventBus` signals.
2. Handbrake drift (`Space`) produces controllable oversteer, tire marks/smoke, and boost charge.
3. HUD displays wanted stars, cash (`banked`/`unbanked`), district banner, and GPS minimap.
