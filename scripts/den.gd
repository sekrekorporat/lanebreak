extends Node3D
class_name Den
# LANEBREAK — round 9 MAIN 3 item 1: a jungle den in one of three tiers (roadmap row M5).
# Real game: about 20 neutral camps in three tiers, small from 2:00, medium from 5:00, strong from 8:00, respawn about
# 1.5 to 6 min after a clear (FULL_FEATURES §2, frame ref_den_11m00.jpg: hooded creatures on a glowing floor circle).
# Ours [design]: 14 dens (8 small, 4 large, 2 elder), Data.DENS. Before it opens a den is an unlit floor sigil; open:
# the sigil lights in its tier colour and its creatures stand asleep on it (no search, no movement) until a hero comes
# within WAKE_R or one of them is hit; they leash home and heal to full when no hero is within LEASH_R of the centre.
# State changes only in _physics_process (NET-READY rule 2); registered as "den", creatures as "den_creature".

const OPEN_AT := {1: 120.0, 2: 300.0, 3: 480.0}
const RESPAWN := {1: 90.0, 2: 180.0, 3: 360.0}
const COLORS := {1: Color(0.45, 1.0, 0.55), 2: Color(1.0, 0.72, 0.3), 3: Color(0.7, 0.45, 1.0)}
const TIER_NAME := {1: "small", 2: "large", 3: "elder"}
const WAKE_R := 14.0
const LEASH_R := 20.0
const SIGIL_R := 3.2
# creature roles per tier: [role, ...]; role 0 = den creature, 1 = brute, 2 = elder
const ROLES := {1: [0, 0], 2: [1, 0, 0], 3: [2, 1, 1]}

var tier := 1
var idx := 0
var alive := false            # its creatures are up
var opens_at := 120.0         # first opening, match seconds
var _next_open := 120.0       # match time of the next (re)spawn
var creatures: Array = []
var awake := false
var opened_n := 0
var cleared_n := 0
var last_clear_by := 0        # net id of the hero that killed the last creature
var _mn = null
var _check_t := 0.0
var _sigil_mat: StandardMaterial3D
var _candle_mat: StandardMaterial3D
var _light: OmniLight3D

func setup(i: int, t: int) -> void:
	idx = i
	tier = t
	opens_at = OPEN_AT[t]
	_next_open = opens_at

func _ready() -> void:
	add_to_group("den")
	_mn = get_node_or_null("/root/Main")
	_build()
	_set_look(0)

func tier_color() -> Color:
	return COLORS[tier]

func _build() -> void:
	# floor sigil: a flat disc with a ring and four rune bars, lit when open (the reference's glowing floor circle)
	_sigil_mat = StandardMaterial3D.new()
	_sigil_mat.albedo_color = Color(0.16, 0.16, 0.18)
	_sigil_mat.emission_enabled = true
	_sigil_mat.emission = tier_color()
	_sigil_mat.emission_energy_multiplier = 0.0
	_sigil_mat.roughness = 0.6
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = SIGIL_R; cm.bottom_radius = SIGIL_R; cm.height = 0.04; cm.radial_segments = 24
	disc.mesh = cm; disc.position.y = 0.06; disc.material_override = _sigil_mat; disc.name = "Sigil"
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.08, 0.08, 0.1); dark.roughness = 0.8
	var inner := MeshInstance3D.new()
	var im := CylinderMesh.new(); im.top_radius = SIGIL_R - 0.35; im.bottom_radius = SIGIL_R - 0.35; im.height = 0.045; im.radial_segments = 24
	inner.mesh = im; inner.position.y = 0.065; inner.material_override = dark
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inner)
	for k in 4:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.22, 0.05, SIGIL_R * 1.5)
		bar.mesh = bm; bar.position.y = 0.07; bar.rotation.y = PI * 0.25 * k; bar.material_override = _sigil_mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bar)
	# candles around the rim (the reference has candles on the den floor)
	_candle_mat = StandardMaterial3D.new()
	_candle_mat.albedo_color = Color(1.0, 0.85, 0.55)
	_candle_mat.emission_enabled = true
	_candle_mat.emission = Color(1.0, 0.7, 0.35)
	_candle_mat.emission_energy_multiplier = 0.0
	var wax := StandardMaterial3D.new(); wax.albedo_color = Color(0.85, 0.82, 0.72)
	for k in 6:
		var a := TAU * float(k) / 6.0 + 0.3
		var p := Vector3(cos(a) * (SIGIL_R + 0.35), 0, sin(a) * (SIGIL_R + 0.35))
		var c := MeshInstance3D.new()
		var ccm := CylinderMesh.new(); ccm.top_radius = 0.07; ccm.bottom_radius = 0.08; ccm.height = 0.35 + 0.1 * float(k % 3)
		c.mesh = ccm; c.position = p + Vector3(0, ccm.height * 0.5, 0); c.material_override = wax
		add_child(c)
		var f := MeshInstance3D.new()
		var fm := SphereMesh.new(); fm.radius = 0.06; fm.height = 0.14; fm.radial_segments = 6; fm.rings = 3
		f.mesh = fm; f.position = p + Vector3(0, ccm.height + 0.07, 0); f.material_override = _candle_mat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(f)
	_light = OmniLight3D.new()
	_light.light_color = tier_color()
	_light.omni_range = 7.0 + 1.5 * tier
	_light.light_energy = 0.0
	_light.position.y = 1.2
	_light.shadow_enabled = false
	add_child(_light)

# 0 = closed (unlit), 1 = open (lit), 2 = cleared (dim)
func _set_look(s: int) -> void:
	_sigil_mat.emission_energy_multiplier = [0.0, 2.6, 0.35][s]
	_candle_mat.emission_energy_multiplier = [0.0, 3.0, 0.6][s]
	_light.light_energy = [0.0, 2.2, 0.0][s]

func respawn_left() -> float:
	if alive or _mn == null: return 0.0
	return maxf(0.0, _next_open - float(_mn.match_time))

func _match_time() -> float:
	return float(_mn.match_time) if _mn else 0.0

func _physics_process(delta: float) -> void:
	if _mn == null: return
	var t := _match_time()
	if not alive:
		if t >= _next_open and not _mn.match_over(): _open(t)
		return
	var live := 0
	for c in creatures:
		if is_instance_valid(c) and c.alive: live += 1
	if live == 0:
		_clear(t)
		return
	_check_t -= delta
	if _check_t > 0.0: return
	_check_t = 0.2
	var nd := 1e9
	var nh = null
	for h in _mn.group_cached("hero"):
		if not is_instance_valid(h) or h.get("alive") == false: continue
		var d := Vector2(h.global_position.x - global_position.x, h.global_position.z - global_position.z).length()
		if d < nd: nd = d; nh = h
	if not awake and nd <= WAKE_R:
		wake(nh)
	elif awake and nd > LEASH_R:
		_leash()

func _open(t: float) -> void:
	alive = true
	awake = false
	opened_n += 1
	creatures.clear()
	var roles: Array = ROLES[tier]
	for k in roles.size():
		var cr := Creep.new()
		cr.setup(Data.NEUTRAL, false, Vector3.FORWARD)
		cr.make_den_role(int(roles[k]), tier_color())
		cr.den = self
		cr.set_meta("camp", idx)   # the minimap (hud.gd) draws a den while a creature with its index lives
		var off := Vector3.ZERO
		if roles.size() == 2:
			off = Vector3(-1.4 + k * 2.8, 0, 0)
		else:
			off = [Vector3(0, 0, 0), Vector3(-1.9, 0, 1.2), Vector3(1.9, 0, 1.2)][k]
		_mn.spawn_entity(cr, "den_creature", global_position + off)
		cr.home = cr.global_position
		creatures.append(cr)
	_set_look(1)
	Audio.play_at("den_wake", global_position, -22.5)   # round 10 AUDIO 7 (was -6: +8.4 LU over own fire)
	print("[den] open tier=%d id=%d t=%.1f" % [tier, NetIds.id_of(self), t])

func _clear(t: float) -> void:
	alive = false
	awake = false
	cleared_n += 1
	_next_open = t + RESPAWN[tier]
	_set_look(2)
	Audio.play_at("den_clear", global_position, -17.5)   # round 10 AUDIO 7
	print("[den] cleared tier=%d id=%d by=%d t=%.1f" % [tier, NetIds.id_of(self), last_clear_by, t])
	creatures.clear()

# a hero came close or a creature was hit: every creature of the den fights (the nearest hero unless it has a target)
func wake(h) -> void:
	awake = true
	for c in creatures:
		if not is_instance_valid(c) or not c.alive: continue
		c.asleep = false
		c.leashing = false
		if c.aggro == null and h != null: c.aggro = h

func on_creature_hit(h) -> void:
	if not awake: wake(h)

func on_creature_died(c, killer_id: int) -> void:
	last_clear_by = killer_id

func _leash() -> void:
	awake = false
	for c in creatures:
		if not is_instance_valid(c) or not c.alive: continue
		c.aggro = null
		c.leashing = true

# selftest helper: open now / clear now
func force_open() -> void:
	_next_open = _match_time()
