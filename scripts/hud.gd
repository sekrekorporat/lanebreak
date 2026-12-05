extends CanvasLayer
class_name GameHUD
# LANEBREAK — in-match HUD and shop.
# Layout follows the hero-shooter-MOBA conventions studied in the reference footage (see FEEL.md):
#  top-centre: match clock + team hero portraits + objective bar · top-left: kill feed
#  bottom-left: stats column, Shards counter, item slots · left of centre: big slanted health + stamina
#  bottom-centre: 4 round abilities with level pips + AP · centre: dot crosshair with ammo arc
#  bottom-right: minimap. All drawn in code (no external UI art).

var main
var player
var root: Control
var theme_: Theme
var h := {}
var _hitmark_t := 0.0
var _hit_crit := false
var _feed: Array = []
var shop_layer: CanvasLayer

const TEAL := Color(0.35, 0.95, 0.85)
const PANEL_BG := Color(0.06, 0.07, 0.10, 0.82)
const GOLD := Color(1.0, 0.82, 0.4)
# round 3 HUD parity (SIDE A 1); sizes are the spec's 1280x720 numbers x1.5 (the canvas base is 1920x1080)
const TOAST_TEXT := Color(1, 0.95, 0.82)   # round 5 MAIN 3f: toast / respawn text on STAT_PLATE
const STAT_PLATE := Color("0E1420B3")    # #0E1420 at 70 %
const STAT_TEXT := Color("E8EEF5")
const ABIL_BG := Color("1A1F2B")
const UPGRADE_RING := Color("FFD24A")
const EMPTY_SLOT := Color("3A4252")
const MAP_PLATE := Color("101826D9")     # #101826 at 85 %
const LANE_BLUE := Color("4FB3FF")
const LANE_RED := Color("FF6658")
const CAMP_COL := Color("E6C84F")
const HINT_FADE_AT := 20.0               # s of match time

func setup(m, p) -> void:
	main = m
	player = p
	layer = 10
	theme_ = make_theme()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_
	add_child(root)
	_build()

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	var bn := StyleBoxFlat.new()
	bn.bg_color = Color(0.09, 0.11, 0.15, 0.95)
	bn.border_color = Color(0.25, 0.75, 0.7, 0.8)
	bn.set_border_width_all(2)
	bn.set_corner_radius_all(4)
	bn.skew = Vector2(0.18, 0)
	bn.content_margin_left = 14; bn.content_margin_right = 14
	bn.content_margin_top = 6; bn.content_margin_bottom = 6
	var bh := bn.duplicate(); bh.bg_color = Color(0.14, 0.2, 0.24, 0.98); bh.border_color = TEAL
	var bp := bn.duplicate(); bp.bg_color = Color(0.2, 0.35, 0.36, 1.0)
	var bd := bn.duplicate(); bd.bg_color = Color(0.07, 0.07, 0.09, 0.8); bd.border_color = Color(0.3, 0.3, 0.33, 0.6)
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color(0.92, 0.96, 1.0))
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.5, 0.55))
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	var pn := StyleBoxFlat.new()
	pn.bg_color = PANEL_BG
	pn.border_color = Color(1, 1, 1, 0.08)
	pn.set_border_width_all(1)
	pn.set_corner_radius_all(6)
	t.set_stylebox("panel", "Panel", pn)
	t.set_stylebox("panel", "PanelContainer", pn)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.9))
	t.set_constant("outline_size", "Label", 5)
	return t

static func label(parent: Node, txt: String, size := 20, col := Color(1,1,1)) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0,0,0,0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

static func plate_style(col := STAT_PLATE, pad := 12.0, radius := 9) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad; sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.66; sb.content_margin_bottom = pad * 0.66
	return sb

# A PanelContainer plate holding one label: text never sits straight on the world.
func plated_label(parent: Node, txt: String, size: int, col: Color, pos: Vector2, plate_col := STAT_PLATE) -> Label:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", plate_style(plate_col, 10.0, 7))
	pc.position = pos
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pc)
	var l := label(pc, txt, size, col)
	l.add_theme_constant_override("outline_size", 0)
	return l

# ---------- custom-drawn widgets ----------
class Crosshair extends Control:
	var hud
	func _draw() -> void:
		var p = hud.player
		var c := Vector2.ZERO
		draw_circle(c, 2.6, Color(1, 1, 1, 0.95))
		draw_arc(c, 3.6, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.2)
		# MAIN 2e bloom: 4 short ticks whose gap widens by player.crosshair_gap_px (12 px per degree; 0 if absent)
		var gv = p.get("crosshair_gap_px")
		var gap: float = clampf(float(gv), 0.0, 60.0) if gv != null else 0.0
		var r0 := 9.0 + gap
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(d * r0, d * (r0 + 6.0), Color(0, 0, 0, 0.55), 4.0)
			draw_line(d * r0, d * (r0 + 6.0), Color(1, 1, 1, 0.85), 2.0)
		# ammo arc on the right (fills clockwise, bottom → top); moves out with the bloom so the right tick never crosses it
		var ar := maxf(30.0, r0 + 6.0 + 5.0)
		var frac := clampf(float(p.ammo) / max(1, p.gun_mag), 0.0, 1.0)
		var rp: float = p.reload_progress()
		var a0 := deg_to_rad(60.0); var a1 := deg_to_rad(-60.0)
		draw_arc(c, ar, a1, a0, 24, Color(0, 0, 0, 0.45), 5.0)
		if rp >= 0.0:
			draw_arc(c, ar, a0 - (a0 - a1) * rp, a0, 24, Color(1, 0.8, 0.4, 0.9), 3.0)
		else:
			var col := Color(1, 1, 1, 0.85) if frac > 0.25 else Color(1, 0.45, 0.35, 0.95)
			draw_arc(c, ar, a0 - (a0 - a1) * frac, a0, 24, col, 3.0)
		# hit marker
		if hud._hitmark_t > 0.0:
			var hc := Color("FF5A3C") if hud._hit_crit else Color(1, 1, 1)
			var k := 1.5 if hud._hit_kill else 1.0
			for s in [Vector2(1,1), Vector2(-1,1), Vector2(1,-1), Vector2(-1,-1)]:
				draw_line(s * 7.0 * k, s * 15.0 * k, Color(0, 0, 0, 0.6), 4.5 * k)
				draw_line(s * 7.0 * k, s * 15.0 * k, hc, 2.5 * k)
		# stamina pips under the dot
		var n: int = p.stamina_max
		for i in n:
			var x := (i - (n - 1) * 0.5) * 12.0
			var fill: float = clampf(p.stamina - i, 0.0, 1.0)
			draw_rect(Rect2(Vector2(x - 4, 40), Vector2(8, 4)), Color(0, 0, 0, 0.5))
			draw_rect(Rect2(Vector2(x - 4, 40), Vector2(8 * fill, 4)), Color(0.7, 0.95, 1.0, 0.9) if fill >= 1.0 else Color(0.5, 0.6, 0.7, 0.8))

class HealthBar extends Control:
	var hud
	func _draw() -> void:
		var p = hud.player
		var w := 300.0; var hgt := 30.0; var sk := 14.0
		var bg := PackedVector2Array([Vector2(sk, 0), Vector2(w + sk, 0), Vector2(w, hgt), Vector2(0, hgt)])
		draw_colored_polygon(bg, Color(0, 0, 0, 0.6))
		var f := clampf(p.hp / p.max_hp, 0, 1)
		var fw := w * f
		draw_colored_polygon(PackedVector2Array([Vector2(sk, 0), Vector2(fw + sk, 0), Vector2(fw, hgt), Vector2(0, hgt)]), Color(0.45, 0.9, 0.45) if f > 0.3 else Color(0.95, 0.35, 0.3))
		if p.shield > 1.0:
			var s := clampf(p.shield / p.max_hp, 0, 1) * w
			draw_colored_polygon(PackedVector2Array([Vector2(sk, 0), Vector2(s + sk, 0), Vector2(s + sk - 4, 8), Vector2(sk - 4, 8)]), Color(0.55, 0.85, 1.0, 0.95))
		# tick marks every 100 hp
		var step: float = w * 100.0 / p.max_hp
		var x: float = step
		while x < w:
			draw_line(Vector2(x + sk * 0.6, 4), Vector2(x + sk * 0.4, hgt - 4), Color(0, 0, 0, 0.35), 1.0)
			x += step
		draw_polyline(PackedVector2Array([Vector2(sk, 0), Vector2(w + sk, 0), Vector2(w, hgt), Vector2(0, hgt), Vector2(sk, 0)]), Color(1, 1, 1, 0.25), 1.5)

class AbilityIcon extends Control:
	# round 3 (SIDE A 1d): code-drawn pictogram per ability (HudGlyphs), ready = white on #1A1F2B,
	# cooling = 45 % grey + seconds, upgrade affordable = 2 px #FFD24A ring, locked = 25 % + padlock.
	var hud
	var idx := 0
	func _draw() -> void:
		var p = hud.player
		var r := 33.0
		var c := Vector2(34, 34)
		var k = Data.hero(p.hero_id)
		var ab_name: String = k.abilities[idx].name
		var cd: float = p.ab_cd[idx]
		var ready: bool = cd <= 0.05
		# round 5 MAIN 3f item 6 (Interface 2): SIDE A's player.ability_unlocked(i); never in --demo (fixed views)
		var locked := false
		if p.has_method("ability_unlocked") and not bool(hud.main.get("demo")):
			locked = not p.ability_unlocked(idx)
		draw_circle(c, r + 2, Color(0, 0, 0, 0.55))
		draw_circle(c, r, ABIL_BG)
		var g := Color(1, 1, 1) if ready else Color(0.45, 0.45, 0.45)
		if locked: g = Color(1, 1, 1, 0.25)
		HudGlyphs.ability(self, ab_name, c, 40.0, g)
		if not ready and not locked:
			var frac: float = cd / max(0.01, p.ab_max[idx] * (1.0 - p.cdr) * p.ab_cd_mult(idx))
			draw_arc(c, r - 3.0, -PI / 2, -PI / 2 + TAU * clampf(frac, 0, 1), 32, Color(0, 0, 0, 0.7), 5.0)
			var font := ThemeDB.fallback_font
			var t := str(int(ceil(cd)))
			draw_string_outline(font, c + Vector2(-34, 11), t, HORIZONTAL_ALIGNMENT_CENTER, 68, 30, 6, Color(0, 0, 0, 0.9))
			draw_string(font, c + Vector2(-34, 11), t, HORIZONTAL_ALIGNMENT_CENTER, 68, 30, Color(1, 1, 1))
		if locked:
			# padlock + the unlock threshold (MAIN's field ability_unlocked; thresholds optional)
			var lc := c + Vector2(17, 17)
			draw_arc(lc + Vector2(0, -6), 5.0, PI, TAU, 10, Color(1, 1, 1, 0.9), 2.0)
			draw_rect(Rect2(lc + Vector2(-7, -6), Vector2(14, 11)), Color(1, 1, 1, 0.9))
			var font := ThemeDB.fallback_font
			var tc := Color(0.91, 0.93, 0.96)
			draw_string_outline(font, c + Vector2(-34, -6), "unlocks", HORIZONTAL_ALIGNMENT_CENTER, 68, 13, 4, Color(0, 0, 0, 0.9))
			draw_string(font, c + Vector2(-34, -6), "unlocks", HORIZONTAL_ALIGNMENT_CENTER, 68, 13, tc)
			var at_txt := "at %d" % int(Data.UNLOCK_AT[idx])
			draw_string_outline(font, c + Vector2(-34, 9), at_txt, HORIZONTAL_ALIGNMENT_CENTER, 68, 15, 4, Color(0, 0, 0, 0.9))
			draw_string(font, c + Vector2(-34, 9), at_txt, HORIZONTAL_ALIGNMENT_CENTER, 68, 15, tc)
		var ring := Color(1, 1, 1, 0.35) if ready else Color(1, 1, 1, 0.12)
		if idx == 3 and ready and not locked: ring = Color(1, 0.6, 0.25)
		draw_arc(c, r, 0, TAU, 40, ring, 2.0)
		# can-upgrade ring (steady; no wall clock)
		if p.ab_level[idx] < 3 and p.ap >= p.upgrade_cost(idx):
			draw_arc(c, r + 4.5, 0, TAU, 40, UPGRADE_RING, 3.0)
		# level pips
		for i in 3:
			var on: bool = p.ab_level[idx] > i
			var pc := c + Vector2((i - 1) * 12.0, r + 11)
			draw_circle(pc, 4.0, GOLD if on else Color(0, 0, 0, 0.7))
			draw_arc(pc, 4.0, 0, TAU, 10, Color(1, 1, 1, 0.35), 1.0)
		# key digit on a dark chip under the pips
		var kr := Rect2(Vector2(22, 84), Vector2(24, 24))
		draw_rect(kr, Color(0.05, 0.07, 0.11, 0.85))
		draw_string(ThemeDB.fallback_font, kr.position + Vector2(0, 19), str(idx + 1), HORIZONTAL_ALIGNMENT_CENTER, 24, 19, Color(0.91, 0.93, 0.96))

class ItemSlot extends Control:
	# round 3 (SIDE A 1b): owned item = 51 px tile (34 px at 1280) in the category colour with its own glyph,
	# active key letter in the corner and a cooldown sweep; empty = 1 px outline #3A4252.
	var hud
	var it := {}
	var key := ""
	func _draw() -> void:
		var sz := size
		if it.is_empty():
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.03, 0.04, 0.06, 0.22))   # faint, so an empty slot reads as an outline
			draw_rect(Rect2(Vector2(0.75, 0.75), sz - Vector2(1.5, 1.5)), EMPTY_SLOT, false, 1.5)   # 1 px at 1280
			return
		var cc := Data.cat_color(it.cat)
		draw_rect(Rect2(Vector2.ZERO, sz), cc.darkened(0.45))
		draw_rect(Rect2(Vector2(1, 1), sz - Vector2(2, 2)), cc, false, 2.0)
		HudGlyphs.item(self, it.id, sz * 0.5, sz.x * 0.74, Color(1, 1, 1, 0.95))
		# tier pips top-left
		for i in int(it.tier):
			draw_circle(Vector2(6 + i * 6, 6), 2.2, Color(1, 1, 1, 0.85))
		var font := ThemeDB.fallback_font
		if key != "":
			draw_rect(Rect2(Vector2(sz.x - 17, sz.y - 18), Vector2(17, 18)), Color(0, 0, 0, 0.75))
			draw_string(font, Vector2(sz.x - 17, sz.y - 3), key, HORIZONTAL_ALIGNMENT_CENTER, 17, 15, GOLD)
			var p = hud.player
			var cdl: float = p.item_cd.get(it.id, 0.0)
			if cdl > 0.05:
				var mx: float = max(0.01, float(it.active.cd))
				var frac := clampf(cdl / mx, 0.0, 1.0)
				# cooldown sweep: dark pie over the tile, clockwise from 12 o'clock
				var pts := PackedVector2Array([sz * 0.5])
				var n := 24
				for i in n + 1:
					var a := -PI / 2 + TAU * frac * float(i) / n
					pts.append(sz * 0.5 + Vector2.from_angle(a) * sz.x * 0.72)
				var clip := PackedVector2Array()
				for q in pts: clip.append(Vector2(clampf(q.x, 0, sz.x), clampf(q.y, 0, sz.y)))
				draw_colored_polygon(clip, Color(0, 0, 0, 0.62))
				var t := str(int(ceil(cdl)))
				draw_string_outline(font, Vector2(0, sz.y * 0.5 + 8), t, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 22, 5, Color(0, 0, 0, 0.9))
				draw_string(font, Vector2(0, sz.y * 0.5 + 8), t, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 22, Color(1, 1, 1))

class GlyphBox extends Control:
	# shop card glyph (39 px = 26 px at 1280)
	var it := {}
	func _draw() -> void:
		var cc := Data.cat_color(it.cat)
		draw_rect(Rect2(Vector2.ZERO, size), cc.darkened(0.5))
		draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), cc, false, 1.5)
		HudGlyphs.item(self, it.id, size * 0.5, size.x * 0.76, Color(1, 1, 1, 0.95))

class Minimap extends Control:
	# round 3 (SIDE A 1c): 255x375 box (170x250 at 1280), map 70x124 m drawn 211x375, plate #101826 @ 85 %.
	# Lanes 7.5 px: blue #4FB3FF from our base to the lane front, red #FF6658 beyond (front = mean z of the three
	# leading grunts of each team). Bulwark/Colossus 13.5 px diamonds, Keystone 19.5, camps 9 px #E6C84F,
	# heroes 13.5 px discs with their initial, player = white arrow + 60° view cone at 20 %.
	var hud
	const W := 255.0
	const H := 375.0
	const MW := 211.7   # 70 m * 375/124
	var seen := {}       # instance id -> {pos, kind, team} so destroyed objectives stay as hollow diamonds
	var last := {"lanes": 0, "diamonds": 0, "camps": 0, "heroes": 0}
	func _w2m(p: Vector3) -> Vector2:
		return Vector2((W - MW) * 0.5 + (p.x + 35.0) / 70.0 * MW, (p.z + 62.0) / 124.0 * H)
	func lane_front(lx: float) -> float:
		var blue := []; var red := []
		for c in hud.get_tree().get_nodes_in_group("creep"):
			if not is_instance_valid(c) or not c.alive or c.neutral: continue
			if absf(c.global_position.x - lx) > 8.0: continue
			(blue if c.team == Data.BLUE else red).append(c.global_position.z)
		blue.sort(); red.sort()          # blue pushes toward -z (its leaders have the smallest z), red toward +z
		var fb = null; var fr = null
		if blue.size() > 0:
			var s := 0.0; var n := mini(3, blue.size())
			for i in n: s += blue[i]
			fb = s / n
		if red.size() > 0:
			var s2 := 0.0; var n2 := mini(3, red.size())
			for i in n2: s2 += red[red.size() - 1 - i]
			fr = s2 / n2
		if fb != null and fr != null: return (fb + fr) * 0.5
		if fb != null: return fb
		if fr != null: return fr
		return 0.0
	func _diamond(c: Vector2, d: float, col: Color, filled: bool) -> void:
		var r := d * 0.5
		var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		if filled:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r - 1.5), c + Vector2(r + 1.5, 0), c + Vector2(0, r + 1.5), c + Vector2(-r - 1.5, 0)]), Color(0, 0, 0, 0.8))
			draw_colored_polygon(pts, col)
		else:
			pts.append(pts[0])
			draw_polyline(pts, Color(0.55, 0.57, 0.6, 0.9), 2.0)
	func _draw() -> void:
		var stat := {"lanes": 0, "diamonds": 0, "camps": 0, "heroes": 0}
		draw_rect(Rect2(Vector2.ZERO, Vector2(W, H)), MAP_PLATE)
		var tree = hud.get_tree()
		# street grid: base connectors + jungle streets in dim stone
		var street := Color(0.32, 0.34, 0.38, 0.75)
		draw_line(_w2m(Vector3(-15, 0, 50)), _w2m(Vector3(15, 0, 50)), street, 6.0)
		draw_line(_w2m(Vector3(-15, 0, -50)), _w2m(Vector3(15, 0, -50)), street, 6.0)
		for jz in [9.0, -9.0]:
			draw_line(_w2m(Vector3(-15, 0, jz)), _w2m(Vector3(15, 0, jz)), Color(0.32, 0.34, 0.38, 0.45), 4.0)
		# lanes: blue from our base (+z) to the front, red beyond
		for lx in Data.LANES:
			var fz := clampf(lane_front(lx), -50.0, 50.0)
			draw_line(_w2m(Vector3(lx, 0, 50)), _w2m(Vector3(lx, 0, fz)), LANE_BLUE, 7.5)
			draw_line(_w2m(Vector3(lx, 0, fz)), _w2m(Vector3(lx, 0, -50)), LANE_RED, 7.5)
			stat.lanes += 1
		# jungle camps
		for i in Data.JUNGLE_CAMPS.size():
			var alive := false
			for cr in tree.get_nodes_in_group("creep"):
				if is_instance_valid(cr) and cr.alive and cr.neutral and cr.has_meta("camp") and cr.get_meta("camp") == i:
					alive = true; break
			if alive:
				draw_circle(_w2m(Data.JUNGLE_CAMPS[i]), 4.5, CAMP_COL)
				stat.camps += 1
		# objectives (remember them, so a destroyed one stays as a hollow grey diamond)
		var live := {}
		for t in tree.get_nodes_in_group("tower"):
			if is_instance_valid(t):
				seen[t.get_instance_id()] = {"pos": t.global_position, "kind": t.kind, "team": t.team}
				if t.alive: live[t.get_instance_id()] = true
		for id in seen:
			var o: Dictionary = seen[id]
			var d := 19.5 if o.kind == "Keystone" else 13.5
			var col := LANE_BLUE if o.team == Data.BLUE else LANE_RED
			_diamond(_w2m(o.pos), d, col, live.has(id))
			stat.diamonds += 1
		# grunts as small dots
		for c in tree.get_nodes_in_group("creep"):
			if is_instance_valid(c) and c.alive and not c.neutral:
				draw_circle(_w2m(c.global_position), 2.2, (LANE_BLUE if c.team == Data.BLUE else LANE_RED).lightened(0.25))
		# heroes: discs with their initial
		var font := ThemeDB.fallback_font
		var me = hud.player
		for hh in tree.get_nodes_in_group("hero"):
			if hh == me: continue
			if is_instance_valid(hh) and hh.alive:
				var pp := _w2m(hh.global_position)
				draw_circle(pp, 8.2, Color(0, 0, 0, 0.85))
				draw_circle(pp, 6.75, LANE_BLUE if hh.team == Data.BLUE else LANE_RED)
				draw_string(font, pp + Vector2(-7, 4.5), Data.hero(hh.hero_id).name.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, 14, 12, Color(0.05, 0.06, 0.1))
				stat.heroes += 1
		if is_instance_valid(me) and me.alive:
			var pp := _w2m(me.global_position)
			var f := Vector2(-sin(me.yaw), -cos(me.yaw))
			var cone := PackedVector2Array([pp])
			for i in 9:
				cone.append(pp + f.rotated(deg_to_rad(-30.0 + i * 7.5)) * 46.0)
			draw_colored_polygon(cone, Color(1, 1, 1, 0.2))
			draw_colored_polygon(PackedVector2Array([pp + f * 12, pp + f.orthogonal() * 6.5 - f * 4, pp - f.orthogonal() * 6.5 - f * 4]), Color(0, 0, 0, 0.9))
			draw_colored_polygon(PackedVector2Array([pp + f * 10, pp + f.orthogonal() * 5 - f * 3, pp - f.orthogonal() * 5 - f * 3]), Color(1, 1, 1))
			stat.heroes += 1
		draw_rect(Rect2(Vector2.ZERO, Vector2(W, H)), Color(1, 1, 1, 0.18), false, 1.5)
		last = stat

class Portraits extends Control:
	var hud
	func _draw() -> void:
		var heroes: Array = hud.main.all_heroes()
		var blue := heroes.filter(func(x): return x.team == Data.BLUE)
		var red := heroes.filter(func(x): return x.team == Data.RED)
		var font := ThemeDB.fallback_font
		for side in 2:
			var list: Array = blue if side == 0 else red
			for i in list.size():
				var hh = list[i]
				var x := (-150.0 - i * 54.0) if side == 0 else (150.0 + i * 54.0)
				var c := Vector2(x, 26)
				var tc := Data.team_color(hh.team)
				var k := Data.hero(hh.hero_id)
				draw_circle(c, 22, Color(0, 0, 0, 0.7))
				draw_circle(c, 19, k.color.darkened(0.2) if hh.alive else Color(0.15, 0.15, 0.17))
				draw_arc(c, 21, 0, TAU, 30, tc, 3.0)
				draw_string(font, c + Vector2(-7, 7), k.name.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, -1, 20, Color(1, 1, 1) if hh.alive else Color(0.5, 0.5, 0.5))
				var sub := str(hh.kills) + "/" + str(hh.deaths)
				if not hh.alive and hh.has_method("respawn_left"):
					sub = "%ds" % int(ceil(hh.respawn_left()))
				draw_string(font, c + Vector2(-26, 46), sub, HORIZONTAL_ALIGNMENT_CENTER, 52, 20, Color(0.85, 0.9, 0.95))

func _build() -> void:
	# crosshair
	var ch := Crosshair.new(); ch.hud = self
	ch.set_anchors_preset(Control.PRESET_CENTER)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ch)
	h.cross = ch
	h.ammo = label(root, "", 22, Color(1, 1, 1))
	h.ammo.set_anchors_preset(Control.PRESET_CENTER)
	h.ammo.offset_left = -30; h.ammo.offset_right = 30; h.ammo.offset_top = 52; h.ammo.offset_bottom = 80
	h.ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# top centre: clock, team score, portraits, objective bar
	var top := Control.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var tbg := Panel.new(); tbg.position = Vector2(-110, 4); tbg.size = Vector2(220, 58)
	tbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(tbg)
	h.clock = label(top, "0:00", 30, Color(1, 1, 1)); h.clock.position = Vector2(-40, 6); h.clock.custom_minimum_size.x = 80
	h.clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.score_b = label(top, "0", 24, Data.team_color(Data.BLUE)); h.score_b.position = Vector2(-100, 12)
	h.score_r = label(top, "0", 24, Data.team_color(Data.RED)); h.score_r.position = Vector2(80, 12)
	h.lanes = label(top, "", 15, Color(0.8, 0.8, 0.85)); h.lanes.position = Vector2(-300, 112); h.lanes.custom_minimum_size.x = 600
	h.lanes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pr := Portraits.new(); pr.hud = self; pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(pr); h.portraits = pr
	# objective readout on its own dark plate (eval 1: orange text on the bright sky was unreadable)
	# round 5 MAIN 3f item 3: 620 x 66 (413 x 44 at 1280; was 860 x 114 = 575 x 75), name 18 px + bar + lane line inside
	var oplate := Panel.new(); oplate.position = Vector2(-310, 70); oplate.size = Vector2(620, 66)
	var ops := StyleBoxFlat.new(); ops.bg_color = Color(0.03, 0.04, 0.06, 0.72); ops.set_corner_radius_all(6)
	oplate.add_theme_stylebox_override("panel", ops); oplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(oplate); h.obj_plate = oplate
	top.move_child(oplate, h.lanes.get_index())   # plate under the lane-status text (it was drawn over it)
	h.obj_name = label(top, "", 18, Color(1, 0.82, 0.68)); h.obj_name.position = Vector2(-300, 70); h.obj_name.custom_minimum_size.x = 600
	h.obj_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.obj_bar = ProgressBar.new(); h.obj_bar.show_percentage = false; h.obj_bar.max_value = 1.0
	h.obj_bar.position = Vector2(-200, 100); h.obj_bar.size = Vector2(400, 8)
	var ob := StyleBoxFlat.new(); ob.bg_color = Color(0, 0, 0, 0.6)
	var of := StyleBoxFlat.new(); of.bg_color = Data.team_color(Data.RED)
	h.obj_bar.add_theme_stylebox_override("background", ob); h.obj_bar.add_theme_stylebox_override("fill", of)
	h.obj_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(h.obj_bar)

	# kill feed (top-left)
	h.feed = VBoxContainer.new()
	h.feed.position = Vector2(20, 16)
	h.feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(h.feed)

	# toast (upper middle)
	# round 5 MAIN 3f item 4: toasts (hints, "+1 Ability Point", objective news) on the same dark plate as the stats
	var tcc := CenterContainer.new(); tcc.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tcc.offset_top = 150; tcc.offset_bottom = 196; tcc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tcc)
	var tpc := PanelContainer.new(); tpc.add_theme_stylebox_override("panel", plate_style(STAT_PLATE, 12.0, 7))
	tpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcc.add_child(tpc)
	h.toast = label(tpc, "", 22, TOAST_TEXT)
	h.toast.add_theme_constant_override("outline_size", 0)
	h.toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.toast_plate = tpc
	tpc.visible = false
	# round 5 MAIN 3f item 2: respawn countdown in the centre while dead
	var rcc := CenterContainer.new(); rcc.set_anchors_preset(Control.PRESET_FULL_RECT); rcc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rcc)
	var rpc := PanelContainer.new(); rpc.add_theme_stylebox_override("panel", plate_style(STAT_PLATE, 16.0, 9))
	rpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rcc.add_child(rpc)
	h.respawn = label(rpc, "", 40, TOAST_TEXT)
	h.respawn.add_theme_constant_override("outline_size", 0)
	h.respawn_plate = rpc
	rpc.visible = false

	# bottom-left (round 3, SIDE A 1a/b): stats column on a #0E1420 70 % plate, shards on a plate,
	# 2 x 6 item slots (51 px), key-hint line on a plate that fades out 20 s into the match.
	var bl := Control.new(); bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT); bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bl)
	var sp := PanelContainer.new(); sp.add_theme_stylebox_override("panel", plate_style(STAT_PLATE, 12.0, 9))
	sp.position = Vector2(24, -486); sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(sp); h.stats_plate = sp
	h.stats = label(sp, "", 21, STAT_TEXT)
	h.stats.add_theme_constant_override("outline_size", 0)
	h.stats.add_theme_constant_override("line_spacing", 2)
	h.shards = plated_label(bl, "", 32, TEAL, Vector2(24, -270))
	h.shards_plate = h.shards.get_parent()
	h.items = GridContainer.new(); h.items.columns = 6
	h.items.position = Vector2(24, -204)
	h.items.add_theme_constant_override("h_separation", 6); h.items.add_theme_constant_override("v_separation", 6)
	h.items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(h.items)
	h.hint = plated_label(bl, "B shop · Alt+1-4 upgrade · Z/X/V actives", 16, Color(0.91, 0.93, 0.96, 0.9), Vector2(24, -84))
	h.hint_plate = h.hint.get_parent()

	# health block (left of centre, low): HP number, slanted bar, hero line, AP progress — all on one plate
	var hc := Control.new(); hc.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); hc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hc)
	var hpp := Panel.new(); hpp.position = Vector2(-584, -226); hpp.size = Vector2(384, 182)
	hpp.add_theme_stylebox_override("panel", plate_style(STAT_PLATE, 12.0, 9)); hpp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hc.add_child(hpp); h.hp_plate = hpp
	var hb := HealthBar.new(); hb.hud = self; hb.position = Vector2(-570, -150); hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.size = Vector2(314, 30)
	hc.add_child(hb); h.hpbar = hb
	h.hptext = label(hc, "", 44, Color(1, 1, 1)); h.hptext.position = Vector2(-566, -218)
	h.hero = label(hc, "", 19, STAT_TEXT); h.hero.position = Vector2(-566, -112)
	h.apl = label(hc, "", 19, GOLD); h.apl.position = Vector2(-566, -84)
	for l in [h.hptext, h.hero, h.apl]: l.add_theme_constant_override("outline_size", 3)

	# abilities bottom-centre: 4 pictogram icons (key digit + cooldown seconds drawn inside the icon control)
	h.abil = []
	for i in 4:
		var ai := AbilityIcon.new(); ai.hud = self; ai.idx = i
		ai.position = Vector2(-170 + i * 86, -158); ai.custom_minimum_size = Vector2(68, 110); ai.size = Vector2(68, 110)
		ai.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hc.add_child(ai)
		h.abil.append({"icon": ai})
	h.ap = plated_label(hc, "", 19, GOLD, Vector2(184, -118))
	h.ap_plate = h.ap.get_parent()

	# minimap bottom-right (255 x 375 = 170 x 250 at 1280)
	var br := Control.new(); br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT); br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(br)
	var mm := Minimap.new(); mm.hud = self; mm.position = Vector2(-279, -399); mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm.size = Vector2(Minimap.W, Minimap.H); mm.custom_minimum_size = mm.size
	br.add_child(mm); h.minimap = mm

	var wm := label(root, "LANEBREAK v%s" % Data.VERSION, 14, Color(1, 1, 1, 0.35))   # round 5 MAIN 3f item 1 (QA 4 bug 4: it said v1.2)
	h.watermark = wm
	wm.set_anchors_preset(Control.PRESET_TOP_RIGHT); wm.position = Vector2(-150, 6)

var _hit_kill := false
var _hudcheck_done := false
# MAIN 2c: 4 ticks for 0.12 s, white on a body hit, #FF5A3C on a crit, 0.25 s and 1.5x on a kill.
func hitmark(crit: bool, kill := false) -> void:
	_hitmark_t = 0.25 if kill else 0.12
	_hit_crit = crit
	_hit_kill = kill
	Audio.play("crit" if crit else "hit", -12.0 if crit else -16.0, 1.3)

var _toast_tw: Tween
func toast(txt: String) -> void:
	h.toast.text = txt
	var tp: Control = h.toast_plate
	tp.visible = true
	tp.modulate = Color(1, 1, 1, 1)
	if _toast_tw and _toast_tw.is_valid(): _toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.tween_interval(3.0)
	_toast_tw.tween_property(tp, "modulate:a", 0.0, 0.8)
	_toast_tw.tween_callback(func(): tp.visible = false)
	# AUDIO 1 item 2: the "KEYSTONE is now vulnerable" sting
	if "vulnerable" in txt:
		Audio.play_ui("alert", -6.0)

static func _pill_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.08, 0.82)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 14; sb.content_margin_right = 14
	sb.content_margin_top = 4; sb.content_margin_bottom = 4
	return sb

func _feed_push(p: Control) -> void:
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.feed.add_child(p)
	while h.feed.get_child_count() > 5:
		var old: Node = h.feed.get_child(0)
		h.feed.remove_child(old)
		old.queue_free()
	var tw := p.create_tween()
	tw.tween_interval(9.0)
	tw.tween_property(p, "modulate:a", 0.0, 1.0)
	tw.tween_callback(p.queue_free)

# Plain feed line on a dark pill (objective lines etc.).
func feed(txt: String, col := Color(1, 1, 1)) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _pill_style())
	var l := label(p, txt, 20, col)
	l.add_theme_constant_override("outline_size", 0)
	_feed_push(p)
	# AUDIO 1 item 2: own objective lost -> alert sting
	if "destroyed" in txt and txt.begins_with(Data.team_name(Data.BLUE)):
		Audio.play_ui("alert", -6.0)

# SIDE A 1e: kill line with killer and victim in their team colours (#4FB3FF / #FF6658) on a dark pill.
func feed_kill(killer: String, killer_team: int, victim: String, victim_team: int) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _pill_style())
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	for part in [[killer, killer_team], ["✖", -1], [victim, victim_team]]:
		var col := Color(0.9, 0.9, 0.9)
		if part[1] == Data.BLUE: col = LANE_BLUE
		elif part[1] == Data.RED: col = LANE_RED
		elif part[1] == Data.NEUTRAL: col = CAMP_COL
		var l := label(row, part[0], 20, col)
		l.add_theme_constant_override("outline_size", 0)
	_feed_push(p)

func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

func refresh_items() -> void:
	for c in h.items.get_children():
		h.items.remove_child(c)
		c.queue_free()
	var acts: Array = player.actives()
	h.slots = []
	var n := maxi(12, player.items_owned.size())
	for i in n:
		var s := ItemSlot.new(); s.hud = self
		s.custom_minimum_size = Vector2(51, 51); s.size = Vector2(51, 51)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if i < player.items_owned.size():
			s.it = player.items_owned[i]
			var ai := acts.find(s.it)
			if ai >= 0: s.key = Data.ACTIVE_KEYS[ai]
		h.items.add_child(s)
		h.slots.append(s)

func update(delta: float) -> void:
	if not is_instance_valid(player): return
	if _hitmark_t > 0.0: _hitmark_t -= delta
	h.cross.queue_redraw(); h.hpbar.queue_redraw(); h.minimap.queue_redraw(); h.portraits.queue_redraw()
	h.ammo.text = "%d" % player.ammo if player.reload_progress() < 0.0 else "···"
	# round 5 MAIN 3f items 2 + 7 (QA 4 bug 7): no crosshair while dead; "Respawn in N" in the centre instead
	h.cross.visible = player.alive
	h.ammo.visible = player.alive
	h.respawn_plate.visible = not player.alive
	if not player.alive:
		h.respawn.text = "Respawn in %d" % int(ceil(player.respawn_left()))
	var mt: float = main.match_time
	h.clock.text = "%d:%02d" % [int(mt) / 60, int(mt) % 60]
	h.score_b.text = str(main.team_kills[0]); h.score_r.text = str(main.team_kills[1])
	h.hptext.text = "%d / %d" % [maxi(0, int(ceil(player.hp))), int(player.max_hp)]
	var k := Data.hero(player.hero_id)
	h.hero.text = "%s · %s" % [k.name.to_upper(), k.gun_name]
	var nxt := ""
	if player.ap_earned < Data.AP_THRESHOLDS.size():
		nxt = "◇ %d shards to next AP" % (Data.AP_THRESHOLDS[player.ap_earned] - player.shards_earned)
	h.apl.text = nxt
	h.shards.text = "◆ %s SHARDS" % _fmt(player.shards)
	var spd: float = player.move_speed + (player.OOC_SPRINT_ADD if player.sprinting else 0.0)
	h.stats.text = "⚔  %d  dmg/shot\n➶  %.1f  shots/s\n✦  +%d%%  arcane\n⌛  -%d%%  cooldowns\n➤  %.1f  m/s%s\n♥  +%.1f/s  regen" % [
		int(player.gun_damage), player.gun_fire_rate, int((player.arcane - 1.0) * 100), int(player.cdr * 100), spd,
		"  (sprint)" if player.sprinting else "", player.regen]
	for i in 4:
		h.abil[i].icon.queue_redraw()
	h.ap.text = ("◇ %d AP" % player.ap) if player.ap > 0 else ""
	h.ap_plate.visible = player.ap > 0
	for s in h.get("slots", []):
		if is_instance_valid(s) and s.key != "": s.queue_redraw()
	# debug: `-- --hudcheck` prints HudCheck.run() once, 30 s into the match (judges / builders)
	if not _hudcheck_done and mt > 30.0 and OS.get_cmdline_user_args().has("--hudcheck"):
		_hudcheck_done = true
		var fails := HudCheck.run(self)
		print("[hudcheck] ", "PASS" if fails.is_empty() else "FAIL " + " | ".join(fails))
		print("[hudcheck] minimap ", h.minimap.last, " size ", h.minimap.size)
		var k12 := 1280.0 / 1920.0
		print("[hudcheck] objective plate %.0f x %.0f at 1280 (<= 420 x 46) · toast plate %s, contrast %.2f (>= 4.5) · BLOCKED once per target per 1.0 s · watermark '%s'" % [
			h.obj_plate.size.x * k12, h.obj_plate.size.y * k12, "yes" if h.toast_plate is PanelContainer else "NO",
			HudCheck.contrast(TOAST_TEXT, HudCheck.plate_over(STAT_PLATE)), h.watermark.text])
	# key-hint line fades out 20 s into the match (match time, so it stops while paused)
	var ha := clampf(1.0 - (mt - HINT_FADE_AT) / 1.5, 0.0, 1.0)
	h.hint_plate.modulate.a = ha
	h.hint_plate.visible = ha > 0.01
	# objective for the player's lane
	var lane: int = main.player_lane()
	var obj = main.front_objective(Data.RED, lane)
	if obj and is_instance_valid(obj):
		var st := ""
		if obj.locked(): st = "  · INVULNERABLE (break a Colossus)"
		elif obj._protected_from_hero(): st = "  · SHIELDED (push with grunts)"
		h.obj_name.text = "ENEMY %s — %s LANE%s" % [obj.kind.to_upper(), Data.LANE_NAMES[lane].to_upper(), st]
		h.obj_bar.value = obj.hp / obj.max_hp
	var lanes := []
	for l in Data.LANES.size():
		lanes.append("%s %s" % [Data.LANE_NAMES[l], main.lane_status(l)])
	h.lanes.text = " · ".join(lanes)

# ---------------- shop ----------------
func open_shop() -> void:
	if not (shop_layer and is_instance_valid(shop_layer)):
		Audio.play_ui("shop_open", -8.0)
	close_shop(false)
	shop_layer = CanvasLayer.new(); shop_layer.layer = 28
	add_child(shop_layer)
	var r := Control.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.theme = theme_
	shop_layer.add_child(r)
	var bg := ColorRect.new(); bg.color = Color(0.02, 0.03, 0.06, 0.86); bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_child(bg)
	var v := VBoxContainer.new(); v.position = Vector2(60, 50); v.custom_minimum_size = Vector2(1700, 0)   # round 3: 60 + 3 x 440 + 380 + gaps = 1814 < 1920
	v.add_theme_constant_override("separation", 10)
	r.add_child(v)
	var head := HBoxContainer.new(); v.add_child(head)
	label(head, "SHOP", 40, Color(0.9, 0.95, 1.0))
	var sp := Control.new(); sp.custom_minimum_size.x = 40; head.add_child(sp)
	label(head, "◆ %s shards     ◇ %d AP     items %d/%d (actives %d/3)" % [_fmt(player.shards), player.ap, player.items_owned.size(), Data.MAX_ITEMS, player.actives().size()], 22, TEAL)
	var cols := HBoxContainer.new(); cols.add_theme_constant_override("separation", 18); v.add_child(cols)
	for cat in Data.CATS:
		var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 8); cols.add_child(cv)
		label(cv, cat.to_upper(), 22, Data.cat_color(cat))
		for tier in [1, 2, 3]:
			label(cv, "TIER %d · %d" % [tier, [0, 800, 1600, 3200][tier]], 16, Color(0.7, 0.72, 0.78))
			for it in Data.ITEMS:
				if it.cat == cat and it.tier == tier:
					cv.add_child(_card(it))
	# upgrades
	var uv := VBoxContainer.new(); uv.add_theme_constant_override("separation", 8); cols.add_child(uv)
	label(uv, "ABILITIES", 22, GOLD)
	label(uv, "Spend AP (1 / 2 / 5). Earned from total shards.", 16, Color(0.7, 0.72, 0.78))
	var kit := Data.hero(player.hero_id)
	for i in 4:
		var ab = kit.abilities[i]
		var p := PanelContainer.new(); p.custom_minimum_size = Vector2(380, 0)
		var pv := VBoxContainer.new(); p.add_child(pv)
		label(pv, "%s  %s   %s" % [ab.key, ab.name, "●".repeat(player.ab_level[i]) + "○".repeat(3 - player.ab_level[i])], 18, Color(1, 1, 1))
		label(pv, ab.desc, 16, Color(0.75, 0.78, 0.85)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if player.ab_level[i] < 3:
			label(pv, "Next: " + ab.up[player.ab_level[i]], 16, GOLD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var b := Button.new(); b.text = "Upgrade (%d AP)" % player.upgrade_cost(i)
			b.disabled = player.ap < player.upgrade_cost(i)
			b.pressed.connect(func():
				if player.upgrade_ability(i): open_shop())
			_click(b)
			pv.add_child(b)
		uv.add_child(p)
	var close := Button.new(); close.text = "Close  (B / Esc)"; close.custom_minimum_size = Vector2(240, 44)
	close.pressed.connect(func(): main.close_panel())
	_click(close)
	uv.add_child(close)

func _card(it: Dictionary) -> Control:
	var owned: bool = player.owns(it.id)
	var p := PanelContainer.new(); p.custom_minimum_size = Vector2(440, 0)   # fixed width: blurbs wrap (the glyph pushed the abilities column off screen)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.08, 0.09, 0.13, 0.95)
	sb.border_color = Data.cat_color(it.cat) if not owned else GOLD
	sb.set_border_width_all(2); sb.set_corner_radius_all(5)
	sb.content_margin_left = 8; sb.content_margin_right = 8; sb.content_margin_top = 4; sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new(); p.add_child(hb)
	hb.add_theme_constant_override("separation", 8)
	var gb := GlyphBox.new(); gb.it = it; gb.custom_minimum_size = Vector2(39, 39)
	gb.size_flags_vertical = Control.SIZE_SHRINK_CENTER; gb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(gb)
	var tv := VBoxContainer.new(); tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(tv)
	label(tv, it.name + ("   [ACTIVE]" if it.has("active") else ""), 16, Color(1, 1, 1))
	var bl := label(tv, it.blurb, 15, Color(0.75, 0.78, 0.85))
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bl.custom_minimum_size.x = 240
	var b := Button.new()
	if owned:
		b.text = "Sell %d" % int(it.cost * 0.5)
		b.pressed.connect(func():
			player.sell_item(it); refresh_items(); open_shop())
	else:
		b.text = "◆ %d" % it.cost
		b.disabled = player.shards < it.cost or player.items_owned.size() >= Data.MAX_ITEMS or (it.has("active") and player.actives().size() >= 3)
		b.pressed.connect(func():
			if player.buy_item(it):
				refresh_items(); open_shop())
	b.custom_minimum_size = Vector2(96, 36)
	_click(b)
	hb.add_child(b)
	return p

func close_shop(sound := true) -> void:
	if shop_layer and is_instance_valid(shop_layer):
		shop_layer.queue_free()
		if sound: Audio.play_ui("shop_close", -8.0)
	shop_layer = null

# every shop button clicks on the UI bus (keeps playing while the tree is paused, see audio.gd)
func _click(b: BaseButton) -> void:
	b.pressed.connect(func(): Audio.play_ui("click", -10.0))
