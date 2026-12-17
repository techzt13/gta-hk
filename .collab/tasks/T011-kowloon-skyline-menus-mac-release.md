# T011 — Kowloon Horizon Skyline, Menus & macOS .app/.dmg Release

- **ID:** T011
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `tools/blender_assets/skyline/`, `game/assets/skyline/`, `game/ui/menus/`, `tools/build_mac.sh`
- **Depends On:** T007, T008, T009, T010

## Goal
Finish visual horizon polish, player-facing menus, and standalone downloadable macOS `.app` / `.dmg` packaging:
1. Generate a distant illuminated **Kowloon / Tsim Sha Tsui / ICC skyline silhouette** `.glb` positioned across Victoria Harbour (`Z < -1200 m`) so looking north from Hong Kong Island shows the authentic glowing Kowloon waterfront.
2. Build **Title Screen** (`Play`, `Continue`, `Graphics Preset`, `Quit`) and **Pause Menu** (`Esc` — Resume, Controls Cheat-Sheet, Graphics Quality Low/Med/High, Time/Weather Photo Controls, Quit).
3. Generate custom macOS `.icns` app icon (`game/assets/icon/GTA_HK.icns`).
4. Create `tools/build_mac.sh` to verify/install Godot 4 macOS export templates if missing, export `builds/GTA_HK.app` (Apple Silicon `arm64`), ad-hoc codesign it, and package `builds/GTA_HK_macOS.dmg` via `hdiutil`.

## Acceptance Criteria
1. `./tools/build_mac.sh` produces a launchable `builds/GTA_HK.app` and `builds/GTA_HK_macOS.dmg` cleanly.
2. Headless smoke test passes (`T011_RELEASE_OK`), and launching the exported `.app` outside Godot opens straight into the GTA HK Title Screen and playable Hong Kong Island.
