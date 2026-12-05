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

# ---------- custom-drawn widgets ----------
class Crosshair extends Control:
	var hud
	func _draw() -> void:
		var p = hud.player
		var c := Vector2.ZERO
		draw_circle(c, 2.6, Color(1, 1, 1, 0.95))
		draw_arc(c, 3.6, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.2)
		# ammo arc on the right (fills clockwise, bottom → top)
		var frac := clampf(float(p.ammo) / max(1, p.gun_mag), 0.0, 1.0)
		var rp: float = p.reload_progress()
		var a0 := deg_to_rad(60.0); var a1 := deg_to_rad(-60.0)
		draw_arc(c, 30, a1, a0, 24, Color(0, 0, 0, 0.45), 5.0)
		if rp >= 0.0:
			draw_arc(c, 30, a0 - (a0 - a1) * rp, a0, 24, Color(1, 0.8, 0.4, 0.9), 3.0)
		else:
			var col := Color(1, 1, 1, 0.85) if frac > 0.25 else Color(1, 0.45, 0.35, 0.95)
			draw_arc(c, 30, a0 - (a0 - a1) * frac, a0, 24, col, 3.0)
		# hit marker
		if hud._hitmark_t > 0.0:
			var hc := Color(1, 0.85, 0.2) if hud._hit_crit else Color(1, 1, 1)
			for s in [Vector2(1,1), Vector2(-1,1), Vector2(1,-1), Vector2(-1,-1)]:
				draw_line(s * 7.0, s * 14.0, hc, 2.5)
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
	var hud
	var idx := 0
	func _draw() -> void:
		var p = hud.player
		var r := 34.0
		var c := Vector2(r, r)
		var k = Data.hero(p.hero_id)
		var col: Color = k.color
		var ready: bool = p.ab_cd[idx] <= 0.05
		draw_circle(c, r, Color(0.05, 0.06, 0.09, 0.92))
		draw_circle(c, r - 5, col.darkened(0.55) if ready else Color(0.12, 0.12, 0.14))
		# glyph: simple procedural sigil per slot
		var g := col.lightened(0.2) if ready else Color(0.4, 0.4, 0.45)
		match idx:
			0: draw_polyline(PackedVector2Array([c + Vector2(-12, 8), c + Vector2(0, -12), c + Vector2(12, 8)]), g, 4.0)
			1: draw_arc(c, 11, 0, TAU, 20, g, 4.0)
			2: draw_rect(Rect2(c - Vector2(10, 10), Vector2(20, 20)), g, false, 4.0)
			3:
				for a in 6:
					var d := Vector2.from_angle(a * TAU / 6.0)
					draw_line(c + d * 5, c + d * 15, g, 3.5)
		if not ready:
			var frac: float = p.ab_cd[idx] / max(0.01, p.ab_max[idx] * (1.0 - p.cdr) * p.ab_cd_mult(idx))
			draw_arc(c, r - 2.5, -PI / 2, -PI / 2 + TAU * clampf(frac, 0, 1), 32, Color(0, 0, 0, 0.75), 5.0)
		draw_arc(c, r - 1, 0, TAU, 40, (Color(1, 0.6, 0.25) if idx == 3 else Color(1, 1, 1, 0.35)) if ready else Color(1, 1, 1, 0.12), 2.0)
		# level pips
		for i in 3:
			var on: bool = p.ab_level[idx] > i
			var pc := c + Vector2((i - 1) * 12.0, r + 10)
			draw_circle(pc, 4.0, GOLD if on else Color(0, 0, 0, 0.55))
			draw_arc(pc, 4.0, 0, TAU, 10, Color(1, 1, 1, 0.3), 1.0)
		# can-upgrade glow
		if p.ab_level[idx] < 3 and p.ap >= p.upgrade_cost(idx):
			draw_arc(c, r + 3, 0, TAU, 40, Color(1, 0.85, 0.3, 0.55 + 0.35 * sin(Time.get_ticks_msec() * 0.008)), 2.5)

class Minimap extends Control:
	var hud
	const W := 200.0
	const H := 300.0
	func _w2m(p: Vector3) -> Vector2:
		return Vector2((p.x + 35.0) / 70.0 * W, (p.z + 62.0) / 124.0 * H)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, Vector2(W, H)), Color(0.04, 0.05, 0.08, 0.8))
		for lx in Data.LANES:
			var a := _w2m(Vector3(lx, 0, -50)); var b := _w2m(Vector3(lx, 0, 50))
			draw_line(a, b, Color(0.5, 0.48, 0.42, 0.7), 9.0)
		draw_line(_w2m(Vector3(-15, 0, 50)), _w2m(Vector3(15, 0, 50)), Color(0.5, 0.48, 0.42, 0.5), 6.0)
		draw_line(_w2m(Vector3(-15, 0, -50)), _w2m(Vector3(15, 0, -50)), Color(0.5, 0.48, 0.42, 0.5), 6.0)
		var tree = hud.get_tree()
		for t in tree.get_nodes_in_group("tower"):
			if is_instance_valid(t) and t.alive:
				var sz := 9.0 if t.kind == "Keystone" else 6.0
				var pp := _w2m(t.global_position)
				draw_rect(Rect2(pp - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Data.team_color(t.team))
		for c in tree.get_nodes_in_group("creep"):
			if is_instance_valid(c) and c.alive:
				draw_circle(_w2m(c.global_position), 1.8, Data.team_color(c.team).lightened(0.2))
		for hh in tree.get_nodes_in_group("hero"):
			if is_instance_valid(hh) and hh.alive:
				var pp := _w2m(hh.global_position)
				draw_circle(pp, 5.5, Color(0, 0, 0, 0.8))
				draw_circle(pp, 4.5, Data.team_color(hh.team))
		var me = hud.player
		if me.alive:
			var pp := _w2m(me.global_position)
			var f := Vector2(-sin(me.yaw), -cos(me.yaw))
			draw_colored_polygon(PackedVector2Array([pp + f * 10, pp + f.orthogonal() * 5, pp - f.orthogonal() * 5]), Color(1, 1, 1))
		draw_rect(Rect2(Vector2.ZERO, Vector2(W, H)), Color(1, 1, 1, 0.15), false, 1.5)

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
	h.lanes = label(top, "", 20, Color(0.8, 0.8, 0.85)); h.lanes.position = Vector2(-300, 154); h.lanes.custom_minimum_size.x = 600
	h.lanes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pr := Portraits.new(); pr.hud = self; pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(pr); h.portraits = pr
	# objective readout on its own dark plate (eval 1: orange text on the bright sky was unreadable)
	var oplate := Panel.new(); oplate.position = Vector2(-330, 72); oplate.size = Vector2(660, 76)
	var ops := StyleBoxFlat.new(); ops.bg_color = Color(0.03, 0.04, 0.06, 0.72); ops.set_corner_radius_all(6)
	oplate.add_theme_stylebox_override("panel", ops); oplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(oplate); h.obj_plate = oplate
	h.obj_name = label(top, "", 22, Color(1, 0.82, 0.68)); h.obj_name.position = Vector2(-330, 78); h.obj_name.custom_minimum_size.x = 660
	h.obj_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.obj_bar = ProgressBar.new(); h.obj_bar.show_percentage = false; h.obj_bar.max_value = 1.0
	h.obj_bar.position = Vector2(-200, 124); h.obj_bar.size = Vector2(400, 10)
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
	h.toast = label(root, "", 22, Color(1, 0.95, 0.8))
	h.toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	h.toast.offset_left = -400; h.toast.offset_right = 400; h.toast.offset_top = 196; h.toast.offset_bottom = 226
	h.toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# bottom-left: stats column + shards + item slots
	var bl := Control.new(); bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT); bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bl)
	h.stats = label(bl, "", 20, Color(0.85, 0.88, 0.92)); h.stats.position = Vector2(24, -400)
	h.shards = label(bl, "", 30, TEAL); h.shards.position = Vector2(24, -170)
	h.items = HBoxContainer.new(); h.items.position = Vector2(24, -122); h.items.add_theme_constant_override("separation", 6)
	h.items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(h.items)
	h.hint = label(bl, "B shop · Alt+1-4 upgrade · Z/X/V item actives", 20, Color(1, 1, 1, 0.6)); h.hint.position = Vector2(24, -40)

	# health (left of centre, low)
	var hc := Control.new(); hc.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); hc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hc)
	var hb := HealthBar.new(); hb.hud = self; hb.position = Vector2(-660, -150); hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hc.add_child(hb); h.hpbar = hb
	h.hptext = label(hc, "", 46, Color(1, 1, 1)); h.hptext.position = Vector2(-650, -212)
	h.hero = label(hc, "", 20, Color(0.75, 0.85, 0.95)); h.hero.position = Vector2(-650, -112)
	h.apl = label(hc, "", 20, GOLD); h.apl.position = Vector2(-430, -112)

	# abilities bottom-centre
	h.abil = []
	for i in 4:
		var ai := AbilityIcon.new(); ai.hud = self; ai.idx = i
		ai.position = Vector2(-170 + i * 86, -140); ai.custom_minimum_size = Vector2(68, 80); ai.size = Vector2(68, 80)
		ai.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hc.add_child(ai)
		var k := label(hc, str(i + 1), 20, Color(1, 1, 1, 0.9)); k.position = Vector2(-170 + i * 86 + 27, -172)
		var cd := label(hc, "", 24, Color(1, 1, 1)); cd.position = Vector2(-170 + i * 86 + 18, -124); cd.custom_minimum_size.x = 32
		cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.abil.append({"icon": ai, "cd": cd})
	h.ap = label(hc, "", 18, GOLD); h.ap.position = Vector2(-40, -44); h.ap.custom_minimum_size.x = 80
	h.ap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# minimap bottom-right
	var br := Control.new(); br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT); br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(br)
	var mm := Minimap.new(); mm.hud = self; mm.position = Vector2(-224, -324); mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br.add_child(mm); h.minimap = mm

	var wm := label(root, "LANEBREAK v1.2", 14, Color(1, 1, 1, 0.35))
	wm.set_anchors_preset(Control.PRESET_TOP_RIGHT); wm.position = Vector2(-150, 6)

func hitmark(crit: bool) -> void:
	_hitmark_t = 0.12
	_hit_crit = crit
	Audio.play("crit" if crit else "hit", -12.0 if crit else -16.0, 1.3)

func toast(txt: String) -> void:
	h.toast.text = txt
	h.toast.modulate = Color(1, 1, 1, 1)
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(h.toast, "modulate:a", 0.0, 0.8)

func feed(txt: String, col := Color(1, 1, 1)) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(p, txt, 20, col)
	h.feed.add_child(p)
	while h.feed.get_child_count() > 5:
		h.feed.get_child(0).queue_free()
		h.feed.remove_child(h.feed.get_child(0))
	var tw := p.create_tween()
	tw.tween_interval(9.0)
	tw.tween_property(p, "modulate:a", 0.0, 1.0)
	tw.tween_callback(p.queue_free)

func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

func refresh_items() -> void:
	for c in h.items.get_children(): c.queue_free()
	var acts: Array = player.actives()
	for it in player.items_owned:
		var p := Panel.new(); p.custom_minimum_size = Vector2(46, 46)
		var sb := StyleBoxFlat.new(); sb.bg_color = Data.cat_color(it.cat).darkened(0.55)
		sb.border_color = Data.cat_color(it.cat); sb.set_border_width_all(2); sb.set_corner_radius_all(4)
		p.add_theme_stylebox_override("panel", sb)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.items.add_child(p)
		var t := label(p, "I".repeat(it.tier), 15, Color(1, 1, 1, 0.8)); t.position = Vector2(4, 1)
		var ai := acts.find(it)
		if ai >= 0:
			var kl := label(p, Data.ACTIVE_KEYS[ai], 16, GOLD); kl.position = Vector2(26, 22)
			var cl := label(p, "", 16, Color(1, 1, 1)); cl.position = Vector2(4, 20); cl.name = "cd_" + it.id

func update(delta: float) -> void:
	if not is_instance_valid(player): return
	if _hitmark_t > 0.0: _hitmark_t -= delta
	h.cross.queue_redraw(); h.hpbar.queue_redraw(); h.minimap.queue_redraw(); h.portraits.queue_redraw()
	h.ammo.text = "%d" % player.ammo if player.reload_progress() < 0.0 else "···"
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
		var a = h.abil[i]
		a.icon.queue_redraw()
		var cd: float = player.ab_cd[i]
		a.cd.text = str(int(ceil(cd))) if cd > 0.1 else ""
	h.ap.text = ("◇ %d AP" % player.ap) if player.ap > 0 else ""
	for it in player.actives():
		var n = h.items.find_child("cd_" + it.id, true, false)
		if n:
			var c: float = player.item_cd.get(it.id, 0.0)
			n.text = str(int(ceil(c))) if c > 0.1 else ""
	# objective for the player's lane
	var lane: int = main.player_lane()
	var obj = main.front_objective(Data.RED, lane)
	if obj and is_instance_valid(obj):
		var st := ""
		if obj.locked(): st = "  · INVULNERABLE (destroy a Colossus)"
		elif obj._protected_from_hero(): st = "  · SHIELDED (push in with grunts)"
		h.obj_name.text = "ENEMY %s — %s LANE%s" % [obj.kind.to_upper(), Data.LANE_NAMES[lane].to_upper(), st]
		h.obj_bar.value = obj.hp / obj.max_hp
	var lanes := []
	for l in Data.LANES.size():
		lanes.append("%s %s" % [Data.LANE_NAMES[l], main.lane_status(l)])
	h.lanes.text = " · ".join(lanes)

# ---------------- shop ----------------
func open_shop() -> void:
	close_shop()
	shop_layer = CanvasLayer.new(); shop_layer.layer = 28
	add_child(shop_layer)
	var r := Control.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.theme = theme_
	shop_layer.add_child(r)
	var bg := ColorRect.new(); bg.color = Color(0.02, 0.03, 0.06, 0.86); bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_child(bg)
	var v := VBoxContainer.new(); v.position = Vector2(110, 50); v.custom_minimum_size = Vector2(1700, 0)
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
			pv.add_child(b)
		uv.add_child(p)
	var close := Button.new(); close.text = "Close  (B / Esc)"; close.custom_minimum_size = Vector2(240, 44)
	close.pressed.connect(func(): main.close_panel())
	uv.add_child(close)

func _card(it: Dictionary) -> Control:
	var owned: bool = player.owns(it.id)
	var p := PanelContainer.new(); p.custom_minimum_size = Vector2(390, 0)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.08, 0.09, 0.13, 0.95)
	sb.border_color = Data.cat_color(it.cat) if not owned else GOLD
	sb.set_border_width_all(2); sb.set_corner_radius_all(5)
	sb.content_margin_left = 8; sb.content_margin_right = 8; sb.content_margin_top = 4; sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new(); p.add_child(hb)
	var tv := VBoxContainer.new(); tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(tv)
	label(tv, it.name + ("   [ACTIVE]" if it.has("active") else ""), 16, Color(1, 1, 1))
	label(tv, it.blurb, 15, Color(0.75, 0.78, 0.85))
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
	hb.add_child(b)
	return p

func close_shop() -> void:
	if shop_layer and is_instance_valid(shop_layer):
		shop_layer.queue_free()
	shop_layer = null
