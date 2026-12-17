# GTA HK — Shared Technical Interfaces

This document defines the strict contracts between **Map Pipeline**, **3D Blender Assets**, **Godot Core / Shaders**, and **Gameplay / UI** so Track A and Track B can be developed in parallel and integrate cleanly.

---

## 1. World Coordinate System

* **Engine:** Godot 4 (right-handed Y-up metric coordinates, `1 unit = 1 meter`).
* **Axes:**
  * `+X` = East
  * `-Z` = North
  * `+Y` = Up
* **World Origin `(0.0, 0.0, 0.0)`:** Central Waterfront / Connaught Road (`22.2810° N, 114.1580° E`, sea level `Y = 0.0 m`).
* **Ocean Level:** Victoria Harbour & South China Sea water plane rests at `Y = 0.0`. Land and seawalls sit at `Y >= 0.5 m`.

---

## 2. Map Chunk Naming & Manifest Schema

* **Chunk Size:** `500 m × 500 m` grid indexed by integer `(cx, cz)` where `cx = floor(x / 500)` and `cz = floor(z / 500)`.
* **Chunk File Path:**
  * `game/world/chunks/chunk_<cx>_<cz>_lod0.glb` (0–450 m: detailed roads, sidewalks, buildings, props, colliders)
  * `game/world/chunks/chunk_<cx>_<cz>_lod1.glb` (450–1500 m: simplified blocks & arterials)
  * `game/world/chunks/chunk_<cx>_<cz>_lod2.glb` (1500 m+: distant terrain/skyline mass)
* **Chunk Manifest (`game/world/chunk_manifest.json`):**
  ```json
  {
    "origin_lat": 22.281,
    "origin_lon": 114.158,
    "chunk_size_m": 500,
    "chunks": [
      {
        "id": "chunk_0_0",
        "cx": 0,
        "cz": 0,
        "bounds_min": [0.0, -5.0, 0.0],
        "bounds_max": [500.0, 420.0, 500.0],
        "district": "Central",
        "lods": {
          "0": "res://world/chunks/chunk_0_0_lod0.glb",
          "1": "res://world/chunks/chunk_0_0_lod1.glb",
          "2": "res://world/chunks/chunk_0_0_lod2.glb"
        }
      }
    ]
  }
  ```
* **Traffic & Minimap Graph (`game/world/traffic_graph.json`):**
  ```json
  {
    "nodes": [{"id": 1, "pos": [12.5, 1.2, -45.0], "type": "intersection"}],
    "edges": [
      {
        "from": 1,
        "to": 2,
        "road_class": "primary",
        "lanes": 2,
        "speed_limit_kph": 50,
        "oneway": false,
        "waypoints": [[12.5, 1.2, -45.0], [45.0, 1.2, -48.0]]
      }
    ]
  }
  ```

---

## 3. 3D Asset & Blender `.glb` Conventions

* **Units & Orientation:** `1.0 Blender unit = 1 meter`, Forward = `-Z`, Up = `+Y`, Scale applied `(1, 1, 1)`.
* **Pivot:** Bottom-center of bounding box at `(0, 0, 0)` resting on `Y = 0`.
* **Vehicles (`game/assets/vehicles/*.glb`):**
  Required named child nodes inside the `.glb` root:
  * `Chassis` (main body mesh)
  * `Wheel_FL`, `Wheel_FR`, `Wheel_RL`, `Wheel_RR` (centered on each wheel axle)
  * `Headlight_L`, `Headlight_R`, `Taillight_L`, `Taillight_R` (markers or emissive meshes)
  * `DriverSeat` (`Node3D` / Empty positioned where the driver sits, facing `-Z`)
  * `Exhaust_L` (optional particle anchor)
* **Hero Landmarks (`game/assets/landmarks/*.glb`):**
  * Origin at ground-level footprint center `(0, 0, 0)`, rotated to real compass heading (`-Z = North`).
  * Separate emissive night-window material slot named `Mat_NightWindows` or `Mat_NeonAccent` so `TimeOfDayController` can modulate glow cleanly.
* **Characters (`game/assets/characters/*.glb`):**
  * Standard humanoid height `~1.75 m`, feet at `Y = 0`, facing `-Z`.
  * Required animation clips: `Idle`, `Walk`, `Run`, `Sprint`, `Jump`, `Vault`, `Punch`, `DriveIdle`.

---

## 4. Godot Physics Collision Layers (1–8)

Configure these exact layer names in `game/project.godot`:

| Layer # | Name | Used For |
| :--- | :--- | :--- |
| `1` | `WorldTerrain` | Terrain mesh, roads, sidewalks, bridges |
| `2` | `WorldBuildings` | Buildings, walls, street props, barriers |
| `3` | `Water` | Victoria Harbour & ocean surface |
| `4` | `Player` | On-foot player `CharacterBody3D` |
| `5` | `Vehicles` | Drivable & AI traffic vehicles |
| `6` | `Police` | Police cruisers, PTU vans, helicopter |
| `7` | `Pedestrians` | Sidewalk NPCs |
| `8` | `Triggers` | Heist zones, safehouses, checkpoints |

---

## 5. Godot Autoloads & `EventBus` Signals

Planned autoload singletons in `game/project.godot`:
* `EventBus` (`res://autoloads/event_bus.gd`)
* `GameState` (`res://autoloads/game_state.gd`)

Required `EventBus` signals:
* `time_of_day_changed(hour: float, phase_name: String)` (`"day" | "sunset" | "night"`)
* `weather_changed(rain_intensity: float, wetness: float)`
* `wanted_level_changed(stars: int, cooldown_progress: float)`
* `cash_changed(banked: int, unbanked: int)`
* `district_entered(district_name: String)`
* `heist_started(heist_id: String)`
* `heist_completed(heist_id: String, reward: int)`
* `player_entered_vehicle(vehicle: Node3D)`
* `player_exited_vehicle(vehicle: Node3D)`
