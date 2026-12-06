extends RefCounted
class_name HudGlyphs
# LANEBREAK — code-drawn pictograms for the HUD (round 3, SIDE A 1 b/d). Own work, no font icons.
# item(ci, id, c, s, col): one glyph per item id (18, all different), centred on c, s = box size in px.
# ability(ci, name, c, s, col): one pictogram per ability (8).

const ITEM_IDS := ["w1","w2","w3","w4","w5","w6","w7","w8","w9","w10","v1","v2","v3","v4","v5","v6","v7","v8","v9","v10",
	"s1","s2","s3","s4","s5","s6","s7","s8","s9","s10"]   # round 6: 30 items, 12 new glyphs (same drawing language)
const ABILITY_NAMES := ["Emberdash","Cinderbloom","Ashward","Pyreclaim","Arc Step","Chain Spark","Capacitor","Thunderhead"]

static func has_item(id: String) -> bool:
	return id in ITEM_IDS

static func has_ability(n: String) -> bool:
	return n in ABILITY_NAMES

static func _pts(c: Vector2, s: float, arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr: out.append(c + Vector2(p) * s)
	return out

static func _poly(ci: CanvasItem, c: Vector2, s: float, arr: Array, col: Color) -> void:
	ci.draw_colored_polygon(_pts(c, s, arr), col)

static func _line(ci: CanvasItem, c: Vector2, s: float, arr: Array, col: Color, w: float) -> void:
	ci.draw_polyline(_pts(c, s, arr), col, w, true)

static func item(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color) -> void:
	var u := s * 0.5          # unit: half the box
	var w := maxf(1.5, s * 0.075)
	match id:
		"w1":   # Scrapshot Rounds: three cartridges
			for i in 3:
				var x := (i - 1) * 0.42
				ci.draw_rect(Rect2(c + Vector2(x - 0.13, -0.15) * u, Vector2(0.26, 0.62) * u), col)
				_poly(ci, c, u, [Vector2(x - 0.13, -0.17), Vector2(x + 0.13, -0.17), Vector2(x, -0.55)], col)
		"w2":   # Quickcycle Spring: zig-zag spring between two plates
			ci.draw_rect(Rect2(c + Vector2(-0.6, -0.62) * u, Vector2(1.2, 0.14) * u), col)
			ci.draw_rect(Rect2(c + Vector2(-0.6, 0.48) * u, Vector2(1.2, 0.14) * u), col)
			_line(ci, c, u, [Vector2(0, -0.48), Vector2(0.45, -0.3), Vector2(-0.45, -0.1), Vector2(0.45, 0.1), Vector2(-0.45, 0.3), Vector2(0, 0.48)], col, w)
		"w3":   # Deepdrum Magazine: drum with 6 chambers
			ci.draw_arc(c, 0.62 * u, 0, TAU, 28, col, w)
			for i in 6:
				ci.draw_circle(c + Vector2.from_angle(i * TAU / 6.0) * 0.36 * u, 0.12 * u, col)
			ci.draw_circle(c, 0.1 * u, col)
		"w4":   # Keeneye Sights: scope reticle
			ci.draw_arc(c, 0.58 * u, 0, TAU, 28, col, w)
			for d in [Vector2(1,0), Vector2(-1,0), Vector2(0,1), Vector2(0,-1)]:
				ci.draw_line(c + d * 0.2 * u, c + d * 0.8 * u, col, w)
			ci.draw_circle(c, 0.08 * u, col)
		"w5":   # Overpressure Chamber: chamber with blast lines
			ci.draw_rect(Rect2(c + Vector2(-0.55, -0.25) * u, Vector2(0.7, 0.5) * u), col)
			for a in [-0.5, 0.0, 0.5]:
				var d := Vector2.from_angle(a)
				ci.draw_line(c + Vector2(0.25, 0) * u + d * 0.05 * u, c + Vector2(0.25, 0) * u + d * 0.55 * u, col, w)
		"w6":   # Overclock Trigger: gauge with needle in the red
			ci.draw_arc(c + Vector2(0, 0.2) * u, 0.62 * u, PI, TAU, 20, col, w)
			ci.draw_line(c + Vector2(0, 0.2) * u, c + (Vector2(0, 0.2) + Vector2.from_angle(-0.55) * 0.55) * u, col, w * 1.3)
			ci.draw_circle(c + Vector2(0, 0.2) * u, 0.12 * u, col)
			ci.draw_line(c + Vector2(-0.6, 0.45) * u, c + Vector2(0.6, 0.45) * u, col, w)
		"v1":   # Ironhide Plate: shield
			_line(ci, c, u, [Vector2(-0.55, -0.55), Vector2(0.55, -0.55), Vector2(0.5, 0.05), Vector2(0, 0.62), Vector2(-0.5, 0.05), Vector2(-0.55, -0.55)], col, w)
			ci.draw_line(c + Vector2(0, -0.45) * u, c + Vector2(0, 0.45) * u, col, w)
		"v2":   # Mending Draught: flask with a plus
			_line(ci, c, u, [Vector2(-0.15, -0.6), Vector2(-0.15, -0.25), Vector2(-0.5, 0.45), Vector2(0.5, 0.45), Vector2(0.15, -0.25), Vector2(0.15, -0.6)], col, w)
			ci.draw_line(c + Vector2(-0.18, 0.18) * u, c + Vector2(0.18, 0.18) * u, col, w)
			ci.draw_line(c + Vector2(0, 0.0) * u, c + Vector2(0, 0.36) * u, col, w)
		"v3":   # Striderunes: double chevron (speed)
			_line(ci, c, u, [Vector2(-0.55, -0.45), Vector2(-0.1, 0), Vector2(-0.55, 0.45)], col, w * 1.3)
			_line(ci, c, u, [Vector2(0.0, -0.45), Vector2(0.45, 0), Vector2(0.0, 0.45)], col, w * 1.3)
		"v4":   # Blink Charm: dotted trail to a diamond
			for i in 3:
				ci.draw_circle(c + Vector2(-0.6 + i * 0.22, 0) * u, 0.06 * u, col)
			_poly(ci, c, u, [Vector2(0.25, -0.38), Vector2(0.6, 0), Vector2(0.25, 0.38), Vector2(-0.1, 0)], col)
		"v5":   # Ironroot Heart: heart
			ci.draw_circle(c + Vector2(-0.24, -0.18) * u, 0.28 * u, col)
			ci.draw_circle(c + Vector2(0.24, -0.18) * u, 0.28 * u, col)
			_poly(ci, c, u, [Vector2(-0.5, -0.06), Vector2(0.5, -0.06), Vector2(0, 0.55)], col)
		"v6":   # Stoneweave Mantle: stacked stones (three bricks)
			ci.draw_rect(Rect2(c + Vector2(-0.6, 0.1) * u, Vector2(0.56, 0.36) * u), col)
			ci.draw_rect(Rect2(c + Vector2(0.04, 0.1) * u, Vector2(0.56, 0.36) * u), col)
			ci.draw_rect(Rect2(c + Vector2(-0.28, -0.34) * u, Vector2(0.56, 0.36) * u), col)
		"s1":   # Hexfocus: hexagon with a centre dot
			var hx := []
			for i in 6: hx.append(Vector2.from_angle(i * TAU / 6.0 + PI / 6.0) * 0.6)
			hx.append(hx[0])
			_line(ci, c, u, hx, col, w)
			ci.draw_circle(c, 0.16 * u, col)
		"s2":   # Emberwell: hourglass (cooldowns)
			_line(ci, c, u, [Vector2(-0.45, -0.6), Vector2(0.45, -0.6), Vector2(-0.45, 0.6), Vector2(0.45, 0.6), Vector2(-0.45, -0.6)], col, w)
			_poly(ci, c, u, [Vector2(-0.25, 0.48), Vector2(0.25, 0.48), Vector2(0, 0.2)], col)
		"s3":   # Arcane Conduit: three nodes on a vertical conduit
			ci.draw_line(c + Vector2(0, -0.6) * u, c + Vector2(0, 0.6) * u, col, w)
			for y in [-0.45, 0.0, 0.45]:
				ci.draw_circle(c + Vector2(0, y) * u, 0.15 * u, col)
				ci.draw_line(c + Vector2(-0.45, y) * u, c + Vector2(0.45, y) * u, col, w * 0.7)
		"s4":   # Disruptor Pulse: centre + two ripples
			ci.draw_circle(c, 0.14 * u, col)
			ci.draw_arc(c, 0.36 * u, 0, TAU, 24, col, w)
			ci.draw_arc(c, 0.62 * u, 0, TAU, 28, col, w * 0.8)
		"s5":   # Archon Lens: eye
			_line(ci, c, u, [Vector2(-0.65, 0), Vector2(-0.3, -0.32), Vector2(0.3, -0.32), Vector2(0.65, 0), Vector2(0.3, 0.32), Vector2(-0.3, 0.32), Vector2(-0.65, 0)], col, w)
			ci.draw_circle(c, 0.2 * u, col)
		"s6":   # Timewound Coil: spiral
			var sp := []
			for i in 40:
				var a := i * 0.42
				sp.append(Vector2.from_angle(a) * (0.08 + i * 0.0145))
			_line(ci, c, u, sp, col, w)
		# ---- round 6 (spec SIDE A 1 item 3): the 12 new items ----
		"w7":   # Bloodtap Rounds: a cartridge over a drop
			ci.draw_rect(Rect2(c + Vector2(-0.14, -0.62) * u, Vector2(0.28, 0.5) * u), col)
			_poly(ci, c, u, [Vector2(-0.14, -0.64), Vector2(0.14, -0.64), Vector2(0, -0.9)], col)
			_poly(ci, c, u, [Vector2(0, -0.05), Vector2(0.34, 0.38), Vector2(0.2, 0.62), Vector2(0, 0.68), Vector2(-0.2, 0.62), Vector2(-0.34, 0.38)], col)
		"w8":   # Longbarrel Rig: a long barrel with a grip and a front post
			ci.draw_rect(Rect2(c + Vector2(-0.8, -0.16) * u, Vector2(1.6, 0.2) * u), col)
			_poly(ci, c, u, [Vector2(-0.55, 0.04), Vector2(-0.3, 0.04), Vector2(-0.4, 0.6), Vector2(-0.62, 0.6)], col)
			ci.draw_rect(Rect2(c + Vector2(0.62, -0.38) * u, Vector2(0.1, 0.22) * u), col)
		"w9":   # Stormfeed Belt: a cartridge belt bending round
			for i in 6:
				var a := PI * 0.95 + i * 0.26
				var q := c + Vector2.from_angle(a) * 0.58 * u + Vector2(0.35, 0.2) * u
				ci.draw_set_transform(q, a + PI * 0.5, Vector2.ONE)
				ci.draw_rect(Rect2(Vector2(-0.09, -0.3) * u, Vector2(0.18, 0.44) * u), col)
				ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_line(ci, c, u, [Vector2(-0.1, 0.62), Vector2(0.75, 0.62)], col, w)
		"w10":   # Executioner's Bore: a bore seen end-on with a heavy crosshair
			ci.draw_arc(c, 0.66 * u, 0, TAU, 32, col, w * 1.6)
			ci.draw_arc(c, 0.34 * u, 0, TAU, 24, col, w)
			for d in [Vector2(1,0), Vector2(-1,0), Vector2(0,1), Vector2(0,-1)]:
				_poly(ci, c, u, [d * 0.42 + Vector2(-d.y, d.x) * 0.1, d * 0.9, d * 0.42 - Vector2(-d.y, d.x) * 0.1], col)
		"v7":   # Roadwraps: a boot with wind lines
			_poly(ci, c, u, [Vector2(-0.3, -0.6), Vector2(0.05, -0.6), Vector2(0.05, 0.15), Vector2(0.6, 0.3), Vector2(0.62, 0.55), Vector2(-0.3, 0.55)], col)
			for i in 3:
				var y := -0.35 + i * 0.25
				ci.draw_line(c + Vector2(-0.85, y) * u, c + Vector2(-0.45, y) * u, col, w)
		"v8":   # Wardstitch Vest: a vest with a stitch line
			_poly(ci, c, u, [Vector2(-0.6, -0.5), Vector2(-0.25, -0.65), Vector2(0, -0.4), Vector2(0.25, -0.65), Vector2(0.6, -0.5), Vector2(0.55, 0.65), Vector2(-0.55, 0.65)], col)
			for i in 5:
				var y := -0.3 + i * 0.22
				ci.draw_line(c + Vector2(-0.07, y) * u, c + Vector2(0.07, y + 0.1) * u, Color(0.06, 0.07, 0.1), w)
		"v9":   # Mountain's Marrow: a peak with a heart in it
			_poly(ci, c, u, [Vector2(-0.85, 0.65), Vector2(-0.2, -0.65), Vector2(0.1, -0.15), Vector2(0.3, -0.4), Vector2(0.85, 0.65)], col)
			_poly(ci, c, u, [Vector2(0, 0.5), Vector2(-0.24, 0.24), Vector2(-0.2, 0.06), Vector2(0, 0.14), Vector2(0.2, 0.06), Vector2(0.24, 0.24)], Color(0.06, 0.07, 0.1))
		"v10":   # Aegis of Cinders: a shield with a flame
			_poly(ci, c, u, [Vector2(-0.6, -0.6), Vector2(0.6, -0.6), Vector2(0.55, 0.1), Vector2(0, 0.7), Vector2(-0.55, 0.1)], col)
			_poly(ci, c, u, [Vector2(0, -0.42), Vector2(0.2, -0.05), Vector2(0.14, 0.28), Vector2(0, 0.38), Vector2(-0.14, 0.28), Vector2(-0.2, -0.05)], Color(0.06, 0.07, 0.1))
		"s7":   # Kindling Vial: a flask with a small flame
			_poly(ci, c, u, [Vector2(-0.12, -0.35), Vector2(0.12, -0.35), Vector2(0.12, -0.1), Vector2(0.45, 0.4), Vector2(0.4, 0.65), Vector2(-0.4, 0.65), Vector2(-0.45, 0.4), Vector2(-0.12, -0.1)], col)
			_poly(ci, c, u, [Vector2(0, -0.9), Vector2(0.14, -0.62), Vector2(0, -0.48), Vector2(-0.14, -0.62)], col)
		"s8":   # Leyline Tap: two crossing lines with a tap point
			_line(ci, c, u, [Vector2(-0.8, 0.6), Vector2(-0.2, 0.0), Vector2(0.2, 0.1), Vector2(0.8, -0.6)], col, w)
			_line(ci, c, u, [Vector2(-0.8, -0.5), Vector2(-0.1, -0.1), Vector2(0.3, 0.4), Vector2(0.8, 0.55)], col, w)
			ci.draw_circle(c + Vector2(0.05, 0.02) * u, 0.18 * u, col)
		"s9":   # Worldsplit Prism: a prism split by a crack
			_poly(ci, c, u, [Vector2(0, -0.75), Vector2(0.6, 0.55), Vector2(-0.6, 0.55)], col)
			_line(ci, c, u, [Vector2(0.02, -0.6), Vector2(-0.1, -0.15), Vector2(0.08, 0.1), Vector2(-0.04, 0.52)], Color(0.06, 0.07, 0.1), w * 1.2)
		"s10":   # Hourglass of Ash: an hourglass
			_poly(ci, c, u, [Vector2(-0.5, -0.7), Vector2(0.5, -0.7), Vector2(0.08, 0.0), Vector2(0.5, 0.7), Vector2(-0.5, 0.7), Vector2(-0.08, 0.0)], col)
			ci.draw_line(c + Vector2(-0.6, -0.72) * u, c + Vector2(0.6, -0.72) * u, col, w)
			ci.draw_line(c + Vector2(-0.6, 0.72) * u, c + Vector2(0.6, 0.72) * u, col, w)
		_:
			ci.draw_circle(c, 0.3 * u, col)

static func ability(ci: CanvasItem, n: String, c: Vector2, s: float, col: Color) -> void:
	var u := s * 0.5
	var w := maxf(2.0, s * 0.08)
	match n:
		"Emberdash":   # chevron with a flame tail
			_line(ci, c, u, [Vector2(0.0, -0.45), Vector2(0.45, 0), Vector2(0.0, 0.45)], col, w * 1.2)
			_poly(ci, c, u, [Vector2(-0.05, -0.18), Vector2(-0.35, -0.3), Vector2(-0.25, -0.08), Vector2(-0.65, 0.0), Vector2(-0.25, 0.1), Vector2(-0.35, 0.3), Vector2(-0.05, 0.18)], col)
		"Cinderbloom":   # lob arc + burst
			ci.draw_arc(c + Vector2(-0.05, 0.25) * u, 0.5 * u, PI * 1.05, PI * 1.75, 16, col, w * 0.8)
			var bc := c + Vector2(0.38, 0.28) * u
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8.0)
				ci.draw_line(bc + d * 0.1 * u, bc + d * 0.3 * u, col, w * 0.7)
			ci.draw_circle(bc, 0.08 * u, col)
		"Ashward":   # shield
			_line(ci, c, u, [Vector2(-0.5, -0.5), Vector2(0, -0.62), Vector2(0.5, -0.5), Vector2(0.45, 0.1), Vector2(0, 0.6), Vector2(-0.45, 0.1), Vector2(-0.5, -0.5)], col, w)
			_poly(ci, c, u, [Vector2(0, -0.4), Vector2(0.3, -0.32), Vector2(0.26, 0.06), Vector2(0, 0.38)], col)
		"Pyreclaim":   # ring with rays
			ci.draw_arc(c, 0.3 * u, 0, TAU, 24, col, w)
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8.0 + PI / 8.0)
				ci.draw_line(c + d * 0.45 * u, c + d * 0.68 * u, col, w * 0.9)
		"Arc Step":   # bolt + footprint
			_poly(ci, c, u, [Vector2(0.05, -0.65), Vector2(-0.3, 0.02), Vector2(-0.05, 0.02), Vector2(-0.2, 0.5), Vector2(0.25, -0.12), Vector2(0.0, -0.12), Vector2(0.2, -0.65)], col)
			ci.draw_circle(c + Vector2(0.42, 0.42) * u, 0.13 * u, col)
			ci.draw_circle(c + Vector2(0.42, 0.18) * u, 0.07 * u, col)
		"Chain Spark":   # three linked nodes
			var a := c + Vector2(-0.48, 0.35) * u
			var b := c + Vector2(0.0, -0.4) * u
			var d2 := c + Vector2(0.48, 0.35) * u
			ci.draw_polyline(PackedVector2Array([a, b, d2]), col, w * 0.8, true)
			for p in [a, b, d2]: ci.draw_circle(p, 0.17 * u, col)
		"Capacitor":   # battery with charge bars
			ci.draw_rect(Rect2(c + Vector2(-0.55, -0.32) * u, Vector2(1.0, 0.64) * u), col, false, w)
			ci.draw_rect(Rect2(c + Vector2(0.45, -0.13) * u, Vector2(0.14, 0.26) * u), col)
			for i in 3:
				ci.draw_rect(Rect2(c + Vector2(-0.43 + i * 0.3, -0.2) * u, Vector2(0.2, 0.4) * u), col)
		"Thunderhead":   # cloud + bolt
			ci.draw_circle(c + Vector2(-0.28, -0.22) * u, 0.24 * u, col)
			ci.draw_circle(c + Vector2(0.05, -0.34) * u, 0.3 * u, col)
			ci.draw_circle(c + Vector2(0.36, -0.2) * u, 0.22 * u, col)
			ci.draw_rect(Rect2(c + Vector2(-0.5, -0.24) * u, Vector2(1.06, 0.22) * u), col)
			_poly(ci, c, u, [Vector2(0.02, 0.0), Vector2(-0.2, 0.36), Vector2(-0.02, 0.36), Vector2(-0.12, 0.68), Vector2(0.2, 0.26), Vector2(0.02, 0.26), Vector2(0.14, 0.0)], col)
		_:
			ci.draw_circle(c, 0.3 * u, col)

# ---------------- round 8 (SIDE A 1 items 1, 2, 4): objective marks + hero glyphs ----------------
# objective(ci, kind, c, s, col, state): minimap / plate mark per objective kind, s = outer size in px.
#   Bulwark = square, Colossus = big square with an inner square, Gatewarden = small diamond (new),
#   Wardstone = upward triangle (new), Keystone = five-point star. state "open" = filled on a dark rim,
#   "locked" = hollow outline in the team colour, "dead" = grey cross.
const OBJECTIVE_KINDS := ["Bulwark", "Colossus", "Gatewarden", "Wardstone", "Keystone"]

static func has_objective(kind: String) -> bool:
	return kind in OBJECTIVE_KINDS

static func objective_shape(kind: String) -> Array:
	match kind:
		"Bulwark": return [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]
		"Colossus": return [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]
		"Gatewarden": return [Vector2(0, -0.55), Vector2(0.42, 0), Vector2(0, 0.55), Vector2(-0.42, 0)]
		"Wardstone": return [Vector2(0, -0.58), Vector2(0.52, 0.42), Vector2(-0.52, 0.42)]
		"Keystone":
			var out := []
			for i in 10:
				var r := 0.55 if i % 2 == 0 else 0.24
				out.append(Vector2.from_angle(-PI / 2 + i * TAU / 10.0) * r)
			return out
	return [Vector2(0, -0.5), Vector2(0.5, 0), Vector2(0, 0.5), Vector2(-0.5, 0)]

static func objective(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color, state := "open") -> void:
	var shape := objective_shape(kind)
	if state == "dead":
		var r := s * 0.36
		ci.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), Color(0, 0, 0, 0.8), 4.0)
		ci.draw_line(c + Vector2(r, -r), c + Vector2(-r, r), Color(0, 0, 0, 0.8), 4.0)
		ci.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), Color(0.6, 0.62, 0.66, 0.95), 2.0)
		ci.draw_line(c + Vector2(r, -r), c + Vector2(-r, r), Color(0.6, 0.62, 0.66, 0.95), 2.0)
		return
	if state == "locked":
		var pts := _pts(c, s, shape)
		pts.append(pts[0])
		ci.draw_polyline(pts, Color(0, 0, 0, 0.8), 4.0, true)
		ci.draw_polyline(pts, col, 2.0, true)
		return
	ci.draw_colored_polygon(_pts(c, s * 1.18, shape), Color(0, 0, 0, 0.8))
	ci.draw_colored_polygon(_pts(c, s, shape), col)
	if kind == "Colossus":
		ci.draw_colored_polygon(_pts(c, s * 0.45, shape), col.darkened(0.55))

# hero(ci, id, c, s, col): the hero's mark on discs (top bar, board) = the pictogram of its 4th ability (each kit has
# its own), so a new hero gets a glyph with its kit; unknown heroes fall back to the initial.
static func hero(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color) -> void:
	var k: Dictionary = Data.hero(id)
	var abs_: Array = k.get("abilities", [])
	if abs_.size() >= 4 and has_ability(abs_[3].name):
		ability(ci, abs_[3].name, c, s, col)
		return
	var nm: String = str(k.get("name", "?"))
	ci.draw_string(ThemeDB.fallback_font, c + Vector2(-s * 0.5, s * 0.3), nm.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, s, int(s * 0.8), col)

static func has_hero(id: String) -> bool:
	var k: Dictionary = Data.hero(id)
	var abs_: Array = k.get("abilities", [])
	return abs_.size() >= 4 and has_ability(abs_[3].name)
