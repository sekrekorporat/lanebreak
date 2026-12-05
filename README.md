# LANEBREAK — v0 vertical slice

An original third-person **lane-pusher / hero-shooter** built in **Godot 4.7**, as a
mechanics study inspired by the genre. Single-player + bots, offline, built
net-ready. All names, the hero, the map, items, art and code are **original**
(see `LICENSE` — no assets, logos or names from any existing game).

> Working title: **LANEBREAK**. Internally this is "our Deadlock-style replica",
> but it ships under an original title and contains no third-party IP.

---

## What v0 does

- **Responsive third-person controller** — over-shoulder camera, mouse-look,
  WASD strafe, sprint (FOV kick), jump, accel/decel movement, camera collision.
- **One original hero: _Vess, the Ashbinder_** — a hitscan repeater (aim / fire /
  reload, recoil + tracer) and a full kit on cooldowns:
  - `1` **Emberdash** — burst dash
  - `2` **Cinderbloom** — ground fire AoE (damage-over-time)
  - `3` **Ashward** — self shield / warding
  - `4` **Pyreclaim** (ultimate) — big area burst
- **A lane with creep waves** — melee + ranged troopers march, steer to the lane
  and fight. **Last-hit** a creep to drop a **Soul Orb**; shoot it to secure the
  full value (Deadlock-style combined gold+XP = **Souls**).
- **Lane objectives** — an enemy **Guardian** then a **Walker** (tower types) with
  the **shield mechanic**: immune to hero fire unless an allied creep is nearby,
  and a **weak point** once below 50% HP.
- **Curiosity-style shop** (`B`) — spend Souls on items across **Weapon /
  Vitality / Spirit** that actually modify stats (damage, fire-rate, mag, HP,
  move-speed, ability power, lifesteal, cooldown).
- **Enemy hero bot** — walks the lane, fights, retreats low, respawns. Gives a
  win/lose condition (destroy the enemy Walker, or lose your own).
- **Readable HUD** — health + shield, 4 abilities with live cooldowns, Souls,
  ammo, objective tracker, hit markers, floating damage numbers, crit feedback.
- **Game feel** — camera shake, hit-stop, screen flash, procedural SFX
  (synthesized at runtime, no audio files), kill/soul juice.
- **Menu + pause**, and a scripted **`--demo` autopilot** used to record clips.

Everything visual is **placeholder art** (primitives + clean materials +
lighting) and is flagged in-game with a "PLACEHOLDER ART" watermark.

---

## Controls

| Action | Key |
|---|---|
| Move | `W` `A` `S` `D` |
| Look | Mouse |
| Jump | `Space` |
| Sprint | `Shift` |
| Fire | Left mouse |
| Reload | `R` |
| Abilities | `1` `2` `3`, ultimate `4` |
| Shop | `B` |
| Pause | `Esc` |

## Run it

Install **Godot 4.7** (standard build), then:

```bash
godot --path .            # play from the main menu
godot --path . -- --demo  # watch the autopilot demo
```

No external assets or addons are required.

---

## Project layout

```
project.godot        input map, autoloads, render settings (gl_compatibility)
scenes/main.tscn     single entry scene
scripts/
  data.gd            autoload: teams, hero/ability/item tables, Souls economy
  main.gd            game manager: world + HUD build, match flow, waves, shop, demo
  player.gd          hero: camera rig, movement, hitscan gun, abilities, items
  bot_hero.gd        enemy hero AI (walk / fight / retreat / respawn)
  creep.gd           lane troopers (march, steer, fight)
  tower.gd           Guardian / Walker with shield + weak-point
  soul_orb.gd        last-hit pickups
  projectile.gd      pooled manual-step projectile
  fire_patch.gd      ground DoT area
  juice.gd           autoload: shake, hit-stop, flash, damage numbers
  audio.gd           autoload: runtime-synthesized SFX (no files)
```

Collision layers: `WORLD=1`, `UNIT=2`, `ORB=4`. Friendly fire passes through
same-team units (RID-exclude on the ray). Renderer is **gl_compatibility** so it
runs on low-end GPUs and software GL (used to record the demo headless).

---

## What's placeholder vs real

- **Real (mechanics):** controller feel, camera, gunplay, abilities + cooldowns,
  creep waves + steering, last-hit Souls economy, tower shield/weak-point, shop
  stat items, enemy bot, win/lose, HUD, juice, procedural audio.
- **Placeholder (art):** hero/creep/tower are primitives; the map is a blockout
  lane with cover + flank buildings; UI is functional but unstyled; no music.

## Roadmap (next milestones)

1. **Networking** — the structure is kept server-authoritative-ready; port to the
   multiplayer template for real 1vN / co-op.
2. **Art pass** — real hero/creep/tower models + animation, map art, UI theme.
3. **Content** — more heroes & kits, full item tree, jungle/second lane, bosses.
4. **Audio** — music + mixed SFX bus.

See `/work/deadlock/plan.md` for the full phased plan.

---

## License

MIT (code). Original work; no third-party assets or trademarks. See `LICENSE`.
