extends Node3D
# LANEBREAK — generic projectile (ability bombs + ranged grunt/bot shots).

var vel := Vector3.ZERO
var team := 0
var by_player := false   # spawned by the player: its damage numbers are shown
var gravity := 0.0
var damage := 0.0
var _life := 4.0
var color := Color(1,1,1)
var on_impact: Callable = Callable()
var trail := false        # round 5 (spec SIDE A 1b): Cinderbloom's lobbed ember leaves an ember trail (ability_fx dots)
var _trail_k := 0
var _mesh: MeshInstance3D
var _started := false

func setup(pos: Vector3, dir: Vector3, t: int, dmg: float, speed: float, col: Color, arc := false) -> void:
	global_position = pos
	team = t
	damage = dmg
	color = col
	vel = dir.normalized() * speed
	gravity = 18.0 if arc else 0.0
	if arc:
		vel += Vector3.UP * 6.0
	_started = true

func _ready() -> void:
	_mesh = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.28
	s.height = 0.56
	_mesh.mesh = s
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.0
	_mesh.mesh.surface_set_material(0, m)
	add_child(_mesh)
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 4.0
	light.light_energy = 1.4
	add_child(light)

func _physics_process(delta: float) -> void:
	if not _started:
		return
	_life -= delta
	if _life <= 0.0:
		_impact(global_position)
		return
	vel.y -= gravity * delta
	if trail:
		_trail_k += 1
		if _trail_k % 2 == 0:
			preload("res://scripts/ability_fx.gd")._trail_dot(get_tree().current_scene, global_position, color)
	var from := global_position
	var to := from + vel * delta
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
	var hit := sp.intersect_ray(q)
	if hit:
		var col = hit.collider
		if col and col.is_in_group("unit") and col.get("team") == team:
			# pass through friendlies
			global_position = to
			return
		if col and col.has_method("take_damage") and col.get("team") != team and damage > 0.0:
			Juice.by_player = by_player
			col.take_damage(damage, team, false, hit.position)
			Juice.by_player = false
		_impact(hit.position)
		return
	global_position = to

func _impact(pos: Vector3) -> void:
	if on_impact.is_valid():
		on_impact.call(pos)
	queue_free()
