# T004 — Headless Blender Hong Kong Vehicle Fleet

- **ID:** T004
- **Status:** todo
- **Owner:** unassigned
- **Track:** B
- **Paths:** `tools/blender_assets/vehicles/`, `game/assets/vehicles/`

## Goal
Create headless Blender Python (`bpy`) generators that build and export `.glb` vehicles matching `docs/INTERFACES.md`: Red/Silver HK Urban Taxi, Green Minibus, JDM Street Tuner, and HK Police Cruiser.

## Acceptance Criteria
1. Running `blender --background --python ...` reproduces each `.glb` deterministically into `game/assets/vehicles/`.
2. Every `.glb` follows exact scale (`1m`), `-Z` forward, `Y = 0` pivot, and includes `Chassis`, `Wheel_FL/FR/RL/RR`, `Headlight_L/R`, `Taillight_L/R`, and `DriverSeat` nodes.
3. Materials include clearcoat car paint, tinted glass, chrome, and emissive headlights/taillights (plus red/blue lightbar on Police Cruiser).
