# Tuning log

All flight values live in `game/data/handling_default.tres` (HandlingConfig). Record every change.

| Date | Change | Why / evidence |
|---|---|---|
| 2026-11-24 | Baseline: speed 35 → 65 m/s over 5000 m (`pow(t, 0.85)`), envelope ±8 m × ±4.5 m, ship radius 0.85 m | Guide p.4 initial envelope 35–65 m/s |
| 2026-11-24 | `max_lateral_speed` 24 → **28**, `lateral_accel` 110 → **150**, vertical 17/85 → **20/120**, `steer_response` 10 → **14** | Snappier dodge = more achievable near misses; bot study showed 24/110 left routes un-followable at 65 m/s |
| 2026-11-24 | `safety_margin` 0.4 → **0.7** m (hazards inflated by 1.55 m) | 0.4 m left no room for tracking error; bot crashed in 2–80 % of chains depending on band |
| 2026-11-24 | `reach_efficiency` 0.7 → **0.55** (validator assumes 55 % of max lateral speed) | Validator ignored acceleration ramp; 0.55 + margin 0.7 gives 0 bot crashes in 480 chains while keeping band-3 fallbacks ≈ 4 % |
| 2026-11-24 | Certified route made continuous across chunks (each chunk certified from the previous route's end cell) | Independent per-chunk routes jumped at chunk seams – the biggest bot failure source |
| 2026-11-24 | Route backtracking prefers real obstacle clearance and penalises zig-zags; partial smoothing | Remaining failures were 1-cell zig-zags right beside hazards |
| 2026-11-24 | Near-miss threshold **1.7 m** surface clearance, combo max 5, timeout 4 s, 40 pts | Guide p.3 contract; soak bot averages ~35 near misses per 2.2 km |
| 2026-11-24 | Ring hole half-size ≥ 2.9 × 2.4 m, canyon edge growth 0.7/band, debris density 9+3·band | Keep band-3 fallback (recovery chunk) rate near 4 % |
| 2026-11-25 | Slalom walls always ≥ 30 m apart (3 walls per 120 m), reach −0.5…1.0 m past centre | Autotest crashed at 6 km: at ≥ 62 m/s the 22.5 m band-3 slalom caused 100 % of bot crashes (~4 % of chains). After: 0/1200 at 55–65 m/s |
| 2026-11-25 | Hull: no clearcoat, metallic 0.2; ship key light 1.4 → 3.2 | Screenshot review: white NOVA hull rendered dull grey under the Mobile renderer (clearcoat), fine under Compatibility |
| 2026-11-25 | Audio: master hard limiter (−1 dB), boom normalised and −4 dB, engine cut on crash, seamless folded loops, ambient pad on menu/results | Measured: crash clipped at 0 dBFS, boom asset itself clipped (+3.3 dB), engine/wind loops clicked once per second, results screen −64 dB (silent) |
| 2026-11-25 | Barrel roll: 0.5 s, 4.5 m sidestep, ×1.7 lateral speed / ×2.2 accel during the roll, 0.9 s cooldown | Adds a skill dodge; only ever increases capability beyond what the fairness validator assumes, collision sphere unchanged |
| 2026-11-25 | Visual tilt is a damped spring (k 140, damping 0.62) with 0.06 s acceleration anticipation; bank 40 → 52 deg, pitch 16, yaw 9; idle hover 7 cm | More readable, lively motion; purely visual (collision unchanged) |
| 2026-11-25 | Engine plume rebuilt: flow shader on a swept mesh + heat sheath; length / throttle / tail-bend on springs (no per-frame randomness); nozzle ribbons reduced to thin wisps; surges 0.6 launch, 0.7 roll, 0.3+0.06·combo near miss | Old plume was a cone with per-frame random length (rigid/jittery) and its UVs put the bright end at the tail; long uniform nozzle ribbons read as rigid beams |
| 2026-11-25 | Smooth steering (player only; autopilot keeps validated P+FF): adaptive input filter 16–48 /s over 1.5 m, braking curve sqrt(2·0.55·a·d), jerk limit 2400 m/s³ | `--trace-steer`: peak jerk 20,214 → 2,410 m/s³, RMS jerk 5,383 → 862, shaky-thumb vx σ 0.645 → 0.101 m/s, overshoot 0.40 → 0.22 m, 90 % rise 0.217 → 0.267 s. Sweep: brake 0.75 overshot 0.60 m; 0.4 sluggish/jittery |
| 2026-11-25 | Camera: critically damped follow (ω 7.5), 2.2 m look lead into turns, simplex-noise shake, springy FOV; tilt spring 140/0.62 → 120/0.74; hit-stop and crash slow-mo eased instead of snapped | Per-frame random shake and instant time-scale changes read as jerks |
| 2026-11-25 | Ship redesign: lofted chined fuselage + canopy, cranked wings, pods with petal nozzles (iris 3–16 deg with throttle), turbines (6–40 rad/s), heat rings (surge ×6), wingtip RCS (lateral accel / 110 m/s²); hull shader two-tone + panel lines + spine stripe + wing chevrons | Primitive-built ship (hex cone, flat delta, box, sphere) read as generic. Same footprint and collision sphere, so fairness is unchanged |
| 2026-11-25 | 6 worlds (added Frozen Expanse, Molten Core, Lumina Reef), sector length 2000 → 1500 m, order interleaves canyon/space/ice/city/lava/reef; warp pulse + accent flash on entry; camera weather (snow / embers / spores) | More variety per run: a typical 2–3 km run now sees 2–3 worlds. Gameplay layouts are world-independent, so fairness is unchanged |
| 2026-11-25 | Decoration fixes found by the new envelope test: Silent Spires gate ring could be rolled into the corridor (Euler order), reef arch squashed into it; leaning crystals/coral now lean outward | Test checks every decoration vertex against \|x\| < 8.85, \|y\| < 5.35 |
| 2026-11-26 | Tilt steering: gravity sensor (accelerometer fallback), relative to calibrated holding angle, 2 deg dead zone, full deflection at 34→12 deg (sensitivity 0→1, default 0.5 = 23 deg), filter 14 /s, absolute mapping to the envelope, feeds the smooth-steering filter | Enabled Android sensors in project settings (Godot defaults them off). Off by default; touch stays the default control |
| 2026-11-26 | Performance pass after device report (Snapdragon 4 Gen 4, laggy): mobile governor (FSR 1.0 from 760p High / 620p Low, dynamic resolution 0.5-1.0, 60 fps cap), draw-call and shader reductions, async chunk planning, shader warm-up | `tools/perf.sh` 2400x1080: 307 → 126 ms avg, p95 380 → 149 ms, draws 330 → 190; Low 157 → 82 ms. Visual 1:1 crop vs native: marginally softer, otherwise equivalent |

Open questions for the playtest: is 1.5 km per world the right pace, and does weather (especially snow) ever hurt hazard readability? does the extra ~50 ms of rise time from smoothing feel floaty, or just fluid? (Tune live with --steer_jerk / --brake_factor.) is the roll cooldown (0.9 s) too generous, and are thumb roll buttons reachable without breaking the steering drag? drag gain (26 m per screen height) on small phones; whether the
first-run safe opening (4 recovery chunks) is too long; camera height 2.3 m vs. readability.

## 0.2.0 - difficulty and readability pass (player feedback: "Shattered Belt is hard to navigate")

- Density by band 0.5 / 0.68 / 0.85 / 1.0 at 0 / 800 / 2000 / 3600 m (was a steeper ramp); top speed now reached at 6.5 km.
- Shattered Belt: background asteroid multimeshes 26+26 → 14+14, shards → 5, all placed outside |x| ≥ 16 m / |y| ≥ 11 m, darker, low-contrast deco rock; hazard asteroids brighter (rim 1.1, lighter albedo), ambient 0.85, nebula 0.8.
- Power-up chance 0.24 per chunk (from chunk 3), always on the certified safe line.
- Revive: 150 CR base, doubles per use, 2 per run, 5 s decision window, 3 s invulnerability after resuming.
- Needs on-device feel check: revive cost vs typical credits per run (~300-600), shield duration.

## 0.3.0 - variety within a run (generator v2)

- Moving modules (weight 0.7 each, min band 1; pendulums band 2): laser_grid, blast_doors, drift_field, pendulums. Debris fields: 30% of rocks drift (band >= 1).
- Fairness: the validator and route smoothing use `ObstacleSpec.swept_distance` (all poses, <= 0.5 m apart; lasers always on). Measured min clearance of the certified route against live poses: 1.55 m (= ship radius + margin) for every module.
- Doors close to a 4.8 m gap (horizontal) / 4.6 m (vertical); laser window 5.2 x 4.8 m; laser cycle 2.2-2.8 s, 55% on, 0.45 s warning flicker.
- Wormhole: portal first at 550-800 m, then every 1300-1800 m (missed portals are not re-offered); ~10 s at x1.25 speed; orbs: line every 6 m + one ring of 8 per chunk (~130 per wormhole; first pass gave ~200, which made revives too cheap).
- Events: first at 800-1100 m, then every 1200-1700 m after the previous one ends; 520 m; meteors 2-4 per chunk; reward 250. Flare glare toned down after a review render where hazards washed out.
- Pool prewarm raised (CYL_V 56, CYL_H 28, bonus orbs/tunnels 7) to the 12-run soak peaks so laser grids never allocate mid-run.
