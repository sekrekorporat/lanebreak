extends CharacterBody3D
class_name Creep
# LANEBREAK — lane grunt (marches its lane, fights the nearest enemy, drops a Shard Orb)
# and jungle creature (team NEUTRAL: stays at its camp, only fights whoever hits it, leashes home).

const WORLD := 1
const UNIT := 2
const PUSH_R := 1.2       # round 4: push-apart radius from heroes (m)
const PUSH_SPEED := 6.0   # m/s at contact, falling to 0 at PUSH_R

var team := 0
var ranged := false
var hp := 90.0
var max_hp := 90.0
var alive := true
var speed := 4.6
var atk_range := 2.3
var atk_dmg := 18.0
var atk_cd := 1.0
var _atk_t := 0.0
var lane_dir := Vector3.FORWARD
var lane_x := 0.0
var lane := -1                # round 10 MAIN 1 item 3: lane index; grunts walk Data.lane_x(lane, z) (the bowed lanes)
var neutral := false
var home := Vector3.ZERO
var aggro = null
# round 9 MAIN 3 item 1: den creatures (den.gd): asleep until woken by the den, leash home and heal to full
var den = null
var asleep := false
var leashing := false
var role := 0                 # 0 den creature, 1 brute, 2 elder
var body_scale := 1.0
var pay_mult := 1.0
var last_hitter_id := 0
var _rim_color := Color(0, 0, 0, 0)
const ROLE_HP := [1.0, 2.5, 6.0]
const ROLE_DMG := [1.0, 1.6, 2.2]
const ROLE_PAY := [1.0, 2.5, 6.0]
const ROLE_SCALE := [1.0, 1.35, 1.8]
func make_den_role(r: int, rim: Color) -> void:
	role = r
	max_hp *= ROLE_HP[r]; hp = max_hp
	atk_dmg *= ROLE_DMG[r]
	pay_mult = ROLE_PAY[r]
	body_scale = ROLE_SCALE[r]
	atk_range += 0.4 * (body_scale - 1.0)
	asleep = true
	if r == 2: _rim_color = rim
var _model: CharModel
var _bar: OverheadBar
var _mesh: MeshInstance3D

func setup(t: int, is_ranged: bool, dir: Vector3, lx := 0.0) -> void:
	team = t
	ranged = is_ranged
	lane_dir = dir.normalized()
	lane_x = lx
	neutral = t == Data.NEUTRAL
	if neutral:
		max_hp = 340.0; hp = 340.0; atk_range = 2.6; atk_dmg = 34.0; atk_cd = 1.2; speed = 5.0
	elif ranged:
		max_hp = 70.0; hp = 70.0; atk_range = 9.0; atk_dmg = 14.0; atk_cd = 1.5; speed = 4.4
	else:
		max_hp = 100.0; hp = 100.0; atk_range = 2.3; atk_dmg = 20.0; atk_cd = 1.0; speed = 4.8

# round 9 MAIN 1: per-tick lists from main, a 10 Hz target look (slot = spawn order % 6), neighbourhood search
static var _next_slot := 0
var _slot := 0
var _tgt = null
var _never_looked := true
var _mn = null
const LOOK_EVERY := 6
func _grp(n: String) -> Array:
	if _mn != null and is_instance_valid(_mn): return _mn.group_cached(n)
	return get_tree().get_nodes_in_group(n)

func _ready() -> void:
	add_to_group("unit")
	add_to_group("creep")
	_slot = _next_slot % LOOK_EVERY; _next_slot += 1
	var m0 = get_node_or_null("/root/Main")
	if m0 != null and m0.has_method("group_cached"): _mn = m0
	collision_layer = UNIT
	collision_mask = WORLD
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var hk := (1.0 if neutral else 1.15) * body_scale
	cap.radius = 0.4; cap.height = 1.3 * hk
	cs.shape = cap; cs.position.y = 0.65 * hk
	add_child(cs)
	_model = CharModel.new()
	add_child(_model)
	# round 4 (spec SIDE A 1b): dark cloth + iron helmet/plates + ONE team-coloured visor light, 0.85x a hero;
	# jungle creatures hunched moss-green with two yellow eyes (scripts/char_model.gd build_grunt / build_jungle).
	# Real game: small dark lane units, one glowing team-colour light each (IGN_FhJDzbVRSgE @ 3:00).
	var sc := (1.05 if neutral else 0.85 * 1.15) * body_scale   # round 8 MAIN 3 item 3: grunts +15 % (hit capsule scaled with it)
	if neutral:
		_model.build_jungle(sc)
	else:
		_model.build_grunt(team, sc, ranged)
	if neutral:
		home = global_position
	if _rim_color.a > 0.0:
		# round 9: the elder's emissive tier-colour rim (a glowing ring at its feet and one around its shoulders)
		var rm := StandardMaterial3D.new()
		rm.albedo_color = _rim_color; rm.emission_enabled = true; rm.emission = _rim_color; rm.emission_energy_multiplier = 3.0
		for rr in [[0.95, 0.08], [0.55, 1.55]]:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new(); tm.inner_radius = rr[0] * body_scale * 0.8; tm.outer_radius = rr[0] * body_scale * 0.8 + 0.09
			ring.mesh = tm; ring.position.y = rr[1] * body_scale; ring.material_override = rm; ring.name = "Rim"
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ring)
	_build_bar()

func _build_bar() -> void:
	_bar = OverheadBar.make(self, (1.75 if neutral else 2.0) * body_scale, 56.0 * (1.0 + 0.3 * role), 6.0, Data.team_color(team), 55.0)

func _physics_process(delta: float) -> void:
	if Prof.on:
		var t0 := Time.get_ticks_usec(); _tick(delta); Prof.add("creep", t0)
	else:
		_tick(delta)

func _tick(delta: float) -> void:
	if not alive:
		return
	if asleep:   # round 9 MAIN 3: a sleeping den creature does nothing until its den wakes it
		return
	if _atk_t > 0.0:
		_atk_t -= delta
	# round 9 MAIN 1 item 2: den creatures only fight their aggro (their search result was thrown away); grunts look
	# at 10 Hz and keep their target between looks while it stays valid
	var tgt = null
	if not neutral:
		if _never_looked or (Engine.get_physics_frames() + _slot) % LOOK_EVERY == 0:
			_tgt = _find_target(); _never_looked = false
		elif not _keep_ok(_tgt):
			_tgt = null
		tgt = _tgt
	var moving := not neutral
	if neutral:
		if den != null:
			# den creature: chase while the target stays within the den's leash radius
			if aggro and (not is_instance_valid(aggro) or aggro.get("alive") == false or Vector2(aggro.global_position.x - den.global_position.x, aggro.global_position.z - den.global_position.z).length() > Den.LEASH_R):
				aggro = null
		elif aggro and (not is_instance_valid(aggro) or aggro.get("alive") == false or global_position.distance_to(home) > 14.0):
			aggro = null
		tgt = aggro
		if tgt == null and global_position.distance_to(home) > 1.0:
			moving = true
		elif tgt:
			moving = true
	if neutral and den != null and tgt == null and global_position.distance_to(home) <= 1.0:
		# round 9: back home after a leash: full health, asleep again (unless the den is awake)
		hp = max_hp
		if _bar: _bar.set_ratio(1.0)
		leashing = false
		if not den.awake: asleep = true
	if tgt and global_position.distance_to(tgt.global_position) <= atk_range + 0.4:
		moving = false
		look_at_flat(tgt.global_position)
		if _atk_t <= 0.0:
			_attack(tgt)
	if moving:
		var dir := lane_dir
		# steer back toward the lane centre
		var lx := lane_x
		var in_enemy_base: bool = (team == Data.BLUE and global_position.z < -(Data.GATE_Z + 1.5)) or (team == Data.RED and global_position.z > Data.GATE_Z + 1.5)
		if lane >= 0 and not in_enemy_base:
			# round 10 MAIN 1 item 3: follow the bowed lane: face the lane tangent (toward the enemy base), steer to
			# lane_x at a point 1.5 m ahead; speed stays `speed` along the path (dir is normalised)
			var fwd: float = signf(lane_dir.z)
			dir = Data.lane_tangent(lane, global_position.z) * fwd
			lx = Data.lane_x(lane, global_position.z + fwd * 1.5)
			# round 10: back to the centre line faster after a chase (long demos: lane-walking grunts up to 15 m off)
			dir.x += clampf((lx - global_position.x) * 0.15, -1.2, 1.2)
		else:
			# round 8: past the enemy gate line, converge on the nearest standing enemy Wardstone, then the Keystone
			if in_enemy_base:
				lx = _base_target_x()
			dir.x += clampf((lx - global_position.x) * 0.08, -0.7, 0.7)
		dir = dir.normalized()
		if neutral and tgt == null:
			dir = (home - global_position); dir.y = 0; dir = dir.normalized()
			if global_position.distance_to(home) < 1.0: hp = min(max_hp, hp + 60 * delta)
		if tgt:
			dir = (tgt.global_position - global_position).normalized()
			dir.y = 0
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, 30*delta)
		velocity.z = move_toward(velocity.z, 0, 30*delta)
	# round 4 (spec SIDE A 1b): never stand inside a hero (V7 t=55 had an ally grunt inside the player):
	# a soft push-apart inside 1.2 m of the player (grunts do not collide with units). Player only: pushing grunts
	# away from bot heroes too moved the enemy wave from t=6 s and changed the demo's kills/shards
	if not neutral:
		var sc := get_tree().current_scene
		var pl = sc.get("player") if sc else null
		for h in ([pl] if is_instance_valid(pl) else []):
			if h.get("alive") == false: continue
			var away: Vector3 = global_position - h.global_position
			away.y = 0.0
			var l := away.length()
			if l < PUSH_R:
				var dirp := away / l if l > 0.01 else Vector3(1, 0, 0)
				var k := (PUSH_R - l) / PUSH_R
				velocity.x += dirp.x * PUSH_SPEED * k
				velocity.z += dirp.z * PUSH_SPEED * k
	if not is_on_floor():
		velocity.y -= 24 * delta
	else:
		velocity.y = 0
	move_and_slide()
	if _model:
		var hs := Vector2(velocity.x, velocity.z).length()
		if hs > 0.3: look_at_flat(global_position + Vector3(velocity.x, 0, velocity.z))
		_model.locomotion(hs, true, false, 99.0, not moving)

# round 5 Interface 3: faded by the player camera when standing between it and the hero (char_model.gd)
func set_fade(a: float) -> void:
	if _model: _model.set_fade(a)

func fade_alpha() -> float:
	return _model.fade_alpha() if _model else 1.0

func look_at_flat(p: Vector3) -> void:
	var f := p - global_position
	f.y = 0
	if f.length() > 0.05:
		rotation.y = atan2(-f.x, -f.z)

# x to walk toward inside the enemy base: the nearest standing, unlocked enemy Wardstone, else the Keystone (x = 0)
func _base_target_x() -> float:
	var best := 0.0
	var bd := 1e9
	for tw in _grp("tower"):
		if not is_instance_valid(tw) or tw.get("team") == team or tw.get("alive") == false: continue
		if tw.get("kind") != "Wardstone" or tw.locked(): continue
		var d := absf(tw.global_position.x - global_position.x)
		if d < bd: bd = d; best = tw.global_position.x
	return best

func _keep_ok(u) -> bool:
	if u == null or not is_instance_valid(u) or u.get("alive") == false: return false
	if u is Tower and u.locked(): return false
	return global_position.distance_to(u.global_position) < 12.5

func _find_target():
	var best = null
	var bd := 12.0
	var sc := get_tree().current_scene
	var zone_ok: bool = sc != null and sc.has_method("in_spawn_zone")
	# round 9 MAIN 1: only the units of the surrounding 12 m grid cells (towers are searched below, with the lock rule)
	var near: Array = _mn.lane_units(team, 0, global_position) if _mn != null and is_instance_valid(_mn) else _grp("unit")
	for u in near:
		if not is_instance_valid(u) or u == self: continue
		if u is Tower: continue
		if u.get("team") == team or u.get("team") == Data.NEUTRAL: continue
		if u.get("alive") == false: continue
		# round 7 MAIN 1a item 1: grunts never pick a hero standing inside its own spawn zone
		if zone_ok and u.is_in_group("hero") and sc.in_spawn_zone(u.team, u.global_position): continue
		var d := global_position.distance_to(u.global_position)
		if d < bd:
			bd = d; best = u
	# towers also targetable (round 8: never a locked one: grunts walked into a locked Gatewarden and stood there)
	for tw in _grp("tower"):
		if not is_instance_valid(tw) or tw.get("team") == team or tw.get("alive") == false: continue
		if tw.has_method("locked") and tw.locked(): continue
		var d := global_position.distance_to(tw.global_position)
		if d < bd:
			bd = d; best = tw
	return best

func _attack(tgt) -> void:
	_atk_t = atk_cd
	# round 6 MAIN 1a: a grunt's hit on an objective goes through Tower.grunt_damage (armour ramp, Keystone damage split);
	# a ranged grunt's shot at an objective lands when it fires, its projectile is then only the visual
	var at_tower: bool = tgt is Tower
	if ranged:
		var proj = preload("res://scripts/projectile.gd").new()
		get_tree().current_scene.add_child(proj)
		var muzzle := global_position + Vector3(0,1.0,0)
		if at_tower: tgt.grunt_damage(atk_dmg, team, tgt.global_position, global_position)
		proj.setup(muzzle, (tgt.global_position + Vector3(0,0.8,0) - muzzle).normalized(), team, 0.0 if at_tower else atk_dmg, 24.0, Data.team_color(team).lightened(0.2), false)
		# round 4 (spec SIDE A 1c): a 3 m streak at 60 % width in the team colour (visual only)
		preload("res://scripts/tracer.gd").shoot(self, muzzle, tgt.global_position + Vector3(0,0.8,0), Data.team_color(team).lightened(0.4), Data.team_color(team), 3.0, 0.6)
		Audio.play_at("creep_shot", global_position, -16.0)
	else:
		if at_tower:
			tgt.grunt_damage(atk_dmg, team, tgt.global_position, global_position)
		elif tgt.has_method("take_damage"):
			tgt.take_damage(atk_dmg, team, false, tgt.global_position)
		Audio.play_at("hit", global_position, -16.0, 0.8)
		if _model: _model.one_shot("Punch_Jab" if not neutral else "Zombie_Scratch", 0.5)

func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or from_team == team:
		return
	hp -= amount
	if den != null:
		var who = _attacker_of(from_team, hit_pos)
		last_hitter_id = NetIds.id_of(who) if who else 0
		asleep = false
		if aggro == null: aggro = who
		if is_instance_valid(den): den.on_creature_hit(who)
	elif neutral and aggro == null:
		aggro = _attacker_of(from_team, hit_pos)
	Juice.damage_number(global_position + Vector3(0,1.9,0), amount, Color(1,0.85,0.5), crit)
	if _bar:
		_bar.set_ratio(hp / max_hp)
	if hp <= 0.0:
		_die(from_team, crit)

func _die(from_team: int, last_hit: bool) -> void:
	alive = false
	Audio.play_at("hit", global_position, -10.0, 0.6)
	# enemy creeps dying for the player's team drop a collectable Shard Orb
	if team == Data.RED or neutral:
		var orb = preload("res://scripts/shard_orb.gd").new()
		if neutral:
			orb.amount_hit = int(Data.SHARD_JUNGLE * pay_mult)
			orb.amount_passive = int(Data.SHARD_JUNGLE * 0.5 * pay_mult)
		var mn0 = get_node_or_null("/root/Main")
		if mn0 and mn0.has_method("spawn_entity"): mn0.spawn_entity(orb, "orb", global_position + Vector3(0, 1.0, 0))   # round 11 net ids
		else:
			get_tree().current_scene.add_child(orb)
			orb.global_position = global_position + Vector3(0, 1.0, 0)
	if den != null and is_instance_valid(den): den.on_creature_died(self, last_hitter_id)
	var main = get_node_or_null("/root/Main")
	if main and main.has_method("on_creep_died"):
		main.on_creep_died(self, from_team)
	queue_free()

func _attacker_of(from_team: int, _p: Vector3):
	var best = null
	var bd := 60.0
	for h in _grp("hero"):
		if is_instance_valid(h) and h.get("team") == from_team and h.get("alive") != false:
			var d := global_position.distance_to(h.global_position)
			if d < bd: bd = d; best = h
	return best
