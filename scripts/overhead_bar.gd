extends Node3D
class_name OverheadBar
# LANEBREAK — overhead health bar: a billboard with a FIXED on-screen size that is depth-tested, so walls hide it and a
# unit right under the camera no longer paints a huge slab over the screen (eval 1 SHOULD 1). Same idea as the small
# fixed-size bars over units in the reference footage (IGN_FhJDzbVRSgE @ 1:50 / 2:40); our own look.

# fixed_size: one unit is drawn as big as one metre seen from one metre away. With the 62° vertical FOV that is
# 720 / (2 * tan 31°) ≈ 599 px on a 720p window, so sizes are given in px at 720p and scale with the window.
const PX_PER_UNIT_720 := 599.0

var _w := 0.1
var _h := 0.012
var _fill_mesh: QuadMesh
var _fill: MeshInstance3D
var _bg: MeshInstance3D
var ratio := 1.0

static func make(parent: Node3D, height: float, w_px: float, h_px: float, col: Color, max_dist := 60.0) -> OverheadBar:
	var b := OverheadBar.new()
	b.name = "OverheadBar"
	b.position = Vector3(0, height, 0)
	parent.add_child(b)
	b._build(w_px / PX_PER_UNIT_720, h_px / PX_PER_UNIT_720, col, max_dist)
	return b

static func _mat(col: Color, prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.fixed_size = true
	m.no_depth_test = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = prio
	return m

func _build(w: float, h: float, col: Color, max_dist: float) -> void:
	_w = w
	_h = h
	var border := 2.0 / PX_PER_UNIT_720
	_bg = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w + border, h + border)
	_bg.mesh = q
	_bg.material_override = _mat(Color(0.02, 0.02, 0.03, 0.78), 1)
	_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bg.visibility_range_end = max_dist
	add_child(_bg)
	_fill = MeshInstance3D.new()
	_fill_mesh = QuadMesh.new()
	_fill_mesh.size = Vector2(w, h)
	_fill.mesh = _fill_mesh
	_fill.material_override = _mat(Color(col.r, col.g, col.b, 1.0), 2)
	_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fill.visibility_range_end = max_dist
	add_child(_fill)

func set_ratio(r: float) -> void:
	ratio = clampf(r, 0.0, 1.0)
	if _fill_mesh == null:
		return
	# shrink from the right inside the mesh (center_offset), never by moving the node: a node offset would be in world
	# metres and drift away from the fixed-size background at distance
	_fill_mesh.size = Vector2(maxf(_w * ratio, 0.0001), _h)
	_fill_mesh.center_offset = Vector3(-_w * (1.0 - ratio) * 0.5, 0, 0)
	_fill.visible = ratio > 0.0

func set_color(col: Color) -> void:
	if _fill:
		(_fill.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 1.0)
