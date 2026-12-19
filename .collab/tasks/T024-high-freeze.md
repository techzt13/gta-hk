# T024 — High graphics beachball on macOS

- **ID:** T024
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/ui/menus/menus_controller.gd`, `.collab/tasks/T024-high-freeze.md`

Priority before T022. Reproduce on rendered Metal, measure first and repeat switches, isolate SDFGI and volumetric fog separately. Check title and pause menus. Fix the stall, retaining Medium default and an honest supported High preset. Test repeated Medium → High → Medium with gameplay resuming; report timings, any fallback and unresolved issues. Headless checks alone cannot establish success.

## Diagnosis — Apple M3, Godot 4.8 Forward+ Metal, 1280×720

Measured wall time between rendered frames (`frame_post_draw`), 12 frames per switch after startup. Baseline Medium median 21.07 ms. Original title cycle reached Low but did not complete the first High sample before the 75 s process timeout; no repeat measurement for that combined preset. Separate fresh runs toggling one effect from Medium:

| Effect | First activation peak | Repeat peak |
|---|---:|---:|
| SDFGI | 9,445.36 ms | 92.99 ms |
| Volumetric fog | 192.90 ms | 38.00 ms |

SDFGI was the dominant isolated stall. The property setter itself took only 0.03 ms. High now increases SSR from 48 to 96 steps and SSAO detail from 0.5 to 0.8. No runtime SDFGI or volumetric fog; standard atmospheric fog remains. Both menus disclose the tradeoff in tooltips. Medium remains the default.

## Retest

- First revised run: direct Medium → High peaks 22.53 / 22.56 ms. Cycling the title button via Low → High peaked at 22.34 / 44.27 ms. First return to Medium peaked at 121 ms. T011/T007 and their T012 startup checks passed.
- A rapid Play → Pause → High run had a 13.89 s outlier. A control timed out during Pause on Medium alone, before any High selection. Overlapping Metal test instances also timed out, including one before the baseline sample. These timeouts are not attributed to High. A subsequent isolated rapid test completed all three High → Medium → resume cycles, High peaks 23.55 / 21.11 / 21.06 ms, with one 342.52 ms frame on resume. Intermittent general pause/render stalls remain unexplained; no guarantee against unrelated frame hitches.
- Final single-instance Metal run, separating gameplay and opening Pause from the changes: direct High peaks 19.89/24.86 ms, title button High 30.11/22.04 ms, pause button High 31.87/21.47/23.27 ms. Returns to Medium peaked at 180.50 ms across all paths. Gameplay resumed with physics advancing on every cycle. Automated button signals in source project; no packaged or manual test.
