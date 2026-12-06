# LANEBREAK — credits

LANEBREAK is an original game. All names, heroes, abilities, items, UI text, code and music are our own.
No footage, audio, art or assets from any commercial game are included.

## Code, design, music
- Game code, design, HUD and UI: written for this project (GDScript, Godot 4.7).
- music v3: own composition, rendered by tools/music.py (numpy synth, no samples, round 5 after William's "more battle,
  more intense"): 140 BPM, D minor, two stems of equal length that loop seamlessly, `assets/audio/music_loop.ogg`
  (calm lane bed: bass ostinato, toms, hats) and `assets/audio/music_fight.ogg` (+ taiko ensemble, kit, brass stabs,
  string ostinato, horn motif, risers), crossfaded in game by `scripts/audio.gd`.
- music v3c (round 7, William msgs 38342 "too stringy at the first" and 38352 "too much beats make it slower and the
  calm part need more melody"): same tool, 120 BPM (was 140), round 8th-note bass instead of the saw bass, fewer drum
  hits, an own horn melody over the calm stem (quieter in the fight stem); 128 s loops; own work.
- Guns, grunt/tower shots, kill, hurt, jump, land, respawn, objective alert and item-active sounds: synthesized at
  runtime in `scripts/audio.gd` (own work, round 3).
- Ability voices (8, one per ability), objective sounds (`obj_charge`, `obj_fall`, `obj_taken`, `obj_lost`) and the 30 s
  street ambience loop: own synth, made at runtime in `scripts/audio.gd` (own work, round 5; no samples). Ability
  effects (`scripts/ability_fx.gd`): meshes and shaders made in code, own work (round 5).
- HUD pictograms (18 item glyphs, 8 ability icons, minimap) are drawn in code (`scripts/hud_glyphs.gd`, `scripts/hud.gd`).
- Most sound effects (shots, shards, reload, death, abilities) are synthesized at runtime in `scripts/audio.gd`.

## Third-party assets (all free licences that allow redistribution)
- **Universal Animation Library [Standard]** by Quaternius — https://quaternius.com/packs/universalanimationlibrary.html
  (https://quaternius.itch.io/universal-animation-library), licence **CC0 1.0**.
  Used: the mannequin model + clips (idle, jog, sprint, jump, pistol aim/shoot/reload, spell cast, punches, hits, death)
  → `assets/models/UAL1_Standard.glb`. Heroes, grunts and bots are this mannequin, tinted in code.
- **Universal Animation Library 2 [Standard]** by Quaternius — https://quaternius.com/packs/universalanimationlibrary2.html
  (https://quaternius.itch.io/universal-animation-library-2), licence **CC0 1.0**.
  Used: slide, knockback, zombie walk/idle/scratch (jungle creatures) → `assets/models/UAL2_Standard.glb`.
- **Quaternius "Universal Base Characters"** (Superhero_Male/Female_FullBody bodies, Hair_Long) and
  **"Modular Character Outfits – Fantasy"** (Male/Female Ranger pieces: body, legs, feet, bracers, pauldron, belt, hood),
  by Quaternius — https://quaternius.itch.io, licence **CC0 1.0** (round 3). Files: `assets/models/chars/` (base/,
  outfits/, hair/; textures 1024 px, copied from our own UNFIRED project). They share the Universal Animation Library
  skeleton, so `scripts/char_model.gd` skins them onto the mannequin rig: Vess = male body + Ranger outfit + hood,
  Sable = female body + Ranger outfit + long hair; re-tinted in code. Grunts stay the UAL mannequin.
  The guns (Cinder Repeater, Tempest Longrifle) are built in code from boxes and cylinders (`char_model.gd`).
- **Poly Haven** textures — https://polyhaven.com, licence **CC0 1.0**. Resized to 1K (albedo + normal), `assets/textures/`:
  - "Cobblestone 05" by Rob Tuytel — https://polyhaven.com/a/cobblestone_05
  - "Cobblestone Floor 08" by Rob Tuytel — https://polyhaven.com/a/cobblestone_floor_08
  - "Medieval Blocks 02" by Rob Tuytel — https://polyhaven.com/a/medieval_blocks_02
  - "Roof Slates 02" by Rob Tuytel — https://polyhaven.com/a/roof_slates_02
  - "Worn Plaster Wall" by Dimitrios Savva — https://polyhaven.com/a/worn_plaster_wall
  - "Rustic Stone Wall" by Dimitrios Savva — https://polyhaven.com/a/rustic_stone_wall
  - Round 4: the six albedo maps were desaturated by us with ImageMagick (`-modulate 100,35..85`) for a grey-stone palette; normals unchanged. No new downloads.
- **Map dressing and objective models** (round 4): building fronts, shop signs with invented names, lamps, cables,
  pennants, sidewalks, lane marks, crates / barrels / carts, and the Bulwark, Colossus and Keystone models are built in
  code from primitives (`scripts/world.gd`, `scripts/tower.gd`), own work.
- **Kenney** sound packs by Kenney (www.kenney.nl), licence **CC0 1.0** (`assets/audio/KENNEY_LICENSE.txt`):
  - Impact Sounds — hit.ogg, crit.ogg, slide.ogg; step_0–4.ogg (= footstep_concrete_000–004, round 3)
  - Sci-fi Sounds — dash.ogg, shield.ogg, tower.ogg, ult.ogg, zap.ogg (dash.ogg trimmed to 0.36 s with a fade by us, round 2; the unused shoot_heavy.ogg was removed in round 7: both guns use our own synth)
  - Interface Sounds — buy.ogg, upgrade.ogg, ui.ogg; shop_open.ogg (= open_001), shop_close.ogg (= close_001), click.ogg (= click_001) (round 3)
- **Intro sting** (round 7, 1.5 s taiko hit + low brass fifth in D minor at the start of a match): own synthesis in
  code (`scripts/audio.gd` `_v_sting`), own work, no samples.
- **End stingers** (round 10, 3 s, replace the Kenney win / lose jingles): win = D minor -> D major resolve, lose = a
  falling low-passed D minor line, both on the music's own horn; rendered offline by `tools/sfx.py` into
  `assets/audio/end_win.wav` and `end_lose.wav`, own work, no samples.
- **Own synthesized cues** (rounds 8-9): `ks_crack`, `ward_buzz`, `den_wake`, `den_clear`, `crate_break`, `idol_claim`,
  `heal_pickup`, synthesized in code (`scripts/audio.gd`), own work, no samples.

CC0 does not require credit; we credit anyway. Thank you Quaternius, Poly Haven and Kenney.
