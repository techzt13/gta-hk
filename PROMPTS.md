# GTA HK — Copy-Paste AI Prompts

Ready-to-paste prompts for **Zack's Antigravity** (`/Users/zacktudor/gta-hk`) and **Collaborator's Codex** (`/Applications/Github/gta-hk`).

---

## Hotfix / Wave 3 Polish — Startup Hang & Shader Warnings (`T012`)

### `T012` — Fix macOS Startup "Not Responding" Freeze & Parallax Shader Tangent Warnings
```text
Follow AGENTS.md, docs/INTERFACES.md, and .collab/tasks/T012-startup-freeze-and-shader-fix.md.
Check `python3 tools/collab/collab.py inbox` and `locks`, lock T012 (`python3 tools/collab/collab.py lock --task T012 --paths game/world/world_streamer.gd game/world/environment/hk_world_environment.tres game/world/environment/time_of_day_controller.gd game/shaders/parallax_interior.gdshader game/ui/menus/menus_controller.gd game/scenes/main.gd`), and mark `.collab/tasks/T012-startup-freeze-and-shader-fix.md` `in_progress` / `antigravity`.

Fix the 8–15s startup "Not Responding" stall and parallax shader tangent warnings diagnosed from `builds/GTA_HK.app`:
1. Smooth frame-budgeted streaming (`game/world/world_streamer.gd`): set `max_loads_per_frame = 1`, `max_in_flight_loads = 2`, cap chunk instantiation to at most 1 completed chunk per frame, sort queued chunks strictly closest-first so Central LOD0 loads first, and defer distant LOD2 chunks until after the first 10 rendered frames so the Title Screen is interactive in < 1 second.
2. Instant-boot default graphics preset (`game/world/environment/hk_world_environment.tres` & `game/ui/menus/menus_controller.gd`): default startup preset to `Medium` (`ssr_enabled = true`, `ssao_enabled = true`, `glow_enabled = true`, `sdfgi_enabled = false`, `volumetric_fog_enabled = false`) so Apple Silicon M3 boots immediately without Frame-1 SDFGI stall; keep `High` (SDFGI + Volumetric Fog) selectable via the Graphics Preset toggle.
3. Eliminate tangent warnings (`game/shaders/parallax_interior.gdshader` & `game/world/environment/time_of_day_controller.gd`): compute wall tangent/bitangent basis analytically from `NORMAL` (triplanar wall basis) instead of reading vertex `TANGENT`/`BINORMAL`, and skip applying the parallax shader to distant `LOD2` chunks.
4. Rebuild the standalone macOS app and `.dmg` by running `./tools/build_mac.sh`.

Verify:
- `godot --headless --path game -- --verify-t007` and `--verify-t011` pass with ZERO `parallax_interior.gdshader` tangent warnings (`T012_STARTUP_FIX_OK`).
- Launch `builds/GTA_HK.app` briefly to confirm the Title Screen renders interactively in < 2 seconds without freezing.
Mark T012 `done`, unlock, and announce.
```

---

## Wave 2 — Playable v1 to macOS `.dmg` Release (`T007`–`T011`) `[DONE]`

- [x] **T007** — Main Scene Integration (Playable GTA HK v1) (`antigravity`)
- [x] **T008** — Living City: OSM Traffic, North Shore Trams & Pedestrians (`antigravity`)
- [x] **T009** — Heists, Safehouse Garage & District Takeover Loop (`antigravity`)
- [x] **T010** — Procedural Audio, City Radio & Police Dispatch Voices (`antigravity`)
- [x] **T011** — Kowloon Horizon Skyline, Menus & macOS `.app`/`.dmg` Release (`antigravity`)

---

## Wave 1 — Foundation (`T001`–`T006`) `[DONE]`

- [x] **T001** — Godot 4 Metal 3 Project Bootstrap (`antigravity`)
- [x] **T002** — Real Hong Kong Island 3D Map Pipeline (`antigravity`)
- [x] **T003** — Graphics Look-Dev, Dynamic Day/Sunset/Night & Custom Shaders (`antigravity`)
- [x] **T004** — Headless Blender Hong Kong Vehicle Fleet (`codex`)
- [x] **T005** — Headless Blender Hero Hong Kong Landmarks (`antigravity`)
- [x] **T006** — Third-Person Player, Drift Driving & Wanted/Minimap HUD (`antigravity`)

*(Onboarding prompts for fresh machines are preserved in [COLLAB_SETUP.md](COLLAB_SETUP.md).)*
