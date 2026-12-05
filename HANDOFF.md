# HANDOFF (top = newest)

## Round 3 (BUILDER 3 MAIN = job 3842 + SIDE BUILDER a = job 3017, 5 Dec 2026) → v1.3
- State: master 5058d23 builds, selftest 38/38, ruler 24/24, `--demo --hudcheck` PASS, release v1.3 (Linux +
  Windows x86_64, built not launched on ARM, .exe unsigned). Details + Decisions: /work/deadlock/loop/iter_03/dev.md.
- Done: shop/pause/result screen work with real keys and mouse while paused; clothed CC0 Quaternius heroes with
  code-built guns aimed by an upper-body modifier (gun low on dash, reload on the upper body); camera yaw bug fixed
  (rig turned 2× since v1) and the demo is deterministic (game time only); camera shoulder 0.50 / up 0.08 (head top
  0.46 H measured on the Head bone); short hero-coloured tracers, small muzzle light, stacked damage numbers,
  recoil + bloom; no white blobs; Vess fire colours, Sable bolt ribbons; `--bench`; SHARD_START 800; menu version
  from Data.VERSION. SIDE A: HUD parity (plates, item glyphs, minimap with lane fronts, ability icons, kill feed,
  bloom ticks, kill hit marker, HudCheck), positional audio, synthesized guns, music v2 stems, volume sliders.
- Next round should start with:
  * map dressing + objective models (spec carry-over, ref_compare V1/V6/V7);
  * ability unlocks by shards earned (4b) — decide how `--demo` keeps its fixed views;
  * HUD watermark still "v1.2" (hud.gd, read Data.VERSION);
  * V5/V7 head top ~0.42 H when aiming up (ruler checks level/−8° only); Vess back patch: undershirt = coat colour;
  * footage frame counts for run speed / dash length ([frames] ruler lines); mouse turn rate check (half of v1.2).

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
