# FEEL.md — camera, movement and HUD vs the reference footage (v1)

These were compared by eye against 1280×720 frames from Deadlock gameplay footage. The frames are kept for analysis only and are not in this repo:
- IGN_FhJDzbVRSgE @ 1:00, 2:30, 4:00, 5:30 and 9:00;
- the HD sheets in /work/deadlock/refs/frames/hd.

We copy how it *works*: distances, layout zones and timings. We never copy art, icons, fonts or pixel layouts.
Nothing here is frame-counted yet. A ruler script (`tools/feel_ruler.gd`) is planned for loop round 2.

## Camera
| Item | Reference (by eye) | v0 | v1 | Why |
|---|---|---|---|---|
| Hero screen position | hero centre at ~0.37–0.41 of width, head at ~half height | ~0.44 (shoulder 0.55 m, distance 4.2 m), small | ~0.37 (shoulder 0.68 m, distance 2.45 m) | The hero sits left of the crosshair so the lane ahead stays readable |
| Hero size | the hero fills roughly the lower half of the screen | ~25% of height | ~45% of height | Closer camera, and it reads like the footage |
| FOV | wide, ~90° horizontal | 74° vertical, +6° on sprint | 62° vertical (≈90° horizontal at 16:9) with +5° on sprint and +6° on dash | Matches the width of the footage; the kicks sell the speed |
| Collision | the camera pulls in at walls | yes | yes, plus the camera dips while sliding | Keeps the hero visible |

## Crosshair and gun
| Item | Reference | v1 |
|---|---|---|
| Crosshair | small centre dot with an ammo arc beside it and the ammo count under it | dot, ammo arc on the right, reload arc, count under it |
| Hit feedback | hitmarker and damage numbers; crits are bigger and coloured | hitmarker, floating numbers, crit colour and sound |
| Weak spot | head crits | crit above 1.45 m on heroes (1.0 m on troopers) |

## HUD zones (the zones are the same idea; the art and layout are our own)
- **Top centre**: clock, team kills and hero portraits with K/D or respawn timer. The objective tracker sits under them.
  - The reference has 6v6 portraits with souls; ours are 2v2.
- **Bottom left**: stats column, souls total, item slots, then a **slanted health bar** with 100 hp ticks and a shield.
- **Bottom centre**: 4 round ability icons with key labels, cooldown sweeps, level pips and an AP count.
  - Alt+number upgrades an ability, as in the reference ("hold Alt to unlock").
- **Bottom right**: minimap.
- **Top left**: kill feed.

## Movement
| Item | Reference | v1 |
|---|---|---|
| Run speed | ~7 m/s on the HUD speed stat | 6.8 m/s base; +2.2 out-of-combat sprint after 4 s |
| Dash | short stamina burst, 3 pips that regen | 16 m/s for 0.18 s (≈2.9 m); 3 pips; 4.5 s per pip |
| Dash-jump | jump right after a dash carries the momentum | jump within 0.28 s keeps the dash speed |
| Slide | crouch while running = slide with a speed boost | Ctrl/C above 5 m/s: +3 m/s, friction 5, up to 1.6 s, capsule shrinks |
| Double jump | uses stamina | costs 1 pip |
| Air control | limited | 35% |

## Known gaps (for the loop)
- The numbers are by eye; they still need frame counts from the footage.
- The gun mesh is a box held by a mannequin, and the aim pose is generic.
- The map is a textured blockout. The reference has dense, lit city streets.
