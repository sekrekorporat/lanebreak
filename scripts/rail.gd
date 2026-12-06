extends Node3D
class_name Rail
# LANEBREAK round 11 SIDE A 2 (MUST 1, row M7): lane rails. Real game: each lane has an overhead line per team; a hero
# near it mounts with the jump key, rides toward the front faster than running and falls off when hit. Numbers are
# [design] (iter_10/qa.md item 6 has no "Real game:" measurement): 6.0 m up, 1.5 m to the team's right of the lane
# centre, from the team's gate (|z| 47) to the far Bulwark row (|z| 22 on the enemy side). Look only: no collider.
# Riding lives in player.gd (HeroCommand only); this node only knows its own cable.

const HEIGHT := 6.0          # cable above the road
const SIDE := 1.5            # to the team's right of the lane centre
const RADIUS := 0.12
const EMISSION := 2.0
const POST_EVERY := 24.0     # a post every 24 m along the cable
const POST_OFF := 3.5        # posts stand >= 3 m off the lane centre line (no collider)
const FROM_Z := 47.0         # own gate
const TO_Z := 22.0           # far Bulwark row, enemy side

var team := 0
var lane := 0
var alive := true            # for NetState lines (a rail never dies)
var path := PackedVector3Array()     # cable points in world space, from the gate toward the enemy
var cum := PackedFloat32Array()      # arc length at each point
var length := 0.0
var posts := 0

## Makes the six rails (3 lanes x 2 teams) through main.spawn_entity. One call from main.gd (merge script).
static func build(main: Node) -> void:
	for t in [Data.BLUE, Data.RED]:
		for l in 3:
			var r = load("res://scripts/rail.gd").new()   # load, not the class name: a fresh checkout has no class cache yet
			r.name = "Rail_%d_%d" % [t, l]
			r.setup(t, l)
			main.spawn_entity(r, "rail", r.path[0])
			r.dress()

## The z stops of a team's cable (own gate -> far Bulwark row), on the lane's knots in between.
static func zs_for(t: int) -> Array:
	var s: float = 1.0 if t == Data.BLUE else -1.0    # blue base at +z, rides toward -z
	return [FROM_Z * s, 38.0 * s, 25.0 * s, 12.0 * s, 0.0, -12.0 * s, -TO_Z * s]

func setup(t: int, l: int) -> void:
	team = t
	lane = l
	add_to_group("rail")
	var zs := zs_for(t)
	var centre: Array = []
	for z in zs:
		centre.append(Vector3(Data.lane_x(l, z), 0.0, z))
	path = PackedVector3Array()
	for i in centre.size():
		var n := _right_at(centre, i)
		var p: Vector3 = centre[i] + n * SIDE
		p.y = HEIGHT
		path.append(p)
	cum = PackedFloat32Array()
	var acc := 0.0
	for i in path.size():
		if i > 0: acc += path[i].distance_to(path[i - 1])
		cum.append(acc)
	length = acc

# the team's right at centre point i (mean of the neighbouring segments' right normals), flat
static func _right_at(c: Array, i: int) -> Vector3:
	var n := Vector3.ZERO
	if i > 0:
		var d: Vector3 = (c[i] - c[i - 1]); d.y = 0.0
		n += d.normalized().cross(Vector3.UP)
	if i < c.size() - 1:
		var d2: Vector3 = (c[i + 1] - c[i]); d2.y = 0.0
		n += d2.normalized().cross(Vector3.UP)
	return n.normalized()

## Point on the cable at arc length s (clamped).
func point_at(s: float) -> Vector3:
	s = clampf(s, 0.0, length)
	for i in range(1, path.size()):
		if s <= cum[i] or i == path.size() - 1:
			var seg: float = maxf(cum[i] - cum[i - 1], 0.0001)
			return path[i - 1].lerp(path[i], clampf((s - cum[i - 1]) / seg, 0.0, 1.0))
	return path[path.size() - 1]

## Unit direction of travel at arc length s.
func dir_at(s: float) -> Vector3:
	s = clampf(s, 0.0, length)
	for i in range(1, path.size()):
		if s <= cum[i] or i == path.size() - 1:
			return (path[i] - path[i - 1]).normalized()
	return Vector3.FORWARD

## [arc length of the closest cable point, flat distance to it] for a world position (xz only).
func closest_flat(p: Vector3) -> Array:
	var best_s := 0.0
	var best_d := INF
	var q := Vector2(p.x, p.z)
	for i in range(1, path.size()):
		var a := Vector2(path[i - 1].x, path[i - 1].z)
		var b := Vector2(path[i].x, path[i].z)
		var ab := b - a
		var t: float = clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d: float = q.distance_to(a + ab * t)
		if d < best_d:
			best_d = d
			best_s = cum[i - 1] + (cum[i] - cum[i - 1]) * t
	return [best_s, best_d]

## Arc length where the cable reaches depth z (the cable runs monotonic in z), clamped to the cable.
func s_at_z(z: float) -> float:
	var z0: float = path[0].z
	var z1: float = path[path.size() - 1].z
	if (z - z0) * (z1 - z0) <= 0.0: return 0.0
	if absf(z - z0) >= absf(z1 - z0): return length
	for i in range(1, path.size()):
		var a: float = path[i - 1].z
		var b: float = path[i].z
		if (z - a) * (z - b) <= 0.0:
			var t: float = (z - a) / (b - a) if absf(b - a) > 0.0001 else 0.0
			return cum[i - 1] + (cum[i] - cum[i - 1]) * t
	return length

## Where a ride on this cable must end now: 10 m (in z, so >= 10 m flat) before the nearest living enemy objective
## of this lane, or the end of the cable.
func end_s(tree: SceneTree, margin := 10.0) -> float:
	var s := 1.0 if team == Data.BLUE else -1.0   # z grows by -s along the ride
	var lim := length
	for o in tree.get_nodes_in_group("tower"):
		if not is_instance_valid(o) or not o.alive or int(o.team) == team or int(o.get("lane")) != lane: continue
		if not (str(o.get("kind")) in ["Bulwark", "Colossus", "Gatewarden"]): continue
		var oz: float = (o as Node3D).global_position.z
		var stop_z: float = oz + margin * s          # 10 m on our side of it
		var st: float = s_at_z(stop_z)
		if (stop_z - path[0].z) * -s <= 0.0: st = 0.0   # objective within 10 m of the gate: no ride
		lim = minf(lim, st)
	return lim

## Cable, posts and arms: look only (no collision object anywhere under a rail).
func dress() -> void:
	var col: Color = Data.team_color(team)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = col
	cm.emission_enabled = true
	cm.emission = col
	cm.emission_energy_multiplier = EMISSION
	cm.roughness = 0.4
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color8(0x2A, 0x2E, 0x36)
	pm.metallic = 0.6
	pm.roughness = 0.5
	for i in range(1, path.size()):
		_rod(path[i - 1], path[i], RADIUS, cm, "Cable%d" % i)
	# posts every 24 m along the cable, standing POST_OFF off the lane centre, with an arm up to the cable
	var s := 0.0
	while s <= length + 0.01:
		var c := point_at(s)
		var lx: float = Data.lane_x(lane, c.z)
		var side: float = signf(c.x - lx) if absf(c.x - lx) > 0.01 else 1.0
		var foot := Vector3(lx + side * POST_OFF, 0.0, c.z)
		var top := Vector3(foot.x, HEIGHT + 0.35, foot.z)
		_rod(foot, top, 0.11, pm, "Post%d" % posts)
		_rod(top, c, 0.06, pm, "Arm%d" % posts)
		posts += 1
		s += POST_EVERY

func _rod(a: Vector3, b: Vector3, r: float, mat: Material, nm: String) -> void:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = a.distance_to(b)
	m.radial_segments = 8
	m.rings = 1
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var mid := (a + b) * 0.5
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	mi.global_transform = Transform3D(Basis(x, y, z), mid)
