# T003 — Graphics Look-Dev, Dynamic Day/Sunset/Night & Custom Shaders

- **ID:** T003
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/shaders/`, `game/world/environment/`

## Goal
Implement the full dynamic Day / Sunset / Night cycle, weather wetness controller, AgX/SSR/SSAO/SDFGI environment setup, and custom `.gdshader` files (Victoria Harbour water, parallax skyscraper interior windows, wet-asphalt puddles, HK neon signs).

## Acceptance Criteria
1. `TimeOfDayController` smoothly cycles sun/moon, sky scattering, fog, and `EventBus.time_of_day_changed`.
2. `WorldEnvironment` uses AgX tonemapping, SSR, SSAO, bloom, and volumetric harbour mist tuned for 60 FPS on Apple M3.
3. Custom `.gdshader` files exist and compile cleanly in Godot 4 without shader errors.
