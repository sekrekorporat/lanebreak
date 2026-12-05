extends Area3D
# LANEBREAK — Shard Orb. Shoot it to SECURE full Shards (last-hit). If it expires you still get a smaller amount.

const ORB := 4
var _life := 4.0
var amount_hit := Data.SHARD_LASTHIT
var amount_passive := Data.SHARD_PASSIVE
var _secured := false
var _mesh: MeshInstance3D
var _t := 0.0   # own clock (the bob read the wall clock; orb height decides hits, so the demo must repeat)

func _ready() -> void:
	add_to_group("orb")
	collision_layer = ORB
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new(); sp.radius = 0.5
	cs.shape = sp
	add_child(cs)
	_mesh = MeshInstance3D.new()
	var s := SphereMesh.new(); s.radius = 0.32; s.height = 0.64
	_mesh.mesh = s
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.7, 0.9, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.5, 0.8, 1.0)
	m.emission_energy_multiplier = 1.4   # round 2: was 3.0 and blew out to white (eval 1)
	_mesh.material_override = m
	add_child(_mesh)
	var light := OmniLight3D.new()
	light.light_color = Color(0.6,0.85,1.0)
	light.omni_range = 4.0
	light.light_energy = 2.0
	add_child(light)

func _process(delta: float) -> void:
	_life -= delta
	_t += delta
	position.y += sin(_t * 4.0) * delta * 0.5
	if _mesh:
		_mesh.rotation.y += delta * 3.0
	if _life <= 0.0 and not _secured:
		_grant(amount_passive, false)

func secure(hero) -> void:
	if _secured:
		return
	_grant(amount_hit, true)

func _grant(amount: int, lasthit: bool) -> void:
	_secured = true
	var main = get_node_or_null("/root/Main")
	if main and main.has_method("award_shards"):
		main.award_shards(amount, lasthit, global_position)
	Audio.play("shard", -6.0, 1.0 if lasthit else 0.7)
	queue_free()
