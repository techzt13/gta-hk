# T023 — Steering and unwanted spin

- **ID:** T023
- **Status:** done
- **Owner:** codex
- **Track:** B
- **Paths:** `game/entities/vehicles/drift_vehicle_controller.gd`, `.collab/tasks/T023-steering.md`

Trace neutral steering and yaw torque. Ease player A/D input, reduce high-speed steering, preserve low-speed maneuvering, AI and intentional handbrake drift. Test all four vehicles at rest for 30 seconds, short taps, release, sustained turns and drift recovery. Run T007/T019. Record before/after measurements, unresolved symptoms and untested cases.

## Findings and fix

Neutral input read zero and did not request drift torque. The old 5.2 rad/s steering ramp reached nearly full lock in 100 ms regardless of speed. Front tyre forces then produced substantial yaw, and handbrake assist used raw key input. Uneven axle loads also tilted suspension thrust on level ground, causing idle creep.

Player lock now tapers above 5 m/s, with slower turn-in, faster centring and eased drift assist. Grounded yaw damping responds to speed, chassis inertia, steering release and handbrake state. Player and parked suspension use the road normal on supporting surfaces. AI and scripted overrides retain the old response.

## Verification

Godot 4.8, isolated copy, Medium, fixed 60 Hz physics. Used the four vehicle scenes on a flat test surface, with two seconds to settle and scripted player input actions. Values are before → after. Yaw is integrated signed vertical angular velocity in degrees, including two seconds of coasting after releasing controls. Left taps held W+A for 100 ms. Turns held W+A for 2 s. Drift held W+A+Space for 750 ms.

| Vehicle | 30 s idle end km/h | Tap at 90 km/h | Turn at 90 km/h | Turn at 144 km/h | Drift at 72 km/h |
|---|---:|---:|---:|---:|---:|
| Taxi | 1.36 → 0.00 | 48.08 → 1.12 | 351.2 → 97.8 | 352.8 → 91.0 | 215.0 → 87.9 |
| Minibus | 2.05 → 0.00 | 34.94 → 0.71 | 262.3 → 83.8 | 278.3 → 75.4 | 153.4 → 61.8 |
| Tuner | 0.22 → 0.00 | 30.91 → 0.90 | 368.6 → 84.7 | 381.5 → 75.8 | 219.2 → 83.0 |
| Cruiser | 0.01 → 0.00 | 28.60 → 0.78 | 322.9 → 83.1 | 342.2 → 72.2 | 189.1 → 74.7 |

- All four stayed stationary at displayed precision, both occupied and parked. Right taps at 90 km/h fell from 28.6–47.9° to 0.65–1.03° in magnitude. Both directions centred within two ticks after release and no tap triggered drift.
- Starting at 4 m/s, one second of W+A achieved 27.9–32.6° wheel lock against original 28–34°. All four intentional drifts registered. Peak absolute yaw rate 1–2 seconds after drift release was below 0.6°/s. A separate neutral 2 rad/s yaw disturbance at 20 m/s produced 6.3–8.7° integrated yaw, down from 14.3–26.3°.
- One-second AI full-steer traces matched baseline for every preset. T007_INTEGRATION_OK, T019_TRIPO_ASSETS_OK and T006_GAMEPLAY_VERIFY_OK passed headlessly.
- Rendered M1 Metal Forward+ run confirmed Medium with SDFGI off. Repeated steering and handbrake tests with W held through recovery. After a two-second intentional drift, all four turned less than 12° more over the next two seconds.
- Residual behaviour: full steering at 144 km/h can still trigger the lateral-slip drift flag on the taxi and minibus. Both recovered on release. Prolonged handbrake turns can intentionally exceed 180°. No manual city, uneven-road, collision, controller hardware, High preset or packaged build tests.
