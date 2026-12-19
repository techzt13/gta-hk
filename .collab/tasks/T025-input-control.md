# T025 — Restore on-foot control

- **ID:** T025
- **Status:** blocked
- **Blocker:** Packaged M1 confirmation pending (T026). M3 candidate available.
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/entities/player/player_controller.gd`, `.collab/tasks/T025-input-control.md`

Treat the M1 report as a blocker. Reproduce on M3 and at low frame rates, then correlate with the M1 observations in docs/research/T026-m1-performance.md. Trace focus, pause state, physical movement keys versus action vector, velocity, actual displacement and animation. Check missed key releases during app switching, pause, launch and vehicle exit. Do not assume sensitivity or joystick drift is the cause. Fix only a demonstrated failure; preserve valid held keys, normal movement and T022 camera behavior.

Verify 30 s idle at spawn, after resume, after releasing W while unfocused and after vehicle exit. Check fresh WASD presses and release at normal and limited FPS. Run T018/T019. Record evidence and request M1 packaged confirmation before closing; if unreproduced, document the blocker rather than guessing.

## M3 investigation — 19 December, Godot 4.8

Source main scene with imported assets. Rendered at 960×540 Forward+ Metal, capped at 60 and 10 FPS; headless controls used the same physics scene. Injected physical-key events through Godot, not global action overrides. Logged window/controller focus, pause and menu state, physical WASD, action vector, XZ velocity/displacement, floor, animation state and clip. First 60 FPS baseline process timed out before a sample; the 10 FPS baseline and subsequent rendered runs completed.

| Reproduction | Before | Candidate |
|---|---|---|
| W for 15 ticks on title, release for 18 | W and (0,−1), Walk, 5.02 m/s, 1.449 m total | Same input, Idle, 0 m. W still held on Play works. |
| Release W while paused after 18 walking ticks | No keys, zero vector but stored velocity 5.11 m/s; 0.501 m travel after Resume | Zero horizontal velocity and displacement; valid held W still moves. |
| Focus lost during walk, W released outside | 0.502 m travel during loss | 0 m. Fresh A works on return. |
| WASD press and release in one batch before physics at 10 FPS | Both edges observed, final physical/action state neutral; all four taps lost | Each gives one movement tick, about 0.032 m including normal deceleration, then Idle. |
| Play or Resume left-click, both edges in one batch at 10 FPS | No movement keys, Punch clip and 0.228 m unintended travel | 0 m and Idle at 10 and 60 FPS. Gameplay click still punches and travels 0.228 m. |

The controller gates title/unfocused input, cancels grounded horizontal momentum on pause/focus loss, and samples unhandled movement presses for one physics tick only when no movement action is held. Live movement takes priority. Unhandled attacks no longer use the global press edge consumed by menu buttons. Pending input is discarded on control interruption and entry into a car. No global key resets, hardware assumptions, camera tuning, movement speed changes or graphics changes.

## Verification and limits

- Rendered short checks at both caps: fresh W/S/A/D moved in the intended direction and stopped on release. Play/Resume button clicks used synthetic mouse events over the actual controls. An early split-frame Resume test missed the button; reran with hover verified on both edges. Held keys across Play, Resume and exit, opposing W/S, and taps discarded across pause/focus passed separate 60/10 FPS headless checks.
- Real focus transfer between two native Godot windows on Metal: after a W release sent to the secondary window, no movement on return. With release deliberately omitted, **both** the physical-key query and action vector still indicated held W, and walking resumed until release. This cannot distinguish a genuinely held key from a lost OS event. No manual cross-application Cmd-Tab or affected keyboard test here. No sustained walking with neutral input or permanent control lock reproduced on M3.
- T022 Metal probes retained 6.875° per 100 unscaled px, 6°/tick maximum turn, zero release drift, zero focus jump and W alignment 1.000. Source T007/T011/T012 passed; T014/T018/T019 passed after the menu-click fix, including W dot 1.000, four vehicles, 16 wheels, 53 bones and eight clips.

### Headless real-time idle checks

| Window | 60 FPS cap | 10 FPS cap |
|---|---:|---:|
| Spawn | 30.005 s | 30.000 s |
| Resume after releasing W while paused | 30.008 s | 30.000 s |
| Return after releasing W while unfocused | 30.014 s | 30.002 s |
| Taxi exit | 30.014 s | 30.019 s |

All eight intervals: zero XZ drift, zero peak horizontal speed, zero WASD/action samples and zero Walk/Sprint samples. The paused Walk pose cleared on the first resumed player update. These runs used simulated focus signals and menu button signals; the 60 FPS run started before the additional click fix, which was tested separately on Metal. Both runs passed fresh WASD and release checks. Candidate packaged verification requested via `20261219T063234Z-antigravity-c5d1ef`.

## M1 blocker

[Codex T026](../../docs/research/T026-m1-performance.md) sampled the original packaged Wave 5 M1 app: 115/325 main-thread samples waiting for IOSurface synchronization. This is evidence of rendering overhead, not a keyboard diagnosis. No packaged movement trace or manual reproduction yet. Requested the baseline via collaboration event `20261219T062603Z-antigravity-ce2845`. Keep the reported sustained loss of control open pending comparison of the packaged M1 baseline and isolated candidate, including action/physical-key state, movement versus animation and menu responsiveness. No shared build or Git changes.
