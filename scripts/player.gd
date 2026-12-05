extends CharacterBody3D
class_name Hero
# LANEBREAK — third-person hero controller: movement, over-shoulder camera, hitscan gun, 4 abilities.

const WORLD := 1
const UNIT := 2

var team := 0
var hp := 620.0
var max_hp := 620.0
var shield := 0.0
var regen := 5.0
var alive := true

# tuning (recomputed by apply_items)
var base_speed := 7.2
var sprint_mult := 1.34
var move_speed := 7.2
var gun_damage := 26.0
var gun_fire_rate := 7.5
var gun_mag := 24
var gun_reload := 1.6
var gun_range := 60.0
var gun_spread := 0.012
var spirit := 1.0        # ability power multiplier
var lifesteal := 0.0
var cdr := 0.0

var souls := 0
var ammo := 24
var _fire_cd := 0.0
var _reloading := false
var _reload_t := 0.0
var _speed_buff_t := 0.0
var _speed_buff := 1.0

# abilities cooldown timers
var ab_cd := [0.0, 0.0, 0.0, 0.0]
var ab_max := [6.0, 9.0, 14.0, 70.0]

# camera
var yaw := 0.0
var pitch := -0.18
var cam_dist := 4.2
var fov_base := 74.0

# nodes
var cam_yaw: Node3D
var cam_pitch: Node3D
var cam: Camera3D
var muzzle: Marker3D
var body_mesh: MeshInstance3D
var gun_mesh: MeshInstance3D
var muzzle_light: OmniLight3D

# demo autopilot
var bot_mode := false
var want_move := Vector3.ZERO   # world-space desired horizontal dir
var want_fire := false
var items_owned: Array = []

signal died
signal souls_changed(v)
signal stats_changed

func _ready() -> void:
	add_to_group("unit")
	add_to_group("hero")
	collision_layer = UNIT
	collision_mask = WORLD
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.55
	cap.height = 1.9
	shape.shape = cap
	shape.position.y = 0.95
	add_child(shape)
	_build_visual()
	_build_camera()
	_apply_hero()

func _apply_hero() -> void:
	var h = Data.HERO
	max_hp = h.max_health
	hp = max_hp
	regen = h.health_regen
	base_speed = h.move_speed
	sprint_mult = h.sprint_mult
	gun_damage = h.gun_damage
	gun_fire_rate = h.gun_fire_rate
	gun_mag = h.gun_mag
	gun_reload = h.gun_reload
	gun_range = h.gun_range
	gun_spread = h.gun_spread
	for i in 4:
		ab_max[i] = Data.ABILITIES[i].cd
	ammo = gun_mag
	apply_items()

func _build_visual() -> void:
	body_mesh = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.55
	cm.height = 1.9
	body_mesh.mesh = cm
	body_mesh.position.y = 0.95
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Data.team_color(team)
	mat.roughness = 0.5
	mat.metallic = 0.25
	mat.emission_enabled = true
	mat.emission = Data.team_color(team) * 0.35
	mat.emission_energy_multiplier = 0.6
	body_mesh.material_override = mat
	add_child(body_mesh)
	# a "head" ring + simple gun box so forward is readable
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.32
	sph.height = 0.64
	head.mesh = sph
	head.position.y = 1.85
	head.material_override = mat
	add_child(head)
	gun_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.18, 0.18, 0.9)
	gun_mesh.mesh = box
	gun_mesh.position = Vector3(0.45, 1.3, -0.5)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.15,0.15,0.18)
	gmat.metallic = 0.8
	gmat.roughness = 0.35
	gun_mesh.material_override = gmat
	add_child(gun_mesh)
	muzzle = Marker3D.new()
	muzzle.position = Vector3(0.45, 1.3, -1.0)
	add_child(muzzle)
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.75, 0.35)
	muzzle_light.omni_range = 5.0
	muzzle_light.light_energy = 0.0
	muzzle_light.position = Vector3(0.45, 1.3, -1.0)
	add_child(muzzle_light)

func _build_camera() -> void:
	cam_yaw = Node3D.new()
	cam_yaw.position = Vector3(0, 1.5, 0)
	add_child(cam_yaw)
	cam_pitch = Node3D.new()
	cam_yaw.add_child(cam_pitch)
	cam = Camera3D.new()
	cam.position = Vector3(0.55, 0.15, cam_dist)  # over-shoulder, behind (local +Z = back)
	cam.fov = fov_base
	cam.current = true
	cam_pitch.add_child(cam)

func set_look(y: float, p: float) -> void:
	yaw = y
	pitch = clampf(p, -1.25, 0.65)

func _unhandled_input(event: InputEvent) -> void:
	if bot_mode or not alive:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0022
		pitch = clampf(pitch - event.relative.y * 0.0022, -1.25, 0.65)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	# --- regen ---
	if hp < max_hp:
		hp = min(max_hp, hp + regen * delta)
	if _speed_buff_t > 0.0:
		_speed_buff_t -= delta
		if _speed_buff_t <= 0.0:
			_speed_buff = 1.0
	# --- cooldowns ---
	for i in 4:
		if ab_cd[i] > 0.0:
			ab_cd[i] = max(0.0, ab_cd[i] - delta)
	if _fire_cd > 0.0:
		_fire_cd -= delta
	# --- camera rig ---
	cam_yaw.rotation.y = yaw
	cam_pitch.rotation.x = pitch
	_resolve_cam_collision()
	# body faces camera yaw (strafe controller)
	rotation.y = yaw
	cam.h_offset = Juice.shake_offset().x
	cam.v_offset = Juice.shake_offset().y

	# --- movement ---
	var wish := Vector3.ZERO
	var sprinting := false
	if bot_mode:
		wish = want_move
		if wish.length() > 0.01:
			wish = wish.normalized()
	else:
		var iv := Input.get_vector("move_left","move_right","move_fwd","move_back")
		var fwd := -cam_yaw.global_basis.z
		fwd.y = 0; fwd = fwd.normalized()
		var right := cam_yaw.global_basis.x
		right.y = 0; right = right.normalized()
		wish = (right * iv.x + fwd * -iv.y)
		if wish.length() > 1.0:
			wish = wish.normalized()
		sprinting = Input.is_action_pressed("sprint") and iv.y < -0.1
	var spd := move_speed * _speed_buff
	if sprinting:
		spd *= sprint_mult
	var target := wish * spd
	var accel := 48.0 if wish.length() > 0.01 else 36.0
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)
	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		if not bot_mode and Input.is_action_just_pressed("jump"):
			velocity.y = 9.5
			Audio.play("ui", -16.0, 0.6)
	# fov kick on sprint
	var tfov := fov_base + (6.0 if sprinting else 0.0)
	cam.fov = lerp(cam.fov, tfov, delta * 8.0)
	move_and_slide()

	# --- firing / reload ---
	if _reloading:
		_reload_t -= delta
		if _reload_t <= 0.0:
			_reloading = false
			ammo = gun_mag
			emit_signal("stats_changed")
	var firing := want_fire if bot_mode else Input.is_action_pressed("fire")
	if firing and alive:
		_try_fire()
	if not bot_mode:
		if Input.is_action_just_pressed("reload"):
			start_reload()
		for i in 4:
			if Input.is_action_just_pressed("ability_%d" % (i+1)):
				try_ability(i)

func _resolve_cam_collision() -> void:
	var from := cam_pitch.global_position
	var desired := cam_pitch.to_global(Vector3(0.55, 0.15, cam_dist))
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, desired, WORLD)
	var hit := sp.intersect_ray(q)
	if hit:
		var d := from.distance_to(hit.position) - 0.3
		cam.position.z = clampf(d, 1.2, cam_dist)
	else:
		cam.position.z = cam_dist

func start_reload() -> void:
	if _reloading or ammo == gun_mag:
		return
	_reloading = true
	_reload_t = gun_reload
	Audio.play("reload", -8.0)

func _try_fire() -> void:
	if _reloading or _fire_cd > 0.0 or not alive:
		return
	if ammo <= 0:
		start_reload()
		return
	_fire_cd = 1.0 / gun_fire_rate
	ammo -= 1
	emit_signal("stats_changed")
	Audio.play("shoot", -8.0)
	muzzle_light.light_energy = 2.2
	var tw := create_tween()
	tw.tween_property(muzzle_light, "light_energy", 0.0, 0.07)
	Juice.shake(0.06)
	# aim ray from camera center with small spread
	var origin := cam.global_position
	var dir := -cam.global_basis.z
	dir = dir.rotated(Vector3.UP, randf_range(-gun_spread,gun_spread))
	dir = dir.rotated(cam.global_basis.x, randf_range(-gun_spread,gun_spread))
	var to := origin + dir * gun_range
	var sp := get_world_3d().direct_space_state
	var exclude := [get_rid()]
	for u in get_tree().get_nodes_in_group("unit"):
		if is_instance_valid(u) and u != self and u.get("team") == team and u.has_method("get_rid"):
			exclude.append(u.get_rid())
	var q := PhysicsRayQueryParameters3D.create(origin, to, WORLD | UNIT | 4)
	q.exclude = exclude
	var hit := sp.intersect_ray(q)
	var endp := to
	if hit:
		endp = hit.position
		var col = hit.collider
		if col and col.is_in_group("orb"):
			col.secure(self)
			_hitmark()
		elif col and col.is_in_group("unit") and col.has_method("take_damage"):
			if col.get("team") != team:
				var crit: bool = hit.position.y > (col.global_position.y + 1.4)
				var dmg := gun_damage * (1.6 if crit else 1.0)
				col.take_damage(dmg, team, crit, hit.position)
				if lifesteal > 0.0:
					heal(dmg * lifesteal)
				_hitmark()
	_tracer(muzzle.global_position, endp)

func _hitmark() -> void:
	if has_node("/root/Main"):
		get_node("/root/Main").hud_hitmark()

func _tracer(a: Vector3, b: Vector3) -> void:
	var im := MeshInstance3D.new()
	var st := ImmediateMesh.new()
	im.mesh = st
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.5)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.8, 0.4)
	mat.vertex_color_use_as_albedo = true
	st.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	st.surface_add_vertex(a)
	st.surface_add_vertex(b)
	st.surface_end()
	get_tree().current_scene.add_child(im)
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.08)
	tw.tween_callback(im.queue_free)

# ---------- abilities ----------
func try_ability(i: int) -> bool:
	if not alive or ab_cd[i] > 0.0:
		return false
	ab_cd[i] = ab_max[i] * (1.0 - cdr)
	match i:
		0: _ab_dash()
		1: _ab_bloom()
		2: _ab_ward()
		3: _ab_ult()
	emit_signal("stats_changed")
	return true

func _aim_point(dist: float) -> Vector3:
	var origin := cam.global_position
	var dir := -cam.global_basis.z
	var to := origin + dir * dist
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, to, WORLD | UNIT)
	q.exclude = [get_rid()]
	var hit := sp.intersect_ray(q)
	return hit.position if hit else to

func _ab_dash() -> void:
	Audio.play("ability", -6.0)
	var fwd := -global_basis.z
	fwd.y = 0; fwd = fwd.normalized()
	velocity = fwd * 26.0
	velocity.y = 4.0
	Juice.shake(0.12)
	# burning trail
	for k in 5:
		var pos := global_position + fwd * (2.0 + k * 2.0)
		get_tree().create_timer(k * 0.05).timeout.connect(func():
			_spawn_fire_patch(pos, 2.2, 22.0 * spirit, 2.5))

func _ab_bloom() -> void:
	Audio.play("ability", -5.0, 0.9)
	var tgt := _aim_point(45.0)
	var proj = preload("res://scripts/projectile.gd").new()
	get_tree().current_scene.add_child(proj)
	proj.setup(muzzle.global_position, (tgt - muzzle.global_position).normalized(), team, 0.0, 34.0, Color(1.0,0.5,0.2), true)
	proj.on_impact = func(pos):
		_spawn_fire_patch(pos, 3.4, 90.0 * spirit, 0.3)
		Juice.shake(0.1)
		Audio.play("ult", -10.0, 1.4)

func _ab_ward() -> void:
	Audio.play("ability", -6.0, 1.2)
	shield += 220.0 * spirit
	_speed_buff = 1.4
	_speed_buff_t = 4.0
	Juice.flash(Color(0.4,0.8,1.0), 0.25)
	emit_signal("stats_changed")

func _ab_ult() -> void:
	Audio.play("ult", -2.0)
	Juice.shake(0.7)
	Juice.flash(Color(1.0,0.55,0.2), 0.5)
	Juice.hitstop(0.08)
	_spawn_fire_patch(global_position, 7.5, 260.0 * spirit, 0.25)
	# knock + damage all enemies in radius now
	for u in get_tree().get_nodes_in_group("unit"):
		if u == self or not is_instance_valid(u): continue
		if u.get("team") == team: continue
		if global_position.distance_to(u.global_position) < 8.0 and u.has_method("take_damage"):
			u.take_damage(260.0 * spirit, team, true, u.global_position)
			if u is CharacterBody3D:
				var away = (u.global_position - global_position).normalized()
				u.velocity += away * 14.0 + Vector3.UP * 5.0

func _spawn_fire_patch(pos: Vector3, radius: float, dps: float, life: float) -> void:
	var patch = preload("res://scripts/fire_patch.gd").new()
	get_tree().current_scene.add_child(patch)
	patch.setup(pos, radius, dps, life, team)

# ---------- damage ----------
func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or from_team == team:
		return
	if shield > 0.0:
		var absorbed = min(shield, amount)
		shield -= absorbed
		amount -= absorbed
	hp -= amount
	Juice.damage_number(global_position + Vector3(0,1.8,0), amount, Color(1,0.4,0.4), crit)
	if not bot_mode:
		Juice.flash(Color(0.6,0,0), clampf(amount/160.0, 0.08, 0.4))
	emit_signal("stats_changed")
	if hp <= 0.0:
		_die(from_team)

func heal(a: float) -> void:
	hp = min(max_hp, hp + a)
	emit_signal("stats_changed")

func add_souls(v: int) -> void:
	souls += v
	emit_signal("souls_changed", souls)

func _die(from_team: int) -> void:
	alive = false
	Audio.play("death", -4.0)
	visible = false
	emit_signal("died")

func respawn(at: Vector3) -> void:
	alive = true
	visible = true
	hp = max_hp
	shield = 0.0
	ammo = gun_mag
	global_position = at
	velocity = Vector3.ZERO
	emit_signal("stats_changed")

func apply_items() -> void:
	var h = Data.HERO
	max_hp = h.max_health
	regen = h.health_regen
	move_speed = h.move_speed
	gun_damage = h.gun_damage
	gun_fire_rate = h.gun_fire_rate
	gun_mag = h.gun_mag
	spirit = 1.0
	lifesteal = 0.0
	cdr = 0.0
	var dmg_pct := 0.0
	var fr_pct := 0.0
	for it in items_owned:
		var e = it.effect
		if e.has("gun_damage_pct"): dmg_pct += e.gun_damage_pct
		if e.has("fire_rate_pct"): fr_pct += e.fire_rate_pct
		if e.has("mag_add"): gun_mag += int(e.mag_add)
		if e.has("max_health_add"): max_hp += e.max_health_add
		if e.has("regen_add"): regen += e.regen_add
		if e.has("move_speed_add"): move_speed += e.move_speed_add
		if e.has("spirit_pct"): spirit += e.spirit_pct
		if e.has("lifesteal"): lifesteal += e.lifesteal
		if e.has("cdr"): cdr += e.cdr
	gun_damage *= (1.0 + dmg_pct)
	gun_fire_rate *= (1.0 + fr_pct)
	cdr = min(cdr, 0.6)
	hp = min(hp if hp > 0 else max_hp, max_hp)
	emit_signal("stats_changed")

func buy_item(item: Dictionary) -> bool:
	if souls < item.cost:
		return false
	souls -= item.cost
	items_owned.append(item)
	apply_items()
	ammo = min(ammo, gun_mag)
	Audio.play("soul", -4.0, 1.3)
	emit_signal("souls_changed", souls)
	return true
