# LANEBREAK — v1.9 (round 11)

An original third-person **lane-pusher / hero shooter** made in **Godot 4.7**. You play offline, alone with bots, in a 3v3 match on three lanes (since v1.8; v1.7 was 2v2 on two lanes).
The heroes, names, map, items, art direction and code are original. Third-party assets are CC0 only (see `CREDITS.md`).

## Play in 60 seconds
1. **Goal:** destroy the enemy **Keystone** (the big crystal at the far base). Push a lane (Harbor, Midway or
   Orchard) with your grunts: the enemy **Bulwark**, then the **Colossus**, then the lane's two **Gatewardens** at
   the base gate. Once one lane's gate is open the two **Wardstones** inside the base can be hit; both down opens
   the Keystone. At 40 % health its shell breaks: from then on only damage from inside its **10 m ring** counts, and
   defenders standing in the ring halve it (one) or block it (two or more) — clear the ring.
2. **Keys:** `WASD` move, mouse look, left mouse shoot, `R` reload, `Shift` dash, `Ctrl`/`C` slide, `Space` jump
   (double jump), `1`–`4` abilities, `Alt`+`1`–`4` upgrade an ability, `Z` `X` `V` item actives, `B` shop (left click
   buys, right click sells), `Esc` pause / volume / mouse sensitivity (mouse scale) / quit, hold `Tab` for the scoreboard.
3. **Safe ground:** you respawn with 3 s of protection (it ends when you shoot or cast). Your spawn pad is warded:
   enemy heroes inside it burn (150 hp/s), and bots and grunts never pick you there. You get the same burn if you
   walk onto the enemy's pad.
4. **Known limits:** 2 heroes (Vess, Sable), 3 lanes, you + 2 bots against 3 bots, no online play; the Windows and
   Linux builds are made on an ARM machine and are unsigned (Windows: **More info → Run anyway**).

## New in v1.9 (rounds 10–11; v1.8 was never published, its round-9 changes ship here too)
- **Matches end.** When a lane's Bulwark and Colossus are down, bots of that team gather on it and push with the
  waves (`[bot] push_call`); at the Keystone every bot goes. In the Keystone's phase 2, hero hits count 4× more than
  before (×0.8, was ×0.2) and grunts a third less (×4, was ×6), so the ring fight is won by heroes standing in it.
  From 20:00 living Gatewardens and Wardstones soften (+6 % damage taken per minute, at most +60 %); from 30:00 every
  grunt wave grows by one grunt per 2 minutes (at most 3).
- **The map.** Bowed lanes like the reference map (round 10); lane stripes in the lane's colour, flat dark ground
  outside the walls, and no houses in the base plaza or on the base camera's line of sight (round 11).
- **Fixes.** Bots keep their idol buffs when they buy (all four kinds now work for bots); a dash breaks a crate like
  a slide; shard orbs count down and pay out in the physics step; objectives, grunts and orbs get network ids.
- **For testers.** `--demo-stage=mid|gates|siege|ring` (+ `--stage-side=covenant`) starts a headless demo from a
  prepared mid-match state; `--pace=key=value` overrides one pace number; `tools/pace.sh` runs five full bot matches
  and draws them side by side (`pace_sheet.md` / `.jpg`).

## New in v1.8 (round 9)
- **Jungle.** 14 dens in 3 tiers between the lanes: small ones open at 2:00, large ones at 5:00, the elder den at
  8:00; they respawn 90 / 180 / 360 s after they are cleared. Den creatures sleep until you come within 14 m, chase
  you up to 20 m from their den, then walk home and heal.
- **Breakables.** 24 crates (slide or dash through one: 12–18 shards; every 6th drops a heal pickup), 8 heavy crates
  (400 hp, 60 shards), 8 idols (permanent small buffs: +3 % weapon damage, +30 health, +4 % arcane or +1.5 % move
  speed per idol), 4 heal spots (25 % health over 3 s). Crates appear at 3:00.
- **Faster.** About 22 % less time per frame (grunt and tower logic cached).
- **Fixes.** Shots from outside a Keystone ring no longer leak damage; the "nearly down" alarm fires at 8 % (was
  50 %); pause menu centred at every window size; spawn exits clear; Bulwark hit box matches its model; brighter
  map view (`--qa=map`).
- **Net groundwork** (no online play yet): every spawned unit gets a network id, `--seed=<n>`, `--statehash`.

## On master since v1.7 (round 8, ships as v1.8)
- **The full map shape.** Three lanes, 3 v 3 (you in Harbor, two allied bots, three enemy bots), per lane Bulwark →
  Colossus (6,000 hp) → two Gatewardens at the base gate; two Wardstones in each base (each one down makes the
  attackers' grunts +25 % in two lanes); the Keystone opens when both Wardstones are down.
- **The Keystone is a fight.** Two phases: the shell (60 % of its health), then at 40 % a 4 s crack, the defenders'
  dead heroes respawn once, and only damage from inside the 10 m ring counts (1 defender in the ring halves it, 2
  block it). Siege waves grow +5 % per 30 s (cap ×1.75).
- **HUD for the whole map:** minimap with all three lanes and every objective, 3 + 3 hero discs with respawn
  timers, the objective bar names the lane, hold `Tab` for the scoreboard (side builder).
- **Small fixes:** bots side-step when stuck, retreat via their own objectives and hold their ring in phase 2; an
  orb that expires pays only within 30 m; pause menu text ≥ 20 px; bigger objective models and grunts.

## New in v1.7
- **Safe ground.** Each spawn pad is a 7 m warded zone: enemy bots and grunts do not pick a hero standing on their own
  pad, bots never walk into the enemy pad (and leave at once if pushed in), and an enemy hero on a pad burns at
  150 hp/s ("The spawn ward burns you — leave"). Respawned heroes (you and bots) take no damage for 3 s or until
  they shoot or cast. An idle player is no longer farmed at the spawn (`--demo-idle`: 0 deaths at the spawn).
- **The Keystone phase does not stall.** The Keystone's gate stays open to heroes for 6 s after the last attacking
  grunt left its beam; a lane whose enemy Keystone is open sends waves that grow +10 % every 30 s (cap ×2.5); after
  3:00 open the Keystone's beam hits grunts for ×0.35; heroes deal ×0.20 to it (grunts ×6). A player who only holds
  mid-lane still sees the match end (`--demo-passive`).
- **Bots stop feeding and parking.** A bot back from a retreat or a respawn fights again only at ≥ 85 % health with
  an own grunt within 12 m or an own objective within 20 m; with nothing to fight it waits 8 m behind its lane's
  front and never inside its own base while the enemy Keystone is open.
- **Readable end.** The result screen text is 22–24 px and the HUD hides behind it; the README starts with "Play in
  60 seconds".
- **Mouse turning like the reference game** (William, msg 38348). The window-size fix stays; the turn rate is its scale:
  0.044° per mouse count per sensitivity unit, default **1.25** (0.055° per count; v1.6 turned 0.126°, = 2.86 on that
  scale). Pause menu → **Mouse** slider (0.20–5.00, saved, "Mouse scale (default 1.25)"), so a number from the reference game gives the same cm/360. No
  smoothing, no acceleration.
- **Music v3c** (William's notes on v3 and v3b). Slower (120 BPM, was 140), fewer drum hits, a round bass instead
  of the "stringy" saw bass, and a horn melody over the calm stem (quieter under the fight stem); the two stems stay
  in sync (128 s loops).
- Characters and sound (side builder): see the release notes.

## New in v1.6
- **Matches end.** A lane whose enemy Colossus fell sends waves with +30 % health and damage; the Keystone's beam
  does half damage to grunts; an unlocked Keystone can only be hurt by heroes while the attackers' grunts stand
  inside its beam (22 m), so a lone hero cannot solo it, and the wave does about a third of its damage; bots stand 18 m from it and side-step their wave; the
  demo hero follows its wave in and shoots. The Keystone falling is an event: a slow camera pull, then a result
  screen (VICTORY / DEFEAT, match time, every hero's K / D / shards / objectives, "R — play again").
- **Fair first minutes.** The 10 % floor on the first Bulwark is gone: Bulwarks are fortified (damage from grunts
  x0.40 until 2:00, rising to x1.0 at 5:00; from heroes x0.12 rising to x1.0), Colossi have 5000 hp; bots hit
  heroes softer for the first four minutes (x0.65 rising to x1.0), buy their first item from 0:45 and never idle
  at their spawn.
- **The shop is a board** (SIDE A): tabs Weapon / Vigor / Arcana / Abilities, four price tiers (800 / 1600 / 3200 /
  6400), 30 items, tiles that show owned / affordable / too dear, a detail card, and a spending bonus per category
  (the bots get it too). Mouse and keys both work; the shop also opens while you are dead.
- **You can see your hero.** A soft camera-side fill light on heroes and grunts; the Ashward shield is a rim, not
  a white bubble; light-box blade signs over every street, covered bridges, banners and arches over the lanes,
  shop windows, dressed upper side faces, each objective lit in its team colour, a slightly lower sun.
- **You notice dying.** The world turns grey, a plate counts "DOWN — back in N", it names what hit you last, and
  the toast says "You were slain".

## New in v1.5
- **A battle score.** New own music (`tools/music.py`, numpy synth, no samples): 140 BPM in D minor, taiko and
  kit, a distorted bass ostinato, spiccato strings, brass stabs and a horn theme, risers into each section. Two
  stems of the same 64-bar piece: a calmer one in the lane, the full one in a fight; the game crossfades them.
- **Bots play like heroes.** Bot heroes earn shards like the player (last hits, kills, objectives, jungle), buy
  items in a set build per hero (`Data.BOT_BUILDS`), unlock their abilities at 0 / 400 / 900 / 1800 shards earned
  (same rule as the player) and cast all four with their effects; they dash to chase, escape and dodge, retreat
  below 30 % hp to heal at base and come back, step around walls, and hit an open objective with their wave.
  Grunt waves get 6 % stronger per minute after 8:00, so the late game moves and Colossi fall.
- **Objectives.** A tower's beam is the shot (damage lands when the beam shows); before 3:30 a Bulwark holds at
  10 % hp, so one hero and a wave cannot rush it.
- **Evening.** Low warm sun, dusk sky and cooler fog; brighter lamps and warm lit windows; lane fronts are 4–6
  floors tall; dark window glass with mullions, about a quarter of the windows lit.
- **Abilities and HUD** (SIDE A + MAIN): every cast has a large readable effect and its own voice; abilities unlock
  as you earn shards (a padlock and "unlocks at N" on the slot); the gun reloads by itself when empty; units between
  the camera and your hero fade. "Respawn in N" while dead (no crosshair), smaller objective plate, toasts on a dark
  plate, at most one "BLOCKED" per target per second, version watermark.

## New in v1.4
- **A street you can read.** Every building has a front: a door, shop windows (half of them lit), rows of upper
  windows with frames, ledges and a cornice, a dark ground-floor band and a sidewalk. Our own shop signs (EMBER &
  SONS, THE GILDED ANVIL, SHARDWRIGHT …) hang over the lane-side shops; wall lamps light the lanes; two cables per
  lane carry pennants in the colour of the half you stand in (blue on our side of mid, red on theirs). Lanes get a
  darker centre strip and worn lane marks; jungle camps are paved rounds. The stone cubes along the lanes are now
  crate stacks, barrels under a tarp and market carts (same collision boxes).
- **Grey stone, no shimmer.** Textures have mipmaps and anisotropic filtering, and the stone is desaturated: the
  warmth comes from the sun, the lamps and the signs. Building heights come from a fixed seed, so every match has
  the same map.
- **Objectives are landmarks.** The Bulwark is a stepped stone pylon with bronze braces, a banner and a turning team
  crystal inside two rings; the Colossus is a 7 m stone giant with a sword and a chest crystal; the Keystone is a
  wedge stone floating under an arch, its seams dim while locked and pulsing once it can be hurt. Before each shot
  the crystal flares and a beam hits the target; below 50 % hp it flickers and cracks glow; a destroyed objective
  leaves rubble. Hit points, range, damage and hit boxes are unchanged.
- **The demo keeps playing** after its fixed views: from 0:58 the autopilot follows its own wave and prints a
  `[pace]` line (when the first enemy Bulwark fell) at the end.

## New in v1.3
- **Clothed heroes with real guns**: Vess (hooded ranger in rust and charcoal) and Sable (long-haired ranger in storm
  blue) are CC0 Quaternius characters on our animation rig; each holds a code-built gun (Cinder Repeater, Tempest
  Longrifle) that points where the camera looks. Dashing lowers the gun; reloading plays on the upper body.
- **Gunplay**: tracers are short streaks that fly at 180 m/s in the hero's colours, a smaller muzzle flash, stacked
  damage numbers (grey body hits, big red crits), view recoil that recovers, and bloom on Vess's repeater.
- **Camera**: further right over the shoulder and a little higher, so the lane ahead reads better.
- **Shop and pause** work with keys and mouse while the game is paused; the result screen has Play again / Quit.
  Shooting a shard orb secures it.
- **HUD like the reference**: dark plates for stats and health, 12 item slots with drawn glyphs and cooldown sweeps,
  a 170 x 250 minimap with both lanes split blue/red at the lane front and every objective, drawn ability icons with
  cooldown seconds, a two-colour kill feed, crosshair bloom ticks and a bigger hit marker on a kill.
- **Audio.** Own sounds are positional (24-voice 3D pool, heard up to 45 m); guns, kill, hurt, jump, land and the
  objective alert are synthesized in `scripts/audio.gd`; steps and menu sounds are Kenney CC0. Two music stems from
  `tools/music.py` (calm / fight) crossfade when you fight. Pause menu: Master / Music / SFX / UI volume, saved.
- Fixes: the camera turned twice as far as the body (the hero faced half-way to the aim); the ultimate's hit-stop
  froze the game for ~4 s; grunts now use muted team colours and are smaller than heroes; you start with 800 shards.

## What v1.2 has

- **Two heroes and a hero select screen**
  - **Vess, the Ashbinder**: a fire caster with a repeater.
    - `1` Emberdash, a burst dash.
    - `2` Cinderbloom, a fire bomb that bursts on impact and leaves a 2 s burn.
    - `3` Ashward, a shield that also gives move speed.
    - `4` Pyreclaim, a big area burst (ultimate).
  - **Sable, the Stormwright**: a lightning skirmisher with a heavy rifle.
    - `1` Arcstep, a short blink.
    - `2` Chain Spark, a bolt that jumps between targets.
    - `3` Capacitor, which charges your gun for faster fire and bonus arcane damage.
    - `4` Thunderhead, a storm strike (ultimate).
- **Movement**
  - Accel/decel running.
  - **Stamina dash** (`Shift`, 3 pips).
  - **Dash-jump**: jump within 0.28 s of a dash.
  - **Slide** (`Ctrl`/`C` while running).
  - **Double jump**, which costs stamina.
  - **Out-of-combat sprint**: after 5 s without fighting, moving forward adds 1.6 m/s.
  - FOV kicks when you sprint and dash.
- **Shards**: last-hit grunts to drop **Shard Orbs**, then shoot the orb to secure it. Shards pay for items, and earning them grants **Ability Points**.
- **Ability upgrades**: spend AP with `Alt+1..4` or in the shop. Each ability has 3 levels: +power, −25% cooldown, then a level-3 bonus.
- **Shop** (`B`): 18 items in the **Weapon / Vigor / Arcana** categories, at tiers **800 / 1600 / 3200**.
  - Some items have **actives**, used with `Z` / `X` / `V`: Mend, Blink, Pulse and Overclock.
  - Selling refunds 50%.
- **Map**: **2 lanes** (Left, Right) and **jungle camps** whose neutral creatures drop big orbs.
  - Each lane has a **Bulwark** and then a **Colossus**. Both use the shield rule: they are immune to heroes unless your grunts are near.
  - Behind them, each base has a **Keystone**. It stays locked while both enemy Colossi stand. Destroy it to win.
- **Bots** fill the other 3 slots: one ally and two enemies. They push their lane, last-hit, use their kits, retreat and siege, and they scale over time.
- **HUD**: a slanted health bar with 100 hp ticks, a crosshair with an ammo arc and stamina pips, round ability icons with cooldown sweeps and level pips, shards and items, a minimap, the match clock with team kills and portraits, an objective tracker and a kill feed.
- **Art and audio**: Quaternius CC0 animated mannequins, Poly Haven CC0 PBR textures, Kenney CC0 sound effects, and an original procedural music loop (`tools/music.py`). The mix has Music / SFX / UI buses with a limiter, and the pause menu has volume sliders.

## Controls

| Action | Key |
|---|---|
| Move / look | `WASD` / mouse |
| Fire / reload | Left mouse / `R` |
| Jump (double jump in air) | `Space` |
| Dash (stamina) | `Shift` |
| Slide | `Ctrl` or `C` while running |
| Abilities | `1` `2` `3` `4` |
| Upgrade ability | `Alt` + `1`..`4` |
| Item actives | `Z` `X` `V` |
| Shop | `B` |
| Pause / volume | `Esc` |

## Run

- **Windows**: unzip and run `LANEBREAK-windows.exe`. The exe is unsigned, so Windows SmartScreen may block it: click **More info → Run anyway**.
- **Linux**: unzip, then `chmod +x LANEBREAK-linux.x86_64 && ./LANEBREAK-linux.x86_64`.
- **From source**: open the folder in Godot 4.7.

Developer flags go after `--`:
- `--demo` runs an autopilot match.
- `--selftest` runs the headless logic tests.
- `--ruler` prints the movement and camera numbers (PASS/FAIL, each with its source; tools/feel_ruler.gd).
- `--safegfx` uses the lighter graphics settings (the demo uses the shipping settings).
- `--hero=vess` or `--hero=sable` picks the hero.
- `--bench` runs the 60 s demo headless and prints mean / p95 ms per frame.
- `--qa=shop` with `--demo` opens the shop for a fixed shop view; `--qa=objectives` walks the camera past our Bulwark, Colossus and Keystone (0.5–5 s).
- `--shots=2,7 --shotdir=DIR` saves screenshots at those times.
- `--hudcheck` prints the HUD layout check 30 s into a match; `--audiolog` prints every sound that plays.
- `--demo-end=SECONDS` ends the demo at that match time; a demo prints a `[pace]` line at its end (first enemy Bulwark down, band 3:30–7:00).
- `--demo-idle` (with `--demo`): the hero never leaves its spawn and gives no input; the end prints `[spawnkill] N`
  (deaths within 15 m of its own spawn while an own Colossus stands, target 0).
- `--demo-passive` (with `--demo`): a newcomer that holds 6 m on its own side of mid, shoots what comes into range,
  buys and never follows a wave (the end-of-match test with a human-like player).
- A match demo prints `[end] winner=... t=m:ss keystone_dmg hero=..% grunts=..%` when a Keystone falls.

Example: `godot --headless --path . --fixed-fps 60 -- --selftest`

## Known limits

- The x86_64 builds are made on an ARM machine: they are **built, not launched**. Testing was headless plus xvfb renders of the ARM editor build.
- There is no online or LAN multiplayer yet. Bots fill the slots.
- The map dressing (fronts, signs, lamps, props) and the objective models are built in code from primitives; there are no interiors, alleys or market stalls yet.

See `FEEL.md` for the camera, movement and HUD choices, and `CREDITS.md` for asset licences.
