extends MeshInstance3D

# Round 3 (spec MAIN 2a): a bullet streak 6 m long that flies from the muzzle to the hit point at 180 m/s,
# instead of a full-length ribbon that appears at once. Core 2.5 cm wide (3-6 px at 10 m) in the hero colour,
# fading to the tail colour, plus a faint 7 cm halo so it still reads against bright stone.
# Real game: thin hero-coloured tracer streaks that travel (IGN_FhJDzbVRSgE @ 0:50, 2:40).
const SPEED := 180.0
const LEN := 6.0
const CORE_HALF := 0.0125
const HALO_HALF := 0.035

var a := Vector3.ZERO
var b := Vector3.ZERO
var head_c := Color(1, 1, 1)
var tail_c := Color(1, 1, 1)
var cam: Camera3D
var travelled := 0.0
var _im := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()

func setup(from: Vector3, to: Vector3, c_head: Color, c_tail: Color, camera: Camera3D) -> void:
	a = from; b = to; head_c = c_head; tail_c = c_tail; cam = camera
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_redraw()

func _process(delta: float) -> void:
	travelled += SPEED * delta
	if travelled - LEN >= a.distance_to(b):
		queue_free()
		return
	_redraw()

func _redraw() -> void:
	_im.clear_surfaces()
	var total := a.distance_to(b)
	if total < 0.05:
		return
	var dir := (b - a) / total
	var h := a + dir * minf(maxf(travelled, 0.4), total)        # head (starts 0.4 m out so frame 1 shows a stub)
	var t := a + dir * clampf(travelled - LEN, 0.0, total)      # tail
	var cam_pos := cam.global_position if is_instance_valid(cam) else a + Vector3(0, 1, 2)
	var side := dir.cross(((h + t) * 0.5) - cam_pos).normalized()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	_quad(t, h, side * HALO_HALF, Color(tail_c.r, tail_c.g, tail_c.b, 0.0), Color(tail_c.r, tail_c.g, tail_c.b, 0.22))
	_quad(t, h, side * CORE_HALF, Color(tail_c.r, tail_c.g, tail_c.b, 0.0), Color(head_c.r, head_c.g, head_c.b, 0.95))
	_im.surface_end()

func _quad(t: Vector3, h: Vector3, s: Vector3, ct: Color, ch: Color) -> void:
	for v in [[t + s, ct], [t - s, ct], [h + s, ch], [h + s, ch], [t - s, ct], [h - s, ch]]:
		_im.surface_set_color(v[1])
		_im.surface_add_vertex(v[0])
