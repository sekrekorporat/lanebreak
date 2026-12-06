extends StaticBody3D
class_name Breakable
# LANEBREAK — round 9 MAIN 3 items 2-4: jungle crates, heavy crates, idols and heal pickups (roadmap row M6).
# Real game: breakable crates from 3:00, heavy crates, golden statues that give small permanent buffs, health pickups
# (FULL_FEATURES §2). Ours [design]: Data.BREAKABLES (24 crates, 8 heavy, 8 idols, 4 fixed heal spots), every 6th broken
# crate drops a heal pickup. Crates sit on the UNIT layer only: shots and abilities hit them, heroes walk through them
# (a hero sliding or dashing through breaks one). State changes only in _physics_process / damage calls from it
# (NET-READY rule 2); random pay only from Data.rng; registered as crate / idol / pickup through main.spawn_entity.

const HP := {"crate": 40.0, "heavy": 400.0, "idol": 120.0, "heal": 1.0}
const RESPAWN := {"crate": 180.0, "heavy": 240.0, "idol": 300.0, "heal": 120.0}
const APPEAR_AT := {"crate": 180.0, "heavy": 180.0, "idol": 180.0, "heal": 0.0}
const PAY_HEAVY := 60
const HEAL_FRAC := 0.25
const HEAL_TIME := 3.0
const HEAL_R := 1.2
const DROP_EVERY := 6
const IDOL_TEXT := {"weapon": "+3 % weapon damage", "health": "+30 max health", "arcane": "+4 % arcane", "move": "+1.5 % move speed"}
const GOLD := Color(1.0, 0.78, 0.3)

var kind := "crate"            # crate, heavy, idol, heal
var idol_kind := ""            # weapon, health, arcane, move
var respawns := true           # false: a crate's heal drop (one use)
var team := Data.NEUTRAL
var alive := false
var hp := 40.0
var max_hp := 40.0
var broken_n := 0
var _next_up := 180.0
var _vis: Node3D
var _cs: CollisionShape3D
var _mn = null
var _heals: Array = []         # [hero, hp left to give, seconds left]
static var crates_broken := 0  # all crates this match (every DROP_EVERY-th drops a heal pickup)

func setup(k: String, ik := "", resp := true) -> void:
	kind = k
	idol_kind = ik
	respawns = resp
	max_hp = HP[k]; hp = max_hp
	_next_up = APPEAR_AT[k] if resp else 0.0

func _ready() -> void:
	_mn = get_node_or_null("/root/Main")
	add_to_group("breakable")
	if kind != "heal":
		add_to_group("unit")
	collision_layer = 2 if kind != "heal" else 0   # Creep.UNIT
	collision_mask = 0
	_cs = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	match kind:
		"crate": bs.size = Vector3(0.95, 0.95, 0.95)
		"heavy": bs.size = Vector3(1.5, 1.4, 1.5)
		"idol": bs.size = Vector3(1.0, 2.1, 1.0)
		_: bs.size = Vector3(0.6, 0.6, 0.6)
	_cs.shape = bs
	_cs.position.y = bs.size.y * 0.5
	add_child(_cs)
	_vis = Node3D.new(); _vis.name = "Vis"
	add_child(_vis)
	_build_look()
	_set_up(false)

func _m(c: Color, glow := 0.0, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = glow
	return m

func _box(sz: Vector3, at: Vector3, mt: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm; mi.position = at; mi.material_override = mt
	_vis.add_child(mi)

func _build_look() -> void:
	match kind:
		"crate":
			var wood := _m(Color(0.55, 0.38, 0.22))
			var iron := _m(Color(0.22, 0.22, 0.24), 0.0, 0.5)
			_box(Vector3(0.9, 0.9, 0.9), Vector3(0, 0.45, 0), wood)
			for y in [0.12, 0.78]: _box(Vector3(0.94, 0.07, 0.94), Vector3(0, y, 0), iron)
		"heavy":
			var wood := _m(Color(0.36, 0.26, 0.17))
			var iron := _m(Color(0.3, 0.3, 0.33), 0.0, 0.4)
			_box(Vector3(1.45, 1.35, 1.45), Vector3(0, 0.675, 0), wood)
			for y in [0.15, 0.68, 1.2]: _box(Vector3(1.5, 0.1, 1.5), Vector3(0, y, 0), iron)
			for x in [-0.73, 0.73]: _box(Vector3(0.1, 1.38, 1.5), Vector3(x, 0.69, 0), iron)
		"idol":
			var stone := _m(Color(0.42, 0.4, 0.38))
			_box(Vector3(1.0, 0.6, 1.0), Vector3(0, 0.3, 0), stone)
			var gold := _m(GOLD, 1.6, 0.3)
			gold.metallic = 0.8
			var body := MeshInstance3D.new()
			var cap := CapsuleMesh.new(); cap.radius = 0.24; cap.height = 0.95
			body.mesh = cap; body.position = Vector3(0, 0.6 + 0.48, 0); body.material_override = gold
			_vis.add_child(body)
			var head := MeshInstance3D.new()
			var sm := SphereMesh.new(); sm.radius = 0.17; sm.height = 0.34
			head.mesh = sm; head.position = Vector3(0, 0.6 + 1.05, 0); head.material_override = gold
			_vis.add_child(head)
			var halo := MeshInstance3D.new()
			var tm := TorusMesh.new(); tm.inner_radius = 0.22; tm.outer_radius = 0.27
			halo.mesh = tm; halo.position = Vector3(0, 0.6 + 1.3, 0); halo.material_override = gold
			_vis.add_child(halo)
		_:
			var green := _m(Color(0.35, 1.0, 0.45), 2.4, 0.4)
			_box(Vector3(0.5, 0.16, 0.16), Vector3(0, 0.8, 0), green)
			_box(Vector3(0.16, 0.5, 0.16), Vector3(0, 0.8, 0), green)
			var base := MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = 0.5; cm.bottom_radius = 0.55; cm.height = 0.06
			base.mesh = cm; base.position.y = 0.03; base.material_override = _m(Color(0.2, 0.5, 0.25), 0.8)
			_vis.add_child(base)

func _set_up(up: bool) -> void:
	alive = up
	_vis.visible = up
	_cs.set_deferred("disabled", not up)
	if up:
		hp = max_hp

func _match_time() -> float:
	return float(_mn.match_time) if _mn else 0.0

func _physics_process(delta: float) -> void:
	if _mn == null: return
	if not _heals.is_empty(): _heal_tick(delta)
	var t := _match_time()
	if not alive:
		if respawns and t >= _next_up and not _mn.match_over(): _set_up(true)
		elif not respawns and _heals.is_empty() and broken_n > 0: queue_free()
		if not respawns and broken_n == 0 and not alive: _set_up(true)
		return
	if kind == "heal":
		for h in _mn.group_cached("hero"):
			if not is_instance_valid(h) or h.get("alive") == false: continue
			if h.hp >= h.max_hp - 0.01: continue   # not at full health
			if Vector2(h.global_position.x - global_position.x, h.global_position.z - global_position.z).length() <= HEAL_R:
				_heals.append([h, h.max_hp * HEAL_FRAC, HEAL_TIME])
				broken_n += 1
				_down(t)
				Audio.play_at("heal_pickup", global_position, -19.0)   # round 10 AUDIO 7
				break
		return
	if kind == "crate" or kind == "heavy":
		for h in _mn.group_cached("hero"):
			if not is_instance_valid(h) or h.get("alive") == false: continue
			var sliding: bool = h.get("_sliding") == true
			# round 11 MAIN 3 item 4 (QA 10 S3 3): a dash breaks it too. The 0.18 s dash ends before the hero reaches the
			# crate and the crate's collider stops the hero ~1 m short of its centre, so: a dash in the last DASH_WINDOW s
			# (dash + its carried momentum) and the hero within DASH_REACH m.
			var dashed: bool = float(h.get("_dash_t") if h.get("_dash_t") != null else 0.0) > 0.0 \
					or float(h.get("_since_dash") if h.get("_since_dash") != null else 99.0) < DASH_WINDOW
			var reach: float = 1.1 if sliding else DASH_REACH
			if (sliding or dashed) and Vector2(h.global_position.x - global_position.x, h.global_position.z - global_position.z).length() <= reach:
				_break(h)
				return

const DASH_WINDOW := 0.8
const DASH_REACH := 1.6

func _heal_tick(delta: float) -> void:
	for e in _heals:
		var h = e[0]
		var step: float = minf(e[1], e[1] * delta / maxf(e[2], delta))
		if is_instance_valid(h) and h.get("alive") != false:
			if h.has_method("heal"): h.heal(step)
			else: h.hp = minf(h.max_hp, h.hp + step)
		e[1] -= step; e[2] -= delta
	_heals = _heals.filter(func(e): return e[2] > 0.0 and e[1] > 0.01)

func _down(t: float) -> void:
	_set_up(false)
	_next_up = t + RESPAWN[kind]

func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or kind == "heal" or from_team == team: return
	if from_team != Data.BLUE and from_team != Data.RED: return
	hp -= amount
	Juice.damage_number(global_position + Vector3(0, 1.4, 0), amount, Color(1, 0.85, 0.5), crit)
	if hp <= 0.0:
		_break(_hero_of(from_team, hit_pos))

func _hero_of(from_team: int, p: Vector3):
	var best = null; var bd := 60.0
	for h in _mn.group_cached("hero"):
		if is_instance_valid(h) and h.get("team") == from_team and h.get("alive") != false:
			var d := global_position.distance_to(h.global_position)
			if d < bd: bd = d; best = h
	return best

func _break(h) -> void:
	var t := _match_time()
	broken_n += 1
	_down(t)
	match kind:
		"crate":
			crates_broken += 1
			if h: h.add_shards(Data.rng.randi_range(12, 18))
			Audio.play_at("crate_break", global_position, -15.0)   # round 10 AUDIO 7
			if crates_broken % DROP_EVERY == 0 and _mn.has_method("spawn_entity"):
				var pk := Breakable.new()
				pk.setup("heal", "", false)
				_mn.spawn_entity(pk, "pickup", global_position + Vector3(0.6, 0, 0.6))
				_mn.breakables.append(pk)
		"heavy":
			if h: h.add_shards(PAY_HEAVY)
			Audio.play_at("crate_break", global_position, -16.0, 0.7)   # round 10 AUDIO 7 (heavy crate, pitch stays; -11 measured +4.5 LU over target with the 0.7 pitch)
		"idol":
			Audio.idol_claimed(global_position, h != null and _mn != null and h == _mn.get("player"))   # round 10 AUDIO 7: UI for the claimer, 3D -16 dB for the rest
			if h: Breakable.give_idol(h, idol_kind, _mn)

# the permanent idol buff: counted in the hero's idol_buffs (kind -> count; a field when the hero script has one, else
# meta "idol_buffs"), applied to the live stats now. Survives death (nothing resets it). FOR SIDE A (dev.md): player.gd
# apply_items() adds the same numbers from idol_buffs so a shop rebuild keeps them.
static func give_idol(h, ik: String, mn) -> void:
	var ib: Dictionary = h.get_meta("idol_buffs", {})
	ib[ik] = int(ib.get(ik, 0)) + 1
	h.set_meta("idol_buffs", ib)
	if "idol_buffs" in h: h.set("idol_buffs", ib)
	if h.has_method("_apply_items") and "gun_pct" in h:
		h._apply_items()   # round 11 MAIN 3 (QA 10 S2 1): a bot re-adds every idol in _apply_items (all 4 kinds, kept after purchases)
	else: match ik:
		"weapon":
			if "gun_damage" in h: h.gun_damage *= 1.03
		"health":
			h.max_hp += 30.0; h.hp += 30.0
		"arcane":
			if "arcane" in h: h.arcane += 0.04
		"move":
			if "move_speed" in h: h.move_speed *= 1.015
	if mn and h == mn.get("player") and mn.has_method("_toast"):
		mn._toast("Idol: %s (%d)" % [IDOL_TEXT.get(ik, ik), ib[ik]])
	print("[idol] %s by=%d count=%d t=%.1f" % [ik, NetIds.id_of(h), ib[ik], float(mn.match_time) if mn else 0.0])
