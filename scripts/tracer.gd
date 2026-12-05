extends MeshInstance3D

# Round 3 (spec MAIN 2a): a bullet streak 6 m long that flies from the muzzle to the hit point at 180 m/s,
# instead of a full-length ribbon that appears at once.
# Round 4 (spec SIDE A 1c): the round-3 core (2.5 cm, additive, alpha 0.95) vanished over sunlit stone: 0 of the
# 4 firing views showed a streak. Now:
#  - core = MIX blend (not additive) in the hero colour at HDR energy CORE_ENERGY (>= 3) so it blooms with glow,
#  - core width per end = max(0.0125 m, 1.6 px of a 720-line frame at that end's camera distance): the spec's
#    0.0016 x distance gives only ~1.9 px full width with our 62 deg vertical FOV, so the width is taken from the
#    camera instead (= 0.0027 x distance at 62 deg) -> >= 3 px on screen at any range,
#  - a dark edge (#000 at 35 %) one step wider than the core so it holds on white stone,
#  - the additive halo stays,
#  - after the head reaches the hit point the streak fades over FADE s instead of popping off.
# Real game: while a hero fires nearly every frame shows a bright ~6 px streak (IGN_FhJDzbVRSgE @ 2:40, 3:00).
const SPEED := 180.0
const LEN := 6.0
const CORE_MIN_HALF := 0.0125
const CORE_PX_HALF := 1.6       # half-width in pixels of a 720-line frame -> full core >= 3.2 px at any range
const EDGE_EXTRA := 0.6         # the dark edge is this much wider than the core (x core half-width), min 1 px
const HALO_MUL := 2.8
const CORE_ENERGY := 3.2
const FADE := 0.08

var a := Vector3.ZERO
var b := Vector3.ZERO
var head_c := Color(1, 1, 1)
var tail_c := Color(1, 1, 1)
var cam: Camera3D
var travelled := 0.0
var length_m := LEN
var width_mul := 1.0
var fade_t := -1.0              # >= 0 once the head reached the hit point
var _im := ImmediateMesh.new()
static var _mat_core: StandardMaterial3D
static var _mat_edge: StandardMaterial3D
static var _mat_halo: StandardMaterial3D
static var live := 0            # tracers alive right now (ruler / selftest)

static func _mats() -> void:
	if _mat_core: return
	_mat_core = StandardMaterial3D.new()
	_mat_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_core.vertex_color_use_as_albedo = true
	_mat_core.albedo_color = Color(CORE_ENERGY, CORE_ENERGY, CORE_ENERGY, 1.0)   # HDR: blooms with the glow pass
	_mat_core.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_core.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_mat_core.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_core.render_priority = 2
	_mat_edge = _mat_core.duplicate()
	_mat_edge.albedo_color = Color(1, 1, 1, 1)
	_mat_edge.render_priority = 1
	_mat_halo = _mat_core.duplicate()
	_mat_halo.albedo_color = Color(1, 1, 1, 1)
	_mat_halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_halo.render_priority = 0

# len_m / width: grunt shots use a 3 m streak at 60 % width
func setup(from: Vector3, to: Vector3, c_head: Color, c_tail: Color, camera: Camera3D, len_m := LEN, width := 1.0) -> void:
	a = from; b = to; head_c = c_head; tail_c = c_tail; cam = camera; length_m = len_m; width_mul = width
	_mats()
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	live += 1
	_redraw()

# round 4 (spec SIDE A 1c): bot hero shots and ranged grunt shots draw the same streak (grunts: 3 m at 60 % width).
# Visual only: no Data.rng draw, the projectile still does the damage.
static func shoot(by: Node, from: Vector3, to: Vector3, c_head: Color, c_tail: Color, len_m := LEN, width := 1.0) -> void:
	if by == null or not by.is_inside_tree(): return
	var sc := by.get_tree().current_scene
	if sc == null: return
	var tr = load("res://scripts/tracer.gd").new()
	sc.add_child(tr)
	tr.setup(from, to, c_head, c_tail, by.get_viewport().get_camera_3d(), len_m, width)

func _exit_tree() -> void:
	live = maxi(live - 1, 0)

func _process(delta: float) -> void:
	travelled += SPEED * delta
	var total := a.distance_to(b)
	if fade_t < 0.0 and travelled >= total:
		fade_t = 0.0
	if fade_t >= 0.0:
		fade_t += delta
		if fade_t >= FADE or travelled - length_m >= total:
			queue_free()
			return
	_redraw()

func _half(p: Vector3, cam_pos: Vector3) -> float:
	var fov := cam.fov if is_instance_valid(cam) else 62.0
	return half_at(p.distance_to(cam_pos), fov) * width_mul

static func half_at(dist: float, fov_deg: float) -> float:
	return maxf(CORE_MIN_HALF, CORE_PX_HALF / 720.0 * 2.0 * dist * tan(deg_to_rad(fov_deg) * 0.5))

# full core width in pixels of a 720-line frame at a distance (ruler / selftest)
static func px_at(dist: float, fov_deg: float) -> float:
	return 2.0 * half_at(dist, fov_deg) / (2.0 * dist * tan(deg_to_rad(fov_deg) * 0.5)) * 720.0

func _redraw() -> void:
	_im.clear_surfaces()
	var total := a.distance_to(b)
	if total < 0.05:
		return
	var dir := (b - a) / total
	var h := a + dir * minf(maxf(travelled, 0.4), total)            # head (starts 0.4 m out so frame 1 shows a stub)
	var t := a + dir * clampf(travelled - length_m, 0.0, total)     # tail
	if t.distance_to(h) < 0.01:
		return
	var cam_pos := cam.global_position if is_instance_valid(cam) else a + Vector3(0, 1, 2)
	var side := dir.cross(((h + t) * 0.5) - cam_pos).normalized()
	var fade := 1.0 if fade_t < 0.0 else clampf(1.0 - fade_t / FADE, 0.0, 1.0)
	var ht := _half(t, cam_pos)
	var hh := _half(h, cam_pos)
	var tc := Color(tail_c.r, tail_c.g, tail_c.b, 0.0)
	# halo (additive)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat_halo)
	_quad(t, h, side * ht * HALO_MUL, side * hh * HALO_MUL, tc, Color(tail_c.r, tail_c.g, tail_c.b, 0.22 * fade))
	_im.surface_end()
	# dark edge (mix): #000 at 35 %, wider than the core by EDGE_EXTRA x half-width
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat_edge)
	_quad(t, h, side * ht * (1.0 + EDGE_EXTRA), side * hh * (1.0 + EDGE_EXTRA), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.35 * fade))
	_im.surface_end()
	# core (mix, HDR via the material)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat_core)
	_quad(t, h, side * ht, side * hh, Color(tail_c.r, tail_c.g, tail_c.b, 0.15 * fade), Color(head_c.r, head_c.g, head_c.b, fade))
	_im.surface_end()

func _quad(t: Vector3, h: Vector3, st: Vector3, sh: Vector3, ct: Color, ch: Color) -> void:
	for v in [[t + st, ct], [t - st, ct], [h + sh, ch], [h + sh, ch], [t - st, ct], [h - sh, ch]]:
		_im.surface_set_color(v[1])
		_im.surface_add_vertex(v[0])
