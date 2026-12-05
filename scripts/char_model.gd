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

func locomotion(horiz_speed: float, on_floor: bool, sliding := false, sprint_speed := 8.0, firing := false) -> void:
	if style == "zombie":
		play("Zombie_Walk_Fwd_Loop" if horiz_speed > 0.4 else "Zombie_Idle_Loop", 0.2, clampf(horiz_speed / 2.5, 0.8, 2.0))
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
