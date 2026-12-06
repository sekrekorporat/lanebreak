extends RefCounted
# LANEBREAK — ability effects + voices (SIDE A, round 5; spec 5 SIDE A 1b/1c, Interface 1).
# One code path for the player and the bot heroes:
#   load("res://scripts/ability_fx.gd").cast(id, caster, from, to, color)   # effect + the ability's own voice
#   ...hit(id, pos, color)                                                 # impacts (Cinderbloom burst, Chain Spark jump)
# ids: emberdash cinderbloom ashward pyreclaim arcstep chainspark capacitor thunderhead
# Real game: every cast has a big readable shape in the caster's colour (a beam, a ground pool, a ring, a cloud), seen
# from behind the caster and from across the lane (iter_05/visual/ability_brief.jpg, two reference casts fill 10-15 %
# of the frame). Ours were a thin trail, a faint ground tint, nothing (Ashward) and a thin ribbon (glow 0.000 in V3).
# All shapes are our own, made in code (meshes + one shader), no downloads. Visual-only: no Data.rng / world.rng draws
# (strike spots and flicker phases come from a hash of the position), so the demo does not shift.
# Parts fade on their own (FxPart) and free themselves; tools/feel_ruler.gd reads `FxPart.live_parts()` for the [fx] ruler.

const IDS := ["emberdash", "cinderbloom", "ashward", "pyreclaim", "arcstep", "chainspark", "capacitor", "thunderhead"]
const VOICE_DB := {"emberdash": -5.0, "cinderbloom": -5.0, "ashward": -6.0, "pyreclaim": -2.0, "arcstep": -5.0,
	"chainspark": -4.0, "capacitor": -6.0, "thunderhead": -2.0}
const EMBER := Color("#FF7A2A")
# round 8 (spec SIDE A 2 item 2, ref_compare V3): the impact of the two ground abilities x1.5 (Cinderbloom's burst ring,
# shell, flash, flame height and light; each Thunderhead strike's scorch, glow, column and flash). The lingering
# Cinderbloom pool and the storm's footprint keep their size, because they show the damage area (fire_patch r 3 m,
# strikes within 5 m). The additive burst shell goes 2.4 -> 1.9 energy so the bigger shell does not add white.
const GROUND_FX_K := 1.5
const STORM := Color("#4FC3FF")

static var casts := {}            # id -> casts so far (selftest / audiolog)
static var _sh_add: Shader
static var _sh_mix: Shader

const FX_SHADER := """
shader_type spatial;
render_mode unshaded, BLEND, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 col : source_color = vec4(1.0);
uniform float energy = 2.0;
uniform float alpha = 1.0;
uniform int mode = 0;       // 0 solid, 1 ring, 2 flame card, 3 fresnel shell, 4 sheet (bright foot), 5 soft disc, 6 ember ribbon
uniform bool bill = false;  // y-axis billboard (flame cards)
uniform bool use_vc = false;
uniform float inner = 0.78;
uniform float seed = 0.0;
uniform float inner_a = 0.06;  // mode 7: alpha left in the middle of a rim shell
void vertex() {
	if (bill) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	}
}
void fragment() {
	vec3 c = col.rgb * energy;
	float a = alpha * col.a;
	if (use_vc) { c *= COLOR.rgb; a *= COLOR.a; }
	vec2 p = UV * 2.0 - 1.0;
	if (mode == 1) {
		float d = length(p);
		a *= smoothstep(inner - 0.14, inner, d) * (1.0 - smoothstep(0.9, 1.0, d));
	} else if (mode == 2) {
		float h = 1.0 - UV.y;
		float w = mix(0.95, 0.12, h);
		float wob = 0.12 * sin(h * 9.0 - TIME * 7.0 + seed);
		a *= 1.0 - smoothstep(w * 0.45, w, abs(p.x + wob));
		a *= (0.7 + 0.3 * sin(h * 13.0 - TIME * 11.0 + seed * 3.0)) * smoothstep(0.0, 0.1, h) * (1.0 - smoothstep(0.65, 1.0, h));
		c = mix(c, vec3(1.0, 0.92, 0.7) * energy * 1.4, (1.0 - h) * 0.55);
	} else if (mode == 3) {
		float f = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
		a *= (0.10 + 0.9 * f) * (0.82 + 0.18 * sin(UV.y * 48.0 - TIME * 6.0 + seed));
	} else if (mode == 4) {
		float h = 1.0 - UV.y;
		a *= pow(1.0 - h, 1.6) * (0.75 + 0.25 * sin(UV.x * 31.0 - TIME * 9.0 + seed)) * smoothstep(0.0, 0.04, UV.x) * smoothstep(1.0, 0.96, UV.x);
	} else if (mode == 5) {
		a *= 1.0 - smoothstep(0.0, 1.0, length(p));
	} else if (mode == 7) {
		// rim only (round 6, Ashward): the face of the shell is nearly clear, only the outline reads
		float f = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
		a *= inner_a + (1.0 - inner_a) * smoothstep(0.55, 0.92, f);
	} else if (mode == 6) {
		float x = abs(p.x);
		a *= (1.0 - smoothstep(0.35, 1.0, x)) * (0.65 + 0.35 * sin(UV.y * 40.0 - TIME * 14.0 + seed)) * smoothstep(0.0, 0.05, UV.y) * smoothstep(1.0, 0.9, UV.y);
		c = mix(c, vec3(1.0, 0.9, 0.65) * energy * 1.3, 1.0 - smoothstep(0.0, 0.35, x));
	}
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

# ---------------------------------------------------------------------------------------------------------------
# A self-fading effect part: waits `delay`, fades in, holds, fades out, then frees itself. Optional: scale tween,
# follow a node (offset), spin, flicker, and `jag` (regenerate a jagged arc mesh every 0.06 s: Capacitor crawl).
class FxPart extends MeshInstance3D:
	static var _live: Array = []
	var fx_id := ""
	var delay := 0.0
	var fade_in := 0.04
	var hold := 0.3
	var fade_out := 0.4
	var a_max := 1.0
	var s0 := Vector3.ONE
	var s1 := Vector3.ONE
	var s_time := 0.0
	var follow: Node3D = null
	var offset := Vector3.ZERO
	var local_off := false    # offset turns with the followed node (hand embers)
	var spin := 0.0
	var flicker := 0.0
	var jag := false
	var cam_clear := 0.0      # > 0: a shell that is gone while the camera is inside or within this many metres of it
	var jag_r := 0.5
	var jag_col := Color(1, 1, 1)
	var jag_hw := 0.025
	var cur_alpha := 0.0
	var mat: ShaderMaterial
	var _t := 0.0
	var _jt := 0.0
	var _seed := 0.0

	static func live_parts() -> Array:
		var out := []
		for p in _live:
			if is_instance_valid(p): out.append(p)
		_live = out
		return out

	func _ready() -> void:
		_live.append(self)
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_seed = fmod(absf(global_position.x * 12.9898 + global_position.z * 78.233), 6.283)
		if mat: mat.set_shader_parameter("seed", _seed * 7.0)
		_apply(0.0)

	func _process(delta: float) -> void:
		_t += delta
		_apply(delta)

	func _apply(delta: float) -> void:
		var t := _t - delay
		if t < 0.0:
			visible = false; cur_alpha = 0.0
			return
		visible = true
		if follow != null:
			if is_instance_valid(follow) and follow.is_inside_tree():
				global_position = follow.global_position + (follow.global_basis * offset if local_off else offset)
			else:
				queue_free(); return
		var a := 1.0
		if t < fade_in: a = t / maxf(fade_in, 0.001)
		elif t > fade_in + hold: a = 1.0 - (t - fade_in - hold) / maxf(fade_out, 0.001)
		if t > fade_in + hold + fade_out:
			queue_free(); return
		if flicker > 0.0:
			a *= 1.0 - flicker * (0.5 + 0.5 * sin(t * 23.0 + _seed * 5.0))
		cur_alpha = clampf(a, 0.0, 1.0) * a_max
		# round 5 fixed views (V4 t=18): an Ashward ash card orbiting at 1.8 m passed right in front of the play camera
		# (1.7 m behind the hero) and washed half the frame white (lum 197). Small parts now fade out within 1.6 m
		# of the camera (gone at 0.8 m); big rings/planes (scale >= 3) are left alone.
		var vp := get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp else null
		if cam:
			var dc := cam.global_position.distance_to(global_position)
			if mesh is SphereMesh:
				# a shell (Ashward) seen from inside shows only its back faces = a white wash round the hero when the
				# camera is pulled in by a wall (V4 t=18, lum 197): gone while the camera is inside, back at 0.9 m out
				var lp := global_transform.affine_inverse() * cam.global_position   # ellipsoid-aware (flat cloud disc)
				var k := lp.length() / maxf((mesh as SphereMesh).radius, 0.001)
				if cam_clear > 0.0:
					# round 6 (spec SIDE A 2 item 1): metres from the camera to the shell along the ray from its centre;
					# gone inside and within cam_clear, full 0.5 m further out (V7 t=55: camera at the edge = 25 % white)
					var ds := dc * (1.0 - 1.0 / maxf(k, 0.001)) if k > 1.0 else -1.0
					cur_alpha *= smoothstep(cam_clear, cam_clear + 0.5, ds)
				else:
					cur_alpha *= smoothstep(1.0, 1.35, k)
			elif scale.x < 3.0:
				cur_alpha *= smoothstep(0.8, 1.6, dc)
		if mat: mat.set_shader_parameter("alpha", cur_alpha)
		if s_time > 0.0:
			scale = s0.lerp(s1, clampf(t / s_time, 0.0, 1.0))
		if spin != 0.0:
			rotate_y(spin * delta)
		if jag:
			_jt -= delta
			if _jt <= 0.0:
				_jt = 0.06
				_rejag(t)

	func _rejag(t: float) -> void:
		# 3 short jagged arcs on a sphere around the caster's chest/gun (Capacitor crawl)
		var im := mesh as ImmediateMesh
		if im == null: return
		im.clear_surfaces()
		var eye := global_position + Vector3(0, 0, 4)
		var vp := get_viewport()
		if vp and vp.get_camera_3d(): eye = vp.get_camera_3d().global_position
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 3:
			var ph := t * 9.0 + k * 2.1 + _seed
			var a0 := Vector3(cos(ph), 0.4 * sin(ph * 1.7), sin(ph)) * jag_r
			var a1 := Vector3(cos(ph + 1.3), 0.5 * sin(ph * 1.3 + 1.0), sin(ph + 1.3)) * jag_r
			var pts: Array[Vector3] = []
			for i in 6:
				var q := a0.lerp(a1, i / 5.0)
				if i > 0 and i < 5:
					q += Vector3(sin(ph * 7.0 + i * 3.1), cos(ph * 5.0 + i * 2.3), sin(ph * 3.0 + i)) * 0.07
				pts.append(q)
			AbilityFxLib.strip(im, pts, global_position, eye, jag_hw, jag_col)
		im.surface_end()

# small helpers kept in their own inner class so FxPart can call them
class AbilityFxLib:
	static func strip(im: ImmediateMesh, pts: Array, base: Vector3, eye: Vector3, hw: float, c: Color) -> void:
		for i in pts.size() - 1:
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]
			var side := (p1 - p0).cross(eye - (base + p0))
			side = side.normalized() * hw if side.length() > 0.0001 else Vector3.UP * hw
			for v in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
				im.surface_set_color(c)
				im.surface_add_vertex(v)

# ---------------------------------------------------------------------------------------------------------------
static func _shader(additive: bool) -> Shader:
	if additive and _sh_add: return _sh_add
	if not additive and _sh_mix: return _sh_mix
	var sh := Shader.new()
	sh.code = FX_SHADER.replace("BLEND", "blend_add" if additive else "blend_mix")
	if additive: _sh_add = sh
	else: _sh_mix = sh
	return sh

static func _mat(c: Color, energy: float, mode: int, additive := true) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(additive)
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("mode", mode)
	return m

static func _root(caster: Node) -> Node:
	if caster == null or not is_instance_valid(caster) or not caster.is_inside_tree(): return null
	var t := caster.get_tree()
	return t.current_scene if t.current_scene else t.root

static func _part(root: Node, id: String, mesh: Mesh, m: ShaderMaterial, pos: Vector3, life: Array) -> FxPart:
	var p := FxPart.new()
	p.fx_id = id
	p.mesh = mesh
	p.mat = m
	p.material_override = m
	p.fade_in = life[0]; p.hold = life[1]; p.fade_out = life[2]
	p.position = pos
	root.add_child(p)
	p.global_position = pos
	return p

static func _plane(size: Vector2) -> PlaneMesh:
	var pm := PlaneMesh.new(); pm.size = size
	return pm

static func _quad(size: Vector2) -> QuadMesh:
	var q := QuadMesh.new(); q.size = size
	return q

static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0; s.radial_segments = 24; s.rings = 12
	return s

static func _light(root: Node, pos: Vector3, c: Color, energy: float, rng: float, life: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c; l.light_energy = energy; l.omni_range = rng
	l.shadow_enabled = false
	root.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, life)
	tw.tween_callback(l.queue_free)

static func _h(p: Vector3, k: int) -> float:
	# position hash in [0,1): visual-only "random" (never Data.rng / world.rng)
	var v := sin(p.x * 12.9898 + p.z * 78.233 + p.y * 37.719 + k * 19.19) * 43758.5453
	return v - floor(v)

static func _flame_cards(root: Node, id: String, center: Vector3, radius: float, n: int, c: Color, life: Array,
		size := Vector2(0.9, 1.5), delay := 0.0) -> void:
	for k in n:
		var ang := TAU * (k + _h(center, k) * 0.6) / n
		var rr := radius * (0.35 + 0.65 * _h(center, k + 11))
		var pos := center + Vector3(cos(ang) * rr, size.y * 0.5, sin(ang) * rr)
		var m := _hot_mat(c, 2)
		m.set_shader_parameter("bill", true)
		var p := _part(root, id, _quad(size * (0.8 + 0.4 * _h(center, k + 23))), m, pos, life)
		p.delay = delay + 0.05 * _h(center, k + 31)
		p.flicker = 0.15

static func _bolt_mesh(a: Vector3, b: Vector3, eye: Vector3, halo: float, core: float, c: Color, jitter := 0.3) -> ImmediateMesh:
	var im := ImmediateMesh.new()
	var n := clampi(int(a.distance_to(b) / 1.0), 4, 28)
	var pts: Array[Vector3] = []
	for i in n + 1:
		var q := a.lerp(b, float(i) / n) - a
		if i > 0 and i < n:
			q += Vector3(_h(a + Vector3(i, 0, 0), 1) - 0.5, _h(a + Vector3(0, i, 0), 2) - 0.5, _h(a + Vector3(0, 0, i), 3) - 0.5) * jitter * 2.0
		pts.append(q)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	AbilityFxLib.strip(im, pts, a, eye, halo, Color(c.r, c.g, c.b, 0.45))
	AbilityFxLib.strip(im, pts, a, eye, core, Color(1.0, 1.0, 1.0, 1.0).lerp(c, 0.25))
	im.surface_end()
	return im

static func _eye(caster: Node) -> Vector3:
	var vp := caster.get_viewport() if caster else null
	var cam := vp.get_camera_3d() if vp else null
	return cam.global_position if cam else Vector3(0, 10, 0)

## A bright jagged bolt a -> b (Arc Step crack line, Chain Spark jumps, Thunderhead strikes). Public for player.gd.
static func bolt(caster: Node, id: String, a: Vector3, b: Vector3, c: Color, thick := 1.0, delay := 0.0, hold := 0.12) -> void:
	var root := _root(caster)
	if root == null: return
	var m := _mat(c, 3.2, 0)
	m.set_shader_parameter("use_vc", true)
	var p := _part(root, id, _bolt_mesh(a, b, _eye(caster), 0.22 * thick, 0.07 * thick, c), m, a, [0.01, hold, 0.3])
	p.delay = delay

static func _is_player(caster: Node) -> bool:
	return caster != null and is_instance_valid(caster) and caster.is_in_group("hero") and not caster.is_in_group("bot")

static func voice(id: String, caster: Node3D, pos: Vector3) -> void:
	var nm := "ab_" + id
	if _is_player(caster):
		Audio.play(nm, VOICE_DB.get(id, -5.0))
	else:
		Audio.play_at(nm, pos, VOICE_DB.get(id, -5.0))

# ---------------------------------------------------------------------------------------------------------------
# Saturated core colour that survives ACES + the -18 % scene saturation as a coloured (not white) pixel:
# probe iter_05 (_probe_col): energy 1.0 mix-blend, ember (1, .36, .04) -> S .80, blue (.2, .5, 1) -> S .58; energy >= 2 or
# additive over the street goes white (S < .3). Cyan-ish hero colours are pushed to blue (light cyan reads white).
static func _hot(c: Color) -> Color:
	var h := c.h
	if h > 0.4 and h < 0.75: return Color.from_hsv(0.6, 0.8, 1.0)
	return Color.from_hsv(clampf(h, 0.0, 0.09) if h < 0.5 else 0.02, 0.96, 1.0)

static func _hot_mat(c: Color, mode: int) -> ShaderMaterial:
	return _mat(_hot(c), 1.0, mode, false)

# embers / static that cling to the casting hand for ~1.5 s after any cast (reads in the over-shoulder view)
static func _hand_embers(root: Node, caster: Node3D, c: Color) -> void:
	var anchor: Node3D = caster
	var off := Vector3(0.35, 1.35, -0.75)
	var mdl = caster.get("model")
	if mdl is Node and mdl.get("muzzle_tip") is Node3D:
		anchor = mdl.muzzle_tip; off = Vector3.ZERO
	for k in 3:
		var m := _hot_mat(c, 2); m.set_shader_parameter("bill", true)
		var o := off + Vector3((k - 1) * 0.09, -0.05 + 0.05 * k, 0.06 * (k - 1))
		var p := _part(root, "hand", _quad(Vector2(0.2, 0.36) * (1.0 - 0.15 * k)), m, anchor.global_position + o, [0.03, 1.1, 0.45])
		p.follow = anchor; p.offset = o; p.local_off = anchor == caster; p.flicker = 0.2; p.delay = 0.04 * k

static func cast(id: String, caster: Node3D, from: Vector3, to: Vector3, color: Color) -> void:
	var root := _root(caster)
	if root == null: return
	casts[id] = int(casts.get(id, 0)) + 1
	voice(id, caster, from)
	_hand_embers(root, caster, color)
	match id:
		"emberdash": _emberdash(root, caster, from, to, color)
		"cinderbloom": _cinderbloom(root, caster, from, to, color)
		"ashward": _ashward(root, caster, color)
		"pyreclaim": _pyreclaim(root, caster, from, color)
		"arcstep": _arcstep(root, caster, from, to, color)
		"chainspark":
			bolt(caster, id, from, to, color, 1.6, 0.0, 0.3)
			hit(id, to, color, caster)
		"capacitor": _capacitor(root, caster, color)
		"thunderhead": _thunderhead(root, caster, to, color)

static func hit(id: String, pos: Vector3, color: Color, caster: Node = null) -> void:
	var root: Node = _root(caster) if caster else null
	if root == null:
		var ml := Engine.get_main_loop() as SceneTree
		if ml == null: return
		root = ml.current_scene if ml.current_scene else ml.root
	match id:
		"cinderbloom":
			var g := Vector3(pos.x, pos.y, pos.z)
			var ring := _part(root, id, _plane(Vector2(2, 2)), _mat(color, 3.0, 1), g + Vector3(0, 0.12, 0), [0.02, 0.15, 0.45])
			ring.s0 = Vector3(0.4, 1, 0.4); ring.s1 = Vector3(4.0 * GROUND_FX_K, 1, 4.0 * GROUND_FX_K); ring.s_time = 0.35
			var burst := _part(root, id, _sphere(1.0), _mat(color, 1.9, 3), g + Vector3(0, 0.6 * GROUND_FX_K, 0), [0.02, 0.1, 0.35])
			burst.s0 = Vector3.ONE * 0.4; burst.s1 = Vector3.ONE * 2.2 * GROUND_FX_K; burst.s_time = 0.3
			var pool := _part(root, id, _plane(Vector2(2, 2)), _mat(color, 1.6, 5), g + Vector3(0, 0.1, 0), [0.1, 1.6, 0.5])
			pool.scale = Vector3(3.6, 1, 3.6)
			_flame_cards(root, id, g, 3.0, 9, color, [0.15, 2.4, 0.6], Vector2(1.1, 1.8) * GROUND_FX_K)
			var er := _part(root, id, _plane(Vector2(2, 2)), _hot_mat(color, 1), g + Vector3(0, 0.09, 0), [0.1, 2.4, 0.6])
			er.scale = Vector3(3.4, 1, 3.4); er.a_max = 0.9
			er.mat.set_shader_parameter("inner", 0.8)
			_light(root, g + Vector3(0, 1.0, 0), color, 4.0, 9.0 * GROUND_FX_K, 1.2)
			# round 6 (spec SIDE A 2, effects in the stills): a 3 m saturated flash that holds 0.5 s, so a still taken
			# near the impact shows the burst (v1.5: ~40 px at 30 m, glow 0.000 in V3). Mix-blend (_hot), never white.
			var flash := _part(root, id, _sphere(1.0), _hot_mat(color, 3), g + Vector3(0, 0.9, 0), [0.02, 0.5, 0.3])
			flash.s0 = Vector3.ONE * 0.6; flash.s1 = Vector3.ONE * 1.5 * GROUND_FX_K; flash.s_time = 0.12; flash.a_max = 0.8
		"chainspark":
			var fl := _part(root, id, _sphere(1.0), _mat(color, 3.0, 5), pos, [0.01, 0.08, 0.22])
			fl.scale = Vector3.ONE * 1.1
			var m := _mat(color, 3.4, 0); m.set_shader_parameter("use_vc", true)
			var im := ImmediateMesh.new()
			var eye := _eye(caster) if caster else pos + Vector3(0, 2, 6)
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			for k in 10:
				var d := Vector3(_h(pos, k) - 0.5, _h(pos, k + 40) * 0.8, _h(pos, k + 80) - 0.5).normalized()
				AbilityFxLib.strip(im, [Vector3.ZERO, d * (0.5 + 0.9 * _h(pos, k + 120))], pos, eye, 0.03, Color(1, 1, 1, 1).lerp(color, 0.3))
			im.surface_end()
			_part(root, id, im, m, pos, [0.01, 0.1, 0.25])
			_light(root, pos, color, 2.5, 5.0, 0.3)

# --- Vess -------------------------------------------------------------------------------------------------------
static func _emberdash(root: Node, caster: Node3D, from: Vector3, to: Vector3, c: Color) -> void:
	var d := to - from; d.y = 0.0
	var L := maxf(d.length(), 2.0)
	var dir := d.normalized() if d.length() > 0.01 else -caster.global_basis.z
	var mid := from + dir * L * 0.5
	var yaw := atan2(dir.x, dir.z)
	# ground ribbon 0.6 m wide (spec), bright core, ember bands scrolling
	var rib := _part(root, "emberdash", _plane(Vector2(0.6, L)), _mat(c, 3.0, 6), mid + Vector3(0, 0.1, 0), [0.03, 0.6, 0.9])
	rib.rotation.y = yaw
	# a standing heat sheet over the path (1.5 m, bright at the foot) so the trail reads from behind and across the lane
	var sh := _part(root, "emberdash", _quad(Vector2(L, 1.5)), _mat(c, 2.2, 4), mid + Vector3(0, 0.75, 0), [0.03, 0.35, 0.7])
	sh.rotation.y = yaw - PI * 0.5
	# flame cards along the path
	var n := clampi(int(L / 1.6), 3, 10)
	for k in n:
		var pos := from + dir * (L * (k + 0.5) / n)
		var m := _hot_mat(c, 2); m.set_shader_parameter("bill", true)
		var p := _part(root, "emberdash", _quad(Vector2(0.8, 1.4)), m, pos + Vector3(0, 0.7, 0), [0.05, 0.9, 0.6])
		p.delay = 0.04 * k; p.flicker = 0.15
	# burst at the end
	var end := from + dir * L
	var b := _part(root, "emberdash", _sphere(1.0), _mat(c, 2.6, 3), end + Vector3(0, 1.0, 0), [0.02, 0.15, 0.4])
	b.s0 = Vector3.ONE * 0.3; b.s1 = Vector3.ONE * 1.7; b.s_time = 0.3; b.delay = 0.15
	var r := _part(root, "emberdash", _plane(Vector2(2, 2)), _mat(c, 3.0, 1), end + Vector3(0, 0.12, 0), [0.02, 0.1, 0.4])
	r.s0 = Vector3(0.5, 1, 0.5); r.s1 = Vector3(2.6, 1, 2.6); r.s_time = 0.3; r.delay = 0.15
	_light(root, end + Vector3(0, 1.0, 0), c, 3.0, 7.0, 0.7)

static func _cinderbloom(root: Node, caster: Node3D, from: Vector3, to: Vector3, c: Color) -> void:
	# launch flare at the hand
	var f := _part(root, "cinderbloom", _sphere(1.0), _mat(c, 3.0, 5), from, [0.01, 0.06, 0.2])
	f.scale = Vector3.ONE * 0.7
	if _is_player(caster): return   # the player's real lobbed projectile carries the trail and calls hit() on impact
	# bot heroes: a visual lobbed ember from -> to, landing burst = hit()
	var ember := _part(root, "cinderbloom", _sphere(0.3), _mat(c, 3.2, 0), from, [0.01, 9.0, 0.05])
	var flight := clampf(from.distance_to(to) / 26.0, 0.3, 1.4)
	var arc_h := 4.0 * clampf(from.distance_to(to) / 8.0, 0.6, 2.0)
	var step := func(k: float) -> void:
		if is_instance_valid(ember):
			ember.global_position = from.lerp(to, k) + Vector3(0, arc_h * k * (1.0 - k), 0)
			if k > 0.08:
				_trail_dot(root, ember.global_position, c)
	var land := func() -> void:
		if is_instance_valid(ember):
			ember.queue_free()
		hit("cinderbloom", to, c, caster)
	var tw := ember.create_tween()
	tw.tween_method(step, 0.0, 1.0, flight)
	tw.tween_callback(land)

static func _trail_dot(root: Node, pos: Vector3, c: Color) -> void:
	# round 6: bigger and longer-lived dots (0.26 -> 0.34 m, 0.55 -> 0.8 s) so the ember leaves a ~1.2 m trail in stills
	var p := _part(root, "cinderbloom", _sphere(0.34), _hot_mat(c, 5), pos, [0.01, 0.2, 0.6])
	p.s0 = Vector3.ONE; p.s1 = Vector3.ONE * 0.35; p.s_time = 0.8

static func _ashward(root: Node, caster: Node3D, c: Color) -> void:
	var dur := 4.0
	var chest := Vector3(0, 1.05, 0)
	# Round 6 (spec SIDE A 2 item 1, MUST 3): a tinted RIM on the hero, never a white bubble. v1.5 was an additive
	# fresnel shell (energy 1.2, pale blue): 7.5 % of V4 pure white, 25.4 % in V7 with the camera at its edge.
	# Real game: shields and buffs are thin coloured rims on the hero and the fight stays visible (blown-out pixels
	# <= 1.2 % of any reference frame). Now: mix-blend (not additive), saturated amber (_hot), interior alpha 0.06,
	# gone while the camera is inside or within 1 m of the shell; no ground ring; a small warm light, no wash.
	var shell := _part(root, "ashward", _sphere(1.0), _mat(_hot(c), 1.0, 7, false), caster.global_position + chest, [0.05, dur - 0.5, 0.45])
	shell.follow = caster; shell.offset = chest; shell.a_max = 0.85; shell.cam_clear = 1.0
	shell.mat.set_shader_parameter("inner_a", 0.06)
	shell.s0 = Vector3(0.45, 0.8, 0.45); shell.s1 = Vector3(0.66, 1.08, 0.66); shell.s_time = 0.2
	# ash swirl: 8 small ember cards orbiting at 1.0 m (mix-blend, saturated: they tint, never go white); the pivot
	# carries no mesh any more (v1.5 drew a 2 m additive ground ring = the ground wash under the hero)
	var pivot := _part(root, "ashward", null, null, caster.global_position + Vector3(0, 0.08, 0), [0.05, dur - 0.5, 0.45])
	pivot.follow = caster; pivot.offset = Vector3(0, 0.08, 0); pivot.spin = 2.4
	pivot.scale = Vector3(2.0, 1, 2.0)
	var ash := _hot(c).lerp(Color(0.55, 0.5, 0.48), 0.35)
	for k in 8:
		var ang := TAU * k / 8.0
		var m := _mat(ash, 1.0, 2, false); m.set_shader_parameter("bill", true)
		var card := FxPart.new()
		card.fx_id = "ashward"; card.mesh = _quad(Vector2(0.45, 0.8)); card.mat = m; card.material_override = m
		card.fade_in = 0.1; card.hold = dur - 0.6; card.fade_out = 0.45; card.flicker = 0.25; card.a_max = 0.75
		pivot.add_child(card)
		card.position = Vector3(cos(ang) * 0.5, (0.15 + 1.1 * fmod(k * 0.37, 1.0)) , sin(ang) * 0.5)   # pivot is x2 wide -> 1.0 m
	_light(root, caster.global_position + chest, c, 0.7, 3.5, dur)
	# round 7 (spec SIDE A 2 item 4, BUILDER 6's question): a thin amber ring on the ground at cast, radius 2.2 m,
	# ~0.12 m band, alpha 0.5, fades over 0.6 s, mix blend (never a ground wash), no light. Stays where it was cast.
	var ring := _part(root, "ashward", _plane(Vector2(4.4, 4.4)), _mat(_hot(c), 1.0, 1, false), caster.global_position + Vector3(0, 0.06, 0), [0.02, 0.0, 0.6])
	ring.a_max = 0.5
	ring.mat.set_shader_parameter("inner", 0.96)
	ring.set_meta("ground_ring", true)

static func _pyreclaim(root: Node, caster: Node3D, from: Vector3, c: Color) -> void:
	var g := Vector3(caster.global_position.x, caster.global_position.y, caster.global_position.z)
	var ring := _part(root, "pyreclaim", _plane(Vector2(2, 2)), _mat(c, 3.4, 1), g + Vector3(0, 0.15, 0), [0.02, 0.35, 0.6])
	ring.s0 = Vector3(0.5, 1, 0.5); ring.s1 = Vector3(8.0, 1, 8.0); ring.s_time = 0.5
	ring.mat.set_shader_parameter("inner", 0.86)
	# a standing ring wall that rides out with the ground ring
	var wall := CylinderMesh.new(); wall.top_radius = 1.0; wall.bottom_radius = 1.0; wall.height = 1.6; wall.cap_top = false; wall.cap_bottom = false
	var w := _part(root, "pyreclaim", wall, _mat(c, 2.2, 4), g + Vector3(0, 0.8, 0), [0.02, 0.3, 0.5])
	w.s0 = Vector3(0.5, 1, 0.5); w.s1 = Vector3(8.0, 1, 8.0); w.s_time = 0.5
	# flame column 6 m
	var col := CylinderMesh.new(); col.top_radius = 0.5; col.bottom_radius = 1.4; col.height = 6.0; col.cap_top = false; col.cap_bottom = false
	var cl := _part(root, "pyreclaim", col, _mat(c, 2.8, 4), g + Vector3(0, 3.0, 0), [0.04, 0.6, 0.8])
	cl.s0 = Vector3(1, 0.15, 1); cl.s1 = Vector3.ONE; cl.s_time = 0.25
	_flame_cards(root, "pyreclaim", g, 5.5, 12, c, [0.1, 0.6, 0.6], Vector2(1.2, 2.0), 0.15)
	var sc := _part(root, "pyreclaim", _plane(Vector2(2, 2)), _mat(Color(0.05, 0.03, 0.02), 1.0, 1, false), g + Vector3(0, 0.06, 0), [0.3, 1.8, 1.2])
	sc.scale = Vector3(7.0, 1, 7.0); sc.a_max = 0.55
	sc.mat.set_shader_parameter("inner", 0.35)
	_light(root, g + Vector3(0, 2.0, 0), c, 6.0, 14.0, 1.0)
	# the ring it leaves keeps burning (ember band + a crown of flames at 8 m) for ~2.5 s
	var band := _part(root, "pyreclaim", _plane(Vector2(2, 2)), _hot_mat(c, 1), g + Vector3(0, 0.1, 0), [0.15, 2.2, 0.6])
	band.scale = Vector3(8.0, 1, 8.0); band.delay = 0.4; band.a_max = 0.9
	band.mat.set_shader_parameter("inner", 0.9)
	for k in 22:
		var ang := TAU * (k + 0.4 * _h(g, k)) / 22.0
		var pos := g + Vector3(cos(ang) * 8.0, 0.8, sin(ang) * 8.0)
		var m := _hot_mat(c, 2); m.set_shader_parameter("bill", true)
		var p := _part(root, "pyreclaim", _quad(Vector2(0.9, 1.6) * (0.8 + 0.4 * _h(g, k + 7))), m, pos, [0.12, 2.0, 0.6])
		p.delay = 0.4 + 0.1 * _h(g, k + 3); p.flicker = 0.15

# --- Sable ------------------------------------------------------------------------------------------------------
static func _arcstep(root: Node, caster: Node3D, from: Vector3, to: Vector3, c: Color) -> void:
	# afterimage where the caster stood (a translucent 1.8 m silhouette shell)
	var cap := CapsuleMesh.new(); cap.radius = 0.4; cap.height = 1.85
	var ghost := _part(root, "arcstep", cap, _mat(c, 2.4, 3), Vector3(from.x, from.y, from.z), [0.01, 0.2, 0.5])
	if from.y > caster.global_position.y + 0.5: ghost.global_position = from - Vector3(0, 0.1, 0)
	else: ghost.global_position = from + Vector3(0, 0.92, 0)
	# crack line to the landing
	bolt(caster, "arcstep", ghost.global_position, to, c, 1.5)
	# shock ring + flash where it lands
	var g := Vector3(to.x, caster.global_position.y, to.z) if to.y - caster.global_position.y < 2.5 else to - Vector3(0, 1.0, 0)
	var ring := _part(root, "arcstep", _plane(Vector2(2, 2)), _mat(c, 3.2, 1), g + Vector3(0, 0.12, 0), [0.01, 0.15, 0.45])
	ring.s0 = Vector3(0.5, 1, 0.5); ring.s1 = Vector3(4.0, 1, 4.0); ring.s_time = 0.3
	var fl := _part(root, "arcstep", _sphere(1.0), _mat(c, 2.6, 3), g + Vector3(0, 1.0, 0), [0.01, 0.15, 0.35])
	fl.s0 = Vector3.ONE * 0.4; fl.s1 = Vector3.ONE * 1.8; fl.s_time = 0.25
	_light(root, g + Vector3(0, 1.0, 0), c, 3.0, 7.0, 0.5)

static func _capacitor(root: Node, caster: Node3D, c: Color) -> void:
	var dur := 5.0
	var ct = caster.get("_capacitor_t")
	if ct is float and ct > 0.5: dur = ct
	var chest := Vector3(0, 1.15, 0)
	# charge-up shock sphere (0.6 s) so the cast reads at range, then arcs crawl over the arms/gun for the buff
	var s := _part(root, "capacitor", _sphere(1.0), _mat(c, 2.6, 3), caster.global_position + chest, [0.02, 0.3, 0.35])
	s.follow = caster; s.offset = chest
	s.s0 = Vector3.ONE * 0.5; s.s1 = Vector3(2.1, 2.3, 2.1); s.s_time = 0.25
	var ring := _part(root, "capacitor", _plane(Vector2(2, 2)), _mat(c, 3.0, 1), caster.global_position + Vector3(0, 0.1, 0), [0.01, 0.2, 0.4])
	ring.s0 = Vector3(0.5, 1, 0.5); ring.s1 = Vector3(3.2, 1, 3.2); ring.s_time = 0.3
	var aura := CylinderMesh.new(); aura.top_radius = 0.75; aura.bottom_radius = 0.9; aura.height = 2.2; aura.cap_top = false; aura.cap_bottom = false
	var au := _part(root, "capacitor", aura, _mat(c, 1.4, 4), caster.global_position + Vector3(0, 1.1, 0), [0.1, dur - 0.5, 0.4])
	au.follow = caster; au.offset = Vector3(0, 1.1, 0); au.a_max = 0.55; au.flicker = 0.3
	var m := _hot_mat(c, 0); m.set_shader_parameter("use_vc", true)
	var cr := _part(root, "capacitor", ImmediateMesh.new(), m, caster.global_position + chest, [0.02, dur - 0.3, 0.3])
	cr.follow = caster; cr.offset = chest; cr.jag = true; cr.jag_r = 0.55; cr.jag_col = Color(1, 1, 1)
	cr.jag_hw = 0.04
	_light(root, caster.global_position + chest, c, 1.6, 5.0, dur)

static func _thunderhead(root: Node, caster: Node3D, center: Vector3, c: Color) -> void:
	var life := 0.6 + 6 * 0.35 + 0.3
	var top := center + Vector3(0, 9.0, 0)
	var cloud := _part(root, "thunderhead", _sphere(1.0), _mat(Color(0.12, 0.14, 0.2), 1.0, 0, false), top, [0.25, life - 0.25, 0.8])
	cloud.scale = Vector3(7.5, 1.3, 7.5); cloud.a_max = 0.8
	var under := _part(root, "thunderhead", _plane(Vector2(2, 2)), _hot_mat(c, 5), top - Vector3(0, 1.0, 0), [0.3, life - 0.3, 0.8])
	under.scale = Vector3(6.5, 1, 6.5); under.flicker = 0.5
	var shadow := _part(root, "thunderhead", _plane(Vector2(2, 2)), _mat(Color(0.02, 0.03, 0.06), 1.0, 5, false), center + Vector3(0, 0.08, 0), [0.3, life - 0.3, 0.6])
	shadow.scale = Vector3(8.0, 1, 8.0); shadow.a_max = 0.45
	for k in 6:
		var t := 0.6 + k * 0.35
		var ang := TAU * _h(center, k)
		var rr := 5.0 * sqrt(_h(center, k + 50))
		var g := center + Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
		bolt(caster, "thunderhead", top + Vector3(cos(ang) * rr * 0.5, -0.8, sin(ang) * rr * 0.5), g, c, 2.2, t)
		var sc := _part(root, "thunderhead", _plane(Vector2(2, 2)), _mat(Color(0.03, 0.03, 0.04), 1.0, 1, false), g + Vector3(0, 0.07, 0), [0.05, 1.8, 1.2])
		sc.delay = t; sc.scale = Vector3(1.4, 1, 1.4) * GROUND_FX_K; sc.a_max = 0.7
		sc.mat.set_shader_parameter("inner", 0.3)
		var gl := _part(root, "thunderhead", _plane(Vector2(2, 2)), _hot_mat(c, 1), g + Vector3(0, 0.09, 0), [0.03, 1.4, 0.8])
		gl.delay = t; gl.scale = Vector3(1.9, 1, 1.9) * GROUND_FX_K; gl.a_max = 0.9
		gl.mat.set_shader_parameter("inner", 0.72)
		var col := CylinderMesh.new(); col.top_radius = 0.35 * GROUND_FX_K; col.bottom_radius = 0.55 * GROUND_FX_K; col.height = 3.0 * GROUND_FX_K; col.cap_top = false; col.cap_bottom = false
		var sm := _part(root, "thunderhead", col, _hot_mat(c, 4), g + Vector3(0, 1.5 * GROUND_FX_K, 0), [0.02, 0.5, 0.6])
		sm.delay = t; sm.a_max = 0.8
		var fl := _part(root, "thunderhead", _sphere(1.0), _mat(c, 3.0, 5), g + Vector3(0, 0.6, 0), [0.01, 0.06, 0.2])
		fl.delay = t; fl.scale = Vector3.ONE * 1.3 * GROUND_FX_K
