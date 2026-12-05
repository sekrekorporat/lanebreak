# HANDOFF (top = newest)

## Round 6 (BUILDER 6 MAIN = job 2bb0 + SIDE BUILDER a = job 424c, 6 Dec 2026) → v1.6
- State: master = side/06a merged at minute 62 (`iter_06/side_a_merge.py`: 4 × APPLIED) + MAIN round 6 + VERSION 1.6.
  Selftest 71/71, ruler 37/38 (FAIL: Ashward screen box 2.7 % < 3 %, SIDE A's rim-only shell), hudcheck PASS.
  1500 s demo (2 identical runs): [end] Covenant 12:47, heroes 69 % of the Keystone, Bulwark 3:58, Colossus 9:02,
  [stuck] 0; misses: [follow] 6:00 (47.6 m), Hollow Sable 18 deaths (<= 12), [idle] 18.6 s (Hollow Sable).
  End-of-match demo results, release v1.6 and the fixed views: /work/deadlock/loop/iter_06/dev.md (release + frames
  from heavy-queue ticket lb-build06p/f, `iter_06/final.sh`).
- Done (MAIN): match end (snowball ×1.30 after a lane's Colossus, Keystone beam ×0.5 on grunts, unlocked Keystone
  needs attacking grunts in its 22 m beam before heroes hurt it and takes grunts x6.0 / heroes x0.45, Colossus 5000 hp, Bulwark fortification vs grunts
  ×0.40→1.0 and heroes ×0.12→1.0 over 2:00–5:00 replacing the 3:30 floor, bots siege at 18 m with side-step, demo hero
  follows to 16 m, end camera pull + result layer, `[end]` line, `--demo` stops 8 s after it); bot newcomer ramp
  ×0.65→1.0 over 4:00, first bot buy ≥ 0:45, `[idle]`; char fill light (camera child, layer value 4); blade signs (28);
  bridges/banners/arches, upper side faces, shop windows, objective team lights, sun 0.86; death screen
  (`scripts/death_screen.gd`, `--qa=death`).
- Done (SIDE A): shop tile board (`scripts/shop_ui.gd`, 30 items, tier 4 = 6400, spending bonus), Ashward rim (no
  white-out), `_shrink_under` mesh fix, bus levels, ambience duck, obj_charge 40 m.
- Left: outfit holes (coat–belt gap), Ashward ruler conflict, music states, enemy fx rim check, ally fade shading.


## Round 5 (BUILDER 5 MAIN = job 0d67 + SIDE BUILDER a = job b98c, 6 Dec 2026) → v1.5
- State: **master ee400c7** = code cd31fd4 (merge of side/05a READY at minute 65) + side/05a's 2 late fx commits
  (Ashward shell no longer washes V4 white), merged at minute 80. Selftest 55/55, ruler 37/37 (+ tower beam to
  damage 0.00 s), `--demo --hudcheck` PASS, 900 s demo (two identical runs): `[pace]` first enemy Bulwark 3:33 PASS, 2 Colossi down, Hollow bot deaths
  11/11 (band 1–10, miss), 1 `[stuck]` (miss), `[follow]` 12:00 FAIL. Release v1.5 (Linux + Windows x86_64, built not
  launched on ARM) is made by the heavy-queue ticket `lb-build05` (/work/deadlock/loop/iter_05/final.sh: fixed views,
  bench v1.4 vs v1.5, export, `gh release create v1.5`). Details + Decisions: /work/deadlock/loop/iter_05/dev.md.
- Done (MAIN): music v3 (William msg 38120: 140 BPM D minor battle score, taiko/kit/saw-bass/brass, calm + fight
  stems, `tools/music.py`); bots earn shards, buy `Data.BOT_BUILDS`, unlock their kit at 0/400/900/1800, dash
  (chase/escape/dodge/travel), retreat at 40 % to the base heal, sideways step when pinned, `[bots]`/`[stuck]` logs,
  late-wave scaling, hit open objectives; tower damage is hitscan with the beam; Bulwark holds at 10 % before 3:30;
  demo follow mode from 0:58 (casts abilities 1–2 every 4 s, buys the bot build); evening light (sun −26°,
  #FFD3A8, fog 0.012); lane fronts 13–19 m; dark glass with mullions, ~25 % lit; HUD: watermark v1.5, respawn
  plate, smaller objective plate, toast plates, BLOCKED 1/s, locked-slot padlocks.
- Done (SIDE A): `scripts/ability_fx.gd` (8 effects) + 8 own-synth ability voices, unlock rules, auto-reload,
  camera-line fade, coloured projectiles, kill confirm, objective sounds, street ambience loop.
- Next round should start with:
  * MAIN 3b banners/bridges, 3d side faces, 3e blade signs were not done (time);
  * Vess's back still 1.7–3.1k under-body px in the green probe (target ≤ 150);
  * the Bulwark floor makes the first enemy Bulwark fall at 3:35 every demo (LEAD: keep the floor or tune damage?);
  * bot retreat is 40 % (spec 30 %): LEAD to confirm; Hollow bots still die 11 times in 15 min;
  * a bot parks 3 m behind its own grunt while that wave sieges an objective (`_push_point()`, `[stuck]` t=691.9);
  * demo `[follow]` 12:00: hero back at z 7.6 after a base trip (32.9 m gap).

## Round 4 (BUILDER 4 MAIN = job 79f3 + SIDE BUILDER a = job 6df8, 5 Dec 2026) → v1.4
- State: **v1.4 = 5d2a650** (release https://github.com/sekrekorporat/lanebreak/releases/tag/v1.4, Linux + Windows,
  built not launched); master 2af7ee4 = + env saturation 0.82. Selftest 48/48, ruler 29/29, hudcheck PASS,
  `[pace]` first enemy Bulwark 5:22 PASS, `[follow]` 6:00 / 12:00 PASS (9:00 empty lane). Details:
  /work/deadlock/loop/iter_04/dev.md.
- Done (MAIN): mipmaps + anisotropic, grey-stone palette; `scripts/world.gd` = building fronts, own-name signs,
  lamps (12 lights), cables + half-coloured pennants, sidewalks, lane strips/marks, paved camps, cover props, all as
  24 MultiMeshes on render layer 2; heights from `world.rng` (same map every match); objective models in `tower.gd`
  (Bulwark pylon, Colossus giant, Keystone arch) with wind-up, beam, cracks, rubble; `--qa=objectives`; seeded
  `--ruler`; demo follow mode after the first enemy Bulwark falls, `[pace]` and `[follow]` lines.
- Next round should start with:
  * the `[demo]` log drifts from round 3's at t=54 s (fixed views unaffected, cause not found; dev.md);
  * lamps light only layer 1 (lane, walls, heroes), the fronts do not take lamp light (compatibility renderer cost);
  * no interiors, alleys, stalls or awnings yet; Colossus is boxes, not a sculpted figure;
  * sign text in V4/V7 is 8–10 px (spec 14 px); `--qa=objectives` Colossus frame half behind a wall;
  * sat at env 0.82 is simulated (0.173–0.187 on V1/V2/V4), not yet rendered.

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
