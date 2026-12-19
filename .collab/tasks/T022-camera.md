# T022 — Camera and character spin

- **ID:** T022
- **Status:** done
- **Owner:** antigravity
- **Track:** A
- **Paths:** `game/entities/player/player_controller.gd`, `.collab/tasks/T022-camera.md`

Trace idle yaw and movement input before tuning. Test mouse capture, focus changes, trackpad deltas and vehicle exit. Reduce look sensitivity and smooth character turns without residual drift. Verify 30 seconds hands-off before and after focus and exit, W alignment, and T018/T019. Record before/after measurements, unresolved symptoms and untested cases.

## Diagnosis and changes

Godot 4.8 Forward+ Metal on Apple M3, 960×540. Before tuning, the movement vector stayed zero and body yaw stayed fixed, but captured pointer events changed yaw by up to 3.136 rad in a 4 s trace. Godot delivered real nonzero pointer packets: e.g. 86 screen pixels became 172 viewport pixels. These traces do not establish autonomous rotation with zero pointer input. There was no on-foot idle yaw integrator.

Use `screen_relative` at 0.0012 rad/pixel instead of scaled `relative` at 0.0028. Reject nonfinite deltas, noise below 0.5 px and jumps over 512 px. Suppress transient look for 80 ms when control returns after capture, pause, focus or vehicle exit. Unfocused movement cannot turn the character. Visual yaw now follows the shortest arc at up to 360°/s, easing near its target only while moving. The physics root stays neutral after exit.

## Rendered input probes

| Injected motion / sampled turn | Before | After (short run) |
|---|---:|---:|
| Capture jump, 640 px | −102.67° | 0° |
| 100 screen px at 1.5× viewport scale | −24.06° | −6.88° |
| 100 × 0.2 px jitter | −3.21° | 0° |
| 1,200 px spike | −192.51° | 0° |
| Focus loss and return, 80 px each | −25.67° | 0° |
| Immediate 80 px after taxi exit, heading error | −12.83° | <0.00001° |
| Peak visual turn per 60 Hz tick | 35.32° | 6.00° |
| Drift after movement release | 0° | 0° |

The short run received 27 nonzero pointer events during the first 2 s and camera yaw changed 0.293 rad. This was not a hands-off interval. Ordinary pointer input is still intentionally accepted after the transition guard; the origin of those packets was not determined. A very fast intentional swipe above the warp threshold can be discarded. Trackpad-like deltas were injected; no physical trackpad-specific test or manual macOS app switch. Focus transitions used Godot Window signals. Pause/Resume used the real menu and cursor modes.

Metal also passed deliberate look after Resume and after focus, 20 rapid 10 px samples at 2× stretch, and W after exit (direction dot 1.000, measured velocity dot 0.99999988). The 2 s intervals following focus and exit had no pointer packets and zero yaw, pitch or visual turn. A longer rendered attempt was repeatedly interrupted by device input before obtaining a 30 s initial sample. It did not verify live hands-off behavior.

Headless source checks passed: T018 (W dot 1.000, 3 HDRIs, 15 PBR maps), T019 (4 vehicles, 16 wheels, 16 lights, 4 RHD, 53 bones, 8 clips), T007, T011 and their T012 startup checks. In separate 90-tick action tests, the character traveled 2° rather than 358° between +179° and −179° in both directions. 90° and 180° turns peaked at 6°/tick; all endpoints were within 0.00004° of target.

## Controlled hands-off verification

The actual main scene ran headlessly in real time with player physics active, no pointing device and no mouse capture. The initial interval was 30.012 s (1,802 physics ticks), after simulated focus loss/return 30.013 s (1,800 ticks), and after 12 ticks in the taxi and exit 30.014 s (1,801 ticks). Every sample had zero movement input and zero change in yaw, pitch and visual heading. World camera direction varied by at most 0.000000232 rad. A partial 30° turn stopped on release; movement during lost focus did not rotate the character. After exit, both W direction and measured velocity matched camera forward (dot 1.000). This confirms no autonomous drift in the controller, not 90 seconds of uninterrupted live macOS device testing.
