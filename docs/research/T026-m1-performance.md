# T026 — M1 Wave 5 playtest and performance

## Existing packaged baseline (pre-rebuild)

- App: /Users/harvir/GTA-HK-Wave5.U3Rml3kc/builds/GTA_HK.app; version 1.0.0, built Dec 19 at 14:20 local time, arm64, Godot 4.8.
- Started one packaged instance at 14:28 with `--resolution 1280x720`; Medium is the compiled default. Requested window size is 1280×720; actual backing pixel/render dimensions and active preset during the sample cannot yet be confirmed. M1 MacBook Air (MacBookAir10,1), 16 GiB, 7-core GPU, macOS 26.7.4. Built-in Retina screen mirrored to LF22T35; actual input peripherals unknown.
- At 14:30 a five-second process sample (325 main-thread samples) showed 115 samples under IOSurfaceSharedEvent waitUntilSignaledValue and other stacks in AGX/Metal encoding and resource management. Process physical footprint 2.5 GiB. This is direct packaged evidence of rendering synchronization overhead; it does not establish FPS, whether the title or Play was active, or the cause of lost keyboard control.
- Native UI discovery timed out, and selecting the application returned “Sky Computer Use service startup request failed.” Asked the player to execute the 30-second hands-off, W/A/D tap/release, pause/resume and focus-switch checks. Awaiting observation. Autonomous walking, actual displacement versus walk animation, loss of action state and menu behavior remain unconfirmed on this instance.
- No rebuild performed. Source inspection of the packaged snapshot shows the controller polls Input.get_vector for movement; the earlier T022 changes use screen_relative and guard focus/capture changes. Testing these source paths in isolation is possible after the packaged reproduction attempt.

### Manual packaged outcome

The player completed the requested test and closed the app. Their report was “it seems to be working fine now”. No failing transition or autonomous walking was reported on this run. The reply did not specify each step independently or distinguish displacement from animation. The prior intermittent symptom remains unconfirmed.

## First isolated source profile

Copied the exact Wave 5 source and its imports from the existing local build. Added a temporary autoload for frame-post-draw timing and action/position observations. No shared game edits. Rendered Forward+ Metal on M1, requested 1280×720 window, screen scale 2.0, logical viewport 1920×1080. Each condition had 15 s warmup and 12 s sampling. Started each condition by returning to the initial spawn, with live traffic and pedestrians still active.

| Condition | Frames | Median ms | p95 ms | Max ms | >100 ms |
|---|---:|---:|---:|---:|---:|
| Medium, scale 1 | 242 | 49.43 | 58.60 | 65.96 | 0 |
| Low, scale 1 | 88 | 93.33 | 116.43 | 4102.57 | 15 |
| Medium, scale 0.5 | 225 | 52.98 | 59.67 | 181.77 | 1 |

Medium and Low held zero displacement and idle animation with zero movement actions. All scripted W releases ended with zero input and velocity. Medium coasted 0.47 m after release. The half-scale idle interval displaced 6.4 m horizontally despite zero action and idle animation at the end; traffic/collision and spawn re-positioning were not isolated, so this is not evidence of autonomous walking. Low's severe stall and different order make this comparison insufficient to conclude Low or half scale is inherently slower. A fixed-view repeat is needed.

## T025 candidate and fixed-position repeat

Used the synced candidate controller in the isolated copy; no shared code changed or app repackaged. Disabled player physics only during each frame sample, restored it for input probes, and re-ordered the conditions (Low first). Active traffic and environment still run. The window was unfocused during this rendered test, so the input gate worked but physical responsiveness could not be measured. Conditions used 15 s warmup and 10 s sampling.

| Condition | Frames | Median ms | p95 ms | Max ms | >100 ms |
|---|---:|---:|---:|---:|---:|
| Low, scale 1 | 246 | 39.29 | 46.98 | 58.90 | 0 |
| Medium, scale 1 | 171 | 57.98 | 73.63 | 98.32 | 0 |
| Medium, scale 0.5 | 223 | 45.15 | 50.95 | 53.96 | 0 |

The repeat suggests an interaction between GPU cost and intermittent stalls. Relative to the second Medium sample, Low reduced median frame time by 32%, and half 3D render scale reduced median by 22%. Neither achieved 60 FPS. These are fixed-view samples and the render-scale visual quality tradeoff was not inspected; do not extrapolate to the city route or change defaults for all Macs. The first Low result was much worse and shows the need for repeated, focused route samples.

Candidate input follow-up at a 10 FPS headless cap used explicit simulated focus, real player/controller and action press/release. W, A and D each moved approximately 2.25 m over 350 ms held plus settling, then returned to zero horizontal velocity and idle. Pause release horizontal displacement ~0.00025 m, focus release zero displacement, both zero velocity and idle. All six scripted checks passed (zero failures). This supports the candidate state handling on M1 but does not verify OS-level physical key release or packaged control behavior.

## Recommendation and open issues

Offer Low on the affected M1 if Medium feels sluggish. Consider an optional per-device 3D render-scale setting (keep UI resolution) after verifying a less aggressive scale such as 0.75 on a repeatable route. Do not change defaults on the strength of these two samples. Profile the intermittent stalls separately, particularly Metal synchronization and streaming; the five-second sample alone cannot resolve them. The original player reported normal operation on the packaged retest, so the sustained control-loss symptom remains intermittent/unreproduced. No actual first failure, key-event trace, physical keyboard focus-loss result or packaged T025 candidate confirmation was available. Native computer-use access remained unavailable; a new packaged comparison and explicit manual transition observations are pending if the symptom returns or the manager requests validation. No rebuild was performed.

## Packaged T025 candidate — manual playtest handoff

- Fresh local copy of the current synced files, built Dec 19 at 14:45 local time with Godot 4.8 stable. Player controller SHA-256: `35e434a3de9cd00172db6747084a89e0a6c64b14289d3f04d174a38f63a1ec4b`.
- App: `/Users/harvir/GTA-HK-T025.5aK1sLyM/builds/GTA_HK.app` (294 MiB, arm64). DMG: `/Users/harvir/GTA-HK-T025.5aK1sLyM/builds/GTA_HK_macOS.dmg` (233 MiB).
- App signature valid, DMG CRC32 977EF11D verified. All five packaged tests exited zero: T007_INTEGRATION_OK, T011_RELEASE_OK (Medium), T018_CAR_EXIT_AND_PBR_OK (dot 1.000), T019_TRIPO_ASSETS_OK (4 vehicles, 53 bones, 8 clips), T020_REAL_HK_RELEASE_OK (47,254 building triangles).
- Launched candidate at requested 1280×720 and confirmed process running after 11 seconds. Wave 5 baseline preserved. No previous automated profiling repeated.
- Manual candidate controls, focus, route and stall observations are pending the player's feedback. No pass is claimed for these steps.
