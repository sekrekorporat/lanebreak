# HANDOFF (top = newest)

## Round 2 (DEVELOPER 2 = job eee7, 5 Dec 2026) → v1.2
- State: master builds, selftest 18/18, ruler 14/14 (`-- --ruler`, tools/feel_ruler.gd), release v1.2 (Linux +
  Windows x86_64, built not launched on ARM). Details + Decisions: /work/deadlock/loop/iter_02/dev.md.
- Done: Valve words renamed everywhere (Keystone / Colossus / Bulwark / Shards / Vigor / Arcana / grunts) with a
  selftest guard; fixed-size depth-tested bars (scripts/overhead_bar.gd); fresnel domes; player-only damage numbers;
  ribbon tracers + muzzle flash; camera 1.30 m / shoulder 0.38 (head 0.44 H, hips cut); sprint +1.6 after 5 s;
  HUD text ≥ 20 px at the 1920 base + objective plate; dash.ogg 0.36 s; orb emission 1.4; death cam; demo seeded and
  pushes to the enemy Bulwark with the shipping graphics; map edge walls.
- Next round should start with:
  * gun hold pose (box gun points down-forward in Pistol_Idle; BoneAttachment rotation or Pistol_Aim_* clips);
  * ability VFX (Vess fire trail/pool, Sable lightning) — gunplay round;
  * frame-count run speed / dash length from a footage cut and set ruler targets (dash is [design] today);
  * minimap (map is 70 × 124 m: rotate or crop before making it 0.16 W), item-slot glyphs, `--qa=shop` view;
  * the blue wave loses at mid, so pushes stall — lane balance / bots round.

## Round 1 (DEVELOPER = job w4, 5 Dec 2026) → v1
- State: master builds, selftest 16/16, release v1 (Linux + Windows x86_64, built not launched on ARM).
- Next round should start with: PLAN.md round 2 (movement + camera ruler vs footage), and
  * rename Valve-like objective words to our own terms (PLAN.md hard rule) — DONE in round 2;
  * gun hold pose (box gun points down-forward in Pistol_Idle; tune BoneAttachment rotation or use Pistol_Aim_* clips);
  * death cam (the camera stares at the floor while dead);
  * map dressing: tall plain walls read as a corridor; footage has open, lit streets with props.
- Not done: networking (ENet LAN), deferred — see iter_01/dev.md Decisions.
- Tools: fixed views via /work/deadlock/loop/tools/shots.sh (now ~3 min thanks to render-only-near-shots);
  clips via `-- --demo --clip=a,b,fps --shotdir=DIR` then ffmpeg (see /tmp/lb_clip.sh pattern in iter_01/dev.md).
