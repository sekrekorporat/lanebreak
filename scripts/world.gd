extends Node3D
class_name World
# LANEBREAK — the street dressing (round 4 MAIN 1): building fronts with doors, shop windows, window rows, ledges and
# cornices; sign boards with our own invented shop names; wall lamps; overhead cables with half-coloured pennants;
# sidewalks, lane centre strips and lane marks; paved jungle camps; cover props (crates, barrels, carts).
# Real game: every lane frame shows building fronts with rows of windows, doors and ledges, sign boards, wall lamps,
# kerbs and road marks and overhead lines, with calm grey walls so team colours stand out (IGN_FhJDzbVRSgE @ 0:50,
# 1:50, 2:40, 3:00). We copy how that READS, not its 1930s city, sign texts or art: ours is an old stone town.
#
# Everything here is visual only: no collision is added or moved (the collision boxes stay in main.gd), so the fixed
# views and the demo stay comparable round to round. Repeated parts are MultiMeshes (one per part type) on render
# layer 2, which the lamp lights skip, so a lamp never adds a light pass to a map-sized MultiMesh.

const TEX := "res://assets/textures/"
const DETAIL_LAYER := 2          # VisualInstance3D.layers bit 2 (value 2)
const SEED := 20261205

# palette (spec 4, 1b): calm grey stone; warmth comes from light, lamps and signs
const C_PLASTER := Color8(0xB4, 0xB0, 0xA8)
const C_ROUGH := Color8(0x98, 0x95, 0x90)
const C_BLOCK := Color8(0x8F, 0x8A, 0x84)
const C_BAND := Color8(0x5E, 0x5A, 0x55)
const C_ROOF := Color8(0x4A, 0x4E, 0x57)
const C_COBBLE := Color8(0x7C, 0x78, 0x73)
const C_WALK := Color8(0xA6, 0xA2, 0x9A)
const C_WOOD := Color8(0x3B, 0x2A, 0x1E)
const C_CRATE := Color8(0x6B, 0x4A, 0x2E)
const C_GLASS := Color8(0x1B, 0x22, 0x30)      # round 5 MAIN 3c (was 1E2A38)
const C_LIT_SHOP := Color8(0xFF, 0xC4, 0x7A)
const C_LIT_UP := Color8(0xFF, 0xB8, 0x68)     # round 5 MAIN 3a/3c: warmer lit windows (was FFD9A0)
const C_IRON := Color8(0x22, 0x25, 0x2B)
const C_LANTERN := Color8(0xFF, 0xC0, 0x7A)
const C_SIGN := Color8(0x1C, 0x1F, 0x26)
const C_SIGN_TEXT := Color8(0xE9, 0xDF, 0xC8)
const C_CABLE := Color8(0x1A, 0x1A, 0x1A)
const C_BLADE_AMBER := Color8(0xE8, 0x86, 0x1C)   # round 6 MAIN 2 item 2: blade-sign light boxes (never blue: lookcheck reads blue as sky)
const C_BLADE_RED := Color8(0xD0, 0x3E, 0x26)
const C_BLADE_GREEN := Color8(0x34, 0xA8, 0x52)
const C_BLADE_GOLD := Color8(0xE8, 0xB0, 0x1E)
const C_BLADE_TEXT := Color8(0x16, 0x14, 0x12)
const C_BLUE := Color8(0x4F, 0xB3, 0xFF)
const C_RED := Color8(0xFF, 0x66, 0x58)

# our own invented shop names (none appears in the reference footage)
const SHOP_NAMES := ["EMBER & SONS", "THE GILDED ANVIL", "SHARDWRIGHT", "LANTERN ROW", "COVENANT ARMS",
	"SLATE & SALT", "OLD KILN BAKERY", "THE IRON KETTLE", "WICK & TALLOW", "COPPERGATE", "THE CROOKED NAIL",
	"BELLMAKER", "MOSSWORTH TEA", "THE TWO RAVENS", "HEARTHSTONE INN", "QUILL & SEAL", "ASHWELL APOTHECARY",
	"THE BRASS OWL", "GREYWATER FISH", "TINKER'S YARD", "STONEBRIDGE BANK", "THE AMBER CUP", "MARROW & CO.",
	"NORTHWICK BOOKS", "THE PATIENT LAMP", "FLINT & FEATHER", "OAKHOLLOW", "THE SALT CELLAR"]

var rng := RandomNumberGenerator.new()   # heights + wall pick: same sequence (and so same heights) as round 3's demo
var draws := 0                           # draws taken from rng (main.gd re-syncs the global RNG in --demo)
var deco := RandomNumberGenerator.new()  # look-only choices (lit windows, names): never touches gameplay
var safe_gfx := false
var buildings: Array = []                # [{pos, size}] footprints (for the face-visibility test)
var _parts := {}                         # part name -> Array[Transform3D]
var _part_mesh := {}                     # part name -> Mesh
var _part_mat := {}                      # part name -> Material
var _wall_mats: Array = []
var _roof_mat: Material
var _band_mat: Material
var _sign_i := 0
var stats := {}                          # counts for the selftest / dev.md
var lights := 0

func setup(gfx_safe: bool) -> void:
	safe_gfx = gfx_safe
	rng.seed = SEED
	deco.seed = SEED + 7
	_wall_mats = [mat("worn_plaster_wall", C_PLASTER, 0.22), mat("rustic_stone_wall", C_ROUGH, 0.25), mat("medieval_blocks_02", C_BLOCK, 0.25)]
	_roof_mat = mat("roof_slates_02", C_ROOF, 0.35)
	_band_mat = mat("medieval_blocks_02", C_BAND, 0.3)
	var unit := BoxMesh.new(); unit.size = Vector3.ONE
	var glass := StandardMaterial3D.new(); glass.albedo_color = C_GLASS; glass.roughness = 0.15; glass.metallic = 0.35
	var lit_up := StandardMaterial3D.new(); lit_up.albedo_color = C_LIT_UP.darkened(0.55); lit_up.emission_enabled = true; lit_up.emission = C_LIT_UP; lit_up.emission_energy_multiplier = 1.25
	var lit_shop := StandardMaterial3D.new(); lit_shop.albedo_color = C_LIT_SHOP.darkened(0.5); lit_shop.emission_enabled = true; lit_shop.emission = C_LIT_UP; lit_shop.emission_energy_multiplier = 0.95   # round 6 MAIN 2 item 5: warmer, dimmer (white share)
	var shop_low := StandardMaterial3D.new(); shop_low.albedo_color = Color8(0x3A, 0x22, 0x12); shop_low.emission_enabled = true; shop_low.emission = Color8(0x8A, 0x4A, 0x1C); shop_low.emission_energy_multiplier = 0.6
	var silhouette := StandardMaterial3D.new(); silhouette.albedo_color = Color8(0x1A, 0x14, 0x10); silhouette.roughness = 1.0
	var frame := mat("medieval_blocks_02", Color8(0x7A, 0x76, 0x70), 0.5)
	var wood := StandardMaterial3D.new(); wood.albedo_color = C_WOOD; wood.roughness = 0.8
	var iron := StandardMaterial3D.new(); iron.albedo_color = C_IRON; iron.roughness = 0.55; iron.metallic = 0.6
	var lantern := StandardMaterial3D.new(); lantern.albedo_color = C_LANTERN.darkened(0.3); lantern.emission_enabled = true; lantern.emission = C_LANTERN; lantern.emission_energy_multiplier = 3.6
	var board := StandardMaterial3D.new(); board.albedo_color = C_SIGN; board.roughness = 0.7
	var cable := StandardMaterial3D.new(); cable.albedo_color = C_CABLE; cable.roughness = 0.6
	var pen_b := StandardMaterial3D.new(); pen_b.albedo_color = C_BLUE.darkened(0.2); pen_b.emission_enabled = true; pen_b.emission = C_BLUE; pen_b.emission_energy_multiplier = 0.35; pen_b.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pen_r := StandardMaterial3D.new(); pen_r.albedo_color = C_RED.darkened(0.2); pen_r.emission_enabled = true; pen_r.emission = C_RED; pen_r.emission_energy_multiplier = 0.35; pen_r.cull_mode = BaseMaterial3D.CULL_DISABLED
	var crate := StandardMaterial3D.new(); crate.albedo_color = C_CRATE; crate.roughness = 0.85
	var band := StandardMaterial3D.new(); band.albedo_color = Color8(0x2E, 0x30, 0x34); band.roughness = 0.5; band.metallic = 0.5
	var barrel := StandardMaterial3D.new(); barrel.albedo_color = Color8(0x5A, 0x40, 0x2A); barrel.roughness = 0.8
	var tarp := StandardMaterial3D.new(); tarp.albedo_color = Color8(0x5C, 0x5A, 0x48); tarp.roughness = 0.95
	var walk := mat("cobblestone_05", C_WALK, 0.45)
	var strip := mat("cobblestone_05", Color8(0x5F, 0x5C, 0x58), 0.3)
	var mark_b := StandardMaterial3D.new(); mark_b.albedo_color = Color.from_hsv(C_BLUE.h, C_BLUE.s * 0.25, 0.72); mark_b.roughness = 0.9
	var mark_r := StandardMaterial3D.new(); mark_r.albedo_color = Color.from_hsv(C_RED.h, C_RED.s * 0.25, 0.72); mark_r.roughness = 0.9
	# round 6 MAIN 2 item 2: blade-sign light boxes (lit from inside), four warm colours chosen by position hash
	var blade_mats := {}
	for bc in [["blade_a", C_BLADE_AMBER], ["blade_r", C_BLADE_RED], ["blade_g", C_BLADE_GREEN], ["blade_y", C_BLADE_GOLD]]:
		var bm := StandardMaterial3D.new(); bm.albedo_color = (bc[1] as Color).darkened(0.35); bm.roughness = 0.6
		bm.emission_enabled = true; bm.emission = bc[1]; bm.emission_energy_multiplier = 1.15
		blade_mats[bc[0]] = bm
	var banner_o := StandardMaterial3D.new(); banner_o.albedo_color = Color8(0x9A, 0x6A, 0x22); banner_o.roughness = 0.95; banner_o.cull_mode = BaseMaterial3D.CULL_DISABLED
	var banner_w := StandardMaterial3D.new(); banner_w.albedo_color = Color8(0x6E, 0x24, 0x22); banner_w.roughness = 0.95; banner_w.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cyl := CylinderMesh.new(); cyl.top_radius = 0.5; cyl.bottom_radius = 0.5; cyl.height = 1.0; cyl.radial_segments = 12; cyl.rings = 1
	var pen := PrismMesh.new(); pen.size = Vector3(0.36, 0.5, 0.02)   # a hanging triangle (scaled y negative = points down)
	for p in [["frame", unit, frame], ["glass", unit, glass], ["lit_up", unit, lit_up], ["lit_shop", unit, lit_shop],
			["ledge", unit, frame], ["band", unit, _band_mat], ["door", unit, wood], ["surround", unit, mat("medieval_blocks_02", Color8(0x6A, 0x66, 0x60), 0.4)],
			["board", unit, board], ["iron", unit, iron], ["lantern", unit, lantern], ["cable", unit, cable],
			["pen_b", pen, pen_b], ["pen_r", pen, pen_r], ["crate", unit, crate], ["crate_band", unit, band],
			["barrel", cyl, barrel], ["tarp", unit, tarp], ["walk", unit, walk], ["strip", unit, strip],
			["mark_b", unit, mark_b], ["mark_r", unit, mark_r], ["cart_wood", unit, wood], ["wheel", cyl, wood],
			["shop_low", unit, shop_low], ["silhouette", unit, silhouette],
			["bridge", unit, _wall_mats[1]], ["roof", unit, _roof_mat], ["banner_o", unit, banner_o], ["banner_w", unit, banner_w],
			["blade_a", unit, blade_mats["blade_a"]], ["blade_r", unit, blade_mats["blade_r"]], ["blade_g", unit, blade_mats["blade_g"]], ["blade_y", unit, blade_mats["blade_y"]]]:
		_part_mesh[p[0]] = p[1]
		_part_mat[p[0]] = p[2]
		_parts[p[0]] = []
	# round 10 MAIN 1 item 7: per-lane lantern tint and the lane colour stripe (emission 1.5)
	for li in 3:
		var lc: Color = Data.LANE_COLORS[li]
		var lt := StandardMaterial3D.new(); lt.albedo_color = lc.lerp(C_LANTERN, 0.35).darkened(0.3); lt.emission_enabled = true
		lt.emission = lc.lerp(C_LANTERN, 0.35); lt.emission_energy_multiplier = 3.6
		# round 11 SIDE A 1 item 1: the emissive stripe washed to white in the map view (emission + the QA light): unshaded,
		# albedo = the lane colour, no emission, so every light setting shows the same gold / teal / violet
		var st := StandardMaterial3D.new(); st.albedo_color = lc
		st.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		st.emission_enabled = false
		for pp in [["lantern_%d" % li, lt], ["stripe_%d" % li, st]]:
			_part_mesh[pp[0]] = unit
			_part_mat[pp[0]] = pp[1]
			_parts[pp[0]] = []

func mat(tex: String, tint := Color(1, 1, 1), uv := 0.25, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	var base := TEX + tex + "/"
	if ResourceLoader.exists(base + "albedo.jpg"):
		m.albedo_texture = load(base + "albedo.jpg")
		if ResourceLoader.exists(base + "normal.jpg") and not safe_gfx:
			m.normal_enabled = true
			m.normal_texture = load(base + "normal.jpg")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(uv, uv, uv)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _add(part: String, pos: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	_parts[part].append(Transform3D(basis * Basis.from_scale(size), pos))

# ---------------- buildings ----------------
# Draw order of `rng` is the same as round 3's _building(): height, wall pick, window emission. So every match (not only
# --demo) gets the map round 3's demo had: the same heights and the same collision boxes.
func next_height(lo: float, hi: float) -> float:
	draws += 1
	return rng.randf_range(lo, hi)

# round 5 MAIN 3b: the same draw (same count and order), mapped to a new range: taller lane fronts, same map otherwise
func next_height_to(lo: float, hi: float, nlo: float, nhi: float) -> float:
	var h := next_height(lo, hi)
	return nlo + (h - lo) / (hi - lo) * (nhi - nlo)

# round 5 MAIN 3c: visual-only choice from the window's position (never world.rng / Data.rng)
# round 6 MAIN 3: the death screen greys the world through the environment's adjustment
static func set_world_saturation(e: Environment, sat: float, enabled := true) -> void:
	e.adjustment_enabled = enabled
	e.adjustment_saturation = sat

static func hash01(p: Vector3) -> float:
	var ix := roundi(p.x * 10.0); var iy := roundi(p.y * 10.0); var iz := roundi(p.z * 10.0)
	var hv: int = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791)
	hv = (hv ^ (hv >> 13)) * 1274126177
	hv = hv ^ (hv >> 16)
	return float(absi(hv) % 10007) / 10007.0

func building(parent: Node3D, pos: Vector3, hgt: float, footprint := Vector3(8, 0, 10), yaw := 0.0, edge := false) -> void:
	var wall_i := rng.randi() % _wall_mats.size(); draws += 1
	rng.randf_range(0.2, 0.8); draws += 1          # round 3's window-strip emission draw (kept for the sequence)
	var sz := Vector3(footprint.x, hgt, footprint.z)
	# round 11 SIDE A 1 items 2-3: a house in the base plaza, on the base camera's sight line or in a straight base-side
	# row is not built (its rng draws above are still taken, so every other house keeps its height and wall)
	var why := house_blocked(pos, sz, yaw)
	if why != "":
		skipped_houses[why] = int(skipped_houses.get(why, 0)) + 1
		return
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = sz
	cs.shape = bs; cs.position.y = hgt / 2
	sb.add_child(cs)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	m.mesh = bm; m.position.y = hgt / 2
	m.material_override = _wall_mats[wall_i]
	sb.add_child(m)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new(); pm.size = Vector3(sz.x + 0.6, 2.2, sz.z + 0.6)
	roof.mesh = pm; roof.position.y = hgt + 1.1
	roof.material_override = _roof_mat
	sb.add_child(roof)
	sb.position = pos
	sb.rotation.y = yaw          # round 10 MAIN 1 item 5: houses turned by the lane segment's angle
	parent.add_child(sb)
	buildings.append({"pos": pos, "size": sz, "yaw": yaw, "edge": edge})

# point p in building b's own frame (x across, z along); round 10: houses can be turned
static func _local(b: Dictionary, p: Vector3) -> Vector3:
	return Basis(Vector3.UP, float(b.get("yaw", 0.0))).inverse() * (p - (b.pos as Vector3))

func _inside_building(p: Vector3, skip: int) -> bool:
	for i in buildings.size():
		if i == skip: continue
		var b: Dictionary = buildings[i]
		var lp := _local(b, p)
		var s: Vector3 = b.size
		if absf(lp.x) < s.x * 0.5 and absf(lp.z) < s.z * 0.5:
			return true
	return false

# After all buildings are placed: dress every visible face. Fronts (faces onto a lane, a base plaza or a jungle street
# along x) get the ground floor (door + shop windows + a sign); every visible face gets window rows, ledges, a cornice.
func dress_buildings(parent: Node3D) -> void:
	var walls := 0
	for bi in buildings.size():
		var b: Dictionary = buildings[bi]
		var pos: Vector3 = b.pos
		var sz: Vector3 = b.size
		var bb := Basis(Vector3.UP, float(b.get("yaw", 0.0)))
		# dark ground-floor band (3.2 m), 2 cm proud of the wall on every side
		_add("band", pos + Vector3(0, 1.6, 0), Vector3(sz.x + 0.04, 3.2, sz.z + 0.04), bb)
		for nl in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var half: float = (sz.x if nl.x != 0 else sz.z) * 0.5
			var width: float = sz.z if nl.x != 0 else sz.x
			var n: Vector3 = bb * nl
			var c: Vector3 = pos + n * half
			var out1: Vector3 = c + n * 1.0
			var out2: Vector3 = c + n * 2.6
			# round 6 MAIN 2 item 4: a face against a neighbour is still seen above the neighbour's roof: dress that part
			var nb_h := -1.0
			for nb in [_building_at(out1, bi), _building_at(out2, bi)]:
				if nb >= 0: nb_h = maxf(nb_h, (buildings[nb].size as Vector3).y)
			# round 10: faces beyond the lozenge wall or toward the map edge are never seen
			if absf(out1.z) > 67.0 or absf(out1.x) > Data._outer_x(out1.z) + Data.LANE_OUTER_WALL + 1.0: continue
			if (bool(b.get("edge", false)) and n.x * pos.x > 0.3 * absf(n.x)) or (absf(pos.z) > 55.0 and n.z * pos.z > 0.0 and absf(n.z) > 0.5): continue   # faces the map edge
			var t: Vector3 = Vector3.UP.cross(n)       # along the face (right-handed basis with n)
			if nb_h >= 0.0:
				if sz.y - nb_h > 2.6:
					_dress_face(parent, c, n, t, width, sz.y, false, nb_h)
					stats["upper_faces"] = stats.get("upper_faces", 0) + 1
				continue
			var front := false
			if absf(pos.z) > 55.0 and absf(float(b.get("yaw", 0.0))) < 0.01:
				front = n.z != 0 and signf(n.z) == -signf(pos.z)
			else:
				front = nl.x != 0
			walls += 1
			_dress_face(parent, c, n, t, width, sz.y, front)
	stats["faces"] = walls

func _building_at(p: Vector3, skip: int) -> int:
	for i in buildings.size():
		if i == skip: continue
		var b: Dictionary = buildings[i]
		var lp := _local(b, p)
		var bs: Vector3 = b.size
		if absf(lp.x) < bs.x * 0.5 and absf(lp.z) < bs.z * 0.5:
			return i
	return -1

func _dress_face(parent: Node3D, c: Vector3, n: Vector3, t: Vector3, width: float, hgt: float, front: bool, min_y := 0.0) -> void:
	var rot := Basis(t, Vector3.UP, n)              # local x along the face, z out of it
	# ground floor (fronts only): one door + shop windows, a sign over a shop window, a sidewalk
	if front:
		var slots := maxi(1, int(floor((width - 0.4) / 3.2)))
		var door_i := slots / 2
		var sign_done := false
		for i in slots:
			var off: float = -width * 0.5 + (float(i) + 0.5) * width / float(slots)
			var p: Vector3 = c + t * off
			if i == door_i:
				_add("surround", p + Vector3(0, 1.22, 0) + n * 0.07, Vector3(1.45, 2.45, 0.14), rot)
				_add("door", p + Vector3(0, 1.1, 0) + n * 0.155, Vector3(1.1, 2.2, 0.03), rot)
			else:
				_add("frame", p + Vector3(0, 1.4, 0) + n * 0.03, Vector3(2.56, 1.76, 0.06), rot)
				deco.randf()                                   # round 4's lit/unlit draw, kept so later deco choices stay put
				_add("lit_shop", p + Vector3(0, 1.4, 0) + n * 0.065, Vector3(2.4, 1.6, 0.01), rot)   # 3c: shop windows lit
				# round 6 MAIN 2 item 5: not a flat white block: a dark counter band (warm-to-dark gradient read), two
				# mullions + a transom, and now and then a dark shape inside (shelf or customer) by position hash
				_add("shop_low", p + Vector3(0, 0.82, 0) + n * 0.068, Vector3(2.4, 0.44, 0.01), rot)
				_add("frame", p + Vector3(0, 1.4, 0) + t * 0.6 + n * 0.08, Vector3(0.07, 1.6, 0.03), rot)
				_add("frame", p + Vector3(0, 1.4, 0) - t * 0.6 + n * 0.08, Vector3(0.07, 1.6, 0.03), rot)
				_add("frame", p + Vector3(0, 1.82, 0) + n * 0.08, Vector3(2.4, 0.06, 0.03), rot)
				var hv := hash01(p + Vector3(0, 7, 0))
				if hv < 0.45:
					var sx: float = (hv / 0.45 - 0.5) * 1.6
					_add("silhouette", p + Vector3(0, 1.25, 0) + t * sx + n * 0.072, Vector3(0.42, 0.95, 0.01), rot)
					_add("silhouette", p + Vector3(0, 1.84, 0) + t * sx + n * 0.072, Vector3(0.26, 0.28, 0.01), rot)
				stats["windows"] = stats.get("windows", 0) + 1
				if not sign_done and _wants_sign(c):
					_sign(parent, p + Vector3(0, 3.4, 0) + n * 0.36, rot)   # 0.36 m out: in front of the ledge
					sign_done = true
		_add("walk", c + n * 0.8 + Vector3(0, 0.025, 0), Vector3(width + 0.4, 0.05, 1.6), rot)
	# upper floors every 3.0 m: windows 1.0 x 1.5 m every 2.6 m, frames 0.06 m proud, ledge under each row, 35 % lit
	var cols := maxi(1, int(floor((width - 0.8) / 2.6)))
	var k := 0
	while true:
		var wy := 3.2 + 3.0 * k + 1.55
		if wy + 0.75 > hgt - 0.7: break
		if wy - 0.95 < min_y + 0.2:                  # below the neighbour's roof: hidden
			k += 1
			continue
		_add("ledge", c + Vector3(0, wy - 0.95, 0) + n * 0.15, Vector3(width + 0.1, 0.35, 0.30), rot)
		for i in cols:
			var off: float = (float(i) - float(cols - 1) * 0.5) * 2.6
			var p: Vector3 = c + t * off + Vector3(0, wy, 0)
			_add("frame", p + n * 0.03, Vector3(1.16, 1.66, 0.06), rot)
			deco.randf()                                       # round 4's lit draw, kept for the deco sequence
			var lit := hash01(p) < 0.25                        # 3c: ~25 % lit, by position
			_add("lit_up" if lit else "glass", p + n * 0.065, Vector3(1.0, 1.5, 0.01), rot)
			# 3c: cross mullion in front of the glass
			_add("frame", p + n * 0.08, Vector3(0.07, 1.5, 0.03), rot)
			_add("frame", p + Vector3(0, 0.2, 0) + n * 0.08, Vector3(1.0, 0.07, 0.03), rot)
			if lit: stats["lit"] = stats.get("lit", 0) + 1
			stats["windows"] = stats.get("windows", 0) + 1
		k += 1
	# cornice at the eaves
	_add("ledge", c + Vector3(0, hgt - 0.2, 0) + n * 0.2, Vector3(width + 0.4, 0.4, 0.4), rot)

# signs on fronts that face a lane (centre within 10.5 m) and on every other base-plaza front
var _plaza_fronts := 0
func _wants_sign(c: Vector3) -> bool:
	if absf(c.z) > 55.0:
		_plaza_fronts += 1
		return _plaza_fronts % 2 == 1
	for l in 3:
		if lane_dist(l, c) <= 10.5: return true
	return false

# ---------------- round 10 MAIN 1 (William msg 38769): helpers for the bowed lanes ----------------
# perpendicular distance from p to lane l's centre line (true distance to the polyline)
static func lane_dist(l: int, p: Vector3) -> float:
	var pl: PackedVector2Array = Data.lane_polyline(l)
	var q := Vector2(p.x, p.z)
	var best := INF
	for i in range(pl.size() - 1):
		var a: Vector2 = pl[i]; var b: Vector2 = pl[i + 1]
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		best = minf(best, q.distance_to(a + ab * t))
	return best

# basis whose local z runs along lane l (toward +z) at depth z and local x across it (toward +x)
static func lane_basis(l: int, z: float) -> Basis:
	var t: Vector3 = Data.lane_tangent(l, z)
	return Basis(Vector3.UP, atan2(t.x, t.z))

# the lane's normal (across the road, toward +x)
static func lane_normal(l: int, z: float) -> Vector3:
	var t: Vector3 = Data.lane_tangent(l, z)
	return Vector3(t.z, 0.0, -t.x)

# the lane's road as straight pieces between knots from z0 to z1: [centre, length, yaw]
static func lane_pieces(l: int, z0: float, z1: float) -> Array:
	var zs: Array = [z0]
	for k in Data.LANE_KNOTS:
		for sz in [-float(k[0]), float(k[0])]:
			if sz > z0 + 0.01 and sz < z1 - 0.01 and not zs.has(sz): zs.append(sz)
	zs.append(z1)
	zs.sort()
	if l == 1:                            # Midway is straight: one piece
		return [[(Data.lane_pos(1, z0) + Data.lane_pos(1, z1)) * 0.5, z1 - z0, 0.0]]
	var out: Array = []
	for i in range(zs.size() - 1):
		var a: Vector3 = Data.lane_pos(l, zs[i]); var b: Vector3 = Data.lane_pos(l, zs[i + 1])
		out.append([(a + b) * 0.5, a.distance_to(b), atan2(b.x - a.x, b.z - a.z)])
	return out

# a point on lane l at depth z, `off` metres across the road (toward +x)
static func lane_side(l: int, z: float, off: float) -> Vector3:
	return Data.lane_pos(l, z) + lane_normal(l, z) * off

# the outer wall line on side sx (-1 Harbor side, +1 Orchard side): `off` metres outside the outer lane centre
static func wall_point(sx: float, z: float, off: float) -> Vector3:
	var l := 0 if sx < 0.0 else 2
	return lane_side(l, z, off * sx)

# true if a box (centre, size x across / z along, yaw) keeps `margin` m off every road (lane half-width 4.5)
static func road_clear(pos: Vector3, size: Vector3, yaw: float, margin := 0.5) -> bool:
	var bb := Basis(Vector3.UP, yaw)
	for ix in 5:
		for iz in 5:
			var lp := Vector3((float(ix) / 4.0 - 0.5) * size.x, 0, (float(iz) / 4.0 - 0.5) * size.z)
			var p: Vector3 = pos + bb * lp
			if absf(p.z) > Data.GATE_Z + 6.0: continue
			for l in 3:
				if lane_dist(l, p) < Data.LANE_HALF_WIDTH + margin: return false
	return true

# round 9 MAIN 2 item 3: one sign per post. Two sign texts sat on top of each other in each base gate (base view, r8):
# a sign whose box centre is within SIGN_GAP m of an earlier sign's is not built.
const SIGN_GAP := 1.5
var _sign_spots: Array = []
var signs_skipped := 0
func _sign_free(p: Vector3) -> bool:
	for q in _sign_spots:
		if (q as Vector3).distance_to(p) < SIGN_GAP:
			signs_skipped += 1
			return false
	_sign_spots.append(p)
	return true

func _sign(parent: Node3D, at: Vector3, rot: Basis) -> void:
	var name_txt: String = SHOP_NAMES[_sign_i % SHOP_NAMES.size()]
	_sign_i += 1
	if not _sign_free(at): return
	var w := maxf(2.4, 0.2 * name_txt.length() + 0.5)
	_add("board", at, Vector3(w, 0.7, 0.08), rot)
	var l := Label3D.new()
	l.text = name_txt
	l.font_size = 72
	l.outline_size = 10
	l.pixel_size = 0.0052
	l.modulate = C_SIGN_TEXT
	l.outline_modulate = Color(0.05, 0.05, 0.06, 0.9)
	l.shaded = false
	l.double_sided = false
	l.layers = DETAIL_LAYER
	l.transform = Transform3D(rot, at + rot.z * 0.05)
	l.name = "Sign"
	l.add_to_group("sign")
	parent.add_child(l)
	stats["signs"] = stats.get("signs", 0) + 1

# ---------------- round 11 SIDE A 1 (spec 11, briefs iter_11/visual/map.md + base.md) ----------------
# William msg 38769 ("why the lane like that not like deadlock map"), LEAD 10: the outline must read as a lozenge, the
# base as an open plaza and the first frame as a street, not a wall.
const PLAZA_CLEAR_R := 16.0      # no house, awning, sign or prop within 16 m of a Keystone centre
const SIGHT_CLEAR := 6.0         # ... nor within 6 m of the base camera's sight line (x = 0, |z| 32..58; both bases)
const SIGHT_Z0 := 32.0
const SIGHT_Z1 := 58.0
const MEET_Z := 8.0              # first-meet zone: |z| <= 8 ...
const MEET_CLEAR := 3.0          # ... no solid within 3 m of a lane centre line
const COVER_OFF := 3.2           # cover box centre across the lane (round 10)
const STRIPE_W := 1.0           # round 11 SIDE A 1 item 1: lane colour stripe width (was 0.5 m)
const C_OUTSIDE := Color8(0x15, 0x17, 0x1C)   # round 11 SIDE A 1 item 2: ground outside the lozenge wall line (no cobble)
const COVER_OFF_MEET := 4.4      # in the first-meet zone the 2.2 m box keeps its inner face 3.3 m off the centre line
var skipped_houses := {}         # reason -> count (selftest / side_a.md)
var skipped_parts := 0           # lamps, blade signs, arches left out of the plaza / sight line / spawn view

# 5 x 5 points over a box footprint (centre, size x across / z along, yaw)
static func footprint_points(pos: Vector3, size: Vector3, yaw: float) -> Array:
	var bb := Basis(Vector3.UP, yaw)
	var out: Array = []
	for ix in 5:
		for iz in 5:
			out.append(pos + bb * Vector3((float(ix) / 4.0 - 0.5) * size.x, 0, (float(iz) / 4.0 - 0.5) * size.z))
	return out

static func in_plaza(p: Vector3, r := PLAZA_CLEAR_R) -> bool:
	return Vector2(p.x, absf(p.z) - Data.KEYSTONE_Z).length() < r

static func on_sight_line(p: Vector3, r := SIGHT_CLEAR) -> bool:
	return absf(p.x) < r and absf(p.z) >= SIGHT_Z0 - 1.0 and absf(p.z) <= SIGHT_Z1 + 1.0

# "" = build it; else the reason it is left out
static func house_blocked(pos: Vector3, size: Vector3, yaw: float) -> String:
	# the straight house rows on the base sides (|x| 30, |z| 53..73) read as four leftover roads in the map view
	var base_half_x: float = Data._outer_x(Data.GATE_Z) + Data.LANE_OUTER_WALL
	if absf(yaw) < 0.01 and absf(pos.z) > Data.GATE_Z + 4.0 and absf(pos.z) < Data.MAP_HALF_Z and absf(pos.x) > base_half_x - 0.5:
		return "straight_row"
	for p in footprint_points(pos, size, yaw):
		if in_plaza(p): return "plaza"
		if on_sight_line(p): return "sight_line"
	return ""

# a look-only part (lamp, blade sign, arch pillar) at p is left out of the plaza and off the base sight line
func part_blocked(p: Vector3, r := SIGHT_CLEAR) -> bool:
	if in_plaza(p) or on_sight_line(p, r):
		skipped_parts += 1
		return true
	return false

# round 11 SIDE A 1 item 4: no look-only part within 6 m in front of a spawn point (50 degree half-angle cone toward the
# map centre); the same zone main.gd's spawn_exit_blockers() uses at 8 m for houses and parts taller than 1.2 m
const SPAWN_VIEW_R := 6.0
func spawn_view_blocked(p: Vector3) -> bool:
	for sgn in [1.0, -1.0]:
		for ln in 3:
			var sp := Vector3((float(ln) - 1.0) * 6.0, 0, Data.SPAWN_Z * sgn)
			var d := Vector2(p.x - sp.x, p.z - sp.z)
			if d.length() >= SPAWN_VIEW_R: continue
			var ahead: float = -d.y * sgn
			if d.length() < 0.01 or (ahead > 0.0 and ahead >= d.length() * cos(deg_to_rad(50.0))):
				skipped_parts += 1
				return true
	return false

# round 11 SIDE A 1 item 2: the ground outside the lozenge wall line is flat dark (#15171C, no cobble), so the outline
# reads as a shape in the map view: one strip per side from the wall line (outer lane centre + LANE_OUTER_WALL + 0.5,
# offset across each straight lane piece) out to the slab edge, plus the two ends behind the bases (|z| > MAP_HALF_Z).
var outside_mesh: MeshInstance3D
func outside_ground(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var y := 0.016                       # above the ground slab (top 0.0), under the roads (0.01 + 0.02) and the plazas
	var ex: float = Data.MAP_HALF_X + 8.0
	var ez: float = Data.MAP_HALF_Z + 8.0
	var d: float = Data.LANE_OUTER_WALL + 0.5
	var tris := 0
	for sx in [-1.0, 1.0]:
		var pl: PackedVector2Array = Data.lane_polyline(0 if sx < 0.0 else 2)
		var inner: Array = [Vector2(sx * (absf(pl[0].x) + d), -ez)]
		for i in range(pl.size() - 1):
			var a: Vector2 = pl[i]; var b: Vector2 = pl[i + 1]
			var t := (b - a).normalized()
			var n := Vector2(t.y, -t.x)            # across the piece, toward +x
			if n.x * sx < 0.0: n = -n              # outward
			inner.append(a + n * d)
			inner.append(b + n * d)
		inner.append(Vector2(sx * (absf(pl[pl.size() - 1].x) + d), ez))
		for i in range(inner.size() - 1):
			var a: Vector2 = inner[i]; var b: Vector2 = inner[i + 1]
			if absf(b.y - a.y) < 0.001: continue
			var ao := Vector2(sx * ex, a.y); var bo := Vector2(sx * ex, b.y)
			for q in [[a, b, bo], [a, bo, ao]]:
				for v in q:
					st.add_vertex(Vector3(v.x, y, v.y))
				tris += 1
	# behind each base: |z| from MAP_HALF_Z + 0.5 to the slab edge, between the two side strips
	var bx: float = Data._outer_x(Data.SPAWN_Z) + d
	for sz in [-1.0, 1.0]:
		var z0: float = sz * (Data.MAP_HALF_Z + 0.5); var z1: float = sz * ez
		var c := [Vector3(-bx, y, z0), Vector3(bx, y, z0), Vector3(bx, y, z1), Vector3(-bx, y, z1)]
		for q in [[c[0], c[1], c[2]], [c[0], c[2], c[3]]]:
			for v in q: st.add_vertex(v)
			tris += 1
	var m := StandardMaterial3D.new()
	m.albedo_color = C_OUTSIDE
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	outside_mesh = MeshInstance3D.new()
	outside_mesh.mesh = st.commit()
	outside_mesh.material_override = m
	outside_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outside_mesh.name = "OutsideGround"
	parent.add_child(outside_mesh)
	stats["outside_tris"] = tris

# cover box position (main.gd _cover): 3.2 m across the lane, 4.4 m in the first-meet zone (|z| <= 8)
static func cover_spot(l: int, z: float, side: float) -> Vector3:
	var off: float = COVER_OFF_MEET if absf(z) <= MEET_Z else COVER_OFF
	return lane_side(l, z, off * side)

# ---------------- blade signs (round 6 MAIN 2 item 2) ----------------
# Light-box signs on iron brackets, perpendicular to the lane (they read from down the street), 3.45-4.55 m up, every
# 14 m on both sides of each lane, midway between the lamps: outer side on the house fronts (x = +-23), inner side on an
# iron post at the lane edge. Names: SHOP_NAMES that fit two lines of <= 9 letters. Colour by position hash (look only:
# no rng draw, the demo cannot shift).
static func blade_lines(nm: String) -> PackedStringArray:
	var words := nm.split(" ")
	if nm.length() <= 9: return PackedStringArray([nm])
	var best := PackedStringArray()
	var best_len := 99
	for cut in range(1, words.size()):
		var a := " ".join(words.slice(0, cut))
		var b := " ".join(words.slice(cut))
		var m := maxi(a.length(), b.length())
		if m < best_len: best_len = m; best = PackedStringArray([a, b])
	return best if best_len <= 9 else PackedStringArray()

func blade_signs(parent: Node3D, half_w: float) -> void:
	# round 10 MAIN 1 item 5: the signs follow the bowed lanes, both sides on iron posts at the lane edge, turned with
	# the lane (they still read from down the street)
	var names: Array = []
	for nm in SHOP_NAMES:
		if not blade_lines(nm).is_empty(): names.append(nm)
	var parts := ["blade_a", "blade_r", "blade_g", "blade_y"]
	var ni := 3
	for li in 3:
		for side in [-1.0, 1.0]:
			var z := -42.0
			while z <= 42.5:
				var rb: Basis = lane_basis(li, z)               # local x across the lane, z along it
				var nrm: Vector3 = rb.x
				var mount: Vector3 = Data.lane_pos(li, z) + nrm * side * (half_w + 0.9)
				var toward: Vector3 = -nrm * side                # from the post into the lane
				if part_blocked(mount) or part_blocked(mount + toward * 3.0) or spawn_view_blocked(mount):   # round 11 SIDE A 1 item 3: the "awning block" of the base view
					z += 14.0
					continue
				var nm: String = names[ni % names.size()]
				ni += 5
				var lines := blade_lines(nm)
				var longest := 0
				for ln in lines: longest = maxi(longest, ln.length())
				var bw := clampf(0.25 * float(longest) + 0.45, 1.3, 2.7)
				var bh := 1.1 if lines.size() > 1 else 0.7
				var cy := 4.0
				var near: Vector3 = mount + toward * 0.3
				var cc: Vector3 = near + toward * bw * 0.5
				if not _sign_free(Vector3(cc.x, cy, cc.z)):
					z += 14.0
					continue
				_add("iron", mount + Vector3(0, 2.35, 0), Vector3(0.14, 4.7, 0.14), rb)          # the post
				var arm_len: float = bw + 0.35
				_add("iron", mount + toward * arm_len * 0.5 + Vector3(0, 4.67, 0), Vector3(arm_len, 0.08, 0.08), rb)   # bracket arm
				_strut("iron", mount + Vector3(0, 3.75, 0), mount + toward * 0.9 + Vector3(0, 4.63, 0), 0.05)          # brace
				for hd in [0.15, bw - 0.15]:
					_add("iron", near + toward * hd + Vector3(0, cy + bh * 0.5 + 0.06, 0), Vector3(0.03, 0.12, 0.03), rb)   # hangers
				var part: String = parts[int(hash01(Vector3(cc.x, cy, cc.z)) * 4.0) % 4]
				var c3 := Vector3(cc.x, cy, cc.z)
				_add(part, c3, Vector3(bw, bh, 0.07), rb)                                           # the light box
				_add("iron", c3 + Vector3(0, bh * 0.5, 0), Vector3(bw + 0.08, 0.05, 0.1), rb)
				_add("iron", c3 - Vector3(0, bh * 0.5, 0), Vector3(bw + 0.08, 0.05, 0.1), rb)
				_add("iron", c3 - rb.x * bw * 0.5, Vector3(0.05, bh, 0.1), rb)
				_add("iron", c3 + rb.x * bw * 0.5, Vector3(0.05, bh, 0.1), rb)
				for face in [1.0, -1.0]:
					var l := Label3D.new()
					l.text = "\n".join(lines)
					l.font_size = 64
					l.pixel_size = 0.0062
					l.line_spacing = -6.0
					l.outline_size = 0
					l.modulate = C_BLADE_TEXT
					l.shaded = false
					l.double_sided = false
					l.layers = DETAIL_LAYER
					var fb: Basis = rb if face > 0.0 else rb * Basis(Vector3.UP, PI)
					l.transform = Transform3D(fb, c3 + rb.z * face * 0.045)
					l.name = "Blade"
					l.add_to_group("blade_sign")
					parent.add_child(l)
				stats["blade_signs"] = stats.get("blade_signs", 0) + 1
				z += 14.0

# ---------------- close the sky (round 6 MAIN 2 item 3) ----------------
# Per lane: two covered bridges 6.4-9.4 m up at z = +-26 (house front to the inner block), two cloth banners 7-8.4 m up
# at z = +-10 and a stone arch over each lane end (z = +-44.5, 13.5 m). Visual only: no collision, no rng draw.
func close_sky(parent: Node3D, half_w: float) -> void:
	# round 10 MAIN 1 item 5: per lane, turned with the lane: a covered bridge on two pillars over the road at z = +-26,
	# a cloth banner between two poles at z = +-10 and a stone arch over each lane end (z = +-44.5)
	for li in 3:
		for zs in [-26.0, 26.0]:
			var rb: Basis = lane_basis(li, zs)
			var c: Vector3 = Data.lane_pos(li, zs)
			var ln: float = (half_w + 2.5) * 2.0
			for sd in [-1.0, 1.0]:
				var pp: Vector3 = c + rb.x * sd * (half_w + 2.0)
				_add("bridge", pp + Vector3(0, 3.2, 0), Vector3(1.6, 6.4, 1.6), rb)
			_add("bridge", c + Vector3(0, 7.9, 0), Vector3(ln, 3.0, 3.0), rb)
			_add("ledge", c + Vector3(0, 6.35, 0), Vector3(ln, 0.3, 3.3), rb)
			_add("roof", c + Vector3(0, 9.55, 0), Vector3(ln + 0.2, 0.3, 3.5), rb)
			var cols := maxi(1, int(floor((ln - 1.0) / 2.6)))
			for face in [1.0, -1.0]:
				var fb: Basis = rb if face > 0.0 else rb * Basis(Vector3.UP, PI)
				for i in cols:
					var off: float = (float(i) - float(cols - 1) * 0.5) * 2.6
					var wp: Vector3 = c + rb.x * off + Vector3(0, 7.95, 0) + rb.z * face * 1.5
					_add("frame", wp + rb.z * face * 0.03, Vector3(1.16, 1.46, 0.06), fb)
					var lit := hash01(wp) < 0.4
					_add("lit_up" if lit else "glass", wp + rb.z * face * 0.065, Vector3(1.0, 1.3, 0.01), fb)
					_add("frame", wp + rb.z * face * 0.08, Vector3(0.07, 1.3, 0.03), fb)
			stats["bridges"] = stats.get("bridges", 0) + 1
		for zs in [-10.0, 10.0]:
			var rb: Basis = lane_basis(li, zs)
			var c: Vector3 = Data.lane_pos(li, zs)
			var pa: Vector3 = c - rb.x * (half_w + 1.6)
			var pb: Vector3 = c + rb.x * (half_w + 1.6)
			_add("iron", pa + Vector3(0, 4.5, 0), Vector3(0.16, 9.0, 0.16), rb)
			_add("iron", pb + Vector3(0, 4.5, 0), Vector3(0.16, 9.0, 0.16), rb)
			_strut("cable", pa + Vector3(0, 8.6, 0), pb + Vector3(0, 8.6, 0), 0.04)
			var bw: float = (half_w + 1.6) * 2.0 - 0.4
			_add("banner_w" if zs > 0.0 else "banner_o", c + Vector3(0, 7.75, 0), Vector3(bw, 1.5, 0.04), rb)
			_add("banner_o" if zs > 0.0 else "banner_w", c + Vector3(0, 7.2, 0) + rb.z * 0.03, Vector3(bw, 0.22, 0.02), rb)
			stats["banners"] = stats.get("banners", 0) + 1
		for zs in [-44.5, 44.5]:
			var rb: Basis = lane_basis(li, zs)
			var c: Vector3 = Data.lane_pos(li, zs)
			for sd in [-6.5, 6.5]:
				var pp: Vector3 = c + rb.x * sd
				_add("bridge", pp + Vector3(0, 6.0, 0), Vector3(1.8, 12.0, 1.8), rb)
				_add("ledge", pp + Vector3(0, 0.4, 0), Vector3(2.2, 0.8, 2.2), rb)
			_add("bridge", c + Vector3(0, 12.2, 0), Vector3(15.0, 2.6, 2.0), rb)
			_add("ledge", c + Vector3(0, 10.8, 0), Vector3(15.4, 0.3, 2.3), rb)
			_add("roof", c + Vector3(0, 13.6, 0), Vector3(15.6, 0.3, 2.4), rb)
			stats["arches"] = stats.get("arches", 0) + 1

# ---------------- lamps, cables, ground ----------------
# Wall lamps every 14 m on both sides of each lane (outer side on the house fronts, inner side on iron posts), lanterns
# glow; only `max_lights` of them carry an OmniLight (no shadows, range 7 m) and those skip the detail layer.
func street(parent: Node3D, half_w: float, max_lights := 12) -> void:
	# round 10 MAIN 1 items 5 + 7: everything follows the bowed lane; lamps on iron posts both sides, lanterns and
	# their lights tinted the lane's colour (Data.LANE_COLORS), a 0.5 m emissive centre stripe in that colour
	var lamp_i := 0
	for li in 3:
		var lane_c: Color = Data.LANE_COLORS[li]
		for side in [-1.0, 1.0]:
			var z := -49.0
			var j := 0
			while z <= 49.5:
				var rb: Basis = lane_basis(li, z)
				var nrm: Vector3 = rb.x
				var mount: Vector3 = Data.lane_pos(li, z) + nrm * side * (half_w + 1.4)
				var toward: Vector3 = -nrm * side
				if part_blocked(mount) or spawn_view_blocked(mount):   # round 11 SIDE A 1 items 3-4
					z += 14.0
					j += 1
					continue
				_add("iron", mount + Vector3(0, 2.1, 0), Vector3(0.14, 4.2, 0.14), rb)
				var arm_y := 4.1
				_add("iron", mount + toward * 0.4 + Vector3(0, arm_y, 0), Vector3(0.8, 0.07, 0.07), rb)
				var lamp_pos: Vector3 = mount + toward * 0.75 + Vector3(0, arm_y - 0.32, 0)
				_add("iron", lamp_pos + Vector3(0, 0.22, 0), Vector3(0.32, 0.06, 0.32), rb)
				_add("lantern_%d" % li, lamp_pos, Vector3(0.24, 0.36, 0.24), rb)
				var want_light := (j % 2 == 0) if side > 0.0 else (j == 2 or j == 5)
				if want_light and lights < max_lights:
					var ol := OmniLight3D.new()
					ol.light_color = lane_c.lerp(C_LANTERN, 0.35)
					ol.omni_range = 8.5
					ol.light_energy = 1.3
					ol.shadow_enabled = false
					ol.light_cull_mask = 1
					ol.position = lamp_pos + toward * 0.1 + Vector3(0, -0.1, 0)
					ol.name = "Lamp"
					parent.add_child(ol)
					lights += 1
				stats["lamps"] = stats.get("lamps", 0) + 1
				lamp_i += 1
				z += 14.0
				j += 1
		# two overhead cables 6 m up, 1.6 m either side of the centre line, sagging between anchors every 16 m of z;
		# a pennant every 8 m in the half's colour
		for off in [-1.6, 1.6]:
			var z0 := -56.0
			while z0 < 56.0:
				var z1: float = minf(z0 + 16.0, 56.0)
				var segs := 4
				for sg in segs:
					var za: float = lerpf(z0, z1, float(sg) / segs)
					var zb: float = lerpf(z0, z1, float(sg + 1) / segs)
					var ya := 6.0 - 0.45 * sin(PI * float(sg) / segs)
					var yb := 6.0 - 0.45 * sin(PI * float(sg + 1) / segs)
					_strut("cable", lane_side(li, za, off) + Vector3(0, ya, 0), lane_side(li, zb, off) + Vector3(0, yb, 0), 0.04)
				z0 = z1
			var zp := -52.0
			while zp <= 52.0:
				if absf(zp) > 1.0:
					var yy := 6.0 - 0.45 * sin(PI * fposmod(zp + 56.0, 16.0) / 16.0)
					var pb: Basis = lane_basis(li, zp) * Basis(Vector3.UP, PI * 0.5)
					_add("pen_b" if zp > 0.0 else "pen_r", lane_side(li, zp, off) + Vector3(0, yy - 0.27, 0), Vector3(1, -1, 1), pb)
					stats["pennants"] = stats.get("pennants", 0) + 1
				zp += 8.0
		# ground: the lane's colour stripe (0.5 m, emissive) on a darker 2.6 m centre strip, worn marks every 12 m
		for pc in lane_pieces(li, -54.0, 54.0):
			var pbas := Basis(Vector3.UP, float(pc[2]))
			_add("strip", (pc[0] as Vector3) + Vector3(0, 0.035, 0), Vector3(2.6, 0.01, float(pc[1]) + 0.6), pbas)
			_add("stripe_%d" % li, (pc[0] as Vector3) + Vector3(0, 0.045, 0), Vector3(STRIPE_W, 0.01, float(pc[1]) + 0.3), pbas)   # round 11: 1.0 m
			stats["stripes"] = stats.get("stripes", 0) + 1
		var zm := -48.0
		while zm <= 48.0:
			if absf(zm) > 2.0:
				_add("mark_b" if zm > 0.0 else "mark_r", lane_side(li, zm, 1.2) + Vector3(0, 0.042, 0), Vector3(0.3, 0.01, 2.0), lane_basis(li, zm))
			zm += 12.0

# the road slabs of the bowed lanes (round 10 MAIN 1 item 5): one cobbled piece per straight lane segment, a little
# longer than the segment so the joints close; alternate pieces 4 mm apart in height (no z-fighting)
func road(parent: Node3D, half_w: float, road_mat: Material) -> void:
	outside_ground(parent)   # round 11 SIDE A 1 item 2 (look only, no collider)
	for li in 3:
		var k := 0
		for pc in lane_pieces(li, -(Data.GATE_Z + 4.0), Data.GATE_Z + 4.0):
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new(); bm.size = Vector3(half_w * 2.0 + 1.0, 0.04, float(pc[1]) + 1.6)
			m.mesh = bm
			m.material_override = road_mat
			m.position = (pc[0] as Vector3) + Vector3(0, 0.01 + 0.004 * float(k % 2), 0)
			m.rotation.y = float(pc[2])
			m.name = "Road"
			parent.add_child(m)
			stats["road_pieces"] = stats.get("road_pieces", 0) + 1
			k += 1

func _strut(part: String, a: Vector3, b: Vector3, thick: float) -> void:
	var up := (b - a)
	var l := up.length()
	if l < 0.01: return
	up /= l
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.95 else Vector3.FORWARD
	var x := up.cross(ref).normalized()
	var z := x.cross(up).normalized()
	_parts[part].append(Transform3D(Basis(x * thick, up * l, z * thick), (a + b) * 0.5))

# jungle camp: a paved round with a low kerb (was a stone ring)
func camp(parent: Node3D, at: Vector3) -> void:
	var pave := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 4.1; cm.bottom_radius = 4.1; cm.height = 0.05; cm.radial_segments = 24
	pave.mesh = cm
	pave.material_override = mat("cobblestone_05", Color8(0x8A, 0x86, 0x7E), 0.45)
	pave.position = at + Vector3(0, 0.03, 0)
	parent.add_child(pave)
	var kerb := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 4.05; tm.outer_radius = 4.4; tm.rings = 32; tm.ring_segments = 6
	kerb.mesh = tm
	kerb.scale = Vector3(1, 0.5, 1)
	kerb.material_override = mat("medieval_blocks_02", Color8(0x80, 0x7C, 0x76), 0.5)
	kerb.position = at + Vector3(0, 0.06, 0)
	parent.add_child(kerb)

# cover prop on a 2.2 x 1.4 x 2.2 m collision box (the box itself is made in main.gd): crates, barrels + tarp, cart
func cover_prop(at: Vector3, i: int) -> void:
	var kind := i % 3
	var yaw := Basis(Vector3.UP, deg_to_rad(float((i * 37) % 20) - 10.0))
	if kind == 0:   # crate stack: 4 below, 2 on top, iron bands
		for cx in [-0.53, 0.53]:
			for cz in [-0.53, 0.53]:
				var p := at + yaw * Vector3(cx, 0.35, cz)
				_add("crate", p, Vector3(1.02, 0.68, 1.02), yaw)
				_add("crate_band", p, Vector3(1.05, 0.07, 1.05), yaw)
		for cz in [-0.53, 0.53]:
			var p := at + yaw * Vector3(-0.2, 1.05, cz)
			_add("crate", p, Vector3(1.02, 0.68, 1.02), yaw)
			_add("crate_band", p, Vector3(1.05, 0.07, 1.05), yaw)
		stats["props"] = stats.get("props", 0) + 1
	elif kind == 1: # three barrels under a tarp, plus a crate
		for bp in [Vector3(-0.5, 0, -0.5), Vector3(0.52, 0, -0.42), Vector3(-0.1, 0, 0.55)]:
			_add("barrel", at + yaw * (bp + Vector3(0, 0.62, 0)), Vector3(0.9, 1.24, 0.9), yaw)
			_add("crate_band", at + yaw * (bp + Vector3(0, 0.95, 0)), Vector3(0.93, 0.06, 0.93), yaw)
		_add("tarp", at + yaw * Vector3(0, 1.28, 0), Vector3(2.15, 0.08, 1.9), yaw * Basis(Vector3.FORWARD, 0.06))
		_add("crate", at + yaw * Vector3(0.62, 0.34, 0.62), Vector3(0.8, 0.68, 0.8), yaw)
		stats["props"] = stats.get("props", 0) + 1
	else:           # market cart: bed, boards, two wheels, shafts, a crate load
		_add("cart_wood", at + yaw * Vector3(0, 0.75, 0), Vector3(2.0, 0.14, 1.35), yaw)
		for sz in [-0.62, 0.62]:
			_add("cart_wood", at + yaw * Vector3(0, 1.0, sz), Vector3(2.0, 0.4, 0.08), yaw)
		for wz in [-0.75, 0.75]:
			_add("wheel", at + yaw * Vector3(0.1, 0.55, wz), Vector3(1.1, 0.1, 1.1), yaw * Basis(Vector3.RIGHT, PI * 0.5))
		for sz in [-0.4, 0.4]:
			_add("cart_wood", at + yaw * Vector3(-1.35, 0.55, sz), Vector3(1.1, 0.08, 0.08), yaw * Basis(Vector3.FORWARD, -0.35))
		_add("crate", at + yaw * Vector3(0.35, 1.18, 0.05), Vector3(0.85, 0.7, 0.85), yaw)
		_add("tarp", at + yaw * Vector3(-0.5, 0.95, 0), Vector3(0.8, 0.3, 1.0), yaw)
		stats["props"] = stats.get("props", 0) + 1

# one MultiMeshInstance per part type
func finish(parent: Node3D) -> void:
	var mm_count := 0
	for part in _parts.keys():
		var xs: Array = _parts[part]
		if xs.is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _part_mesh[part]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _part_mat[part]
		mi.layers = DETAIL_LAYER
		mi.name = "MM_" + part
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if part in ["glass", "lit_up", "lit_shop", "cable", "pen_b", "pen_r", "walk", "strip", "mark_b", "mark_r", "stripe_0", "stripe_1", "stripe_2", "door", "board", "blade_a", "blade_r", "blade_g", "blade_y", "banner_o", "banner_w", "shop_low", "silhouette"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mi)
		stats["mm_" + part] = xs.size()
		mm_count += 1
	stats["multimeshes"] = mm_count
