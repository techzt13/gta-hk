# GTA HK — Copy-Paste AI Prompts

Ready-to-paste prompts for **Zack's Antigravity** (`/Users/zacktudor/gta-hk`) and **Collaborator's Codex** (`/Applications/Github/gta-hk`).

---

## T030 — Source changes ready, exact locations still unverified

[Sign, hill and pause-menu results](docs/research/T030-signs-terrain.md). No new packaged build. Quit the old game and run `cd ~/gta-hk && godot --path game`. Revisit the sign and hillside, press Esc twice and check the resumed view. If anything remains, capture a short route from the starting taxi or a screenshot with the minimap visible. Record any stretched brown ground separately. Do not restart the whole task.

T029 complete in source: Low → Medium → High → Low; default Medium. Arrows and WASD share movement and driving actions. Restart from source to test.

## Central playtest — source only (T027 and T028 implemented)

Run `cd ~/gta-hk && godot --path game`. The Wave 5 package predates the repairs. Check the sidewalk start, taxi access and street ahead; drive two intersections and inspect for wall/ground texture stretching, misplaced trees/rails or floating markers. Keep the M1 comparison build unchanged.

[Road report](.collab/tasks/T027-central-roads.md) · [Arrival report](.collab/tasks/T028-central-arrival.md). Original radius rechecked: 0/152 measured road segments over 20% grade. Local T007 and T012 passed. Visual review remains open.

## Wave 6 — M1 loss of control and lag

The collaborator reports autonomous walking, no control and severe lag in Wave 5 on M1. Zack reports little or no lag on M3. Do not assume a common cause or change defaults for all Macs.

**December 19 priorities:** Before new feature work, review the uncommitted changes and prepare a Git checkpoint. Keep raw Tripo inputs, caches, local state and packaged builds excluded. Treat T025 as a candidate, not a verified release. Do not replace the M1 build before the December 20 playtest.

**Optional M3 check tonight:** Quit the older app. Run `cd ~/gta-hk && godot --path game` to test the current source. Use the same controls checklist as below. Record any failures separately from M1 results. T025 and T026 remain open until M1 feedback.

### T025 — Antigravity: awaiting packaged M1 verification

[Candidate input fixes](.collab/tasks/T025-input-control.md) tested on M3. Local source T018 and T019 passed. Sustained loss of control remains unconfirmed. Do not restart the implementation or change M3 graphics defaults.

### T026 — M1 build complete; awaiting player feedback

[Codex’s M1 report](docs/research/T026-m1-performance.md): five packaged checks passed and the T025 candidate launched. Use the December 19 14:45 build, not Wave 5. No rebuild or repeat profiling needed.

```text
Use the T025 build already launched on the M1. If closed, reopen it with:
open /Users/harvir/GTA-HK-T025.5aK1sLyM/builds/GTA_HK.app

Ask the player to click Play, stay hands-off for 30 seconds, tap and release WASD, then pause while walking, release W and resume. Hold W, Cmd-Tab away, release W, and return. Check that walking stops and fresh keys respond. Try the same short route on Medium and Low and note any stalls.

Record actual manual results in docs/research/T026-m1-performance.md, distinguishing untested steps from passes. Follow AGENTS.md for locks, task status and announcement. Release the lock while waiting for feedback. No shared game edits or Git operations.
```

## Completed Milestones `[DONE]`

### Wave 5 — Controls and graphics (`T022`–`T024`) `[DONE]`
- [x] **T022** — Camera sensitivity and character rotation.
- [x] **T023** — Steering response and spin recovery.
- [x] **T024** — High graphics preset freeze mitigation.

December 19, 14:09: Mac app and DMG built. Packaged checks T007, T011, T018, T019 and T020 passed; app signature and DMG checksum verified. Wave 4 backup: `builds/Wave4/`. Follow-up M1 input and performance reports are tracked separately under Wave 6 (T025–T026).

<details>
<summary>Archived build instructions for Codex (not an active assignment)</summary>

```text
Build and launch GTA HK on this Apple Silicon Mac for local playtesting.
In /Applications/Github/gta-hk, read AGENTS.md, check inbox and locks, and confirm the synced T019–T024 assets, city chunks, dashboard, controls and graphics fixes are present. Use the current synced files, not a Git checkout. No pulls, resets, commits, pushes or asset regeneration.

Copy game/ (excluding .godot) and tools/build_mac.sh into a fresh local folder outside Syncthing, preserving paths. From that copy run ./tools/build_mac.sh with Godot 4.8. Keep all build changes local.

Verify the app and DMG exist. Run "builds/GTA_HK.app/Contents/MacOS/GTA HK" --headless -- --verify-t007 and repeat for t011, t018, t019 and t020. Check each success marker. If anything fails, report the exact error. Otherwise run open builds/GTA_HK.app and leave it running for the player. Share the full app path so they can reopen it later.
```

</details>

### Wave 4 (`T018`–`T021`) `[DONE]`
- [x] **T021** — Driving dashboard and independent vehicle indicators (`codex`).
- [x] **T020** — Procedural Hong Kong city upgrade and Mac release (`antigravity`).
- [x] **T019** — Four imported vehicles and protagonist (`antigravity`).
- [x] **T018** — Fix Car-Exit `W`-Backwards Bug & Upgrade to Real 2K/4K Poly Haven HDRI Skies + Scanned PBR (`antigravity`)

### Visual Hotfix (`T017`) `[DONE]`
- [x] **T017** — Fix Road/Sidewalk Geometry, Giant Beacons, Blown-Out Neon & Streetlamp Clearance (`antigravity`)

### Wave 3 — Graphics & Visual Overhaul (`T013`–`T016`) `[DONE]`
- [x] **T013** — PBR Buildings, Ground-Floor Shopfronts, Roof Masking & Multi-Layer Terrain (`antigravity`)
- [x] **T014** — Articulated 3D Protagonist, Varied HK Pedestrians & Vehicle Visual Polish (`antigravity`)
- [x] **T015** — Dense HK Street Dressing, Victoria Peak Forest Canopy & Neon Corridors (`antigravity`)
- [x] **T016** — Cinematic Sky Clouds, Dynamic Reflections, Dusk Mood & Final Release Rebuild (`antigravity`)

### Hotfix (`T012`) `[DONE]`
- [x] **T012** — Fix macOS Startup "Not Responding" Freeze & Parallax Shader Tangent Warnings (`antigravity`)

### Wave 2 — Playable v1 to macOS `.dmg` Release (`T007`–`T011`) `[DONE]`
- [x] **T007** — Main Scene Integration (Playable GTA HK v1) (`antigravity`)
- [x] **T008** — Living City: OSM Traffic, North Shore Trams & Pedestrians (`antigravity`)
- [x] **T009** — Heists, Safehouse Garage & District Takeover Loop (`antigravity`)
- [x] **T010** — Procedural Audio, City Radio & Police Dispatch Voices (`antigravity`)
- [x] **T011** — Kowloon Horizon Skyline, Menus & macOS `.app`/`.dmg` Release (`antigravity`)

### Wave 1 — Foundation (`T001`–`T006`) `[DONE]`
- [x] **T001** — Godot 4 Metal 3 Project Bootstrap (`antigravity`)
- [x] **T002** — Real Hong Kong Island 3D Map Pipeline (`antigravity`)
- [x] **T003** — Graphics Look-Dev, Dynamic Day/Sunset/Night & Custom Shaders (`antigravity`)
- [x] **T004** — Headless Blender Hong Kong Vehicle Fleet (`codex`)
- [x] **T005** — Headless Blender Hero Hong Kong Landmarks (`antigravity`)
- [x] **T006** — Third-Person Player, Drift Driving & Wanted/Minimap HUD (`antigravity`)

*(Onboarding prompts for fresh machines are preserved in [COLLAB_SETUP.md](COLLAB_SETUP.md).)*
