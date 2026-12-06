# LANEBREAK — SPEC (v1.7 + round 8 "r8")

Original third-person lane-pusher hero shooter, Godot 4.7 (gl_compatibility), offline 3v3 with bots (2v2 until round 7).

## Match
- Round 8 (build "r8", `Data.BUILD`): **3 v 3 on three lanes** at x = −30 / 0 / +30 (`Data.LANES`, names Harbor /
  Midway / Orchard), walkable 93 × 156 m (`Data.MAP_HALF_X` 46.5, `MAP_HALF_Z` 78), blue base at +z, red at −z.
  Player in Harbor, allied bots in Midway and Orchard, one enemy bot per lane; three spawn points 6 m apart at
  z ±72 (`spawn_point(team, lane)`), all inside the spawn ward and outside the Keystone ring.
- Objective chain per team (keys in `main.towers`): per lane Bulwark (z ±22, 1500 hp) → Colossus (z ±37, 6000 hp)
  → **two Gatewardens** (`"<t>:Gatewarden:<lane>:<0|1>"`, lane x ± 5, z ±47, 1400 hp, 14 m, 40 dmg; locked while
  that lane's Colossus stands; 250-shard bounty split among attacking heroes within 30 m) → **two Wardstones**
  (`"<t>:Wardstone:<0|1>"`, (±14, ±54), 2600 hp, no attack; locked until both Gatewardens of one lane are dead;
  each dead stone gives the attackers' grunts +25 % hp/damage in two lanes, first stone Midway + its side, second
  the rest, `[obj] wardstone down team=<t> buff_lanes=<..>`) → **Keystone** (z ±60, locked until both Wardstones
  are dead). Gatewardens and Wardstones follow the Bulwark/Colossus shield rule; grunt damage to them ×0.8.
- **Keystone phases**: phase 1 = the top 60 % of its hp. At 40 % hp it breaks (`[obj] keystone phase2 team=<t>
  t=m:ss`): 4 s invulnerable, a toast for both sides, the defenders' dead heroes respawn at once (one time per
  Keystone). Phase 2: only damage from sources inside its **10 m ring** counts (drawn on the ground in the
  attackers' colour); a grunt counts by its own position, a hero hit counts while an attacking hero stands in the
  ring; living defender heroes in the ring: 1 → ×0.5, 2+ → ×0 (ring turns white, toast "Clear the ring").
- Siege: a lane whose enemy Colossus fell spawns waves ×1.30 (`SNOWBALL`), +5 % per 30 s once the enemy Keystone is
  unlocked, cap ×1.75 (`SIEGE_STEP`, `SIEGE_CAP`).
- Bots: objective order Bulwark → Colossus → Gatewardens → Wardstones → Keystone (`main.front_objective`); in the
  base every wave converges on the nearest open Wardstone; in phase 2 defenders above 40 % hp hold their own ring
  and attackers shoot heroes in the enemy ring first; retreat via the nearest own objective behind them; a bot that
  moved < 1 m in 4 s with somewhere to go side-steps 3 m (`[bot] unstick`); no waiting behind the own Bulwark line
  for more than 20 s while the lane has a wave.
- Waves every 20 s per lane: 3 melee + 1 ranged grunt (0.85 × 1.15 hero size). Jungle: 4 dens at (±15, ±9),
  2 creatures each, respawn 45 s, 70-shard orbs. An orb that expires pays only within 30 m of the player.
- Earlier (round 1–7) map: 2 lanes at x = ±15, 84 × 136 m, Keystone at z ±52 unlocked by one Colossus.
- Player respawn 6 s + 1.5 s per match minute. Hero kill = 280 shards.
- v1.5: a tower's damage lands on the frame its beam is drawn (hitscan); a Bulwark cannot drop below 10 % hp before
  3:30 of match time (`Tower.EARLY_UNTIL/EARLY_FLOOR`); grunt hp and damage × (1 + 0.06 per minute after 8:00).
- v1.6 (round 6): the 3:30 floor is gone. Bulwark fortification: damage from grunts ×0.40 until 2:00 → ×1.0 at
  5:00, from heroes ×0.12 → ×1.0 over the same span (`HERO_RAMP_MIN`), weak point only from 5:00. Colossus 5000 hp.
  A lane whose enemy Colossus fell spawns waves ×1.30 hp/damage (`main.SNOWBALL`); the Keystone beam does ×0.5 to
  grunts (`KEYSTONE_GRUNT_BEAM`) and, once unlocked, takes hero damage only while an attacking grunt is within its
  22 m beam; it takes grunt damage ×6.0 and hero damage ×0.45 (`KEYSTONE_GRUNT/KEYSTONE_HERO`, env LB_KSG/LB_KSH:
  heroes 69 % / grunts 31 % of its damage, end 12:47 in the 1500 s demo). Bot damage to heroes ×0.65 → ×1.0 over the first 4:00, first bot buy ≥ 0:45. Keystone down → `[end]`
  line, 2.5 s camera pull, result layer (K / D / shards / objectives per hero). `--demo` stops 8 s after `[end]`.
  Death screen `scripts/death_screen.gd` (saturation 0.15, plate, last hit, `--qa=death`). Shop board `scripts/shop_ui.gd` (SIDE A).

## Heroes (scripts/player.gd; data in scripts/data.gd)
- Vess (fire): Emberdash, Cinderbloom (burst + 2 s burn), Ashward (shield + speed), Pyreclaim (ult).
- Sable (lightning): Arcstep, Chain Spark, Capacitor, Thunderhead (ult).
- Ability points from shards earned (Data.AP_THRESHOLDS); 3 upgrade levels (Data.AP_COST): +power, −25% cd, L3 bonus.

## Economy
- Shards from last hits (orb; shoot it to secure), passive trickle, jungle, kills, objectives.
- 18 items, Weapon/Vigor/Arcana × tiers 800/1600/3200; actives (heal, blink, pulse, overclock) on Z/X/V (max 3); sell 50%.

## Movement (numbers in FEEL.md)
Run 6.8 m/s, OOC sprint +1.6 after 5 s (wiki), stamina dash 16 m/s × 0.18 s ≈ 5.7 m with glide-out (3 pips, 4.5 s/pip), dash-jump window 0.28 s, slide, double jump (1 pip), air control 35%.

## Flags (after `--`)
--demo, --selftest, --ruler, --bench, --hero=vess|sable, --safegfx, --qa=shop|objectives|map|base|death, --shots=a,b,… --shotdir=DIR --demo-end=S, --clip=a,b[,fps].
Shot/clip mode only renders frames near capture times (fast under xvfb).

## Tests
`godot --headless --path . --fixed-fps 60 -- --selftest` → 16 checks, `[selftest] RESULT n/16 passed`, exit code 0 on pass.

## Round 2 (v1.2) additions
- Names are our own: Keystone (base), Colossus (lane tower pair), Bulwark (first tower), Shards (currency), Vigor/Arcana (item categories), grunts (lane units). Selftest fails if a Valve-specific word shows anywhere the player can read.
- Camera: pivot 1.62 m, shoulder 0.38 m, up 0.12 m, distance 1.30 m, 62° vertical FOV. Ruler: hero 0.36 W, head top 0.44 H, hips 0.99 H at level aim.
- Overhead bars keep a fixed on-screen size and are hidden by walls (OverheadBar). Damage numbers only for the player's own hits, beside the target.
- `-- --ruler` prints the feel numbers (tools/feel_ruler.gd). `--demo` is seeded and uses the shipping graphics (`--safegfx` opts out). Gameplay random draws (spread, recoil yaw, bot aim error, grunt spawn offsets) use `Data.rng`; sounds and VFX use the global RNG, so audio timing cannot change a fight. Two `--demo` runs of the same commit give identical `[demo]` lines.

## Round 3 (v1.3) additions
- Heroes: Quaternius CC0 bodies + Ranger outfits skinned onto the UAL rig (`char_model.gd build_hero`); code-built
  guns (Vess 0.45 m / 10 parts, Sable 0.95 m / 11 parts). An upper-body SkeletonModifier3D holds the Pistol_Aim
  N/U/D pose by camera pitch × 0.6 and points the gun at the aim point (clamp 35°); dash / sprint-jump use the
  gun-down pose; reload samples Pistol_Reload by reload progress. Grunts: #3E6FA8 / #A8443E, 0.85× hero size.
- Camera: shoulder 0.50 m, up 0.08 m (was 0.38 / 0.12); the camera rig no longer adds the body yaw a second time. The ruler measures the head top from the Head bone after the aim pose.
- Gunplay: tracer streak 6 m at 180 m/s (`scripts/tracer.gd`), muzzle light 0.9 / 3 m for 0.05 s, recoil Vess 0.35°
  (±0.15° yaw, 8°/s recovery) / Sable 1.4° (6°/s), Vess bloom 0.8→2.4° over 10 shots (reset 0.35 s),
  `player.crosshair_gap_px` = 12 px per degree of bloom. Damage numbers body 24 px #E6E6E6, crit 40 px #FF5A3C,
  stacked 22 px within 0.4 s (game time).
- UI input: `scripts/ui_input.gd` (PROCESS_MODE_ALWAYS) handles B / Esc; HUD and panels run while paused; result
  screen Play again (Esc) / Quit.
- Demo: everything gameplay-relevant uses game time; two runs of one commit give identical logs. It pushes to mid
  by 0:18 and fires into the enemy Bulwark only while its shield is down, leaving it at ~1030/1500 at 0:55. Once the
  enemy left Bulwark has fallen it walks with its wave (11 m behind the lead grunt, outside the next objective's
  reach when no grunt is in the lane), fights grunts and heroes and leaves objectives to the wave and the bots.
  At the end it prints `[pace]` (time of every `[obj]` event; first enemy Bulwark band 3:30–7:00) and, in a 900 s
  run, `[follow]` lines at 6:00 / 9:00 / 12:00 (hero within 20 m of the blue lane front).
- World (`scripts/world.gd`, v1.4): building heights from `world.rng` (seed 20261205, round 3's draw order) in every
  match; fronts (door, shop windows, upper windows, ledges, cornice, ground band, sidewalk), own-name signs (Label3D),
  32 wall lamps with 12 OmniLights (cull mask 1), cables + half-coloured pennants, lane strip + marks, paved camps,
  cover props on the unchanged 2.2 × 1.4 × 2.2 m boxes. Detail = 24 MultiMeshes on render layer 2, no collision.
- Objectives (`scripts/tower.gd`, v1.4): Bulwark pylon, Colossus stone giant, Keystone arch + floating wedge, built
  from primitives; crystal wind-up ×3 for 0.25 s, 0.15 s beam per shot, cracks + flicker below 50 %, rubble on death;
  hp / range / damage / collision unchanged. `--qa=objectives` shows ours from 14 m.
- Economy: SHARD_START 800. `Data.VERSION` = "1.4".

## Round 5 (v1.5) additions
- Music v3 (`tools/music.py <out_dir> --ogg`): 140 BPM D minor, 64 bars (109.7 s), two stems, loop seam ≤ 0.2 dB;
  fight −16.4 LUFS / TP −1.9 dBTP, calm −18.6 LUFS.
- Bots (`scripts/bot_hero.gd`): shards from the player's events (`main._bot_creep_income`, kills, objectives),
  `Data.BOT_BUILDS`, unlocks `Data.UNLOCK_AT`, full kit through `ability_fx.cast`, stamina dash (chase/escape/dodge
  with `Data.rng`/travel), retreat < 30 % → base heal 10 %/s → back at 90 %, sideways step when blocked, siege an
  open objective; log lines `[bots]` (5/10/15 min), `[stuck]`.
- Demo: follow mode from 0:58 (after the fixed views): walks with its wave, shoots grunts, heroes and open
  objectives, buys `Data.BOT_BUILDS`; `[follow]` uses the nearest second within ±20 s with a grunt.
- Light: sun −26°, 0.95, #FFD3A8; ambient 0.45; sky #2E3A52/#8A8C94; fog 0.012 #6E7480; lit windows #FFB868.
- World: lane fronts 13–19 m (same `world.rng` draws mapped), glass #1B2230 with mullions, ~25 % lit by position hash.
- HUD: watermark from `Data.VERSION`, respawn countdown, objective plate 413×44 at 1280, toast plate, BLOCKED once
  per target per second; `--hudcheck` prints the plate size, toast contrast and watermark.

## Round 8 additions
- Objective models: Bulwark and Colossus ×1.35 tall (×1.15 wide) with their hit boxes (5 × 1.35, 7 × 1.35 m);
  Gatewarden 4.6 m gate post, Wardstone 8 m lit stone with a team halo; dome rims −30 % alpha; Keystone wedge ×1.25.
- Fixed views from `tools/qa_views.txt`: `--qa=map` (orthographic top-down of the whole map at 3 s, HUD hidden),
  `--qa=base` (20 m in front of the red base at 3 s).
- Demo: walks with its wave from 0:30 (7 m behind the front grunt) and holds 12–15 m from a grunt or hero it shoots;
  in Keystone phase 2 it stands 7 m from the Keystone (inside the ring).
- Pause menu text ≥ 20 px; caption "Mouse scale (default 1.25)". `BANNED_WORDS` also covers the reference title and
  its map words, and the scan includes every file name under res://.
