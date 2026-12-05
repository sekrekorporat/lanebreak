extends CharacterBody3D
class_name BotHero
# LANEBREAK — hero bot (ally or enemy). Plays one lane: pushes behind its grunts, fights heroes and
# grunts, sieges objectives when they are open, retreats when low, respawns. Uses the same two kits
# as the player (simplified) and scales up over time the way a player would by buying items.

const WORLD := 1
const UNIT := 2

var team := 1
var lane := 0
var lane_x := 0.0
var hero_id := "vess"
var hp := 700.0
var max_hp := 700.0
var alive := true
var speed := 6.4
var atk_range := 26.0
var atk_dmg := 30.0
var atk_cd := 0.45
var _atk_t := 0.0
var _ability_t := 3.0
var _ult_t := 40.0
var home := Vector3.ZERO
var _respawn_t := 0.0
var _bar: OverheadBar
var model: CharModel
var hero_name := ""
var kills := 0
var deaths := 0
var shards := 0
var level_t := 0.0      # minutes alive in match, drives scaling
var net_id := 0

func setup(t: int, ln: int, hid: String) -> void:
	team = t
	lane = ln
	lane_x = Data.LANES[ln]
	hero_id = hid
	var k := Data.hero(hid)
	hero_name = "%s, %s" % [k.name, k.title]
	max_hp = k.max_health + 60.0
	hp = max_hp
	speed = k.move_speed - 0.4
	if hid == "sable":
		atk_dmg = 40.0; atk_cd = 0.75; atk_range = 34.0
	else:
		atk_dmg = 22.0; atk_cd = 0.32; atk_range = 22.0

func _ready() -> void:
	add_to_group("unit")
	add_to_group("hero")
	add_to_group("bot")
	collision_layer = UNIT
	collision_mask = WORLD
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new(); cap.radius = 0.45; cap.height = 1.85
	cs.shape = cap; cs.position.y = 0.925
	add_child(cs)
	var k := Data.hero(hero_id)
	model = CharModel.new()
	add_child(model)
	# round 3: clothed CC0 body + code-built gun (char_model.gd build_hero); team mark on the shoulders
	model.build_hero(hero_id, Data.team_color(team), Color("#4FB3FF") if team == Data.BLUE else Color("#FF6658"))
	_build_bar()

func _build_bar() -> void:
	_bar = OverheadBar.make(self, 2.3, 96.0, 9.0, Data.team_color(team), 80.0)

func _update_bar() -> void:
	if _bar:
		_bar.set_ratio(hp / max_hp)

func _main():
	return get_node_or_null("/root/Main")

var _gt := 0.0   # game time (round 3: the strafe read the wall clock, so no two demo runs matched)

func _physics_process(delta: float) -> void:
	_gt += delta
	if not alive:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			respawn()
		return
	# scale like a player buying items: +4% damage and +45 hp per minute
	level_t += delta / 60.0
	var scale := 1.0 + 0.04 * level_t
	var want_max: float = (Data.hero(hero_id).max_health + 60.0) + 45.0 * level_t
	if want_max > max_hp:
		hp += want_max - max_hp
		max_hp = want_max
	if hp < max_hp:
		hp = min(max_hp, hp + 5.0*delta)
		_update_bar()
	if _atk_t > 0.0: _atk_t -= delta
	if _ability_t > 0.0: _ability_t -= delta
	if _ult_t > 0.0: _ult_t -= delta
	var tgt = _find_target()
	var low := hp < max_hp * 0.28
	var dest := _push_point()
	var firing := false
	if low:
		dest = home     # retreat
	elif tgt:
		var d := global_position.distance_to(tgt.global_position)
		look_at_flat(tgt.global_position)
		if d <= atk_range:
			firing = true
			if _atk_t <= 0.0:
				_shoot(tgt, scale)
			# kite: keep mid distance, strafe a little
			var keep := 14.0 if hero_id == "sable" else 8.0
			if d < keep:
				dest = global_position + (global_position - tgt.global_position).normalized() * 5.0
			else:
				dest = tgt.global_position
			dest += global_basis.x * sin(_gt * 1.5 + lane) * 3.0
			if _ability_t <= 0.0 and d < 16.0:
				_ability(tgt, scale)
			if _ult_t <= 0.0 and tgt.is_in_group("hero") and d < 12.0:
				_ult(tgt, scale)
	else:
		var obj = _siege_target()
		if obj:
			look_at_flat(obj.global_position)
			firing = true
			if _atk_t <= 0.0:
				_shoot(obj, scale)
	var dir := (dest - global_position)
	dir.y = 0
	if dir.length() > 1.0:
		dir = dir.normalized()
		velocity.x = dir.x*speed; velocity.z = dir.z*speed
		if not firing: look_at_flat(global_position + dir)
	else:
		velocity.x = move_toward(velocity.x,0,30*delta)
		velocity.z = move_toward(velocity.z,0,30*delta)
	if not is_on_floor(): velocity.y -= 24*delta
	else: velocity.y = max(velocity.y, 0)
	move_and_slide()
	if model:
		model.aim_target = _aim_at if _aim_at != Vector3.ZERO else global_position - global_basis.z * 15.0 + Vector3(0, 1.3, 0)
		model.aim_on = true
		model.locomotion(Vector2(velocity.x, velocity.z).length(), is_on_floor(), false, speed + 1.0, firing)

# where to stand in the lane: just behind our front grunts, never deep under a shielded objective
func _push_point() -> Vector3:
	var fwd := -1.0 if team == Data.BLUE else 1.0      # BLUE pushes toward -Z
	var front := home.z
	for c in get_tree().get_nodes_in_group("creep"):
		if is_instance_valid(c) and c.get("team") == team and absf(c.global_position.x - lane_x) < 8.0:
			if (c.global_position.z - front) * fwd > 0.0:
				front = c.global_position.z
	var z := front - fwd * 3.0
	var m = _main()
	if m and m.has_method("front_objective"):
		var obj = m.front_objective(1 - team, lane)
		if obj and is_instance_valid(obj):
			var stand: float = obj.global_position.z - fwd * (6.0 if not obj._protected_from_hero() else 20.0)
			if (z - stand) * fwd > 0.0:
				z = stand
	return Vector3(lane_x, 0, z)

var _aim_at := Vector3.ZERO

func look_at_flat(p: Vector3) -> void:
	var f := p - global_position; f.y = 0
	if f.length() > 0.05:
		rotation.y = atan2(-f.x, -f.z)    # model faces -Z
		# where the gun points (char_model aim): the target's chest, or 15 m straight ahead when just walking
		_aim_at = (p + Vector3(0, 1.2, 0)) if f.length() > 4.0 else (global_position + f.normalized() * 15.0 + Vector3(0, 1.3, 0))

func _find_target():
	var best = null
	var bd := 30.0
	for g in ["hero","creep"]:
		for u in get_tree().get_nodes_in_group(g):
			if not is_instance_valid(u) or u == self: continue
			if u.get("team") == team or u.get("team") == Data.NEUTRAL or u.get("alive") == false: continue
			var d := global_position.distance_to(u.global_position)
			if g == "hero": d -= 6.0    # prefer heroes
			if d < bd: bd = d; best = u
	return best

func _siege_target():
	for t in get_tree().get_nodes_in_group("tower"):
		if not is_instance_valid(t) or t.team == team or not t.alive: continue
		if global_position.distance_to(t.global_position) < atk_range and not t._protected_from_hero():
			return t
	return null

func _shoot(tgt, scale: float) -> void:
	_atk_t = atk_cd
	var muzzle := global_position + Vector3(0,1.4,0)
	if model and model.muzzle_tip: muzzle = model.muzzle_tip.global_position
	var aim = tgt.global_position + Vector3(0, 1.0, 0)
	var miss := 1.2 if hero_id == "vess" else 0.6
	aim += Vector3(Data.rng.randf_range(-miss,miss),Data.rng.randf_range(-0.5,0.5),Data.rng.randf_range(-miss,miss))
	var proj = preload("res://scripts/projectile.gd").new()
	get_tree().current_scene.add_child(proj)
	var col := Color(0.6, 0.95, 1.0) if hero_id == "sable" else Color(1.0, 0.75, 0.4)
	proj.setup(muzzle, (aim-muzzle).normalized(), team, atk_dmg * scale, 60.0 if hero_id == "sable" else 46.0, col, false)
	# round 4 (spec SIDE A 1c): the player's streak in this hero's colour (visual only)
	if hero_id == "sable": preload("res://scripts/tracer.gd").shoot(self, muzzle, aim, Color("#BFF3FF"), Color("#3FA9FF"))
	else: preload("res://scripts/tracer.gd").shoot(self, muzzle, aim, Color("#FFB04A"), Color("#FF5A1E"))
	Audio.play_at("shoot_heavy" if hero_id == "sable" else "shoot", global_position, -12.0, 1.1)

func _ability(tgt, scale: float) -> void:
	_ability_t = 7.0
	if model: model.one_shot("Spell_Simple_Shoot", 0.35)
	if hero_id == "sable":
		# chain spark: instant hit + one bounce
		Audio.play_at("zap", global_position, -10.0, 1.2)
		tgt.take_damage(80.0 * scale, team, false, tgt.global_position)
		for u in get_tree().get_nodes_in_group("unit"):
			if u != tgt and is_instance_valid(u) and u.get("team") != team and u.get("team") != Data.NEUTRAL and not u.is_in_group("tower") and u.global_position.distance_to(tgt.global_position) < 7.0:
				u.take_damage(60.0 * scale, team, false, u.global_position)
				break
		return
	var muzzle := global_position + Vector3(0,1.2,0)
	var proj = preload("res://scripts/projectile.gd").new()
	get_tree().current_scene.add_child(proj)
	proj.setup(muzzle, (tgt.global_position - muzzle).normalized(), team, 60.0 * scale, 28.0, Color(1.0,0.5,0.2), true)
	proj.on_impact = func(pos):
		var patch = preload("res://scripts/fire_patch.gd").new()
		get_tree().current_scene.add_child(patch)
		patch.setup(pos, 3.0, 60.0 * scale, 1.5, team)
	Audio.play_at("ability", global_position, -10.0, 0.8)

func _ult(tgt, scale: float) -> void:
	_ult_t = 75.0
	Audio.play_at("ult", global_position, -6.0)
	var patch = preload("res://scripts/fire_patch.gd").new()
	get_tree().current_scene.add_child(patch)
	patch.setup(tgt.global_position if hero_id == "sable" else global_position, 6.0, 120.0 * scale, 2.0, team)

func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or from_team == team:
		return
	hp -= amount
	Juice.damage_number(global_position + Vector3(0,2.2,0), amount, Color(1,0.6,0.6), crit)
	_update_bar()
	if hp <= 0.0:
		_die(from_team)

func _die(from_team: int) -> void:
	alive = false
	visible = false
	deaths += 1
	_respawn_t = 8.0 + 2.0 * level_t
	Audio.play_at("death", global_position, -6.0, 0.9)
	var m = _main()
	if m and m.has_method("on_hero_killed"):
		m.on_hero_killed(self, from_team)

func respawn() -> void:
	alive = true
	visible = true
	hp = max_hp
	global_position = home
	velocity = Vector3.ZERO
	_update_bar()

func respawn_left() -> float:
	return max(0.0, _respawn_t)
