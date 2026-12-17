# T005 — Headless Blender Hero Hong Kong Landmarks

- **ID:** T005
- **Status:** done
- **Owner:** antigravity
- **Track:** B
- **Paths:** `tools/blender_assets/landmarks/`, `game/assets/landmarks/`
- **Note:** Picked up by Zack (`antigravity`) while collaborator (`codex`) is away.

## Goal
Create headless Blender Python (`bpy`) generators for Hong Kong Island's iconic skyline landmarks and street dressing: Bank of China Tower, Two IFC, HSBC Main Building, HKCEC (Wan Chai), The Peak Tower, Star Ferry Pier, and hanging vertical neon signs.

## Acceptance Criteria
1. Each landmark exports as a clean `.glb` in `game/assets/landmarks/` at real-world scale and compass orientation (`-Z = North`).
2. Includes dedicated `Mat_NightWindows` / `Mat_NeonAccent` material slots for dynamic night illumination.
3. Includes a landmark placement manifest JSON (`game/assets/landmarks/landmarks_manifest.json`) with exact WGS84 / local meter coordinates.
