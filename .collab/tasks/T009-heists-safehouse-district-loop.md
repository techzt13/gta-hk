# T009 — Heists, Safehouse Garage & District Takeover Loop

- **ID:** T009
- **Status:** todo
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/systems/heists/`, `game/systems/safehouse/`, `game/ui/heist_overlay.gd`, `game/ui/safehouse_menu.tscn`
- **Depends On:** T007

## Goal
Build the addictive push-your-luck progression loop for GTA HK:
1. `HeistManager` (`game/systems/heists/heist_manager.gd`) with 5 signature Hong Kong Island jobs placed at authentic real-world coordinates:
   - *Central Armored Convoy* (Central — Two IFC / Bank of China)
   - *Causeway Bay Smash & Grab* (Causeway Bay neon strip)
   - *Victoria Peak Midnight Drift* (Peak Road hairpin time-attack)
   - *Aberdeen Dock Smuggling* (Aberdeen Harbour coastal run)
   - *Repulse Bay Villa Heist* (South Shore coastal getaway)
2. 3D world job beacons, automatic GPS waypoint routing via `GameHUD.minimap.set_gps_target(...)`, push-your-luck unbanked cash + chain multiplier, automatic wanted-star escalation on heist triggers, and busted/wrecked unbanked loot forfeiture.
3. **Safehouse Garage** (`game/systems/safehouse/`): drive into safehouse zone with `0` wanted stars to bank cash, repair vehicle, purchase upgrades (Engine/Top Speed, Drift Grip, Nitro Capacity, Armor, Paint), and increase District Control across HK Island.
4. Persistent JSON save/load in `user://gta_hk_save.json`.

## Acceptance Criteria
1. `godot --headless --path game -- --verify-t009` simulates starting a heist, earning unbanked cash + wanted stars, clearing heat, banking at the safehouse, purchasing an upgrade, and saving/reloading `user://gta_hk_save.json` (`T009_HEIST_LOOP_OK`).
2. Players can chain jobs, evade police back to a safehouse, upgrade rides, and claim districts end-to-end.
