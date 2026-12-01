# What the headless setup cannot verify — test these by hand on a phone

The automated harness (README "Verify it") proves logic, flow, fairness, save integrity and that
every screen renders. It runs on software rendering with no speakers and no fingers, so:

| Area | Why automation can't tell | What to do on a device |
|---|---|---|
| **Touch feel** | Synthetic drags have perfect precision and zero latency | Is 26 m per screen-height drag gain right on a 6" phone? Does the ship feel like it follows the thumb? Try left- and right-handed, thumb near the screen edge (edge re-anchoring) |
| **Tilt steering** | No motion sensor in the build environment; tested with simulated gravity only | Settings → TILT STEERING on. Check: right-edge-down goes right (if reversed on your phone, tell me - Godot's sensor axis convention is assumed), top-away goes down, sensitivity range feels right, RECALIBRATE TILT re-centres, works in both landscape orientations, playable reclined on a sofa and sitting upright, no drift over a 5-minute run |
| **Smoothness vs responsiveness** | The trace measures jerk and lag, not how they feel | Does steering feel fluid but still precise in tight gaps? If floaty, raise `steer_jerk` / lower `input_smooth_min`; if twitchy, the reverse. Compare against `--legacy-steer` |
| **Roll buttons + steering together** | Simulated input can't reproduce two thumbs | While dragging with one thumb, tap ROLL with the other: does it fire every time, never steal the drag, never trigger twice? Are the buttons in comfortable thumb reach on 6\" and 6.7\" phones? |
| **Reaction window at 65 m/s** | The bot reacts instantly | Can a new player read and dodge hazards in Silent Spires at top speed? Watch the 10-person gate (≥8 start unaided, ≥7 know why they died, ≥6 replay ×3) |
| **Performance** | lavapipe/llvmpipe is a CPU rasteriser, nothing like a phone GPU | Fill `DEVICE_BENCHMARKS.md`: p95 frame time Low/High, worst frame, PSS, thermal after 20 min, on 4/6/8 GB phones. Compare Mobile vs Compatibility renderer on the 4 GB phone |
| **How it sounds** | Audio is measured (levels, clipping, loop seams), not heard | Engine drone pitch ramp pleasant or grating? Whoosh audible over engine at top speed? Crash boom satisfying? Ambient pad on menu/results ok? Check with phone speaker *and* headphones |
| **Haptics** | Vibration can't be observed | Near-miss tick (18 ms) and crash (140 ms) noticeable but not annoying; off when disabled |
| **Lifecycle** | Focus-loss is simulated | Home button, incoming call, screen lock, notification shade mid-run → paused, no stuck steering on resume. Android back button → pause/resume, never quits mid-run |
| **Readability outdoors / small screens** | Screenshots are viewed on a monitor | HUD and popups legible in sunlight and on the smallest supported phone; 48 dp touch targets comfortable |
| **Motion comfort** | — | Speed streaks, FOV kick, chromatic edge blur: anyone queasy? Does Reduced motion fix it? |

## 0.2.0 additions (on device)

- [ ] Settings → CONTROLS LAYOUT: drag both roll buttons, change size/opacity, SAVE; start a run and confirm the buttons sit where you put them and don't clash with your steering thumb. Try each preset and RESET.
- [ ] Pick up each power-up (blue shield, red magnet, green time warp, violet x2); HUD badge appears and drains; shield absorbs one crash with a flash.
- [ ] Crash with ≥150 CR: SAVE ME offer, tap REVIVE, run continues from the same distance with a clear lane and a brief shield; second offer costs 300; third crash goes straight to results.
- [ ] Crash with <150 CR: button reads NEED … CR, countdown expires or NO THANKS → results.
- [ ] Shattered Belt (1.5-3 km): lane readable at full speed; difficulty feels fair through 4 km.

## 0.3.0 additions (on device)

- [ ] Laser fence: red bars flicker before switching on; flying through a bar while it is off is safe, while on it is a crash ("You clipped a laser fence").
- [ ] Blast doors / swinging pylons / drifting boulders: motion is smooth (no jitter at 60 fps), the safe gap is always readable.
- [ ] Portal (purple swirl, from ~0.6 km): flying through gives the WORMHOLE banner, violet tunnel, faster flight, orb lines; WORMHOLE EXIT banner with orb count after ~10 s.
- [ ] Events: WARNING banner before each; Solar Flare glare never hides hazards; Meteor Shower has burning meteors in the lane and streaks in the sky; Power Failure in Silent Spires: lights stutter, go dark, headlight on, hazards still visible; +250 popup when it ends.
- [ ] Frame rate during a laser grid, inside the wormhole and during a blackout (headlight) vs normal flight.
