# LANEBREAK — SPEC (v1)

Original third-person lane-pusher hero shooter, Godot 4.7 (gl_compatibility), offline 2v2 with bots.

## Match
- Map 84×136 m, two lanes at x = ±15 (Left, Right), jungle camps between them, blue base at +z, red base at −z.
- Per lane per team: Bulwark (z ±22) → Colossus (z ±37). Base: Keystone (z ±52) — locked while both of its team's Colossi
  stand; destroying it wins. Bulwark/Colossus take hero damage only with own grunts nearby (shield) and expose a weak
  point under 50% hp.
- Waves every 20 s per lane: 3 melee + 1 ranged grunt. Jungle: 2 neutral creatures per camp, respawn 45 s, 70-shard orbs.
- Player respawn 6 s + 1.5 s per match minute. Hero kill = 280 shards.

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
--demo, --selftest, --hero=vess|sable, --safegfx, --shots=a,b,… --shotdir=DIR --demo-end=S, --clip=a,b[,fps].
Shot/clip mode only renders frames near capture times (fast under xvfb).

## Tests
`godot --headless --path . --fixed-fps 60 -- --selftest` → 16 checks, `[selftest] RESULT n/16 passed`, exit code 0 on pass.

## Round 2 (v1.2) additions
- Names are our own: Keystone (base), Colossus (lane tower pair), Bulwark (first tower), Shards (currency), Vigor/Arcana (item categories), grunts (lane units). Selftest fails if a Valve-specific word shows anywhere the player can read.
- Camera: pivot 1.62 m, shoulder 0.38 m, up 0.12 m, distance 1.30 m, 62° vertical FOV. Ruler: hero 0.36 W, head top 0.44 H, hips 0.99 H at level aim.
- Overhead bars keep a fixed on-screen size and are hidden by walls (OverheadBar). Damage numbers only for the player's own hits, beside the target.
- `-- --ruler` prints the feel numbers (tools/feel_ruler.gd). `--demo` is seeded and uses the shipping graphics (`--safegfx` opts out).
