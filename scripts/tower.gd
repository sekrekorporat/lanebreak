extends StaticBody3D
class_name Tower
# LANEBREAK — objectives: Bulwark / Colossus per lane, Keystone at each base.
# Bulwark/Colossus are shielded from heroes until allied grunts push in (or below 50% HP).
# The Keystone is invulnerable until one of its team's Colossi falls; destroying it wins.

const WORLD := 1
const UNIT := 2

var team := 0
var kind := "Bulwark"   # "Colossus" / "Gatewarden" / "Wardstone" / "Keystone"
var lane := 0
var index := 0           # Gatewarden 0/1 of its lane pair, Wardstone 0/1 of its base
# round 8 MAIN 2 (MUST 2): the Keystone has two phases. Phase 1 = the outer shell (the first 60 % of its hp), hit as
# before once it is unlocked. At 40 % hp it breaks: 4 s invulnerable, then phase 2 = the core: only damage from
# sources inside a RING_R ring counts, and living defender heroes in the ring cut it (1 -> x0.5, 2 or more -> x0).
# Real game: the core's second phase can only be hurt from inside its pit and defenders standing in it block it
# (refs/FULL_FEATURES.md 2, late-2026 guides). Ring size and factors are ours [design].
var phase := 1
const PHASE2_AT := 0.40
const RING_R := 10.0
# round 9 MAIN 2 item 5 (QA 8 S3: "finish it!" fired while the phase-2 break toast was up, two toasts at once): the
# Keystone alarm fires at 20 % of its phase-2 health (40 % x 0.2 = 8 % of max hp), not at 50 %
const ALARM_AT := 0.4 * 0.2
const CRACK_INVULN := 4.0
var _invuln_until := -1.0
var phase2_at := -1.0           # match time of the break
var ring_defenders := 0         # living defender heroes inside the ring (updated 4 x per second)
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _ring_t := 0.0
var _ring_toast_t := -99.0
var _src_pos := Vector3.INF     # a grunt's own position while its hit is applied (grunt_damage)
var hp := 2200.0
var max_hp := 1500.0
var alive := true
var atk_range := 18.0
var atk_dmg := 55.0
var atk_cd := 1.1
var _atk_t := 0.0
var guard_radius := 15.0
# round 6 MAIN 1a item 4 (replaces round 5's 10 % floor until 3:30, which made the first Bulwark fall by the clock):
# grunts' damage to a Bulwark is x0.40 until 2:00 of match time, rising linearly to x1.0 at 5:00 (heroes untouched).
# A Colossus takes COLOSSUS_GRUNT x grunt damage all match (QA 5 feel note 2: the first Colossus fell 1:46 after its
# Bulwark; the band is >= 2:30 after it and not before 7:00). The Keystone's beam hits grunts for x0.5.
const RAMP_FROM := 120.0
const RAMP_TO := 300.0
const RAMP_MIN := 0.40
var HERO_RAMP_MIN := float(OS.get_environment("LB_HRM")) if OS.get_environment("LB_HRM") != "" else 0.12
const COLOSSUS_GRUNT := 0.55
const GATE_GRUNT := 0.8          # round 8 [design]: Gatewardens and Wardstones take grunt hits x0.8
var KEYSTONE_GRUNT_BEAM := float(OS.get_environment("LB_KSB")) if OS.get_environment("LB_KSB") != "" else 0.5
# round 6 MAIN 1a: the Keystone falls to the wave AND the heroes (spec: heroes 25-75 % of its damage). v1.6 first pass
# (end1/end2: 12:02) had heroes 97 %: grunts deal x KEYSTONE_GRUNT to it, heroes x KEYSTONE_HERO.
var KEYSTONE_GRUNT := float(OS.get_environment("LB_KSG")) if OS.get_environment("LB_KSG") != "" else 6.0
# round 7 tuning pass (MAIN 1b): 0.45 -> 0.20. With the 6 s gate grace the standard demo ended 9:27 with heroes 84 % of the
# Keystone's damage (band 10:00-20:00, 25-75 %); x0.20 puts heroes near 70 % and the Keystone near 3:30 of siege.
var KEYSTONE_HERO := float(OS.get_environment("LB_KSH")) if OS.get_environment("LB_KSH") != "" else 0.20
# round 7 MAIN 1b (MUST 1, QA 6 bug 2: with a human-like player the Keystone phase ran 12.5 min or never ended, because
# waves died right as they reached the beam and the gate shut the moment the last grunt fell):
# item 1: the gate stays open to heroes GATE_GRACE s after the last attacking grunt was inside the beam;
# item 3: the beam hits grunts x KEYSTONE_GRUNT_BEAM_LATE once the Keystone has been unlocked for 3:00.
# Real game: the last objective falls to troopers and heroes together within a few minutes of being exposed
# (IGN_FhJDzbVRSgE ~11:00-11:34, round-6 builder's reading; not re-measured).
var GATE_GRACE := float(OS.get_environment("LB_GRACE")) if OS.get_environment("LB_GRACE") != "" else 6.0
var KEYSTONE_GRUNT_BEAM_LATE := float(OS.get_environment("LB_KSB2")) if OS.get_environment("LB_KSB2") != "" else 0.35
const BEAM_LATE_AFTER := 180.0
var _gate_open_until := -1.0
var p2_hero := 0.0              # round 11: damage taken in phase 2 from heroes / grunts ([pace] phase2_dmg, [take] p2_hero)
var p2_grunt := 0.0
var dmg_hero := 0.0             # damage taken from heroes (gun, abilities) — the [end] line's keystone_dmg split
var dmg_grunt := 0.0            # damage taken from grunts
var _grunt_hit := false
var _half_told := false

var _dmglog := OS.get_environment("LB_DMGLOG") == "1"
var _shield_mesh: MeshInstance3D
var _eye: MeshInstance3D
var _bar: OverheadBar
const DOME_SHADER := preload("res://scripts/dome.gdshader")
var exposed := false

func setup(t: int, k: String, ln := 0, idx := 0) -> void:
	team = t
	kind = k
	lane = ln
	index = idx
	if k == "Keystone":
		max_hp = 6000.0; atk_dmg = 95.0; atk_range = 22.0; atk_cd = 0.9
	elif k == "Colossus":
		max_hp = 6000.0; atk_dmg = 70.0; atk_range = 20.0   # round 6 MAIN 1a: 3400 -> 5000; round 8 MAIN 2 item 3: +20 % (6000) against the snowball
	elif k == "Gatewarden":
		max_hp = 1400.0; atk_dmg = 40.0; atk_range = 14.0; atk_cd = 1.0   # round 8 MAIN 1 item 3
	elif k == "Wardstone":
		max_hp = 2600.0; atk_dmg = 0.0; atk_range = 0.0                 # round 8 MAIN 1 item 4: no attack
	else:
		max_hp = 1500.0; atk_dmg = 48.0; atk_range = 18.0
	hp = max_hp

# round 9 MAIN 1: per-tick group lists from main (one copy per tick for all units) and a 10 Hz look slot
static var _next_slot := 0
var _slot := 0
var _tgt = null
var _mn = null
func _grp(n: String) -> Array:
	if _mn != null and is_instance_valid(_mn): return _mn.group_cached(n)
	return get_tree().get_nodes_in_group(n)
func _look_tick() -> bool:
	return (Engine.get_physics_frames() + _slot) % LOOK_EVERY == 0
const LOOK_EVERY := 6    # 60 Hz / 6 = 10 looks per second

func _ready() -> void:
	add_to_group("unit")
	add_to_group("tower")
	_slot = _next_slot % LOOK_EVERY; _next_slot += 1
	var m0 = get_node_or_null("/root/Main")
	if m0 != null and m0.has_method("group_cached"): _mn = m0
	collision_layer = UNIT
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var h := _height()
	var w := 5.0 if kind == "Keystone" else 2.6
	if kind == "Bulwark": w = BW_HIT_W   # round 9 MAIN 2 item 3: the hit box follows the bigger Bulwark model
	box.size = Vector3(w, h, w)
	cs.shape = box
	cs.position.y = h/2.0
	add_child(cs)
	_build_visual(h)

func _height() -> float:
	match kind:
		"Keystone": return 10.0
		"Colossus": return 7.0 * VIS_Y
		"Bulwark": return 5.0 * BW_Y
		"Wardstone": return 8.0
		"Gatewarden": return 4.6
	return 5.0

# round 8: the objective chain. Gatewardens are locked while their lane's Colossus stands, Wardstones until both
# Gatewardens of at least one lane are down, the Keystone until both Wardstones are down.
func locked() -> bool:
	if kind == "Bulwark" or kind == "Colossus": return false
	var main = get_node_or_null("/root/Main")
	if main == null: return false
	if kind == "Keystone": return main.has_method("keystone_locked") and main.keystone_locked(team)
	if kind == "Gatewarden": return main.has_method("gate_locked") and main.gate_locked(team, lane)
	if kind == "Wardstone": return main.has_method("wardstone_locked") and main.wardstone_locked(team)
	return false

# round 8 MAIN 3 item 2: Bulwark and Colossus models x1.35 in height (x1.15 in width) so they read at fight distance
const VIS_Y := 1.35
const VIS_XZ := 1.15
# round 9 MAIN 2 item 3: the Bulwark reads at fight distance (V7: lit part ~95 px, asked >= 160): x1.75 tall, x1.4 wide,
# with a team-colour lens head on a turning neck and a lit spine on its lane face
const BW_Y := 1.75
const BW_XZ := 1.4
const BW_HIT_W := 2.6 * BW_XZ / VIS_XZ

# ---------------- look (round 4 MAIN 2: objectives are landmarks, not a box with a ball) ----------------
# Real game: the first lane objective is a figure about two hero heights tall with a burning head that fires a beam
# (IGN_FhJDzbVRSgE @ 3:00); the second a huge machine filling a third of the screen (@ 6:10); both show damage. Ours are
# our own designs in stone + bronze + a team-coloured shard crystal: a sentinel pylon (Bulwark), a stone giant
# (Colossus) and a floating keystone under an arch (Keystone). Collision box, hp, range and damage are unchanged.
var parts := 0                 # visual parts (selftest: >= 8)
var _crystal_mat: StandardMaterial3D
var _seam_mats: Array = []     # Keystone seams / crack lines (emission set per frame)
var _cracks: Array = []        # shown below 50 % hp
var _rings: Array = []
var _crystal_base_y := 0.0
var _lens_mat: StandardMaterial3D
var _core: MeshInstance3D
var _core_mat: StandardMaterial3D
var _flash_t := 0.0
var _beam: MeshInstance3D
var _beam_t := 0.0
const BEAM_TIME := 0.15
const WINDUP := 0.25
static var _mats := {}

static func _stone(kind_key: String) -> StandardMaterial3D:
	if _mats.has(kind_key): return _mats[kind_key]
	var m := StandardMaterial3D.new()
	var tex_path := "res://assets/textures/medieval_blocks_02/albedo.jpg"
	if kind_key == "stone_dark":
		m.albedo_color = Color8(0x6E, 0x6B, 0x67)
	elif kind_key == "stone_light":
		m.albedo_color = Color8(0xA8, 0xA4, 0x9C)
		tex_path = "res://assets/textures/rustic_stone_wall/albedo.jpg"
	else:
		m.albedo_color = Color8(0x8F, 0x8A, 0x84)
	m.roughness = 0.85
	if ResourceLoader.exists(tex_path):
		m.albedo_texture = load(tex_path)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.45, 0.45, 0.45)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[kind_key] = m
	return m

static func _bronze() -> StandardMaterial3D:
	if _mats.has("bronze"): return _mats["bronze"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color8(0x8A, 0x6A, 0x3A)
	m.metallic = 0.8
	m.roughness = 0.4
	_mats["bronze"] = m
	return m

static func _cloth(team_id: int) -> StandardMaterial3D:
	var key := "cloth%d" % team_id
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	var c := Data.team_color(team_id)
	m.albedo_color = c.darkened(0.25)
	m.roughness = 0.95
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.25
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m

func _glow_mat(energy: float) -> StandardMaterial3D:
	var c := Data.team_color(team)
	var m := StandardMaterial3D.new()
	m.albedo_color = c.lightened(0.1)
	m.roughness = 0.25
	m.metallic = 0.2
	m.rim_enabled = true; m.rim = 0.6; m.rim_tint = 0.4
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	parts += 1
	return mi

# a box from a to b (local space), thick x thick in cross-section
func _strut(a: Vector3, b: Vector3, thick: Vector2, mat: Material) -> MeshInstance3D:
	var mi := _box(Vector3(thick.x, a.distance_to(b), thick.y), (a + b) * 0.5, mat)
	var up := (b - a).normalized()
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := up.cross(ref).normalized()
	var z := x.cross(up).normalized()
	mi.basis = Basis(x, up, z)
	return mi

# faceted crystal: two 6-sided cones, 1.1 m tall by default
func _make_crystal(center: Vector3, tall: float, radius: float) -> MeshInstance3D:
	var root := MeshInstance3D.new()
	var up := CylinderMesh.new(); up.top_radius = 0.0; up.bottom_radius = radius; up.height = tall * 0.55; up.radial_segments = 6; up.rings = 1
	root.mesh = up
	_crystal_mat = _glow_mat(1.2)
	root.material_override = _crystal_mat
	root.position = center
	add_child(root)
	parts += 1
	var lo := MeshInstance3D.new()
	var lm := CylinderMesh.new(); lm.top_radius = radius; lm.bottom_radius = 0.0; lm.height = tall * 0.45; lm.radial_segments = 6; lm.rings = 1
	lo.mesh = lm
	lo.material_override = _crystal_mat
	lo.position = Vector3(0, -tall * 0.5, 0)
	root.add_child(lo)
	# the upper cone's origin is its centre: shift so the seam sits at `center`
	root.mesh = up
	lo.position = Vector3(0, -(tall * 0.55 + tall * 0.45) * 0.5, 0)
	parts += 1
	return root

func _make_cracks(pts: Array) -> void:
	# pts: [[a, b], ...] in local space; thin glowing lines shown below 50 % hp
	var m := _glow_mat(1.6)
	_seam_mats.append(m)
	for ab in pts:
		var c := _strut(ab[0], ab[1], Vector2(0.06, 0.03), m)
		c.visible = false
		_cracks.append(c)

func _build_visual(h: float) -> void:
	_beam = MeshInstance3D.new()
	_beam.name = "Beam"
	var cm := CylinderMesh.new(); cm.top_radius = 0.04; cm.bottom_radius = 0.04; cm.height = 1.0; cm.radial_segments = 6; cm.rings = 1
	_beam.mesh = cm
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tc := Data.team_color(team)
	bmat.albedo_color = tc.lightened(0.45)
	bmat.emission_enabled = true
	bmat.emission = tc
	bmat.emission_energy_multiplier = 3.0
	_beam.material_override = bmat
	var halo := MeshInstance3D.new()
	var hm := CylinderMesh.new(); hm.top_radius = 0.13; hm.bottom_radius = 0.13; hm.height = 1.0; hm.radial_segments = 8; hm.rings = 1
	halo.mesh = hm
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.albedo_color = Color(tc.r, tc.g, tc.b, 0.45)
	halo.material_override = hmat
	_beam.add_child(halo)
	_beam.top_level = true
	_beam.visible = false
	add_child(_beam)
	var before := get_child_count()
	if kind == "Keystone":
		_build_keystone(h)
	elif kind == "Colossus":
		_build_colossus(h / VIS_Y)
	elif kind == "Gatewarden":
		_build_gatewarden(h)
	elif kind == "Wardstone":
		_build_wardstone(h)
	else:
		_build_bulwark(h / BW_Y)
	if kind == "Bulwark" or kind == "Colossus":
		# round 8 MAIN 3 item 2: the model parts move under one scaled node (collision box scaled by _height())
		var model := Node3D.new()
		model.name = "Model"
		model.scale = Vector3(BW_XZ, BW_Y, BW_XZ) if kind == "Bulwark" else Vector3(VIS_XZ, VIS_Y, VIS_XZ)
		var moved: Array = []
		for i in range(before, get_child_count()): moved.append(get_child(i))
		add_child(model)
		for c in moved:
			remove_child(c)
			model.add_child(c)
	# round 6 MAIN 2 item 6: each objective reads in the dark: one team-coloured light at its crystal (no shadow,
	# ~9 m, walls + ground layer like the street lamps), the Keystone the strongest
	var ol := OmniLight3D.new()
	ol.name = "ObjLight"
	# blue team: a cool cyan-white with green >= blue, so lit walls never read as sky in lookcheck (blue = sky)
	ol.light_color = Color(0.72, 0.92, 0.92) if team == Data.BLUE else Data.team_color(team).lightened(0.15)
	ol.omni_range = 18.0 if kind == "Keystone" else 9.0                 # round 9 MAIN 2 item 3: Keystone 11 -> 18 m
	ol.light_energy = 2.0 if kind == "Keystone" else (1.9 if kind == "Colossus" else 1.6)
	ol.shadow_enabled = false
	ol.light_cull_mask = 1
	var eye_local: Vector3 = Vector3(0, h, 0)
	if _eye:
		eye_local = _eye.position
		var mp := _eye.get_parent()
		if mp is Node3D and mp != self: eye_local = (mp as Node3D).transform * _eye.position
	ol.position = eye_local + Vector3(0, 0.6, 0)
	add_child(ol)
	# shield dome, fitted to the new model
	var c := Data.team_color(team)
	_shield_mesh = MeshInstance3D.new()
	var dr := 6.4
	match kind:
		"Colossus": dr = 4.0
		"Bulwark": dr = 3.4
		"Gatewarden": dr = 3.0
		"Wardstone": dr = 3.6
	var dome := SphereMesh.new(); dome.radius = dr; dome.height = dr * 2.0
	_shield_mesh.mesh = dome
	_shield_mesh.position.y = (5.2 if kind == "Keystone" else (3.6 if kind == "Colossus" else (3.4 if kind == "Wardstone" else 2.6 if kind == "Gatewarden" else 2.9)))
	var sm := ShaderMaterial.new()
	sm.shader = DOME_SHADER
	sm.set_shader_parameter("col", Color(c.r, c.g, c.b, (0.55 if team == 0 else 0.9) * 0.7))   # round 8 MAIN 3 item 2: rim alpha -30 %
	_shield_mesh.material_override = sm
	add_child(_shield_mesh)
	# hp bar (fixed on-screen size, hidden behind walls)
	_bar = OverheadBar.make(self, h + 2.0, 150.0 if kind == "Keystone" else (96.0 if kind == "Gatewarden" else 112.0), 11.0 if kind == "Keystone" else 9.0, c, 70.0)   # round 2 shots: 150 px bars stacked at range
	if kind == "Keystone": _build_ring()

# Bulwark (5 m): three stepped stone tiers, four bronze corner braces, a cloth banner on the lane side, and above it a
# faceted crystal (the old "eye": same place) turning inside two slow stone rings.
func _build_bulwark(h: float) -> void:
	var stone := _stone("stone")
	var dark := _stone("stone_dark")
	var br := _bronze()
	_box(Vector3(2.6, 1.0, 2.6), Vector3(0, 0.5, 0), dark)
	_box(Vector3(2.0, 2.4, 2.0), Vector3(0, 2.2, 0), stone)
	_box(Vector3(1.4, 1.0, 1.4), Vector3(0, 3.9, 0), stone)
	_box(Vector3(2.15, 0.14, 2.15), Vector3(0, 3.42, 0), br)            # bronze band on tier 2
	_box(Vector3(1.6, 0.12, 1.6), Vector3(0, 4.46, 0), br)              # cap plate
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_strut(Vector3(1.2 * sx, 1.0, 1.2 * sz), Vector3(0.8 * sx, 3.4, 0.8 * sz), Vector2(0.2, 0.2), br)
	# banner on the lane side (Bulwarks stand 4.5 m on the +x side of their lane)
	var side := -1.0
	_box(Vector3(0.06, 0.06, 1.1), Vector3(side * 1.06, 3.25, 0), br)
	var ban := _box(Vector3(0.04, 2.0, 0.9), Vector3(side * 1.05, 2.2, 0), _cloth(team))
	ban.name = "Banner"
	# crystal + rings
	_crystal_base_y = h + 0.6
	_eye = _make_crystal(Vector3(0, _crystal_base_y, 0), 1.1, 0.42)
	_eye.name = "Crystal"
	# round 9 MAIN 2 item 3: a team-colour lens (1.1 m across, energy 2.2) on the crystal's front; the crystal turns to
	# its target (<= 120 deg/s, _animate), idle sweep +-30 deg; a lit spine runs up the lane face of the body
	_lens_mat = _glow_mat(2.2)
	var lens := MeshInstance3D.new()
	var lm := CylinderMesh.new(); lm.top_radius = 0.55; lm.bottom_radius = 0.55; lm.height = 0.12; lm.radial_segments = 20; lm.rings = 1
	lens.mesh = lm; lens.material_override = _lens_mat
	lens.rotation_degrees = Vector3(90, 0, 0); lens.position = Vector3(0, 0, -0.5); lens.name = "Lens"
	_eye.add_child(lens)
	var spine := _box(Vector3(0.1, 3.3, 0.36), Vector3(-1.07, 2.35, 0), _glow_mat(1.6))
	spine.name = "Spine"
	parts += 2
	for i in 2:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new(); tm.inner_radius = 0.72; tm.outer_radius = 0.86; tm.rings = 18; tm.ring_segments = 6
		ring.mesh = tm
		ring.material_override = stone
		ring.position = Vector3(0, _crystal_base_y, 0)
		ring.rotation_degrees = Vector3(70.0 if i == 0 else -70.0, 0, 0)
		add_child(ring)
		_rings.append(ring)
		parts += 1
	_make_cracks([[Vector3(1.01, 1.3, -0.4), Vector3(1.01, 2.6, 0.2)], [Vector3(-0.3, 1.5, 1.01), Vector3(0.4, 3.1, 1.01)], [Vector3(0.2, 1.2, -1.01), Vector3(-0.5, 2.8, -1.01)]])

# Colossus (7 m): a standing armoured stone giant with a great sword planted in front, bronze pauldrons and belt, a
# helm with a lit visor and a chest crystal in the team colour. Faces the enemy base.
func _build_colossus(h: float) -> void:
	var stone := _stone("stone")
	var dark := _stone("stone_dark")
	var light := _stone("stone_light")
	var br := _bronze()
	var f := -1.0 if team == Data.BLUE else 1.0      # forward = towards the enemy base (blue base is at +z)
	_box(Vector3(2.4, 0.5, 2.0), Vector3(0, 0.25, 0), dark)                         # plinth
	_box(Vector3(0.8, 2.6, 0.9), Vector3(-0.55, 1.8, 0), stone)                      # legs
	_box(Vector3(0.8, 2.6, 0.9), Vector3(0.55, 1.8, 0), stone)
	_box(Vector3(0.95, 0.35, 1.15), Vector3(-0.55, 0.68, 0.1 * f), br)               # boots
	_box(Vector3(0.95, 0.35, 1.15), Vector3(0.55, 0.68, 0.1 * f), br)
	_box(Vector3(2.0, 0.55, 1.15), Vector3(0, 3.3, 0), br)                           # belt
	_box(Vector3(2.4, 2.1, 1.3), Vector3(0, 4.6, 0), light)                          # torso
	_box(Vector3(1.6, 0.9, 0.2), Vector3(0, 4.2, 0.7 * f), stone)                    # breastplate
	for sx in [-1.0, 1.0]:
		_box(Vector3(1.05, 0.55, 1.35), Vector3(1.5 * sx, 5.55, 0), br)             # pauldrons
		_strut(Vector3(1.55 * sx, 5.3, 0), Vector3(0.32 * sx, 3.75, 0.95 * f), Vector2(0.55, 0.6), stone)   # arms down to the hilt
	_box(Vector3(0.8, 0.85, 0.85), Vector3(0, 6.15, 0), stone)                       # head
	_box(Vector3(0.92, 0.35, 0.95), Vector3(0, 6.55, 0), br)                         # helm
	_box(Vector3(0.14, 0.45, 1.0), Vector3(0, 6.9, 0), br)                           # crest
	var visor := _box(Vector3(0.6, 0.09, 0.05), Vector3(0, 6.2, 0.44 * f), _glow_mat(2.0))
	visor.name = "Visor"
	_seam_mats.append(visor.material_override)
	# great sword planted in front
	_box(Vector3(0.16, 3.2, 0.55), Vector3(0, 1.85, 1.25 * f), _stone("stone_light"))
	_box(Vector3(1.3, 0.2, 0.3), Vector3(0, 3.5, 1.25 * f), br)
	_box(Vector3(0.14, 0.6, 0.14), Vector3(0, 3.85, 1.15 * f), br)
	_crystal_base_y = 4.75
	_eye = _make_crystal(Vector3(0, _crystal_base_y, 0.72 * f), 0.7, 0.3)
	_eye.name = "Crystal"
	_make_cracks([[Vector3(-0.8, 3.9, 0.66 * f), Vector3(-0.2, 5.4, 0.66 * f)], [Vector3(1.21, 3.8, -0.3), Vector3(1.21, 5.3, 0.4)], [Vector3(-0.55, 1.0, 0.46 * f), Vector3(-0.4, 2.8, 0.46 * f)]])

# Keystone (10 m): two stone piers and a round arch, a floating wedge stone in the middle with glowing seams in the team
# colour: dim while locked, bright and pulsing at 1 Hz (game time) once it can be hurt.
func _build_keystone(h: float) -> void:
	var stone := _stone("stone")
	var dark := _stone("stone_dark")
	var br := _bronze()
	_box(Vector3(6.6, 0.6, 3.2), Vector3(0, 0.3, 0), dark)
	for sx in [-1.0, 1.0]:
		_box(Vector3(1.3, 6.4, 1.8), Vector3(2.45 * sx, 3.8, 0), stone)
		_box(Vector3(1.55, 0.3, 2.05), Vector3(2.45 * sx, 7.1, 0), br)
	# arch: 7 voussoirs on a half circle (radius 2.45 to the stone centre, springing at 7.25 m)
	var cy := 7.25
	for i in 7:
		var a0 := PI * float(i) / 7.0
		var a1 := PI * float(i + 1) / 7.0
		var p0 := Vector3(cos(a0) * 2.45, cy + sin(a0) * 2.45, 0)
		var p1 := Vector3(cos(a1) * 2.45, cy + sin(a1) * 2.45, 0)
		_strut(p0, p1, Vector2(1.25, 1.8), stone)
	# floating wedge (wider at the top), seams glow in the team colour
	_crystal_base_y = 4.6
	var wedge := MeshInstance3D.new()
	var wm := CylinderMesh.new(); wm.top_radius = 1.15; wm.bottom_radius = 0.62; wm.height = 3.0; wm.radial_segments = 4; wm.rings = 1
	wedge.mesh = wm
	wedge.material_override = _stone("stone_light")
	wedge.position = Vector3(0, _crystal_base_y, 0)
	wedge.rotation_degrees = Vector3(0, 45, 0)
	wedge.scale = Vector3(1.25, 1.25, 1.25)   # round 8 MAIN 3 item 2: the core x1.25
	wedge.name = "Crystal"
	add_child(wedge)
	parts += 1
	_eye = wedge
	_crystal_mat = _glow_mat(0.2)
	_seam_mats.append(_crystal_mat)
	for y in [-0.9, 0.0, 0.9]:
		var w: float = 0.62 + (1.15 - 0.62) * (float(y) + 1.5) / 3.0
		var s := _box(Vector3(w * 1.44, 0.07, w * 1.44), Vector3(0, y, 0), _crystal_mat, wedge)
		s.rotation_degrees = Vector3(0, 0, 0)
	# round 9 MAIN 2 item 3: an emissive core sphere 3.2 m across (energy 3.0, team colour) around the wedge; the
	# Keystone's light reaches 18 m so the plaza floor is lit by it (ref: the core is the light source of the base)
	_core = MeshInstance3D.new()
	# round 10 MAIN 3 item 1 (brief iter_10/visual/base.md): the core x2.9 (radius 1.6 -> 4.6 m, 9.2 m tall) so it reads
	# >= 200 px in the --qa=base frame; lifted so its lowest point stays 1.5 m above the 0.6 m plinth; thinner alpha so
	# the arch and the wedge show through. Hit box and ring radius unchanged.
	var sph := SphereMesh.new(); sph.radius = CORE_R; sph.height = CORE_R * 2.0; sph.radial_segments = 32; sph.rings = 16
	_core.mesh = sph
	# round 11 MAIN 3 item 2 (brief iter_11/visual/base.md, QA 10 S3 5: a flat white ball): a team-tinted shell
	# (SHELL_COL, emission SHELL_E instead of 3.0, which washed to white) with 3 dark bands (#20242C, 8 % of the height
	# each) so it reads as an object.
	_core_mat = _glow_mat(SHELL_E)
	_core_mat.albedo_color = SHELL_COL[team]
	_core_mat.albedo_color.a = 0.88
	_core_mat.emission = SHELL_COL[team]
	_core_mat.rim = 0.3
	_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_core_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_core.material_override = _core_mat
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color("#20242C"); band_mat.roughness = 0.8; band_mat.metallic = 0.1
	var bh := CORE_R * 2.0 * 0.08
	for by in [-0.45 * CORE_R, 0.0, 0.45 * CORE_R]:
		var band := MeshInstance3D.new()
		var cm := CylinderMesh.new(); cm.height = bh; cm.radial_segments = 32; cm.rings = 1
		cm.top_radius = sqrt(maxf(0.0, CORE_R * CORE_R - pow(by + bh * 0.5, 2.0))) + 0.06
		cm.bottom_radius = sqrt(maxf(0.0, CORE_R * CORE_R - pow(by - bh * 0.5, 2.0))) + 0.06
		band.mesh = cm
		band.material_override = band_mat
		band.position = Vector3(0, by, 0)
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		band.name = "Band"
		_core.add_child(band)
		parts += 1
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core.position = Vector3(0, 0.6 + 1.5 + CORE_R * 1.06, 0)   # 1.5 m clear of the plinth even at the +6 % pulse
	_core.name = "Core"
	add_child(_core)
	parts += 1
	# inner edge of the arch glows too
	for i in 7:
		var a := PI * (float(i) + 0.5) / 7.0
		_box(Vector3(0.12, 0.12, 1.84), Vector3(cos(a) * 1.8, cy + sin(a) * 1.8, 0), _crystal_mat)
	_make_cracks([[Vector3(-2.0, 1.5, 0.91), Vector3(-2.6, 4.0, 0.91)], [Vector3(2.2, 2.0, 0.91), Vector3(2.8, 5.2, 0.91)], [Vector3(-2.3, 2.5, -0.91), Vector3(-2.0, 5.5, -0.91)]])

# Gatewarden (4.6 m, round 8 MAIN 1 item 3): a squat stone gate-keeper on a plinth, bronze shoulder plates, a tall
# bronze-tipped pike planted beside it and a team-coloured crystal in its chest. Our own design.
func _build_gatewarden(h: float) -> void:
	var stone := _stone("stone")
	var dark := _stone("stone_dark")
	var br := _bronze()
	var f := -1.0 if team == Data.BLUE else 1.0
	_box(Vector3(2.4, 0.6, 2.4), Vector3(0, 0.3, 0), dark)                  # plinth
	_box(Vector3(1.7, 1.6, 1.3), Vector3(0, 1.4, 0), stone)                 # lower body / robe
	_box(Vector3(2.0, 1.3, 1.4), Vector3(0, 2.75, 0), _stone("stone_light"))  # chest
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.8, 0.4, 1.2), Vector3(1.15 * sx, 3.45, 0), br)        # shoulder plates
	_box(Vector3(0.75, 0.7, 0.75), Vector3(0, 3.8, 0), stone)               # head
	_box(Vector3(0.85, 0.22, 0.85), Vector3(0, 4.25, 0), br)                # helm band
	_strut(Vector3(1.5, 0.6, 0.5 * f), Vector3(1.5, 4.4, 0.5 * f), Vector2(0.16, 0.16), br)   # pike shaft
	_box(Vector3(0.12, 0.7, 0.4), Vector3(1.5, 4.75, 0.5 * f), _stone("stone_light"))         # pike blade
	_box(Vector3(2.2, 0.16, 1.5), Vector3(0, 2.05, 0), br)                  # belt
	_crystal_base_y = 2.8
	_eye = _make_crystal(Vector3(0, _crystal_base_y, 0.72 * f), 0.6, 0.26)
	_eye.name = "Crystal"
	_make_cracks([[Vector3(-0.6, 1.0, 0.66 * f), Vector3(-0.2, 2.2, 0.66 * f)], [Vector3(0.86, 0.9, -0.3), Vector3(0.86, 2.0, 0.3)]])

# Wardstone (8 m, round 8 MAIN 1 item 4): a tall tapering lit standing stone on a stepped base, bronze bands, a team-
# coloured crystal on top and a glowing halo ring around its middle. It does not attack. Our own design.
func _build_wardstone(h: float) -> void:
	var stone := _stone("stone")
	var dark := _stone("stone_dark")
	var light := _stone("stone_light")
	var br := _bronze()
	_box(Vector3(3.6, 0.5, 3.6), Vector3(0, 0.25, 0), dark)
	_box(Vector3(2.8, 0.5, 2.8), Vector3(0, 0.75, 0), stone)
	_box(Vector3(1.8, 2.4, 1.8), Vector3(0, 2.2, 0), light)
	_box(Vector3(1.5, 2.2, 1.5), Vector3(0, 4.5, 0), light)
	_box(Vector3(1.15, 1.6, 1.15), Vector3(0, 6.4, 0), light)
	_box(Vector3(1.95, 0.16, 1.95), Vector3(0, 3.42, 0), br)
	_box(Vector3(1.62, 0.16, 1.62), Vector3(0, 5.62, 0), br)
	var seam := _glow_mat(1.4)
	_seam_mats.append(seam)
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.08, 5.6, 0.08), Vector3(0.78 * sx, 3.9, 0.78), seam)
		_box(Vector3(0.08, 5.6, 0.08), Vector3(0.78 * sx, 3.9, -0.78), seam)
	_crystal_base_y = h + 0.5
	_eye = _make_crystal(Vector3(0, _crystal_base_y, 0), 1.3, 0.55)
	_eye.name = "Crystal"
	var halo := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 1.7; tm.outer_radius = 1.95; tm.rings = 24; tm.ring_segments = 6
	halo.mesh = tm
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tc := Data.team_color(team)
	hm.albedo_color = tc.lightened(0.3)
	halo.material_override = hm
	halo.position = Vector3(0, 4.6, 0)
	halo.name = "Halo"
	add_child(halo)
	_rings.append(halo)
	parts += 1
	_make_cracks([[Vector3(-0.5, 1.4, 0.91), Vector3(0.2, 3.0, 0.91)], [Vector3(0.91, 1.6, -0.4), Vector3(0.91, 3.3, 0.3)]])

# round 8 MAIN 2 item 2: the phase-2 ring on the ground (10 m), drawn in the ATTACKERS' colour, white while blocked
func _build_ring() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	var tm := TorusMesh.new(); tm.inner_radius = RING_R - 0.35; tm.outer_radius = RING_R; tm.rings = 48; tm.ring_segments = 4
	_ring.mesh = tm
	_ring.scale = Vector3(1, 0.15, 1)
	_ring.position = Vector3(0, 0.08, 0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Data.team_color(1 - team).lightened(0.2)
	_ring.material_override = _ring_mat
	_ring.visible = false
	add_child(_ring)

# living heroes of `t` inside the ring (flat distance)
func heroes_in_ring(t: int) -> int:
	var n := 0
	for hh in _grp("hero"):
		if is_instance_valid(hh) and hh.get("team") == t and hh.get("alive") != false:
			if Vector2(hh.global_position.x - global_position.x, hh.global_position.z - global_position.z).length() <= RING_R:
				n += 1
	return n

func in_ring(p: Vector3) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() <= RING_R

# phase 2 damage factor: 0 when the source is outside the ring; 1 / 0.5 / 0 for 0 / 1 / 2+ defenders in the ring.
# A grunt's source is its own position. A hero's hit: with the shooter's position (hero_damage(), or Tower.shooter_pos
# set by the caller) the shooter must stand in the ring. Round 10 MAIN 2 item 1 (QA 9 S1: a hero in the ring did 0
# while any team mate stood outside): the fallback for hits without a shooter position tests ONLY that an attacking
# hero is in the ring; the round-9 "no attacker outside within SHOOT_R" clause and SHOOT_R are gone.
# Round 10 MAIN 2 item 4 [design, not in the reference; logged so it can be removed]: KS_FRAY_AFTER s after phase2_at
# the defenders' block frays: 2+ defenders x0 -> x0.25, 1 defender x0.5 -> x0.75.
const KS_FRAY_AFTER := 180.0
const SHELL_COL := [Color("#4DA3FF"), Color("#FF5A4D")]   # round 11: Keystone shell, Covenant / Hollow (team 0 / 1)
const SHELL_E := 1.2
const CORE_R := 4.6                  # round 10 MAIN 3 item 1: Keystone core sphere radius (round 9: 1.6)
static var shooter_pos := Vector3.INF   # set by a hero's hit code right before take_damage (cleared after)
var ring_blocked := 0                   # hero hits blocked because the shooter stood outside (selftest / [ring] log)
var ring_frayed := false
var _ring_log_t := -99.0
func ring_factor(from_team: int, from_creep: bool) -> float:
	var inside := false
	if from_creep and _src_pos != Vector3.INF:
		inside = in_ring(_src_pos)
	elif from_creep:
		for u in _grp("creep"):
			if is_instance_valid(u) and u.get("team") == from_team and u.get("alive") and in_ring(u.global_position):
				inside = true; break
	elif _hero_src != Vector3.INF:
		inside = in_ring(_hero_src)
	else:
		inside = heroes_in_ring(from_team) > 0
	if not inside:
		if not from_creep:
			ring_blocked += 1
			if _match_time() - _ring_log_t > 10.0:
				_ring_log_t = _match_time()
				print("[ring] blocked outside shot t=%.1f team=%d" % [_match_time(), from_team])
		return 0.0
	var dn := heroes_in_ring(team)
	if is_frayed():
		return 1.0 if dn == 0 else (0.75 if dn == 1 else 0.25)
	return 1.0 if dn == 0 else (0.5 if dn == 1 else 0.0)

func is_frayed() -> bool:
	return kind == "Keystone" and phase == 2 and phase2_at >= 0.0 and _match_time() - phase2_at >= KS_FRAY_AFTER

func _ring_tick(delta: float) -> void:
	if _ring == null: return
	_ring.visible = phase == 2
	if phase != 2: return
	_ring_t += delta
	if _ring_t < 0.25: return
	_ring_t = 0.0
	if not ring_frayed and is_frayed():
		ring_frayed = true
		print("[obj] keystone ring frays team=%s t=%.1f" % [Data.team_name(team), _match_time()])
		var mf = get_node_or_null("/root/Main")
		if mf and mf.has_method("_toast"): mf._toast("The ring frays — defenders block less")
	ring_defenders = heroes_in_ring(team)
	_ring_mat.albedo_color = Color(1, 1, 1) if ring_defenders >= 2 else Data.team_color(1 - team).lightened(0.2)
	if ring_defenders >= 2 and _match_time() - _ring_toast_t > 6.0:
		var mn = get_node_or_null("/root/Main")
		if mn and mn.has_method("on_ring_blocked"):
			_ring_toast_t = _match_time()
			mn.on_ring_blocked(self)

# visual update, game time (called from _physics_process)
func _animate(delta: float) -> void:
	if _eye and kind == "Bulwark":
		# round 9 MAIN 2 item 3: the head turns toward its target at <= 120 deg/s; idle: slow sweep +-30 deg
		var want := 0.0
		if _target_ok(_tgt):
			var d: Vector3 = _tgt.global_position - _eye.global_position
			want = atan2(-d.x, -d.z) - global_rotation.y
		else:
			want = deg_to_rad(30.0) * sin(_t * 0.5) + (PI if team == Data.BLUE else 0.0)
		_eye.rotation.y = rotate_toward(_eye.rotation.y, want, deg_to_rad(120.0) * delta)
		_eye.position.y = _crystal_base_y + 0.15 * sin(_t * 1.6)
		if _lens_mat:
			_flash_t = maxf(0.0, _flash_t - delta)
			_lens_mat.emission_energy_multiplier = 4.0 if _flash_t > 0.0 else 2.2
	elif _eye:
		_eye.rotation.y += deg_to_rad(20.0) * delta
		_eye.position.y = _crystal_base_y + 0.15 * sin(_t * 1.6)
	if _core:
		var tc := Data.team_color(team)
		if phase == 2:
			_core_mat.emission = SHELL_COL[team].lerp(Color(1, 1, 1), 0.25)
			_core_mat.emission_energy_multiplier = SHELL_E * 1.4
			_core.scale = Vector3.ONE * (1.0 + 0.06 * sin(_t * TAU))   # round 10: the big core pulses +-6 % (still 1.5 m over the plinth)
		else:
			_core_mat.emission = SHELL_COL[team]
			_core_mat.emission_energy_multiplier = SHELL_E * (0.9 + 0.1 * sin(_t * PI))
			_core.scale = Vector3.ONE
	for i in _rings.size():
		_rings[i].rotation.y += deg_to_rad(12.0 if i == 0 else -9.0) * delta
	var hurt := hp < max_hp * 0.5
	for c in _cracks:
		c.visible = hurt
	var base := 2.0                                                    # round 6 MAIN 2 item 6: crystal emission up (was 1.2 / 1.5)
	if kind == "Keystone":
		base = 0.5 if locked() else 2.6 * (0.75 + 0.25 * sin(_t * TAU * 1.0))
	if hurt:
		base *= 0.55 + 0.45 * float(int(_t * 9.0) % 3 != 0)          # flicker below 50 % hp
	if _atk_t > 0.0 and _atk_t <= WINDUP:
		base *= 3.0                                                      # 0.25 s wind-up before the next shot
	if _crystal_mat:
		_crystal_mat.emission_energy_multiplier = base
	if _beam_t > 0.0:
		_beam_t -= delta
		if _beam_t <= 0.0:
			_beam.visible = false

func _fire_beam(to: Vector3) -> void:
	var from := _eye.global_position if _eye else global_position + Vector3(0, _height(), 0)
	var d := from.distance_to(to)
	if d < 0.1: return
	_beam.global_position = (from + to) * 0.5
	var up := (to - from) / d
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := up.cross(ref).normalized()
	var z := x.cross(up).normalized()
	_beam.global_basis = Basis(x, up * d, z)
	_beam.visible = true
	_beam_t = BEAM_TIME

func _protected_from_hero() -> bool:
	if kind != "Keystone" and locked(): return true
	if kind == "Keystone" and phase == 2:
		return locked() or _match_time() < _invuln_until   # phase 2: the ring decides (ring_factor), not the gate
	if kind == "Keystone":
		# round 6 MAIN 1a: unlocked, it still needs the attackers' grunts inside its beam (22 m) before heroes can hurt
		# it (run expC: a lone demo hero did 96 % of the Keystone's damage and the match ended at 8:16)
		if locked(): return true
		if _ks_grunt_in_beam(): return false
		return _match_time() > _gate_open_until    # round 7 MAIN 1b item 1: open GATE_GRACE s after the last grunt
	# exposed (weak-point open) once below 50% HP; round 6 MAIN 1a: a Bulwark only from 5:00 (fortification ends)
	if hp < max_hp * 0.5 and (kind != "Bulwark" or _match_time() >= RAMP_TO):
		return false
	for u in _grp("creep"):
		if is_instance_valid(u) and u.get("team") != team and u.get("alive"):
			if global_position.distance_to(u.global_position) < guard_radius:
				return false
	return true

func _ks_grunt_in_beam() -> bool:
	for u in _grp("creep"):
		if is_instance_valid(u) and u.get("team") != team and not u.get("neutral") and u.get("alive"):
			if global_position.distance_to(u.global_position) < atk_range:
				return true
	return false

# seconds since this team's Keystone was unlocked (-1 = still locked / not a Keystone)
func unlocked_for() -> float:
	var mn = get_node_or_null("/root/Main")
	if kind != "Keystone" or mn == null or not ("ks_unlocked_at" in mn): return -1.0
	var ua: float = float(mn.ks_unlocked_at.get(team, -1.0))
	return -1.0 if ua < 0.0 else _match_time() - ua

# round 7 MAIN 1b item 5, the spec's fallback, OFF by default: the passive run of 7e84907 ended by itself at 16:28
# (band 12:00-20:00), and the spec allows the fallback only when it has no [end] by 20:00. LB_CRACK=1 switches it on:
# a Keystone unlocked for more than 5:00 "cracks", losing 1 % of max hp every 2 s (toast + print once; 50 % alarm).
const CRACK_AFTER := 300.0
const CRACK_EVERY := 2.0
const CRACK_FRAC := 0.01
var CRACK_ON := OS.get_environment("LB_CRACK") == "1"
var dmg_crack := 0.0
var _crack_t := 0.0
var _crack_told := false
func _crack_tick(delta: float) -> void:
	_crack_t += delta
	if _crack_t < CRACK_EVERY: return
	_crack_t -= CRACK_EVERY
	var mn = get_node_or_null("/root/Main")
	if not _crack_told:
		_crack_told = true
		if mn and mn.has_method("on_keystone_cracking"): mn.on_keystone_cracking(self)
	var a := max_hp * CRACK_FRAC
	dmg_crack += minf(a, maxf(hp, 0.0))
	hp -= a
	if not _half_told and hp < max_hp * ALARM_AT and hp > 0.0:
		_half_told = true
		if mn and mn.has_method("on_keystone_half"): mn.on_keystone_half(self)
	if _bar: _bar.set_ratio(hp / max_hp)
	if hp <= 0.0: _die(1 - team)

var _t := 0.0
var beam_frame := -1

func _physics_process(delta: float) -> void:
	if Prof.on:
		var t0 := Time.get_ticks_usec(); _tick(delta); Prof.add("tower", t0)
	else:
		_tick(delta)

func _tick(delta: float) -> void:
	if not alive:
		return
	_t += delta
	exposed = hp < max_hp * 0.5
	if kind == "Keystone" and not locked() and _ks_grunt_in_beam():
		_gate_open_until = _match_time() + GATE_GRACE
	if kind == "Keystone" and CRACK_ON and unlocked_for() > CRACK_AFTER:
		_crack_tick(delta)
	if _shield_mesh and _look_tick():   # round 9 MAIN 1: 10 Hz (it scanned every grunt every tick)
		_shield_mesh.visible = team != Data.BLUE and _protected_from_hero()   # only enemy shields matter to the player; ally domes blocked the camera
	if _atk_t > 0.0:
		var _atk_prev := _atk_t
		_atk_t -= delta
		if _atk_prev > WINDUP and _atk_t <= WINDUP and Audio.has_method("objective_charge") and _target_ok(_tgt):
			Audio.objective_charge(global_position)   # round 5 SIDE A 2 item 4
	_animate(delta)
	if kind == "Keystone": _ring_tick(delta)
	if atk_dmg <= 0.0: return          # round 8: the Wardstone does not attack
	if _atk_t <= 0.0:
		# round 9 MAIN 1 item 2: a locked objective does not look for targets; an open one re-targets at 10 Hz and keeps
		# its target between looks while it stays valid, alive and in range
		if locked():
			_tgt = null
			return
		if _look_tick() or _never_looked:
			_tgt = _find_target(); _never_looked = false
		elif not _target_ok(_tgt):
			_tgt = null
		var tgt = _tgt
		if tgt:
			_atk_t = atk_cd
			# round 5 (QA 4 feel note 2: the beam showed at once, the 30 m/s bolt landed 0.40-0.66 s later): the beam IS
			# the shot, so the damage lands on the frame the beam is drawn (selftest + ruler "tower beam to damage")
			_fire_beam(tgt.global_position + Vector3(0, 0.8, 0))
			_flash_t = 0.12
			beam_frame = Engine.get_physics_frames()
			if tgt.has_method("take_damage"):
				tgt.take_damage(beam_damage_to(tgt), team, false, tgt.global_position + Vector3(0, 0.8, 0))
			Audio.play_at("tower_shot", global_position, -8.0)

# round 6 MAIN 1a item 1: the Keystone's beam hits grunts for x0.5 so waves reach it; heroes take the full 95
func beam_damage_to(tgt) -> float:
	if kind == "Keystone" and tgt != null and tgt.is_in_group("creep"):
		return atk_dmg * (KEYSTONE_GRUNT_BEAM_LATE if unlocked_for() >= BEAM_LATE_AFTER else KEYSTONE_GRUNT_BEAM)
	return atk_dmg

var _never_looked := true
func _target_ok(u) -> bool:
	return u != null and is_instance_valid(u) and u.get("alive") != false and u.get("team") != team \
		and global_position.distance_to(u.global_position) < atk_range

func _find_target():
	var best = null
	var bd := atk_range
	# prioritise creeps, then hero
	for u in _grp("creep"):
		if not is_instance_valid(u) or u.get("team") == team or u.get("team") == Data.NEUTRAL or not u.get("alive"): continue
		var d := global_position.distance_to(u.global_position)
		if d < bd: bd = d; best = u
	if best == null:
		for u in _grp("hero"):
			if not is_instance_valid(u) or u.get("team") == team or not u.get("alive"): continue
			var d := global_position.distance_to(u.global_position)
			if d < bd: bd = d; best = u
	return best

func _match_time() -> float:
	var mn = get_node_or_null("/root/Main")
	return float(mn.get("match_time")) if mn else 0.0

# grunt damage multiplier of this objective at the current match time (round 6 MAIN 1a item 4)
func grunt_mult() -> float:
	if kind == "Bulwark":
		var k := clampf((_match_time() - RAMP_FROM) / (RAMP_TO - RAMP_FROM), 0.0, 1.0)
		return lerpf(RAMP_MIN, 1.0, k)
	if kind == "Colossus":
		return COLOSSUS_GRUNT
	if kind == "Keystone":
		return float(Data.PACE.ks_p2_grunt) if phase == 2 else KEYSTONE_GRUNT
	if kind == "Gatewarden" or kind == "Wardstone":
		return GATE_GRUNT
	return 1.0

# round 6 MAIN 1a (builder's rule, see dev.md): Bulwark fortification also against heroes. The first enemy Bulwark took
# 97-100 % of its damage from heroes (the demo hero's gun: 30.7 x ~7/s, 1188 -> 0 in 9 s at 2:15), so the grunt-only
# ramp could not move it. Heroes x HERO_RAMP_MIN until 2:00, linear to x1.0 at 5:00; Colossus / Keystone untouched.
func hero_mult() -> float:
	if kind == "Bulwark":
		var k := clampf((_match_time() - RAMP_FROM) / (RAMP_TO - RAMP_FROM), 0.0, 1.0)
		return lerpf(HERO_RAMP_MIN, 1.0, k)
	if kind == "Keystone":
		return float(Data.PACE.ks_p2_hero) if phase == 2 else KEYSTONE_HERO   # round 11: phase 2 from the pace table
	return 1.0

# a grunt's hit (melee, or a ranged grunt's shot: creep.gd applies it when it fires, its projectile is visual only)
func grunt_damage(amount: float, from_team: int, hit_pos := Vector3.ZERO, src_pos := Vector3.INF) -> void:
	_grunt_hit = true
	_src_pos = src_pos
	take_damage(amount, from_team, false, hit_pos if hit_pos != Vector3.ZERO else global_position)
	_grunt_hit = false
	_src_pos = Vector3.INF

var _hero_src := Vector3.INF
func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

# round 9 MAIN 2 item 2: a hero's hit with the shooter's position (the phase-2 ring tests the shooter, not its allies)
func hero_damage(amount: float, from_team: int, src_pos: Vector3, crit := false, hit_pos := Vector3.ZERO) -> void:
	_hero_src = src_pos
	take_damage(amount, from_team, crit, hit_pos)
	_hero_src = Vector3.INF

# round 10 MAIN 2 item 5 lever (b) defence call: hero hits on a Bulwark / Colossus ([match time, hp lost])
var hero_hits: Array = []
var last_hero_hit_t := -1000.0
func hero_loss(window: float) -> float:
	var now := _match_time()
	while not hero_hits.is_empty() and now - float(hero_hits[0][0]) > window:
		hero_hits.pop_front()
	var sum := 0.0
	for h in hero_hits: sum += float(h[1])
	return sum

# round 11 MAIN 1 step 3 late soften [design, logged, removable]: from Data.PACE.late_soften_from living Gatewardens and
# Wardstones take +late_soften_per_min per minute more damage (cap late_soften_cap), so a level match still opens
static func soften_at(mt: float) -> float:
	var f0: float = float(Data.PACE.late_soften_from)
	if mt <= f0: return 1.0
	return 1.0 + minf(float(Data.PACE.late_soften_cap), float(Data.PACE.late_soften_per_min) * (mt - f0) / 60.0)

func take_damage(amount: float, from_team: int, crit := false, hit_pos := Vector3.ZERO) -> void:
	if not alive or from_team == team:
		return
	if _hero_src == Vector3.INF and shooter_pos != Vector3.INF and not _grunt_hit:
		_hero_src = shooter_pos
		take_damage(amount, from_team, crit, hit_pos)
		_hero_src = Vector3.INF
		return
	# heroes are blocked while protected; creeps always damage
	var from_creep := _grunt_hit
	if not from_creep and _hero_src == Vector3.INF:   # round 10 (SIDE A merge note 4): a hit with a shooter position is never guessed a grunt's
		for u in _grp("creep"):
			if is_instance_valid(u) and u.get("team") == from_team and hit_pos.distance_to(u.global_position) < 3.0:
				from_creep = true; break
	if locked():
		Juice.damage_number(global_position + Vector3(0,6,0), 0, Color(0.6,0.8,1.0))
		return
	if kind == "Keystone" and _match_time() < _invuln_until:
		Juice.damage_number(global_position + Vector3(0,6,0), 0, Color(1.0,1.0,1.0))
		return
	if _protected_from_hero() and not from_creep:
		Juice.damage_number(global_position + Vector3(0,4,0), 0, Color(0.6,0.8,1.0))
		return
	if kind == "Keystone" and phase == 2:
		amount *= ring_factor(from_team, from_creep)
		if amount <= 0.0:
			Juice.damage_number(global_position + Vector3(0,4,0), 0, Color(1.0,1.0,1.0))
			return
	if kind == "Gatewarden" or kind == "Wardstone":
		amount *= soften_at(_match_time())   # round 11 late soften (Data.PACE): 1.0 before 20:00
	if _grunt_hit:
		amount *= grunt_mult()
		dmg_grunt += minf(amount, maxf(hp, 0.0))
		if kind == "Keystone" and phase == 2: p2_grunt += minf(amount, maxf(hp, 0.0))
	else:
		amount *= hero_mult()
		dmg_hero += minf(amount, maxf(hp, 0.0))
		if kind == "Keystone" and phase == 2: p2_hero += minf(amount, maxf(hp, 0.0))
		if kind == "Bulwark" or kind == "Colossus":
			hero_hits.append([_match_time(), minf(amount, maxf(hp, 0.0))])
			last_hero_hit_t = _match_time()
		if _dmglog:
			var st := get_stack()
			var src := "?"
			if st.size() > 1: src = "%s:%d %s" % [str(st[1].source).get_file(), st[1].line, st[1].function]
			print("[dmglog] t=%.1f %s %s %.1f from %s" % [_match_time(), kind, "" if lane < 0 else str(lane), amount, src])
	hp -= amount
	if kind == "Keystone" and phase == 1 and hp <= max_hp * PHASE2_AT:
		hp = max_hp * PHASE2_AT
		phase = 2
		phase2_at = _match_time()
		_invuln_until = phase2_at + CRACK_INVULN
		var m2 = get_node_or_null("/root/Main")
		if m2 and m2.has_method("on_keystone_phase2"): m2.on_keystone_phase2(self)
	if kind == "Keystone" and not _half_told and hp < max_hp * ALARM_AT and hp > 0.0:
		_half_told = true
		var mk = get_node_or_null("/root/Main")
		if mk and mk.has_method("on_keystone_half"): mk.on_keystone_half(self)
	if _bar:
		_bar.set_ratio(hp / max_hp)
	Juice.damage_number(global_position + Vector3(0,4,0), amount, Color(1,0.9,0.5), crit)
	if hp <= 0.0:
		_die(from_team)

func _die(from_team: int) -> void:
	alive = false
	Audio.objective_fell(self, team)   # round 5 SIDE A 2 item 4: obj_fall 3D + obj_taken / obj_lost sting
	Juice.shake(0.5)
	Juice.flash(Color(1,0.8,0.4), 0.3)
	var main = get_node_or_null("/root/Main")
	if main and main.has_method("on_tower_down"):
		main.on_tower_down(self, from_team)
	_leave_rubble()
	queue_free()

# a destroyed objective leaves a rubble pile (5 stone blocks, no collision) for the rest of the match. Its own RNG,
# seeded by the spot, so it never draws from the gameplay RNG.
func _leave_rubble() -> void:
	var scene := get_tree().current_scene if get_tree() else null
	if scene == null: return
	var r := Node3D.new()
	r.name = "Rubble_%s_%d" % [kind, team]
	r.add_to_group("rubble")
	var g := RandomNumberGenerator.new()
	g.seed = hash(Vector3i(roundi(global_position.x), 0, roundi(global_position.z)))
	var stone := _stone("stone_dark")
	var n := 6 if kind == "Keystone" else 5
	var spread := 3.2 if kind == "Keystone" else 1.8
	for i in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := g.randf_range(0.6, 1.3) * (1.4 if kind == "Keystone" else 1.0)
		bm.size = Vector3(s, s * g.randf_range(0.5, 0.9), s * g.randf_range(0.7, 1.1))
		mi.mesh = bm
		mi.material_override = stone
		mi.position = Vector3(g.randf_range(-spread, spread), bm.size.y * 0.4, g.randf_range(-spread, spread))
		mi.rotation = Vector3(g.randf_range(-0.3, 0.3), g.randf_range(0, TAU), g.randf_range(-0.3, 0.3))
		r.add_child(mi)
	scene.add_child(r)
	r.global_position = global_position
