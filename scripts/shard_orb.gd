extends Area3D
# LANEBREAK — Shard Orb. Shoot it to SECURE full Shards (last-hit). If it expires you still get a smaller amount.

const ORB := 4
var _life := 4.0
var amount_hit := Data.SHARD_LASTHIT
var amount_passive := Data.SHARD_PASSIVE
var _secured := false
var _mesh: MeshInstance3D
var _t := 0.0
var _mat: StandardMaterial3D
const NEAR_ALPHA := 0.35   # own clock (the bob read the wall clock; orb height decides hits, so the demo must repeat)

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
	# round 3 (MAIN 3): lit + rim instead of unshaded light blue (iter_02 V7 showed it as an 80 px white disc)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#3F8FE0")
	m.roughness = 0.25
	m.metallic = 0.2
	m.rim_enabled = true; m.rim = 0.8; m.rim_tint = 0.2
	m.emission_enabled = true
	m.emission = Color("#2F7FD8")
	m.emission_energy_multiplier = 0.55
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat = m
	_mesh.material_override = m
	add_child(_mesh)
	var light := OmniLight3D.new()
	light.light_color = Color(0.6,0.85,1.0)
	light.omni_range = 4.0
	light.light_energy = 0.9
	add_child(light)

# round 11 MAIN 3 item 1 (net-ready rule 2, QA 10 S3 6): life count, bob (the orb's height decides hits) and payout
# run in _physics_process; _process only draws (spin, near-camera alpha).
func _physics_process(delta: float) -> void:
	if Prof.on:
		var t0 := Time.get_ticks_usec(); _tick(delta); Prof.add("orb", t0)
	else:
		_tick(delta)

func _tick(delta: float) -> void:
	_life -= delta
	_t += delta
	position.y += sin(_t * 4.0) * delta * 0.5
	if _life <= 0.0 and not _secured:
		_grant(amount_passive, false)

func _process(delta: float) -> void:
	if _mesh:
		_mesh.rotation.y += delta * 3.0
	# round 8 MAIN 3 item 2: close to the camera the orb is a see-through disc (alpha 0.35 inside 3 m, full from 5 m);
	# in iter_07 V7 an orb 2 m in front of the camera was a 90 px blue disc over the crosshair that hid the target
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam and _mat:
		var a := lerpf(NEAR_ALPHA, 1.0, clampf((cam.global_position.distance_to(global_position) - 3.0) / 2.0, 0.0, 1.0))
		_mat.albedo_color.a = a
		_mat.emission_energy_multiplier = 0.55 * a

func secure(hero) -> void:
	if _secured:
		return
	_grant(amount_hit, true)

# round 8 MAIN 4 item 4: an orb that expires pays only a hero within 30 m (QA 7: an idle player at the spawn earned
# 23,154 shards from orbs all over the map). A shot orb (last hit) pays the shooter as before.
const PAY_R := 30.0
func _grant(amount: int, lasthit: bool) -> void:
	_secured = true
	var main = get_node_or_null("/root/Main")
	var near: bool = lasthit or (main != null and main.player != null and main.player.global_position.distance_to(global_position) <= PAY_R)
	if main and main.has_method("award_shards") and near:
		main.award_shards(amount, lasthit, global_position)
		Audio.play("shard", -6.0, 1.0 if lasthit else 0.7)
	queue_free()
