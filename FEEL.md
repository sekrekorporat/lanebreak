# FEEL.md — camera, movement and HUD vs the reference footage (v1.3)

These were compared by eye against 1280×720 frames from Deadlock gameplay footage. The frames are kept for analysis only and are not in this repo:
- IGN_FhJDzbVRSgE @ 1:00, 2:30, 4:00, 5:30 and 9:00;
- the HD sheets in /work/deadlock/refs/frames/hd.

We copy how it *works*: distances, layout zones and timings. We never copy art, icons, fonts or pixel layouts.
Nothing here is frame-counted yet. A ruler script (`tools/feel_ruler.gd`) is planned for loop round 2.

## Camera
| Item | Reference (by eye) | v0 | v1 | Why |
|---|---|---|---|---|
| Hero screen position | hero centre at 0.33–0.40 of width (evaluator framing grid of reference frames) | ~0.44 (shoulder 0.55 m, distance 4.2 m), small | v1: ~0.37 (shoulder 0.68 m, distance 2.45 m); **v1.2: 0.36 (shoulder 0.38 m, distance 1.30 m)** | The hero sits left of the crosshair so the lane ahead stays readable |
| Hero size | head top at 0.42–0.46 H, the bottom edge cuts the hips (framing grid) | ~25% of height | v1: full body, head top 0.51 H (≈ half the reference size); **v1.2: head top 0.44 H, hips at 0.99 H** | Measured by the ruler at level aim, 16:9 |
| FOV | wide, ~90° horizontal | 74° vertical, +6° on sprint | 62° vertical (≈90° horizontal at 16:9) with +5° on sprint and +6° on dash | Matches the width of the footage; the kicks sell the speed |
| v1.3 framing | hero torso ends ≈ 95 px left of the crosshair, hat top at 0.46–0.47 H (IGN_FhJDzbVRSgE @ 1:50, 2:40, by eye) | | **v1.3: shoulder 0.50 m, up 0.08 m → ruler hero 0.32 W, rendered head top 0.46 H (Head bone after the aim pose; look render 2 confirmed the ruler: 0.54 ruler vs 0.55 rendered at up 0.20), torso right edge 0.41 W (≈ 115 px left of the crosshair at 1280), same at pitch −8°** | Spec round 3 g; the rendered views are checked on the contact sheet |
| Collision | the camera pulls in at walls | yes | yes, plus the camera dips while sliding | Keeps the hero visible |

## Crosshair and gun
| Item | Reference | v1 |
|---|---|---|
| Crosshair | small centre dot with an ammo arc beside it and the ammo count under it | dot, ammo arc on the right, reload arc, count under it |
| Hit feedback | hitmarker and damage numbers; crits are bigger and coloured | hitmarker, floating numbers, crit colour and sound |
| Weak spot | head crits | crit above 1.45 m on heroes (1.0 m on grunts) |

| Tracer (v1.3) | thin hero-coloured streaks that travel (IGN @ 0:50, 2:40) | 6 m streak at 180 m/s, 2.5 cm core; Vess #FFB04A→#FF5A1E, Sable #BFF3FF→#3FA9FF |
| Recoil / bloom (v1.3) | [design], no footage count yet | Vess 0.35° up ±0.15° yaw, recovers 8°/s, bloom 0.8→2.4° over 10 shots (reset 0.35 s); Sable 1.4° up, 6°/s |
| Damage numbers (v1.3) | small grey body numbers, a big crit number beside the target (IGN @ 0:50, 2:40) | body 24 px #E6E6E6, crit 40 px #FF5A3C (1920 base), 22 px stacking within 0.4 s |
| Gun hold (v1.3) | the gun arm points at the crosshair in every lane frame (IGN @ 1:50, 2:40) | upper-body aim pose, pitch × 0.6, gun aimed at the aim point; selftest: muzzle within 0.3–5.1° of the camera forward |

## HUD zones (the zones are the same idea; the art and layout are our own)
- **Top centre**: clock, team kills and hero portraits with K/D or respawn timer. The objective tracker sits under them.
  - The reference has 6v6 portraits with shards; ours are 2v2.
- **Bottom left**: stats column, shards total, item slots, then a **slanted health bar** with 100 hp ticks and a shield.
- **Bottom centre**: 4 round ability icons with key labels, cooldown sweeps, level pips and an AP count.
  - Alt+number upgrades an ability, as in the reference ("hold Alt to unlock").
- **Bottom right**: minimap.
- **Top left**: kill feed.

## Movement
| Item | Reference | v1 |
|---|---|---|
| Run speed | [wiki] hero base speeds 6.2–8.2 m/s (most 6.3–7.0); sprint +1.6 m/s after ~5 s out of combat | 6.8 m/s base (ruler 6.80); **v1.2: +1.6 sprint after 5 s** (was +2.2 after 4 s) |
| Dash | [wiki] 3 stamina bars, ~4.5 s each, dash spends one | 16 m/s for 0.18 s then glides out: ruler 5.65 m from standstill (no outside source for the distance yet); 3 pips; 4.5 s per pip |
| Dash-jump | jump right after a dash carries the momentum | jump within 0.28 s keeps the dash speed |
| Slide | crouch while running = slide with a speed boost | Ctrl/C above 5 m/s: +3 m/s, friction 5, up to 1.6 s, capsule shrinks |
| Double jump | uses stamina | costs 1 pip |
| Air control | limited | 35% |

## Known gaps (for the loop)
- Round 2 (v1.2): `godot --headless --path . --fixed-fps 60 -- --ruler` (tools/feel_ruler.gd) prints one PASS/FAIL line per number with its source: [wiki] = deadlock.wiki / liquipedia text found by web search, [frames] = the evaluator's framing grid of reference frames, [design] = ours, no outside source. Nothing here is frame-counted from footage yet (run speed and dash length from a short cut are still to do).
- The reference HUD speed stat (4.6 m/s at 0:50, 6.5 m/s at 7:40 with items) is not settled: it is lower than every wiki base speed, so it is probably not plain base run speed. Our HUD shows current speed (base, plus sprint when sprinting).
- v1.3: heroes are clothed CC0 characters with code-built guns; grunts are still tinted mannequins.
- The map is a textured blockout. The reference has dense, lit city streets.
