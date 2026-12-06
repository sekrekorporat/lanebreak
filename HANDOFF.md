# HANDOFF (top = newest)

## Round 11 — a match that ends (pace), side 11a merged (BUILDER 11 MAIN = job 95cb + SIDE BUILDER a, 7 Dec 2026) → v1.9
- State: master = MAIN round 11 + side/11a merged (tag world-1 at minute 38, the branch at minute 80; `iter_11/side_a_merge.py`
  2 x ALREADY + 6 x APPLIED). `Data.VERSION` "1.9", `Data.BUILD` "r11". v1.8 / round-10 v1.9 tickets were cancelled; this
  commit ships as v1.9 through heavy ticket lb-build11 (`iter_11/final.sh`, waits for `iter_11/final.go`).
- Done: `Data.PACE` (var, `--pace=key=value` override) holds every pace number; `[pace]` milestone lines both teams;
  push call (`[bot] push_call/push_end`, every bot at the Keystone step); late soften from 20:00, sudden waves from 30:00;
  Keystone phase 2 hero x0.80 / grunt x4.0 (was 0.20 / 6.0); `--demo-stage=mid|gates|siege|ring` (+ `--stage-side=covenant`)
  with `[take]` lines; `tools/pace.sh` + `tools/pace_sheet.py`. MAIN 0: shop test in frames, beam probe isolated. MAIN 3: net
  ids for objectives / grunts / orbs + `[net] kinds=`, orb sim in `_physics_process`, Keystone shell (team tint, 3 bands),
  bots keep idol buffs, dash breaks crates, `--qa=pause` writes its frame while paused.
- Ring acceptance takes: 3 of 4 end within 480 s (hero share 37 / 52 / 26 / 43 %); final.go = the master head with
  this entry (code = becd4eb: rails11a freezes other units for its timing lines).
- Not done / open: the 2-bot Covenant side attacking the ring is the slow case (one end at 396 s, one timeout); the 5 full takes on 41b5505 land after hand-off (`iter_11/late.sh` fills
  dev.md). `jungle_until` not built (bots have no jungle code); "third bot holds the lane" not built (every bot goes at
  the Keystone step). Details: `/work/deadlock/loop/iter_11/dev.md`, stage takes `iter_11/takes.txt`.

## Round 10 — the reference map shape, a match that ends (BUILDER 10 MAIN = job caea + SIDE BUILDER a, 7 Dec 2026) → v1.9 queued
- State: master 60fe88f = MAIN round 10 + side/10a merged twice (`iter_10/side_a_merge.py`, 11 × APPLIED). `Data.VERSION`
  "1.9", `Data.BUILD` "r10". `const LANES` is gone: every lane position comes from `Data.lane_x(lane, z)` (bowed lanes,
  `LANE_KNOTS`: outer |x| 40 for |z| ≤ 12 → 35 at 25 → 27 at 38 → 18 at 47+). Selftest 147/148 on 6847160 (1 timing line
  under load); final-commit selftest in ~/.tmp/lb10/selftest5.txt. Release v1.9 = heavy ticket lb-build10r (after v1.8's
  lb-build09r, both still queued at 04:30).
- Done: lane shape (objectives sheared with ±4.5 m kept, grunts follow the polyline, bots per-z lane x, road / stripe /
  lanterns per lane piece, rotated outer houses, lozenge walls, jungle sheared, lane-shape selftest group, `[lane]
  first_meet` / `max_off` logs); ring_factor fallback = attacker in the ring only; bot hits through hero_damage; fray valve
  180 s; attacker ring duty (`[siege] ring_in`, not yet seen in play); pace lever (a) (bots + demo autopilot: first Bulwark
  176 s → 379 / 505 s); lever (b) defence call built and OFF (`main.DEFENCE_CALL`); Keystone core r 4.6 + base fill lights
  (142 px, luma 78.2 — targets 200 / 80 not met).
- Not done: stripe colours do not read in the `--qa=map` frame (washed white by the QA top light); `[lane] max_off` over
  7 m for grunts returning from a chase (steering doubled in 34dc34f, not re-measured); no long demo reached `[end]` by
  hand-off (Sable / idle demos on 6847160 still running, iter_10/long/); MAIN 3 items 2–7; dettest / bench / ruler /
  hudcheck not run; README not updated. Open question for William: objectives on the lane centre or beside it.
- Known: bots path straight to their destination, not along the bowed lane (one bot `[stuck]` 8 s at the Orchard base
  exit, sable demo t=152). Details: `/work/deadlock/loop/iter_10/dev.md`.

## Round 9 — speed, r8 breakage, jungle, v1.8 (BUILDER 9 MAIN = job 21cd + SIDE BUILDER a, 6–7 Dec 2026) → v1.8
- State: master = MAIN round 9 + net-1 + side/09a merged (`iter_09/side_a_merge.py`, idempotent). `Data.VERSION`
  "1.8", `Data.BUILD` "r9". Selftest 130/130 PASS, hudcheck PASS (watermark v1.8), ruler 36 PASS / 1 FAIL (lone hero
  under a Bulwark + 2 heroes dies in 8.02 s, ceiling 8.00; 7.15 s before the merges, not root-caused).
- Done: speed (bench mean 25.08 → 19.62 ms, p95 58.5 → 43.8 ms; creep 8.85 → 2.59 ms, tower 1.49 → 0.73 ms per
  physics frame; `--bench --prof`); ring leak fix (`tower.hero_damage(..., src_pos)`, strict fallback, `[ring]` log);
  alarm toast at 8 % (`ALARM_AT`), no toast within 3 s of a break; pause box centred (selftest at 1280x720 and
  1920x1080); `--spawnscan` 0 blockers; Bulwark hit box = model (`BW_HIT_W`); map view top light; `[push]` line
  every 60 s; jungle: `den.gd` (14 dens, 3 tiers, sleep / wake 14 m / leash 20 m, heal at home, `[den]` logs),
  `breakable.gd` (24 crates, 8 heavy, 8 idols, 4 heal spots, drops), `Data.DENS` / `BREAKABLES()` / `DISTRICTS`,
  `main.spawn_entity()` + NetIds for every den creature / breakable / pickup; `--qa=den|d1|d2|d3|d4`.
- Not done: districts as places (only names + views), bots taking dens, parked-bot fix (r8 item 4), Keystone core
  ≥ 200 px in the base view, idol buffs survive the player's `apply_items` only once SIDE A adds the `idol_buffs`
  lines (see `iter_09/dev.md` FOR SIDE A). MAIN 4 match length (band 20:00–35:00): no lever applied. On the r9 base
  the Vess demo ends 16:30 (one-sided), the Sable demo **stalls in Keystone phase 2** (1966/6000 from 24:30 to past
  37:00: 2–3 defenders stand in the 10 m ring and block all damage; the attacking bots never clear the ring). Next
  round: ring duty for attackers or a defender cap. Lever (c) Wardstone 2000 tried and reverted.
- How to run every check: as round 8, plus `-- --spawnscan`, `-- --bench --prof`, `-- --seed=<n> --statehash`,
  `-- --demo --qa=den|d1..d4 --shots=3 --shotdir=<dir>`. Details and late evidence: `/work/deadlock/loop/iter_09/dev.md`.

## Round 8 — first full-scope round (BUILDER 8 MAIN = job 563b + SIDE BUILDER a = job 57ab, 6 Dec 2026) → master, no release
- State: master 35b6cc1 = MAIN round 8 + side/08a (de244a6) merged at 18:10 (`iter_08/side_a_merge.py`, 5 × APPLIED).
  Selftest 110/110, ruler 37/37, hudcheck PASS, 60 s demo repeats. `Data.VERSION` "1.7", `Data.BUILD` "r8"; v1.8 ships
  after round 9.
- Done: 3 lanes (Harbor / Midway / Orchard at x −30 / 0 / 30), 3 v 3, per lane Bulwark → Colossus (6000) → 2
  Gatewardens; 2 Wardstones per base (+25 % grunt buff per stone); Keystone locked until both Wardstones fall; Keystone
  phase 2 at 40 % hp with a 10 m ring (1 defender ×0.5, 2+ ×0), 4 s crack, one defender respawn; siege +5 %/30 s cap
  ×1.75; bots: ring duty, unstick, retreat via own objectives, no parking behind the Bulwark; orbs pay within 30 m;
  banned words + file names; pause 20 px; `--qa=map|base|board`. SIDE A: whole-map HUD, Tab board, camera 1.57, mix,
  crack / ward cues.
- Pending at hand-off (heavy ticket `lb-build08d`, `iter_08/runs/demos.sh`): fixed views → `iter_08/shots/dev/`, fair
  bench v1.7 vs r8 → `runs/bench.txt`, four 1800 s demos → `runs/demos_summary.txt` (auto-appended to iter_08/dev.md).
- Left: frame measurements for MUST 3 (unit px, objective px), `--qa=map` objective count on a frame, death camera
  (QA 7 note, not reproduced), full jungle (round 9), rails / longer map (round 10), 6 v 6.
- How to run every check: as round 7, plus `-- --demo --qa=map|base|board --shots=3 --shotdir=<dir>` for the new views.

## Round 7 — the last loop round (BUILDER 7 MAIN = job fc61 + SIDE BUILDER a = job be90, 6 Dec 2026) → v1.7
- State: master = MAIN round 7 + side/07a (15f1a94) merged at 09:52 (`iter_07/side_a_merge.py`: 2 × APPLIED) +
  music v3c (William msgs 38342, 38352) + mouse turning on Deadlock's scale (William msg 38348) + VERSION 1.7.
  Selftest 88/88, ruler 37/37, hudcheck PASS (watermark v1.7). Release v1.7 (Linux + Windows) and the fixed views come
  from the heavy-queue ticket `lb-build07p` (`iter_07/final.sh`, release commit in `iter_07/final.go`).
- End of match on the merged build (1500 s headless demos, `iter_07/runs/`, Keystone heroes ×0.20): standard
  [end] Covenant **9:21** (band 10:00–20:00 FAIL; heroes 48 % PASS; two byte-identical runs), passive
  (`--demo-passive`) [end] 16:53 PASS, idle (`--demo-idle`) Hollow 20:08 with [spawnkill] 0 PASS; [stuck] 0,
  [idle] 0.0 s; [pace] first Colossus 5:58 FAIL. Before the side merge: 11:30 / 14:29 / 19:29, all PASS. The
  spending bonus table made the demo hero stronger; ×0.10 / ×0.08 still end 9:27 / 9:28 (the late beam + siege
  wave ends it), the siege step was not retuned (it is the passive run's only end driver). Details: `iter_07/dev.md`.
- Done (MAIN): spawn zone 7 m + ward 150 hp/s + 3 s respawn protection; Keystone gate grace 6 s, siege waves
  +10 %/30 s (cap ×2.5), late beam ×0.35, Keystone heroes ×0.20 / grunts ×6, cracking fallback coded but off
  (`LB_CRACK=1`); bots: rejoin only with support at ≥ 85 % (after retreat and respawn), 8 m behind the front, never
  parked in the own base while the enemy Keystone is open; result screen 22–24 px; README "Play in 60 seconds";
  `--demo-idle`, `--demo-passive`, `[spawnkill]`, `[siege]`; mouse 0.044°/count × sensitivity (default 1.25) +
  pause-menu Mouse slider.
- Done (SIDE A): hero emission floor 0.45 + rim, enemy rim, coat gain 1.5, char fill 1.4; spending bonus table
  800–7200; no refill while dead; HUD hidden under the shop; Ashward amber ring; mix +8.8 dB, compressor, intro sting,
  low-hp music low-pass, end fade; shoot_heavy.ogg removed.
- How to run every check: `godot --headless --path . --fixed-fps 60 -- --selftest` · `-- --ruler` ·
  `-- --demo --hudcheck --demo-end=34` · `-- --demo --demo-end=1500 [--demo-idle | --demo-passive]` (prints [end],
  [pace], [follow], [idle], [stuck], [spawnkill]) · `-- --bench` · fixed views `loop/tools/shots.sh <game> <out>`.
  Give each process its own `XDG_DATA_HOME`.
- Left (the final report lists them): Vess back band (SIDE A 2 item 6), camera feel beyond the turn rate (offset,
  FOV, pitch limits not re-measured against Deadlock), recoil climb, a second gun, kill-cam, more heroes, 3 v 3.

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
