extends StaticBody3D
class_name Tower
# LANEBREAK — objectives: Bulwark / Colossus per lane, Keystone at each base.
# Bulwark/Colossus are shielded from heroes until allied grunts push in (or below 50% HP).
# The Keystone is invulnerable until one of its team's Colossi falls; destroying it wins.

const WORLD := 1
const UNIT := 2

var team := 0
var kind := "Bulwark"   # "Colossus" / "Keystone"
var lane := 0
var hp := 2200.0
var max_hp := 1500.0
var alive := true
var atk_range := 18.0
var atk_dmg := 55.0
var atk_cd := 1.1
var _atk_t := 0.0
var guard_radius := 15.0
var _shield_mesh: MeshInstance3D
var _eye: MeshInstance3D
var _bar_fill: MeshInstance3D
var exposed := false

func setup(t: int, k: String, ln := 0) -> void:
	team = t
	kind = k
	lane = ln
	if k == "Keystone":
		max_hp = 6000.0; atk_dmg = 95.0; atk_range = 22.0; atk_cd = 0.9
	elif k == "Colossus":
		max_hp = 3400.0; atk_dmg = 70.0; atk_range = 20.0
	else:
		max_hp = 1500.0; atk_dmg = 48.0; atk_range = 18.0
	hp = max_hp

func _ready() -> void:
	add_to_group("unit")
	add_to_group("tower")
	collision_layer = UNIT
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var h := _height()
	var w := 5.0 if kind == "Keystone" else 2.6
	box.size = Vector3(w, h, w)
	cs.shape = box
	cs.position.y = h/2.0
	add_child(cs)
	_build_visual(h)

func _height() -> float:
	return 10.0 if kind == "Keystone" else (7.0 if kind == "Colossus" else 5.0)

func locked() -> bool:
	if kind != "Keystone": return false
	var main = get_node_or_null("/root/Main")
	return main != null and main.has_method("keystone_locked") and main.keystone_locked(team)

func _build_visual(h: float) -> void:
	var base := MeshInstance3D.new()
	var w := 5.0 if kind == "Keystone" else 2.6
	var bm: Mesh
	if kind == "Keystone":
		var cm := CylinderMesh.new(); cm.top_radius = 1.6; cm.bottom_radius = 3.0; cm.height = h; cm.radial_segments = 8
		bm = cm
	else:
		var b2 := BoxMesh.new(); b2.size = Vector3(w, h, w); bm = b2
	base.mesh = bm
	base.position.y = h/2.0
	var m := StandardMaterial3D.new()
	var c := Data.team_color(team)
	m.albedo_color = Color(0.55,0.55,0.6)
	m.metallic = 0.3; m.roughness = 0.6
	var tex = load("res://assets/textures/medieval_blocks_02/albedo.jpg") if ResourceLoader.exists("res://assets/textures/medieval_blocks_02/albedo.jpg") else null
	if tex:
		m.albedo_texture = tex
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	m.emission_enabled = true
	m.emission = c * 0.25
	base.material_override = m
	add_child(base)
	# the "eye" weak-point at top
	_eye = MeshInstance3D.new()
	var er := 1.6 if kind == "Keystone" else 0.9
	var sph := SphereMesh.new(); sph.radius = er; sph.height = er * 2.0
	_eye.mesh = sph
	_eye.position.y = h + 0.6
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = c
	em.emission_enabled = true
	em.emission = c
	em.emission_energy_multiplier = 2.0
	_eye.material_override = em
	add_child(_eye)
	# shield dome
	_shield_mesh = MeshInstance3D.new()
	var dr := 6.0 if kind == "Keystone" else 2.8
	var dome := SphereMesh.new(); dome.radius = dr; dome.height = dr * 2.0
	_shield_mesh.mesh = dome
	_shield_mesh.position.y = h/2.0
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(c.r, c.g, c.b, 0.07 if team == 0 else 0.14)
	sm.cull_mode = BaseMaterial3D.CULL_FRONT if team == 0 else BaseMaterial3D.CULL_BACK
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.emission_enabled = true
	sm.emission = c
	_shield_mesh.material_override = sm
	add_child(_shield_mesh)
	# hp bar
	var bg := MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = Vector2(3.0,0.3)
	bg.mesh = q; bg.position = Vector3(0, h+2.0, 0)
	var bgm := StandardMaterial3D.new()
	bgm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bgm.albedo_color = Color(0,0,0,0.7)
	bgm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bgm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bgm.no_depth_test = true
	bg.material_override = bgm
	add_child(bg)
	_bar_fill = MeshInstance3D.new()
	var q2 := QuadMesh.new(); q2.size = Vector2(2.9,0.24)
	_bar_fill.mesh = q2; _bar_fill.position = Vector3(0, h+2.0, 0.02)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = c
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.no_depth_test = true
	_bar_fill.material_override = fm
	add_child(_bar_fill)

func _protected_from_hero() -> bool:
	if kind == "Keystone":
		return locked()
	# exposed (weak-point open) once below 50% HP
	if hp < max_hp * 0.5:
		return false
	# otherwise the hero needs allied creeps nearby to damage it
	for u in get_tree().get_nodes_in_group("creep"):
		if is_instance_valid(u) and u.get("team") != team and u.get("alive"):
			if global_position.distance_to(u.global_position) < guard_radius:
				return false
	return true

func _physics_process(delta: float) -> void:
	if not alive:
		return
	exposed = hp < max_hp * 0.5
	if _shield_mesh:
		_shield_mesh.visible = team != Data.BLUE and _protected_from_hero()   # only enemy shields matter to the player; ally domes blocked the camera
	if _eye:
		var pulse := 0.6 + 0.4*sin(Time.get_ticks_msec()*0.005)
		_eye.scale = Vector3.ONE * (1.0 + (0.3 if exposed else 0.0) * pulse)
	if _atk_t > 0.0:
		_atk_t -= delta
	if _atk_t <= 0.0:
		var tgt = _find_target()
		if tgt:
			_atk_t = atk_cd
			var proj = preload("res://scripts/projectile.gd").new()
			get_tree().current_scene.add_child(proj)
			var muzzle := global_position + Vector3(0, _height() * 0.7, 0)
			proj.setup(muzzle, (tgt.global_position + Vector3(0,0.8,0) - muzzle).normalized(), team, atk_dmg, 30.0, Data.team_color(team), false)
			Audio.play("shoot", -14.0, 0.7)

func _find_target():
	var best = null
	var bd := atk_range
	# prioritise creeps, then hero
	for u in get_tree().get_nodes_in_group("creep"):
		if not is_instance_valid(u) or u.get("team") == team or u.get("team") == Data.NEUTRAL or not u.get("alive"): continue
		var d := global_position.distance_to(u.global_position)
		if d < bd: bd = d; best = u
	if best == null:
		for u in get_tree().get_nodes_in_group("hero"):
			if not is_instance_valid(u) or u.get("team") == team or not u.get("alive"): continue
			var d := global_position.distance_to(u.global_position)
			if d < bd: bd = d; best = u
	return best

func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or from_team == team:
		return
	# heroes are blocked while protected; creeps always damage
	var from_creep := false
	for u in get_tree().get_nodes_in_group("creep"):
		if is_instance_valid(u) and u.get("team") == from_team and hit_pos.distance_to(u.global_position) < 3.0:
			from_creep = true; break
	if locked():
		Juice.damage_number(global_position + Vector3(0,6,0), 0, Color(0.6,0.8,1.0))
		return
	if _protected_from_hero() and not from_creep:
		Juice.damage_number(global_position + Vector3(0,4,0), 0, Color(0.6,0.8,1.0))
		return
	hp -= amount
	if _bar_fill:
		var r := clampf(hp/max_hp,0,1)
		_bar_fill.mesh.size = Vector2(2.9*r, 0.24)
		_bar_fill.position.x = -1.45*(1.0-r)
	Juice.damage_number(global_position + Vector3(0,4,0), amount, Color(1,0.9,0.5), crit)
	if hp <= 0.0:
		_die(from_team)

func _die(from_team: int) -> void:
	alive = false
	Audio.play("tower", -2.0)
	Juice.shake(0.5)
	Juice.flash(Color(1,0.8,0.4), 0.3)
	var main = get_node_or_null("/root/Main")
	if main and main.has_method("on_tower_down"):
		main.on_tower_down(self, from_team)
	queue_free()
