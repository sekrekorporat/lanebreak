extends CharacterBody3D
class_name BotHero
# LANEBREAK — enemy hero bot. Walks the lane, fights, retreats when low, respawns.

const WORLD := 1
const UNIT := 2

var team := 1
var hp := 700.0
var max_hp := 700.0
var alive := true
var speed := 6.4
var atk_range := 26.0
var atk_dmg := 30.0
var atk_cd := 0.45
var _atk_t := 0.0
var _ability_t := 0.0
var home := Vector3.ZERO
var push_target := Vector3.ZERO
var _respawn_t := 0.0
var _bar_fill: MeshInstance3D
var _mesh: MeshInstance3D
var hero_name := "Grix, the Hollow Reaver"

func _ready() -> void:
	add_to_group("unit")
	add_to_group("hero")
	add_to_group("bot")
	collision_layer = UNIT
	collision_mask = WORLD
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new(); cap.radius = 0.55; cap.height = 1.9
	cs.shape = cap; cs.position.y = 0.95
	add_child(cs)
	_mesh = MeshInstance3D.new()
	var cm := CapsuleMesh.new(); cm.radius = 0.55; cm.height = 1.9
	_mesh.mesh = cm; _mesh.position.y = 0.95
	var m := StandardMaterial3D.new()
	var c := Data.team_color(team)
	m.albedo_color = c
	m.metallic = 0.3; m.roughness = 0.45
	m.emission_enabled = true; m.emission = c * 0.4
	_mesh.material_override = m
	add_child(_mesh)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new(); sph.radius = 0.34; sph.height = 0.68
	head.mesh = sph; head.position.y = 1.9
	head.material_override = m
	add_child(head)
	_build_bar()

func _build_bar() -> void:
	var bg := MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = Vector2(1.6,0.2)
	bg.mesh = q; bg.position = Vector3(0,2.5,0)
	var bgm := StandardMaterial3D.new()
	bgm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bgm.albedo_color = Color(0,0,0,0.75)
	bgm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bgm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bgm.no_depth_test = true
	bg.material_override = bgm
	add_child(bg)
	_bar_fill = MeshInstance3D.new()
	var q2 := QuadMesh.new(); q2.size = Vector2(1.54,0.15)
	_bar_fill.mesh = q2; _bar_fill.position = Vector3(0,2.5,0.02)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Data.team_color(team)
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.no_depth_test = true
	_bar_fill.material_override = fm
	add_child(_bar_fill)

func _physics_process(delta: float) -> void:
	if not alive:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			respawn()
		return
	if hp < max_hp:
		hp = min(max_hp, hp + 6.0*delta)
	if _atk_t > 0.0: _atk_t -= delta
	if _ability_t > 0.0: _ability_t -= delta
	var tgt = _find_target()
	var low := hp < max_hp * 0.28
	var dest := push_target
	if low:
		dest = home     # retreat
	elif tgt:
		var d := global_position.distance_to(tgt.global_position)
		look_at_flat(tgt.global_position)
		if d <= atk_range:
			if _atk_t <= 0.0:
				_shoot(tgt)
			# strafe/kite: keep mid distance
			if d < 10.0:
				dest = global_position + (global_position - tgt.global_position).normalized() * 6.0
			else:
				dest = tgt.global_position
			if _ability_t <= 0.0 and d < 14.0:
				_ability(tgt)
	var dir := (dest - global_position)
	dir.y = 0
	if dir.length() > 1.0:
		dir = dir.normalized()
		dir.x += clampf(-global_position.x*0.05,-0.4,0.4)
		dir = dir.normalized()
		velocity.x = dir.x*speed; velocity.z = dir.z*speed
	else:
		velocity.x = move_toward(velocity.x,0,30*delta)
		velocity.z = move_toward(velocity.z,0,30*delta)
	if not is_on_floor(): velocity.y -= 24*delta
	else: velocity.y = max(velocity.y, 0)
	move_and_slide()

func look_at_flat(p: Vector3) -> void:
	var f := p - global_position; f.y = 0
	if f.length() > 0.05:
		rotation.y = atan2(f.x, f.z)

func _find_target():
	var best = null
	var bd := 30.0
	for g in ["hero","creep"]:
		for u in get_tree().get_nodes_in_group(g):
			if not is_instance_valid(u) or u == self: continue
			if u.get("team") == team or not u.get("alive"): continue
			var d := global_position.distance_to(u.global_position)
			if d < bd: bd = d; best = u
	return best

func _shoot(tgt) -> void:
	_atk_t = atk_cd
	var muzzle := global_position + Vector3(0,1.4,0)
	var aim = tgt.global_position + Vector3(0, 0.9, 0)
	aim += Vector3(randf_range(-1.5,1.5),randf_range(-0.6,0.6),randf_range(-1.5,1.5))
	var proj = preload("res://scripts/projectile.gd").new()
	get_tree().current_scene.add_child(proj)
	proj.setup(muzzle, (aim-muzzle).normalized(), team, atk_dmg, 46.0, Data.team_color(team).lightened(0.2), false)
	Audio.play("shoot", -16.0, 1.1)

func _ability(tgt) -> void:
	_ability_t = 7.0
	var muzzle := global_position + Vector3(0,1.2,0)
	var proj = preload("res://scripts/projectile.gd").new()
	get_tree().current_scene.add_child(proj)
	proj.setup(muzzle, (tgt.global_position - muzzle).normalized(), team, 70.0, 28.0, Color(0.8,0.3,0.9), true)
	proj.on_impact = func(pos):
		var patch = preload("res://scripts/fire_patch.gd").new()
		get_tree().current_scene.add_child(patch)
		patch.setup(pos, 3.0, 70.0, 1.5, team)
	Audio.play("ability", -10.0, 0.8)

func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or from_team == team:
		return
	hp -= amount
	Juice.damage_number(global_position + Vector3(0,2.2,0), amount, Color(1,0.6,0.6), crit)
	if _bar_fill:
		var r := clampf(hp/max_hp,0,1)
		_bar_fill.mesh.size = Vector2(1.54*r,0.15)
		_bar_fill.position.x = -0.77*(1.0-r)
	if hp <= 0.0:
		_die(from_team)

func _die(from_team: int) -> void:
	alive = false
	visible = false
	_respawn_t = 8.0
	Audio.play("death", -6.0, 0.9)
	var main = get_node_or_null("/root/Main")
	if main and main.has_method("on_bot_killed"):
		main.on_bot_killed(from_team, global_position)

func respawn() -> void:
	alive = true
	visible = true
	hp = max_hp
	global_position = home
	velocity = Vector3.ZERO
