# LANEBREAK — SPEC (v1.5)

Original third-person lane-pusher hero shooter, Godot 4.7 (gl_compatibility), offline 2v2 with bots.

## Match
- Map 84×136 m, two lanes at x = ±15 (Left, Right), jungle camps between them, blue base at +z, red base at −z.
- Per lane per team: Bulwark (z ±22) → Colossus (z ±37). Base: Keystone (z ±52) — locked while both of its team's Colossi
  stand; destroying it wins. Bulwark/Colossus take hero damage only with own grunts nearby (shield) and expose a weak
  point under 50% hp.
- Waves every 20 s per lane: 3 melee + 1 ranged grunt. Jungle: 2 neutral creatures per camp, respawn 45 s, 70-shard orbs.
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
--demo, --selftest, --ruler, --bench, --hero=vess|sable, --safegfx, --qa=shop|objectives, --shots=a,b,… --shotdir=DIR --demo-end=S, --clip=a,b[,fps].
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
