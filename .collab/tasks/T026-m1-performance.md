# T026 — Reproduce M1 control loss and profile lag

- **ID:** T026
- **Status:** blocked
- **Owner:** codex
- **Track:** B
- **Paths:** `docs/research/T026-m1-performance.md`, `.collab/tasks/T026-m1-performance.md`

Start with one instance of the existing packaged Wave 5 build on the affected M1 before rebuilding. Record app version/time, actual render resolution, preset, and peripherals. Observe 30 s hands-off after Play, tap and release W, try A/D, Pause/Resume, then switch apps while holding W and release outside. Identify when controls fail, whether menus still respond, and whether the character moves in world space or only animates. Share reproduction steps promptly with T025 via the report and announce.

Compare Medium and Low with identical view/route and resolution, recording frame-time median, p95, stalls and input response after warmup. Separate loading from steady gameplay. If necessary, use an isolated local copy for instrumentation, distinguishing its results from the package. Trace focus, movement actions, position and frame time during loss of control. Trial targeted performance improvements only in the isolated copy; compare before/after, report limitations and recommend the narrowest fix. No shared game edits. Retest the candidate T025 fix on M1 when available.

## Results

Original Wave 5 app sampled before any rebuild. Player reported it was working fine on manual retest. Sustained control loss was not reproduced. Isolated M1 Medium/Low/render-scale comparison and T025 candidate headless input tests completed. Native UI access unavailable; focused route and packaged candidate manual verification remain open. See [full report](../../docs/research/T026-m1-performance.md).

Packaged candidate built and launched. All five packaged smoke checks, signature and DMG verification passed. Awaiting player manual feedback on idle, WASD, pause, focus and Medium/Low route. Lock released while awaiting report.
