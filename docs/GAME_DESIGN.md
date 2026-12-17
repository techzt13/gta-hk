# GTA HK — Game Design Document

## 1. Vision & Core Pillars

**GTA HK** delivers a dense, high-craft third-person open-world crime & driving experience across the **real geography of Hong Kong Island**.

### Design Pillars
1. **Authentic Hong Kong Identity:** Every street, harbourfront curve, and mountain switchback mirrors real Hong Kong Island—packed with red urban taxis, hanging vertical neon signs, double-decker trams, and iconic skyline silhouettes.
2. **Instant Tactile Fun:** Seamless transitions between snappy third-person on-foot traversal/combat and weighty, drift-ready arcade-sim driving.
3. **Addictive Push-Your-Luck Loop:** Pulling off a heist is only half the job—your cash isn't safe until you shake the HK Police and make it back to a safehouse.

---

## 2. Controls & Core Gameplay Systems

### Third-Person On-Foot Controls
- **Move / Sprint:** `WASD` + `Shift` (camera-relative third-person orbit via mouse).
- **Jump / Vault / Climb:** `Space` — fluidly vaults low barriers, market stalls, and harbour railings.
- **Combat & Gadgets:**
  - `Left Click` — Combo melee brawling / equipped action weapon.
  - `Right Click` — Aim / lock-on / counter-guard.
  - `Q` / `1-3` — Tactical getaway gadgets (EMP pulse to stall police cruisers, smoke/flash canister, portable boost/ram).
- **Enter / Hijack Vehicle:** `F` — Instantly opens/hijacks nearby parked or moving traffic vehicles.

### Driving & Drift Physics
- **Throttle / Brake-Reverse:** `W` / `S`
- **Steer:** `A` / `D`
- **Handbrake Drift:** `Space` — Kicks out the rear axle with progressive counter-steer assist, sparks/tire smoke, and drift-boost charge.
- **Nitro / Boost:** `Shift` (earned via clean drifts, near-misses, and airborne stunts).
- **Headlights / Siren / Horn:** `L` / `E` / `H`
- **Camera Toggle:** `C` (chase close, chase wide, cinematic hood/bumper).

Vehicles feature real suspension travel, body roll, wheel spin/steering animation, headlight projections, tail-light braking bloom, and progressive visual/handling damage.

---

## 3. Authentic Hong Kong Vehicle Roster

| Vehicle | Class | Feel & Special Trait |
| :--- | :--- | :--- |
| **HK Urban Taxi (Red/Silver)** | Street Sedan | Iconic Toyota Comfort silhouette; balanced drift, durable, instant HK vibe |
| **Green Minibus** | Light Transit | High mass, hilarious cornering roll, great for smashing light roadblocks |
| **JDM Street Tuner** | Sport Coupe | Fast acceleration, razor-sharp handbrake drift tuned for Victoria Peak switchbacks |
| **Harbour Supercar** | Exotic | Top-end highway speed for the Island Eastern Corridor |
| **Cargo Delivery Van** | Utility | Heavy ramming weight, high heist loot capacity |
| **HK Police Cruiser** | Law Enforcement | High-speed pursuit tuning + active red/blue lightbars & siren |
| **HK Tactical Van (PTU)** | Heavy Enforcement | Armored ramming vehicle deployed at 3+ Stars |
| **Police Pursuit Helicopter** | Air Support | Sweeping volumetric searchlight & rooftop tracking at 4–5 Stars |
| **North Shore Double-Decker Tram** | Rail Transit | Runs along real Des Voeux / Hennessy / King's Road tramway spines (moving obstacle & stunt hazard) |

---

## 4. Escalating 1-to-5 Star HK Police Wanted System

Police escalation transforms both pursuit AI and the city streets:

- **★☆☆☆☆ (1 Star — Patrol Alert):** Nearby patrol units investigate with lights/sirens; easy to break line-of-sight in side alleys.
- **★★☆☆☆ (2 Stars — Active Pursuit):** Cruisers coordinate flanking maneuvers and attempt PIT spins; dispatch calls out your vehicle color/district.
- **★★★☆☆ (3 Stars — Highway Containment):** Tactical vans deploy alongside cruisers; roadblocks and spike-strip chokepoints spawn on major North Shore arterials (Connaught Road, Island Eastern Corridor).
- **★★★★☆ (4 Stars — Island Lockdown):** Heavy armored interceptors aggressively ram; **Police Pursuit Helicopter** enters with a sweeping volumetric searchlight that extends detection range.
- **★★★★★ (5 Stars — Maximum Heat):** Relentless multi-unit encirclement across tunnels, waterfront highways, and mountain roads; only elite driving, off-road mountain shortcuts, or clever tunnel/alley line-of-sight breaks will let you cool down.

**Cooldown Mechanic:** Leaving all police vision cones and the helicopter spotlight starts a heat decay timer; hiding in alleys, changing cars, or ducking under elevated expressways speeds up cooldown.

---

## 5. Addictive Core Loop: Heists, Safehouses & District Takeover

```text
[Pick District Job / Free-Roam Crime]
        │
        ▼
[Execute Heist & Grab Unbanked Cash] ──► (Triggers Wanted Stars)
        │
        ▼
[High-Speed Escape Through Real HK] ───► (Shake Police & Helicopter)
        │
        ▼
[Reach Safehouse & Bank Cash] ─────────► (Claim District Control)
        │
        ▼
[Upgrade Garage, Gadgets & Unlock Next District Tier]
```

### Signature Heists & Street Contracts
1. **Central Armored Convoy:** Intercept and hijack a bullion van weaving between Bank of China Tower and Two IFC before escaping onto the Connaught Road flyover.
2. **Causeway Bay Smash & Grab:** High-density neon street robbery with tight alley foot-escapes and quick getaway car swaps.
3. **Victoria Peak Midnight Drift:** Illegal downhill/uphill time-attack & courier run down the hairpins of Peak Road while dodging 3-star interceptors.
4. **Aberdeen Dock Smuggling:** South-shore waterfront cargo grab along Aberdeen Harbour and Deep Water Bay coastal curves.
5. **Repulse Bay Villa Heist:** High-value mansion infiltration and coastal supercar escape toward Stanley/Shek O.

### Progression & Replayability
- **Push-Your-Luck Multiplier:** Chaining crimes without banking increases your payout multiplier, but getting busted or wrecked forfeits unbanked loot.
- **Safehouse Garage:** Spend banked cash on engine/turbo/drift-tire tuning, armor plating, custom paint, and getaway gadgets.
- **District Control:** Completing contracts and clearing heat raises your influence across Central, Wan Chai, Causeway Bay, Peak, Aberdeen, and Stanley—unlocking higher-tier safehouses and iconic rides.

---

## 6. Living City Systems

- **OSM-Lane AI Traffic:** Civilian cars, taxis, and minibuses follow real multi-lane Hong Kong road graphs, obey intersections, yield to sirens, and react to collisions.
- **Pedestrians:** Sidewalk crowds along busy North Shore commercial streets that flee from gunfire, sirens, and reckless driving.
- **Real Hong Kong Island GPS Minimap:** Vector road/coastline minimap generated directly from OpenStreetMap data, showing player heading, active police cones, safehouses, heist markers, and shortest-path GPS routing.
- **Audio & Radio:** Dynamic engine/turbo/tire-screech synthesis, rain & harbour ambiance, switchable synth/electronic/late-night Hong Kong radio channels, and AI-generated police radio dispatch callouts.
