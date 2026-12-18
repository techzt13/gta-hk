# T016 — Cinematic Sky Clouds, Dynamic Reflections, Dusk Mood & Final Release Rebuild

- **ID:** T016
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/shaders/hk_sky.gdshader`, `game/world/environment/hk_world_environment.tres`, `game/world/environment/hk_environment_rig.tscn`, `game/scenes/main.gd`, `game/scenes/main.tscn`, `game/ui/menus/menus_controller.gd`
- **Depends On:** T013, T014, T015

## Goal
Tie together the entire Wave 3 visual overhaul with atmospheric clouds, real-time sky/city reflections, golden neon dusk lighting, and a fresh downloadable macOS `.app` / `.dmg`:
1. **Custom Layered Hong Kong Sky Shader (`game/shaders/hk_sky.gdshader`):**
   - Replace flat procedural sky with drifting layered coastal clouds: backlit golden-pink at sunset, humid azure-white at noon, and moody starry/neon-glowing horizon at night.
2. **Dynamic Player-Following `ReflectionProbe` (`hk_environment_rig.tscn` / `time_of_day_controller.gd`):**
   - Add a `ReflectionProbe` centered near the active player/vehicle that updates cleanly (throttled: only when moving > 50 m or when time-of-day shifts significantly) so glass towers, car paint, and wet asphalt puddles reflect real colourful city/sky lighting instead of flat grey.
3. **Default Opening Mood & Lighting Polish:**
   - Set default startup time to **18:25 Golden Neon Dusk** (`start_hour = 18.4`, `road_wetness = 0.35`) so the Title Screen and opening Central spawn immediately show warm sunset clouds + glowing neon signs + lit skyscraper interiors + wet road reflections.
   - Tune `AgX` exposure/contrast/bloom and directional shadow bias cleanly (zero shadow acne or blown highlights).
4. **Full Integration & Mac Build:**
   - Mount `street_dressing.gd` cleanly in `main.tscn`, ensure `--verify-t007`, `--verify-t013`, `--verify-t014`, `--verify-t015`, and `--verify-t016` (`T016_VISUAL_OVERHAUL_OK`) all pass with zero warnings, and rebuild `builds/GTA_HK.app` + `builds/GTA_HK_macOS.dmg` via `./tools/build_mac.sh`.

## Acceptance Criteria
1. All verification checks (`--verify-t007`, `--verify-t013`, `--verify-t014`, `--verify-t015`, `--verify-t016`) print OK with zero shader/tangent errors.
2. `./tools/build_mac.sh` builds `builds/GTA_HK.app` and `builds/GTA_HK_macOS.dmg` cleanly and `builds/GTA_HK.app` opens straight to the interactive Title Screen in < 2 seconds.
