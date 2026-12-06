extends Node3D
class_name CharModel
# LANEBREAK — animated character model built from Quaternius' CC0 "Universal Animation Library"
# mannequin (assets/models/UAL1_Standard.glb, + slide clips from UAL2). Tinted per hero / team,
# with a code-built gun in the right hand. See CREDITS.md.

const UAL1 := preload("res://assets/models/UAL1_Standard.glb")
const UAL2 := preload("res://assets/models/UAL2_Standard.glb")

static var _extra_lib: AnimationLibrary = null

var anim: AnimationPlayer
var skel: Skeleton3D
var mesh: MeshInstance3D
var _cur := ""
var _lock_t := 0.0     # one-shot clip playing (shoot, hit) — don't override
var gun: Node3D
var muzzle_tip: Node3D

func build(body: Color, joints: Color, team_col: Color, scale_m := 1.0, with_gun := true, gun_len := 0.55) -> void:
	var inst := UAL1.instantiate()
	add_child(inst)
	inst.rotation.y = PI       # glTF faces +Z, our units face -Z
	inst.scale = Vector3.ONE * scale_m
	anim = _find(inst, "AnimationPlayer") as AnimationPlayer
	skel = _find(inst, "Skeleton3D") as Skeleton3D
	mesh = _find_mesh(inst)
	if mesh:
		var m0 := StandardMaterial3D.new()
		m0.albedo_color = body
		m0.roughness = 0.55
		m0.metallic = 0.1
		m0.rim_enabled = true
		m0.rim = 0.35
		m0.rim_tint = 0.6
		m0.emission_enabled = true
		m0.emission = team_col * 0.10
		var m1 := StandardMaterial3D.new()
		m1.albedo_color = joints
		m1.roughness = 0.4
		m1.metallic = 0.4
		m1.emission_enabled = true
		m1.emission = team_col
		m1.emission_energy_multiplier = 0.55
		for s in mesh.mesh.get_surface_count():
			var nm := str(mesh.mesh.surface_get_material(s).resource_name) if mesh.mesh.surface_get_material(s) else ""
			mesh.set_surface_override_material(s, m1 if nm.contains("Joint") else m0)
	if anim:
		for n in anim.get_animation_list():
			if n.contains("Loop"):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_add_extra_clips()
	if with_gun and skel:
		var ba := BoneAttachment3D.new()
		ba.bone_name = "hand_r"
		skel.add_child(ba)
		gun = Node3D.new()
		ba.add_child(gun)
		var body_m := StandardMaterial3D.new()
		body_m.albedo_color = Color(0.13, 0.13, 0.15); body_m.metallic = 0.8; body_m.roughness = 0.35
		var acc := StandardMaterial3D.new()
		acc.albedo_color = team_col; acc.emission_enabled = true; acc.emission = team_col; acc.emission_energy_multiplier = 1.4
		var b := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.07, 0.11, gun_len)
		b.mesh = bm; b.material_override = body_m
		gun.add_child(b)
		var strip := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(0.075, 0.02, gun_len * 0.7)
		strip.mesh = sm; strip.material_override = acc; strip.position = Vector3(0, 0.065, 0)
		gun.add_child(strip)
		var grip := MeshInstance3D.new(); var gm := BoxMesh.new(); gm.size = Vector3(0.06, 0.14, 0.07)
		grip.mesh = gm; grip.material_override = body_m; grip.position = Vector3(0, -0.09, -gun_len*0.25)
		gun.add_child(grip)
		# orient the barrel along the hand's pointing axis (UAL rig: fingers along +Y of hand_r)
		gun.rotation_degrees = Vector3(-90, 0, 0)
		gun.position = Vector3(0.0, 0.10, 0.03)
		muzzle_tip = Node3D.new()
		muzzle_tip.position = Vector3(0, 0, gun_len * 0.55)
		gun.add_child(muzzle_tip)
	play("Idle_Loop")

func _add_extra_clips() -> void:
	if _extra_lib == null:
		_extra_lib = AnimationLibrary.new()
		var i2 := UAL2.instantiate()
		var ap2 := _find(i2, "AnimationPlayer") as AnimationPlayer
		if ap2:
			for n in ["Slide_Loop", "Slide_Start", "Hit_Knockback", "NinjaJump_Start", "Zombie_Walk_Fwd_Loop", "Zombie_Idle_Loop", "Zombie_Scratch", "Sword_Regular_A"]:
				var src: String = n if ap2.has_animation(n) else n.trim_suffix("_Loop")
				if ap2.has_animation(src):
					var a: Animation = ap2.get_animation(src).duplicate()
					if n.contains("Loop"): a.loop_mode = Animation.LOOP_LINEAR
					_extra_lib.add_animation(n.trim_suffix("_Loop"), a)
		i2.free()
	if not anim.has_animation_library("x"):
		anim.add_animation_library("x", _extra_lib)

# Godot's importer strips "_Loop" from clip names (and sets loop mode), so resolve both spellings.
func _resolve(n: String) -> String:
	var b := n.trim_suffix("_Loop")
	for c: String in [n, b, "x/" + n, "x/" + b]:
		if anim.has_animation(c): return c
	return ""

func play(n: String, blend := 0.15, speed := 1.0) -> void:
	if anim == null: return
	if _lock_t > 0.0 and not n.begins_with("Death"): return
	var full := _resolve(n)
	if full == "": return
	if full == _cur:
		anim.speed_scale = speed
		return
	_cur = full
	anim.play(full, blend)
	anim.speed_scale = speed

var style := ""   # "" = gunner, "zombie" = jungle creature

func one_shot(n: String, dur := 0.25) -> void:
	if anim == null: return
	n = _resolve(n)
	if n == "": return
	_cur = n
	anim.play(n, 0.05)
	anim.speed_scale = 1.0
	_lock_t = dur

func locomotion(horiz_speed: float, on_floor: bool, sliding := false, sprint_speed := 8.0, firing := false, dashing := false) -> void:
	if style == "zombie":
		play("Zombie_Walk_Fwd_Loop" if horiz_speed > 0.4 else "Zombie_Idle_Loop", 0.2, clampf(horiz_speed / 2.5, 0.8, 2.0))
		return
	if dashing:
		# spec MAIN 1.4: the dash snaps into the sprint clip (arms pumping close to the body, gun lowered), no T-arms
		play("Sprint_Loop", 0.05, 1.4)
		return
	if not on_floor:
		play("Jump_Loop", 0.2)
	elif sliding:
		play("Slide_Loop", 0.1)
	elif horiz_speed > sprint_speed:
		play("Sprint_Loop", 0.2, clampf(horiz_speed / 9.0, 0.8, 1.5))
	elif horiz_speed > 0.6:
		play("Jog_Fwd_Loop", 0.2, clampf(horiz_speed / 5.5, 0.7, 1.6))
	else:
		play("Pistol_Aim_Neutral" if firing else "Pistol_Idle_Loop", 0.2)

# round 5 Interface 3 (spec SIDE A 2 item 3): the player camera fades units standing between it and the hero.
# Per-instance transparency multiplies every material (incl. shaders), so no material is swapped.
var _fade_a := 1.0
var _fade_geo: Array = []
func set_fade(a: float) -> void:
	a = clampf(a, 0.0, 1.0)
	if absf(a - _fade_a) < 0.01: return
	_fade_a = a
	if _fade_geo.is_empty() or not is_instance_valid(_fade_geo[0]):
		_fade_geo = find_children("*", "GeometryInstance3D", true, false)
	for g in _fade_geo:
		if is_instance_valid(g): (g as GeometryInstance3D).transparency = 1.0 - a

func fade_alpha() -> float:
	return _fade_a

func _process(delta: float) -> void:
	if _lock_t > 0.0:
		_lock_t -= delta

static func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls: return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r: return r
	return null

static func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).skin != null: return n
	if n is MeshInstance3D: return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r: return r
	return null

# ======================================================================================================
# Round 3 (MAIN 1): clothed heroes + a real gun held forward.
# Bodies: Quaternius "Universal Base Characters" (Superhero_Male/Female_FullBody) + "Modular Character
# Outfits – Fantasy" (Ranger pieces) + hair, all CC0, in assets/models/chars/ (CREDITS.md). They share the
# Universal Animation Library skeleton, so their skinned meshes are re-parented onto this rig's Skeleton3D
# (same approach as our own UNFIRED rig.gd). The gun is built in code from 10-12 parts.
# Real game: clothed heroes with a strong hat/coat silhouette, the gun arm on the crosshair in every lane
# frame (IGN_FhJDzbVRSgE @ 1:50, 2:40; MikaelS_HP8-yBieQK8 @ 8:30).
# ======================================================================================================
const QDIR := "res://assets/models/chars/"
const LOOKS := {
	"vess": {"female": false, "coat": Color("#B4421E"), "dark": Color("#2A2320"), "accent": Color("#FF8A2A"),
		"hood": true, "hair": "", "hair_col": Color(0.12, 0.08, 0.06)},
	"sable": {"female": true, "coat": Color("#2F5D8C"), "dark": Color("#1B2233"), "accent": Color("#6FE0FF"),
		"hood": false, "hair": "Hair_Long", "hair_col": Color(0.86, 0.88, 0.92)},
}
const UPPER := ["spine_02", "spine_03", "neck_01", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
	"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]
const GUNMETAL := Color("#2B2E33")
# round 7 (spec SIDE A 1, MUST 2): the coat albedo is ~0.01 linear (tint x the dark Ranger atlas), so more light
# barely moves it. Every hero outfit / body / hood material gets an emission FLOOR = its own albedo x FLOOR_E, plus a
# back rim; enemy heroes (team != the player's, always Data.RED) a stronger rim and a red emission add.
# Real game: the hero is the brightest, most saturated thing in the over-shoulder frame, herocheck ratio 0.70-1.15
# (IGN_FhJDzbVRSgE @ 0:50, 1:50, 3:00, measured in round 5). Enemy red: [design] readability at 25 m, not a reference feature.
const FLOOR_E := 0.45
const HERO_RIM := 0.6
const HERO_RIM_TINT := 0.35
const ENEMY_RIM := 0.9
const ENEMY_RIM_TINT := 0.0
const ENEMY_EMIT := Color("#FF5A4A")
const ENEMY_EMIT_E := 0.12
const GRUNT_FLOOR := 0.30
var enemy_look := false
var floor_n := 0       # materials that got the floor (selftest: N of N)
var floor_of := 0      # hero materials that should carry it

func _floor(m: BaseMaterial3D, col: Color) -> void:
	floor_of += 1
	m.emission_enabled = true
	m.emission = col + ENEMY_EMIT * (ENEMY_EMIT_E / FLOOR_E) if enemy_look else col
	m.emission_energy_multiplier = FLOOR_E
	m.rim_enabled = true
	m.rim = ENEMY_RIM if enemy_look else HERO_RIM
	m.rim_tint = ENEMY_RIM_TINT if enemy_look else HERO_RIM_TINT
	m.set_meta("floor", FLOOR_E)
	floor_n += 1

# selftest helper: how many hero materials carry the floor (emission on, energy FLOOR_E, meta set) out of all of them
func floor_report() -> Dictionary:
	var n := 0
	var of := 0
	for c in (skel.find_children("*", "MeshInstance3D", true, false) if skel else []):
		var mi := c as MeshInstance3D
		if mi.mesh == null or not mi.has_meta("hero_part"): continue
		for si in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(si)
			if m == null: continue
			of += 1
			if m is BaseMaterial3D and (m as BaseMaterial3D).emission_enabled and absf((m as BaseMaterial3D).emission_energy_multiplier - FLOOR_E) < 0.001 and m.has_meta("floor"): n += 1
			elif m is ShaderMaterial and absf(float((m as ShaderMaterial).get_shader_parameter("floor_e")) - FLOOR_E) < 0.001: n += 1
	return {"n": n, "of": of, "enemy": enemy_look}

var hero_look := ""
var aim_target := Vector3.ZERO    # world point the gun points at (set by player.gd / bot_hero.gd every frame)
var aim_on := true                # upper body in the aim pose (false: out-of-combat sprint lowers the gun)
var aim_pitch := 0.0              # camera pitch (rad); the spine follows x0.6 through the Up/Down aim clips
var aim_w := 1.0
var _aim_mod: SkeletonModifier3D
var _aim_bones: Array = []        # bone indices of UPPER (+ right-hand fingers)
var _aim_rot := {}                # "N"/"U"/"D" -> Array[Quaternion] per _aim_bones
var _gun_len := 0.45
var _hand_r := -1
var _hand_l := -1
var measure := false              # selftest: record the rendered (post-modifier) wrist distance each frame
var wrist_axis := 0.0
var hand_r_local := Vector3.ZERO
var head_top_w := Vector3.ZERO     # rendered head top (Head bone after the aim modifier + 0.24 m), ruler
var reload_p := -1.0               # reload progress 0..1 (player sets it), -1 = not reloading
var _reload_anim: Animation
var _reload_tracks: Array = []
var low_ready := false            # dash / airborne sprint: gun lowered, arms tucked (spec MAIN 1.4)
var gun_holder: Node3D            # world-placed each frame by the aim modifier

class AimMod extends SkeletonModifier3D:
	var cm: Node
	func _process_modification_with_delta(delta: float) -> void:
		if cm: cm._apply_aim(delta)

func build_hero(id: String, team_col: Color, mark_col: Color) -> void:
	hero_look = id
	var L: Dictionary = LOOKS.get(id, LOOKS["vess"])
	enemy_look = team_col.is_equal_approx(Data.team_color(Data.RED))   # the player is always Data.BLUE
	build(L.coat, L.dark, team_col, 1.0, false)
	if skel == null: return
	if mesh: mesh.visible = false
	# round 4 (spec SIDE A 1a): the base body pokes through the coat at the shoulder blades (the ~120x85 px salmon
	# patch on V2/V4/V5/V7, confirmed by tinting it green in a one-frame probe). Below the neck it is now exactly
	# the coat's flat colour, so where it pokes through it reads as coat (bare arms become coat sleeves).
	under_col = coat_flat(L.coat)
	_q_body(L.female, L.hair, L.hair_col)
	var pre := "Female_Ranger_" if L.female else "Male_Ranger_"
	var parts := ["Body", "Legs", "Feet", "Arms_Bracer", "Acc_Pauldron", "Belt"]
	if L.hood: parts.append("Head_Hood")
	_q_outfit("%soutfits/%s.gltf" % [QDIR, pre.trim_suffix("_")], parts, L)
	# team mark: a glowing band on the right shoulder (ally #4FB3FF / enemy #FF6658); the overhead bar also carries it
	var band := MeshInstance3D.new(); var bm := TorusMesh.new(); bm.inner_radius = 0.066; bm.outer_radius = 0.084
	bm.rings = 16; bm.ring_segments = 6
	band.mesh = bm
	var mm := StandardMaterial3D.new(); mm.albedo_color = mark_col.darkened(0.25); mm.emission_enabled = true
	mm.emission = mark_col; mm.emission_energy_multiplier = 0.45; mm.roughness = 0.5
	band.material_override = mm
	# an armband around each upper arm (the bone runs along its local Y), not a loose slab on the shoulder
	for bn in ["upperarm_r", "upperarm_l"]:
		if skel.find_bone(bn) < 0: continue
		var ba := BoneAttachment3D.new(); ba.bone_name = bn
		skel.add_child(ba)
		var bd: MeshInstance3D = band if bn == "upperarm_r" else band.duplicate()
		bd.position = Vector3(0, 0.11, 0)     # bones run along their local +Y: the ring sits 11 cm down the arm
		ba.add_child(bd)
	_build_gun(id, L)
	_setup_aim()

# --- bodies -------------------------------------------------------------------------------------------
func _q_load(path: String) -> Node:
	if not ResourceLoader.exists(path): return null
	var ps: PackedScene = load(path)
	return ps.instantiate() if ps else null

func _q_body(female: bool, hair: String, hair_col: Color) -> void:
	var q := _q_load(QDIR + ("base/Superhero_Female_FullBody.gltf" if female else "base/Superhero_Male_FullBody.gltf"))
	if q == null: return
	var head_bind := Transform3D.IDENTITY
	var meshes := q.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		var sk: Skin = (m as MeshInstance3D).skin
		if sk:
			for i in sk.get_bind_count():
				if sk.get_bind_name(i) == "Head": head_bind = sk.get_bind_pose(i)
	for m0 in meshes:
		var m := m0 as MeshInstance3D
		var xf := _local_xf(m, q)
		m.get_parent().remove_child(m); m.owner = null
		_tint_surfaces(m, Color(1, 1, 1), hair_col)
		if m.skin:
			_shrink_under(m)
			_undershirt(m)
			skel.add_child(m); m.transform = Transform3D.IDENTITY; m.skeleton = NodePath("..")
		else:
			_head_attach(m, head_bind * xf)
	q.free()
	if hair != "":
		var hq := _q_load(QDIR + "hair/%s.gltf" % hair)
		if hq:
			for m0 in hq.find_children("*", "MeshInstance3D", true, false):
				var m := m0 as MeshInstance3D
				var xf2 := _local_xf(m, hq)
				m.get_parent().remove_child(m); m.owner = null
				_tint_surfaces(m, hair_col, hair_col)
				if m.skin:
					skel.add_child(m); m.transform = Transform3D.IDENTITY; m.skeleton = NodePath("..")
				else:
					_head_attach(m, head_bind * xf2)
			hq.free()

# The muscular base body pokes through the Ranger tunic (pale skin patches on the back in look render 2), so below
# the neck its skin becomes a dark undershirt (and gloves): a shader by model-space height, face/hair untouched.
const UNDER_SHADER := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 under : source_color = vec4(0.12, 0.11, 0.1, 1.0);
uniform float neck_y = 1.48;
uniform bool has_tex = true;
uniform vec4 floor_col : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float floor_e = 0.0;
uniform float rim_amt = 0.0;
uniform float rim_tint_amt = 0.5;
varying float my;
void vertex() { my = VERTEX.y; }
void fragment() {
	vec3 c = has_tex ? texture(tex, UV).rgb : vec3(0.8, 0.65, 0.55);
	float k = smoothstep(neck_y - 0.03, neck_y + 0.03, my);
	ALBEDO = mix(under.rgb, c, k);
	ROUGHNESS = mix(0.75, 0.6, k);
	EMISSION = floor_col.rgb * floor_e * (1.0 - k);
	RIM = rim_amt * (1.0 - k);
	RIM_TINT = rim_tint_amt;
}
"""
var under_col := Color(0.12, 0.11, 0.1)

# round 5 (spec SIDE A 1a): the coat-coloured under-body still poked through the Ranger coat on the back and the upper
# arms (green probe ~ a 110 x 90 px blob, black under fire light in V5). Every base-body vertex is moved inward along
# its normal by UNDER_SHRINK x (its skin weight on the bones the outfit covers): torso, upper arms, legs sink inside
# the coat; hands (hand_*, fingers), neck and head have weight 0 there and stay exactly where they were. Done once per
# source mesh (cached), so a hero build costs one pass over the vertices.
const UNDER_SHRINK := 0.06
# factor x UNDER_SHRINK = metres inward: the torso is deep (1.5 = 9 cm), limbs are thin (arms 0.8 = 4.8 cm, so they
# never turn inside out); the probe (5 back views, Vess + Sable) picked these
const SHRINK_BONES := {"pelvis": 1.5, "spine_01": 1.5, "spine_02": 1.5, "spine_03": 1.5, "clavicle_l": 1.2,
	"clavicle_r": 1.2, "upperarm_l": 0.8, "upperarm_r": 0.8, "lowerarm_l": 0.8, "lowerarm_r": 0.8, "thigh_l": 1.0,
	"thigh_r": 1.0, "calf_l": 0.8, "calf_r": 0.8}
static var _shrunk := {}
var shrink_amount := UNDER_SHRINK   # probe/selftest may change it before build_hero

func _shrink_under(m: MeshInstance3D) -> void:
	var am := m.mesh as ArrayMesh
	var sk := m.skin
	if am == null or sk == null or shrink_amount <= 0.0: return
	if DisplayServer.get_name() == "headless": return   # no picture there, and the dummy renderer rejects the arrays
	var key := "%d:%.4f" % [am.get_instance_id(), shrink_amount]
	if _shrunk.has(key):
		m.mesh = _shrunk[key]; return
	var f := PackedFloat32Array(); f.resize(sk.get_bind_count())
	for i in sk.get_bind_count():
		var bn := String(sk.get_bind_name(i))
		f[i] = float(SHRINK_BONES.get(bn, 0.0))
	var out := ArrayMesh.new()
	var moved := 0
	for si in am.get_surface_count():
		var arr := am.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n = arr[Mesh.ARRAY_NORMAL]
		var b = arr[Mesh.ARRAY_BONES]
		var w = arr[Mesh.ARRAY_WEIGHTS]
		# round 6 (spec SIDE A 2 item 2): keep the source surface's custom-channel formats and the 8-weights flag.
		# With fl = 0 the real renderer reads custom0..3 as RGBA8 and wants PackedByteArray, so every rendered run of
		# v1.5 logged 'Invalid array format for surface' 5x and kept the UNSHRUNK body (Vess's back showed through).
		var fmt := am.surface_get_format(si)
		var custom_bits := 0
		for ch in 4:
			custom_bits |= fmt & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + ch * Mesh.ARRAY_FORMAT_CUSTOM_BITS))
		var fl := custom_bits | (fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		var bsa := am.surface_get_blend_shape_arrays(si)
		if si == 0:
			out.blend_shape_mode = am.blend_shape_mode
			for bi2 in am.get_blend_shape_count():
				out.add_blend_shape(am.get_blend_shape_name(bi2))
		if bsa.size() != out.get_blend_shape_count(): bsa = []
		if n is PackedVector3Array and n.size() == v.size() and b != null and w != null and b.size() > 0 and v.size() > 0:
			var per: int = b.size() / v.size()
			if per == 8: fl |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			for vi in v.size():
				var s := 0.0
				for k in per:
					var bi: int = b[vi * per + k]
					if bi >= 0 and bi < f.size(): s += f[bi] * w[vi * per + k]
				if s > 0.001:
					v[vi] -= n[vi] * shrink_amount * minf(s, 1.5); moved += 1
			arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(am.surface_get_primitive_type(si), arr, bsa, {}, fl)
		if out.get_surface_count() != si + 1:
			# the headless (dummy) renderer hands back arrays it will not take again: keep the source mesh there
			_shrunk[key] = am
			return
		out.surface_set_material(si, am.surface_get_material(si))
		out.surface_set_name(si, am.surface_get_name(si))
	_shrunk[key] = out
	m.mesh = out

func _undershirt(m: MeshInstance3D) -> void:
	var nb := skel.find_bone("neck_01")
	var neck_y := (skel.get_bone_global_rest(nb).origin.y if nb >= 0 else 1.45) + 0.02
	for si in m.mesh.get_surface_count():
		var src := m.get_active_material(si)
		var sn := String(src.resource_name) if src else ""
		if sn.contains("Hair") or sn.contains("Eye"): continue
		var sm := ShaderMaterial.new()
		sm.shader = Shader.new(); sm.shader.code = UNDER_SHADER
		var bt: Texture2D = (src as BaseMaterial3D).albedo_texture if src is BaseMaterial3D else null
		sm.set_shader_parameter("has_tex", bt != null)
		if bt: sm.set_shader_parameter("tex", bt)
		sm.set_shader_parameter("under", under_col)
		sm.set_shader_parameter("neck_y", neck_y)
		if hero_look != "":   # round 7 floor (only heroes; grunts never use this shader)
			floor_of += 1; floor_n += 1
			sm.set_shader_parameter("floor_col", under_col + ENEMY_EMIT * (ENEMY_EMIT_E / FLOOR_E) if enemy_look else under_col)
			sm.set_shader_parameter("floor_e", FLOOR_E)
			sm.set_shader_parameter("rim_amt", ENEMY_RIM if enemy_look else HERO_RIM)
			sm.set_shader_parameter("rim_tint_amt", ENEMY_RIM_TINT if enemy_look else HERO_RIM_TINT)
			m.set_meta("hero_part", true)
		m.set_surface_override_material(si, sm)

func _q_outfit(path: String, parts: Array, L: Dictionary) -> void:
	var q := _q_load(path)
	if q == null: return
	var none := StandardMaterial3D.new()
	none.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; none.albedo_color = Color(0, 0, 0, 0)
	for m0 in q.find_children("*", "MeshInstance3D", true, false):
		var m := m0 as MeshInstance3D
		var nm := String(m.name)
		var hit := ""
		for pt in parts:
			if nm.ends_with(pt) or nm.contains("_" + pt): hit = pt
		if hit == "" or m.skin == null: continue
		m.get_parent().remove_child(m); m.owner = null
		var tint: Color = L.coat
		if hit in ["Legs", "Feet", "Arms_Bracer", "Belt"]: tint = L.dark
		if hit == "Acc_Pauldron": tint = L.dark.lerp(L.coat, 0.2).darkened(0.2)
		if hit == "Head_Hood": tint = L.coat.darkened(0.15)
		for si in m.mesh.get_surface_count():
			var src := m.get_active_material(si)
			var sn := String(src.resource_name) if src else ""
			if sn.contains("Regular"):
				# the outfit's bare-skin parts: an undershirt in the hero's dark colour (left see-through in the first
				# look render, the base body's pale suit texture showed through as patches on the back)
				var us := StandardMaterial3D.new(); us.albedo_color = L.dark.lightened(0.12); us.roughness = 0.9
				us.grow = true; us.grow_amount = 0.012
				_floor(us, us.albedo_color)
				m.set_surface_override_material(si, us); continue
			if src is BaseMaterial3D:
				var d := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
				d.albedo_color = tint.lightened(0.25)
				if hit in ["Body", "Head_Hood"]:
					# round 4 (spec SIDE A 1a): the Ranger atlas has pale grey-white patches inside the coat islands; tinted
					# they showed as a ~120x85 px salmon patch on Vess's back (V2/V4/V5/V7). Coat + hood are now one flat
					# colour = the tint x the atlas' mean coat-cloth colour (linear), so the coat reads exactly as before
					# minus the patches; folds stay from the normal + ORM maps.
					d.albedo_texture = null
					d.albedo_color = coat_flat(tint)
				d.rim_enabled = true; d.rim = 0.3; d.rim_tint = 0.6
				d.grow = true; d.grow_amount = 0.02 if hit != "Head_Hood" else 0.03   # outfits fit a slimmer base than the hero body
				# round 7 floor: own albedo for the flat coat / hood, tint x coat_flat for the textured pieces
				_floor(d, d.albedo_color if d.albedo_texture == null else coat_flat(tint))
				m.set_surface_override_material(si, d)
		m.set_meta("hero_part", true)
		skel.add_child(m); m.transform = Transform3D.IDENTITY; m.skeleton = NodePath("..")
	q.free()

# --- lane grunts + jungle creatures (round 4, spec SIDE A 1b) ------------------------------------------
# Real game: lane units are small, dark-bodied and carry ONE bright team-coloured light (IGN_FhJDzbVRSgE @ 3:00).
# Ours (own design): dark cloth body, a round iron helmet with a glowing visor slit in the team colour, two iron
# shoulder plates, a short rifle for ranged ones. Jungle creatures: hunched, moss-green, two yellow eyes.
const GRUNT_CLOTH := Color("#2B2F38")
const GRUNT_IRON := Color("#3A3F4A")
const GRUNT_LIGHT := {0: Color("#4FB3FF"), 1: Color("#FF6658")}   # Data.BLUE / Data.RED
const MOSS := Color("#5C6B3A")
const EYE_YELLOW := Color("#E6C84F")
var parts := {}   # name -> Node3D (selftest: "Helmet", "PlateL", "PlateR", "TeamLight", "EyeL", "EyeR")

func _mat(c: Color, metal := 0.0, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.metallic = metal; m.roughness = rough
	return m

func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.emission_enabled = true; m.emission = c
	m.emission_energy_multiplier = energy; m.roughness = 0.4
	return m

func _no_glow() -> void:
	if mesh == null: return
	for si in mesh.mesh.get_surface_count():
		var m := mesh.get_surface_override_material(si) as StandardMaterial3D
		if m:
			m.emission_enabled = false; m.rim = 0.15
	if gun:
		for c in gun.get_children():
			var mi := c as MeshInstance3D
			if mi and mi.material_override is StandardMaterial3D:
				(mi.material_override as StandardMaterial3D).emission_enabled = false
				(mi.material_override as StandardMaterial3D).albedo_color = Color(0.13, 0.13, 0.15)

func _part(nm: String, bone: String, m: Mesh, mat: Material, off: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new(); mi.name = nm; mi.mesh = m; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mat is StandardMaterial3D and (mat as StandardMaterial3D).emission_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_attach_rest(bone, mi, off, rot)
	if mi.is_inside_tree() or mi.get_parent() != null:
		parts[nm] = mi

func build_grunt(team: int, sc: float, ranged: bool) -> void:
	build(GRUNT_CLOTH, GRUNT_CLOTH.darkened(0.25), Color(0, 0, 0), sc, ranged, 0.4)
	_no_glow()
	# round 7 (spec SIDE A 1 item 3): the body material gets an emission floor = albedo x 0.30 + team light x 0.10
	# (marked "floor", so grunt_report still counts ONE team light)
	if mesh:
		var done := {}
		for si in mesh.mesh.get_surface_count():
			var bm := mesh.get_surface_override_material(si) as StandardMaterial3D
			if bm == null or done.has(bm) or bm.albedo_color != GRUNT_CLOTH: continue
			done[bm] = true
			bm.emission_enabled = true
			bm.emission = GRUNT_CLOTH * GRUNT_FLOOR + GRUNT_LIGHT.get(team, Color.BLACK) * 0.10
			bm.emission_energy_multiplier = 1.0
			bm.set_meta("floor", GRUNT_FLOOR)
	if skel == null: return
	var head := skel.get_bone_global_rest(skel.find_bone("Head")).origin if skel.find_bone("Head") >= 0 else Vector3(0, 1.57, 0)
	var iron := _mat(GRUNT_IRON, 0.6, 0.45)
	var dome := SphereMesh.new(); dome.radius = 0.14; dome.height = 0.15; dome.is_hemisphere = true
	dome.radial_segments = 14; dome.rings = 5
	_part("Helmet", "Head", dome, iron, Vector3(0, 0.115, 0.0))
	var brim := CylinderMesh.new(); brim.top_radius = 0.155; brim.bottom_radius = 0.16; brim.height = 0.03; brim.radial_segments = 14
	_part("Brim", "Head", brim, iron, Vector3(0, 0.105, 0.0))
	# the ONE team light: a visor slit across the face (0.16 x 0.05 m)
	var vis := BoxMesh.new(); vis.size = Vector3(0.16, 0.05, 0.04)
	_part("TeamLight", "Head", vis, _glow(GRUNT_LIGHT.get(team, Color.WHITE), 1.5), Vector3(0, 0.085, 0.115))
	var pl := BoxMesh.new(); pl.size = Vector3(0.17, 0.05, 0.19)
	_part("PlateL", "upperarm_l", pl, iron, Vector3(0.03, 0.07, 0.0), Vector3(0, 0, -18))
	_part("PlateR", "upperarm_r", pl, iron, Vector3(-0.03, 0.07, 0.0), Vector3(0, 0, 18))

func build_jungle(sc: float) -> void:
	build(MOSS, MOSS.darkened(0.35), Color(0, 0, 0), sc, false, 0.4)
	_no_glow()
	style = "zombie"
	if skel == null: return
	var eye := SphereMesh.new(); eye.radius = 0.028; eye.height = 0.056; eye.radial_segments = 8; eye.rings = 4
	var em := _glow(EYE_YELLOW, 2.0)
	_part("EyeL", "Head", eye, em, Vector3(0.045, 0.085, 0.105))
	_part("EyeR", "Head", eye, em, Vector3(-0.045, 0.085, 0.105))

# selftest helper: names of the visual parts a grunt carries, and how many team-coloured lights it shows
func grunt_report() -> Dictionary:
	var lights := 0
	for c in find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var m := mi.material_override as StandardMaterial3D
		if m and m.emission_enabled and m.emission_energy_multiplier >= 1.0: lights += 1
	if mesh:
		for si in mesh.mesh.get_surface_count():
			var m2 := mesh.get_surface_override_material(si) as StandardMaterial3D
			if m2 and m2.emission_enabled and m2.emission != Color(0, 0, 0) and not m2.has_meta("floor"): lights += 1
	return {"parts": parts.keys(), "lights": lights}

# mean colour (linear) of the green coat-cloth pixels of T_Ranger_BaseColor.png (44 % of the atlas), measured 5 Dec
const COAT_TEX_LIN := Color(0.0195, 0.0482, 0.0095)
const COAT_GAIN := 1.5   # round 7 (spec SIDE A 1, probe-tuned): the coat albedo x1.5 (sRGB); see side_a.md
static func coat_flat(tint: Color) -> Color:
	var l := tint.lightened(0.25).srgb_to_linear()
	return Color(l.r * COAT_TEX_LIN.r, l.g * COAT_TEX_LIN.g, l.b * COAT_TEX_LIN.b).linear_to_srgb() * COAT_GAIN

func _local_xf(m: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = m
	while n != null and n != root:
		if n is Node3D: xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf

func _head_attach(m: MeshInstance3D, xf: Transform3D) -> void:
	var ba := BoneAttachment3D.new(); ba.bone_name = "Head"
	skel.add_child(ba)
	ba.add_child(m)
	m.transform = xf

func _tint_surfaces(m: MeshInstance3D, tint: Color, hair_col: Color) -> void:
	for si in m.mesh.get_surface_count():
		var src := m.get_active_material(si)
		if not (src is BaseMaterial3D): continue
		var d := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
		var sn := String(src.resource_name)
		if sn.contains("Hair"): d.albedo_color = hair_col
		elif not sn.contains("Eye"): d.albedo_color = tint
		m.set_surface_override_material(si, d)

# Attach `node` to a bone with an offset given at the bone's REST pose in rig space.
func _attach_rest(bone: String, node: Node3D, off := Vector3.ZERO, rot_deg := Vector3.ZERO) -> void:
	var bi := skel.find_bone(bone)
	if bi < 0: return
	var ba := BoneAttachment3D.new(); ba.bone_name = bone
	skel.add_child(ba)
	var rest := skel.get_bone_global_rest(bi)
	var want := Transform3D(Basis.from_euler(rot_deg * PI / 180.0), rest.origin + off)
	var holder := Node3D.new(); holder.transform = rest.affine_inverse() * want
	ba.add_child(holder); holder.add_child(node)

# --- the gun (code-built, >= 8 parts; barrel along -Z, grip at the origin) ------------------------------
func _gpart(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat
	mi.position = pos; mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi

func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new(); b.size = Vector3(x, y, z); return b

func _cyl(r: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r; c.height = h; c.radial_segments = seg; return c

func _build_gun(id: String, L: Dictionary) -> void:
	gun_holder = Node3D.new(); gun_holder.name = "Gun"
	add_child(gun_holder)
	gun = Node3D.new(); gun_holder.add_child(gun)
	var metal := StandardMaterial3D.new(); metal.albedo_color = GUNMETAL; metal.metallic = 0.55; metal.roughness = 0.42
	var dark := StandardMaterial3D.new(); dark.albedo_color = GUNMETAL.darkened(0.45); dark.metallic = 0.3; dark.roughness = 0.6
	var wood := StandardMaterial3D.new(); wood.albedo_color = L.dark.lerp(L.coat, 0.4); wood.roughness = 0.7
	var acc := StandardMaterial3D.new(); acc.albedo_color = L.accent.darkened(0.2); acc.emission_enabled = true
	acc.emission = L.accent; acc.emission_energy_multiplier = 1.1
	if id == "sable":
		_gun_len = 0.95   # "Tempest Longrifle": long barrel, scope, full stock
		_gpart(gun, _box(0.055, 0.085, 0.34), metal, Vector3(0, 0.03, -0.10))              # receiver
		_gpart(gun, _cyl(0.016, 0.46), metal, Vector3(0, 0.045, -0.50), Vector3(90, 0, 0))  # barrel
		_gpart(gun, _box(0.05, 0.05, 0.24), wood, Vector3(0, 0.02, -0.36))                 # handguard
		_gpart(gun, _cyl(0.024, 0.06), dark, Vector3(0, 0.045, -0.74), Vector3(90, 0, 0))   # muzzle brake
		_gpart(gun, _cyl(0.022, 0.20), dark, Vector3(0, 0.11, -0.12), Vector3(90, 0, 0))    # scope tube
		_gpart(gun, _cyl(0.03, 0.03), acc, Vector3(0, 0.11, -0.23), Vector3(90, 0, 0))      # scope lens ring (accent)
		_gpart(gun, _box(0.04, 0.10, 0.05), dark, Vector3(0, -0.04, 0.0), Vector3(-15, 0, 0))   # grip
		_gpart(gun, _box(0.035, 0.09, 0.05), metal, Vector3(0, -0.05, -0.12))              # magazine
		_gpart(gun, _box(0.05, 0.09, 0.22), wood, Vector3(0, 0.0, 0.16))                   # stock
		_gpart(gun, _box(0.058, 0.012, 0.30), acc, Vector3(0.0, 0.078, -0.10))              # accent strip
		_gpart(gun, _box(0.03, 0.025, 0.02), dark, Vector3(0, 0.07, -0.60))                # front sight
	else:
		_gun_len = 0.45   # "Cinder Repeater": compact, drum magazine, short barrel
		_gpart(gun, _box(0.06, 0.09, 0.22), metal, Vector3(0, 0.035, -0.06))                # body
		_gpart(gun, _cyl(0.017, 0.18), metal, Vector3(0, 0.05, -0.25), Vector3(90, 0, 0))   # barrel
		_gpart(gun, _cyl(0.026, 0.12, 10), dark, Vector3(0, 0.05, -0.22), Vector3(90, 0, 0))  # barrel shroud
		_gpart(gun, _cyl(0.025, 0.04), dark, Vector3(0, 0.05, -0.355), Vector3(90, 0, 0))   # muzzle
		_gpart(gun, _cyl(0.05, 0.045, 14), dark, Vector3(0, -0.035, -0.10), Vector3(0, 0, 90))  # drum magazine
		_gpart(gun, _box(0.04, 0.10, 0.05), dark, Vector3(0, -0.04, 0.03), Vector3(-18, 0, 0))   # grip
		_gpart(gun, _box(0.045, 0.06, 0.10), wood, Vector3(0, 0.03, 0.10))                  # short stock
		_gpart(gun, _box(0.022, 0.03, 0.05), dark, Vector3(0, 0.095, -0.02))                # rear sight
		_gpart(gun, _box(0.062, 0.014, 0.18), acc, Vector3(0, 0.083, -0.06))                # ember strip (accent)
		_gpart(gun, _box(0.01, 0.03, 0.05), dark, Vector3(0, -0.005, -0.01))                # trigger guard
	muzzle_tip = Node3D.new()
	muzzle_tip.position = Vector3(0, 0.05, -(0.38 if id != "sable" else 0.78))
	gun.add_child(muzzle_tip)

# --- upper-body aim ---------------------------------------------------------------------------------
func _setup_aim() -> void:
	_hand_r = skel.find_bone("hand_r"); _hand_l = skel.find_bone("hand_l")
	var names: Array = UPPER.duplicate()
	for i in skel.get_bone_count():
		var bn := skel.get_bone_name(i)
		if bn.ends_with("_r") and skel.get_bone_parent(i) >= 0 and (bn.begins_with("index") or bn.begins_with("middle") or bn.begins_with("ring") or bn.begins_with("pinky") or bn.begins_with("thumb")):
			names.append(bn)
	for bn in names:
		var bi := skel.find_bone(bn)
		if bi >= 0: _aim_bones.append(bi)
	for key in ["N", "U", "D"]:
		var clip := _resolve({"N": "Pistol_Aim_Neutral", "U": "Pistol_Aim_Up", "D": "Pistol_Aim_Down"}[key])
		var rots: Array = []
		var a: Animation = anim.get_animation(clip) if clip != "" else null
		for bi in _aim_bones:
			var q := skel.get_bone_rest(bi).basis.get_rotation_quaternion()
			if a:
				var bn := skel.get_bone_name(bi)
				for t in a.get_track_count():
					if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(a.track_get_path(t)).ends_with(":" + bn):
						q = a.rotation_track_interpolate(t, 0.0)
						break
			rots.append(q)
		_aim_rot[key] = rots
	# reload (spec MAIN 2f): the Pistol_Reload clip on the same upper-body bones, sampled by reload progress
	var rc := _resolve("Pistol_Reload")
	_reload_anim = anim.get_animation(rc) if rc != "" else null
	for bi in _aim_bones:
		var tr := -1
		if _reload_anim:
			var bn := skel.get_bone_name(bi)
			for t in _reload_anim.get_track_count():
				if _reload_anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(_reload_anim.track_get_path(t)).ends_with(":" + bn):
					tr = t
					break
		_reload_tracks.append(tr)
	_aim_mod = AimMod.new()
	_aim_mod.cm = self
	skel.add_child(_aim_mod)

func aim_dir_ok() -> float:
	# degrees between the muzzle's forward and the direction to the aim target (selftest "gun follows aim")
	if gun == null or muzzle_tip == null: return 180.0
	var f := -gun.global_basis.z
	return rad_to_deg(f.angle_to((aim_target - muzzle_tip.global_position).normalized()))

func _apply_aim(delta: float) -> void:
	if skel == null or _aim_bones.is_empty(): return
	# low_ready (dash, sprint-jump): the arms go to the gun-down aim pose (wrists ~0.3 m from the spine) instead of the
	# clip's arms, which are spread wide in the UAL jump clip (0.72 m) and pump at 0.45-0.48 m in the sprint clip
	var on := aim_on or low_ready or reload_p >= 0.0
	aim_w = move_toward(aim_w, 1.0 if on else 0.0, delta * (6.0 if on and not low_ready else 14.0))
	var w := aim_w
	if w > 0.001:
		# camera pitch x0.6 on the spine/arms through the Up/Down aim clips (they are about +-45 deg)
		var k := -1.0 if low_ready else clampf(aim_pitch * 0.6 / 0.75, -1.0, 1.0)
		var other: Array = _aim_rot["U"] if k > 0.0 else _aim_rot["D"]
		var base: Array = _aim_rot["N"]
		for j in _aim_bones.size():
			var bi: int = _aim_bones[j]
			var tq: Quaternion = (base[j] as Quaternion).slerp(other[j], absf(k))
			if reload_p >= 0.0 and _reload_anim and _reload_tracks[j] >= 0:
				# reload on the upper body only (legs keep the locomotion clip), eased in/out over 0.12 of the progress
				var rq: Quaternion = _reload_anim.rotation_track_interpolate(_reload_tracks[j], reload_p * _reload_anim.length)
				tq = tq.slerp(rq, clampf(minf(reload_p, 1.0 - reload_p) / 0.12, 0.0, 1.0))
			skel.set_bone_pose_rotation(bi, skel.get_bone_pose_rotation(bi).slerp(tq, w))
	if measure:
		var pa := skel.get_bone_global_pose(skel.find_bone("pelvis")).origin
		var ax := (skel.get_bone_global_pose(skel.find_bone("neck_01")).origin - pa).normalized()
		var wmax := 0.0
		for bn in ["hand_l", "hand_r"]:
			var d := skel.get_bone_global_pose(skel.find_bone(bn)).origin - pa
			wmax = maxf(wmax, (d - ax * d.dot(ax)).length())
		wrist_axis = wmax * skel.global_basis.get_scale().x
		hand_r_local = skel.get_bone_global_pose(_hand_r).origin * skel.global_basis.get_scale().x
		var hb := skel.find_bone("Head")
		if hb >= 0: head_top_w = skel.global_transform * skel.get_bone_global_pose(hb).origin + Vector3.UP * 0.24
	# place the gun in the right hand; while aiming, point it at the aim point (clamped to 35 deg off the body forward)
	if gun_holder and _hand_r >= 0:
		var hand: Transform3D = skel.global_transform * skel.get_bone_global_pose(_hand_r)
		var grip := hand.origin + hand.basis.y.normalized() * 0.07
		var follow := Transform3D(hand.basis.orthonormalized() * Basis.from_euler(Vector3(PI * 0.5, 0, 0)), grip)
		if w > 0.5 and aim_target != Vector3.ZERO and not low_ready and reload_p < 0.0:
			var fwd := -global_basis.z
			var want := (aim_target - grip)
			if want.length() > 0.3:
				want = want.normalized()
				var ang := fwd.angle_to(want)
				var lim := deg_to_rad(35.0) + absf(aim_pitch)
				if ang > lim:
					want = fwd.slerp(want, lim / ang).normalized()
				var up := Vector3.UP if absf(want.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
				gun_holder.global_transform = Transform3D(Basis.looking_at(want, up), grip)
			else:
				gun_holder.global_transform = follow
		else:
			gun_holder.global_transform = follow
