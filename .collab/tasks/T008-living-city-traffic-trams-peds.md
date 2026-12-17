# T008 — Living City: OSM Traffic, North Shore Trams & Pedestrians

- **ID:** T008
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/world/traffic/`, `game/entities/pedestrians/`
- **Depends On:** T007

## Goal
Bring Hong Kong Island to life using the real `5,003`-node / `5,952`-edge road network (`res://world/traffic_graph.json`):
1. `TrafficManager` (`game/world/traffic/traffic_manager.gd`): pools 25–40 civilian HK vehicles (`HK_Urban_Taxi`, `Green_Minibus`, `JDM_Street_Tuner`) around the active player/vehicle, driving smoothly along real OSM edges/intersections with forward obstacle/vehicle braking, siren yielding, and seamless `F` hijacking (promoting the AI vehicle into a player-drivable `DriftVehicleController`).
2. North Shore **Double-Decker Tram** (`game/world/traffic/hk_tram.gd` + lightweight procedural/Blender tram mesh) gliding along the Des Voeux / Hennessy / King's Road east–west corridor with tram bell chime.
3. `PedestrianManager` (`game/entities/pedestrians/pedestrian_manager.gd`): pools stylized sidewalk NPCs near the player in urban districts that stroll along road sidewalk offsets and panic/flee when vehicles speed nearby or wanted stars >= 1.
4. Mount cleanly inside `main.tscn` via a dedicated `LivingCityRoot` node/scene without breaking existing `T007` verification.

## Acceptance Criteria
1. `godot --headless --path game -- --verify-t008` confirms >= 15 active traffic vehicles advancing along `traffic_graph.json`, tram moving on corridor, and pedestrians spawned cleanly with zero errors (`T008_LIVING_CITY_OK`).
2. Driving through Central/Wan Chai shows live multi-lane HK traffic, trams, and sidewalk pedestrians reacting to the player.
