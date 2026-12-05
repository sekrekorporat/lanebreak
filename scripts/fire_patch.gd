extends Node3D
# LANEBREAK — damaging ground patch (Emberdash trail, Cinderbloom burst, Pyreclaim ring).

var radius := 3.0
var dps := 40.0
var life := 2.0
var team := 0
var _tick := 0.0
var _decal: MeshInstance3D
var _light: OmniLight3D

func setup(pos: Vector3, r: float, d: float, l: float, t: int) -> void:
	global_position = pos
	radius = r
	dps = d
	life = l
	team = t

func _ready() -> void:
	_decal = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.12
	_decal.mesh = cyl
	_decal.position.y = 0.06
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.45, 0.15, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(1.0, 0.4, 0.1)
	_decal.material_override = m
	add_child(_decal)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.5, 0.2)
	_light.omni_range = radius * 2.0
	_light.light_energy = 2.5
	_light.position.y = 1.0
	add_child(_light)

func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)
	if _light: _light.light_energy = 1.5 + pulse
	_tick += delta
	if _tick >= 0.25:
		var amt := dps * _tick
		_tick = 0.0
		for u in get_tree().get_nodes_in_group("unit"):
			if not is_instance_valid(u) or u.get("team") == team: continue
			if u.has_method("take_damage") and global_position.distance_to(u.global_position) <= radius + 0.6:
				u.take_damage(amt, team, false, u.global_position)
