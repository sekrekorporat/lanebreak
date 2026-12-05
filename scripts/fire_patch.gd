extends Node3D
# LANEBREAK — damaging ground patch (Emberdash trail, Cinderbloom burst, Pyreclaim ring).

var radius := 3.0
var dps := 40.0
var life := 2.0
var team := 0
var by_player := false   # spawned by the player: its damage numbers are shown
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
	var pl := PlaneMesh.new()
	pl.size = Vector2(radius * 2.0, radius * 2.0)
	_decal.mesh = pl
	_decal.position.y = 0.05
	# soft radial glow instead of a flat orange disc (read better in the v1 shots)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.3, 0.85))
	g.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	g.add_point(0.6, Color(1.0, 0.45, 0.1, 0.45))
	var gt := GradientTexture2D.new()
	gt.gradient = g; gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128; gt.height = 128
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = gt
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_decal.material_override = m
	add_child(_decal)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.5, 0.2)
	_light.omni_range = radius * 2.0
	_light.light_energy = 2.5
	_light.position.y = 1.0
	add_child(_light)

var _t := 0.0

func _physics_process(delta: float) -> void:
	life -= delta
	_t += delta
	if life <= 0.0:
		queue_free()
		return
	var pulse := 0.5 + 0.5 * sin(_t * 20.0)
	if _light: _light.light_energy = 1.5 + pulse
	_tick += delta
	if _tick >= 0.25:
		var amt := dps * _tick
		_tick = 0.0
		for u in get_tree().get_nodes_in_group("unit"):
			if not is_instance_valid(u) or u.get("team") == team: continue
			if u.has_method("take_damage") and global_position.distance_to(u.global_position) <= radius + 0.6:
				Juice.by_player = by_player
				u.take_damage(amt, team, false, u.global_position)
				Juice.by_player = false
