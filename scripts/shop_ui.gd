extends Control
class_name ShopUI
# LANEBREAK — the shop as a board of tiles (round 6, spec SIDE A 1 = MUST 2). Built by hud.open_shop().
# Real game (shop at 4:30 of the reference guide, iter_06/visual/shop_brief.jpg): category tabs, each a grid of icon
# tiles in four price rows with the price on the row header, owned tiles stamped, a bar per category for the bonus
# you get just for spending there, a card for the hovered tile. Read in two seconds by colour and picture.
# Ours, own look: dark slate panels and the HUD's angular frames (no paper board, no reference fonts/icons/layout).
# Sizes in canvas units (base 1920x1080 = the spec's 1280x720 numbers x 1.5; stretch "canvas_items/expand", so
# 1280x720 and 1920x1080 show the same layout): tile 168x198 (= 112x132), glyph 84 (= 56), text >= 20 (= 13.3).
# Input: left click buys, right click sells (50 %), hover or arrows select, Enter buys the selected tile,
# 1-4 or a click switch tabs, B / Esc close (ui_input.gd). Processes ALWAYS: the tree is paused while it is open.

const TILE := Vector2(168, 198)
const GAP := 14.0
const ROW_H := 208.0
const GRID_X := 240.0
const GRID_Y := 212.0
const HEAD_X := 60.0
const PANEL_X := 1404.0
const PANEL_W := 450.0
const SLATE := Color(0.075, 0.085, 0.12, 0.97)
const SLATE_HI := Color(0.12, 0.135, 0.18, 0.98)
const INK := Color(0.06, 0.07, 0.1)
const TEXT := Color(0.93, 0.95, 0.98)
const DIM_TEXT := Color(0.72, 0.75, 0.82)
const RED := Color(1.0, 0.42, 0.38)
const TABS := ["Weapon", "Vigor", "Arcana", "Abilities"]

var hud            # GameHUD
var player
var tiles: Array = []          # ShopTile, current tab, in reading order
var tab_buttons: Array = []
var detail: Dictionary = {}    # name, tier, cost, stats, status, buy (Button)
var invest_bar: Control

# ---------------------------------------------------------------------------------------------------------------
class ShopTile extends Button:
	var shop                     # ShopUI
	var it := {}
	var owned := false
	var afford := true
	var full := false
	var hovered := false
	var selected := false
	var price_lbl: Label

	func _init() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_NONE
		button_mask = MOUSE_BUTTON_MASK_LEFT
		custom_minimum_size = TILE
		size = TILE
		mouse_entered.connect(func(): hovered = true; shop.select_tile(self); _refresh())
		mouse_exited.connect(func(): hovered = false; _refresh())
		pressed.connect(func(): shop.buy(it))

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			accept_event()
			shop.sell(it)

	func _refresh() -> void:
		if price_lbl:
			price_lbl.visible = hovered and not owned
			price_lbl.add_theme_color_override("font_color", GOLD_C if afford else RED)
		queue_redraw()

	const GOLD_C := Color(1.0, 0.82, 0.4)

	func _draw() -> void:
		var cc := Data.cat_color(it.cat)
		var bright := owned or (afford and not full)
		var k := 1.0 if bright else 0.4
		var bg := SLATE_HI if (hovered or selected) else SLATE
		# angular plate: the HUD's cut corner (top-left), own shape
		var cut := 14.0
		var poly := PackedVector2Array([Vector2(cut, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y), Vector2(0, cut)])
		draw_colored_polygon(poly, Color(bg.r * k + 0.02, bg.g * k + 0.02, bg.b * k + 0.02, bg.a))
		var fr: Color = (GOLD_C if owned else cc) * Color(k, k, k, 1.0)
		var fw := 4.0 if owned else (3.0 if selected else 2.0)
		if selected and not owned: fr = fr.lightened(0.35)
		var outline := poly.duplicate(); outline.append(poly[0])
		draw_polyline(outline, fr, fw, true)
		# glyph box 84 x 84, centred, 14 from the top
		var gb := Rect2(Vector2((size.x - 84.0) * 0.5, 14.0), Vector2(84, 84))
		draw_rect(gb, cc.darkened(0.55) * Color(k, k, k, 1.0))
		draw_rect(gb.grow(-1.0), cc * Color(k, k, k, 1.0), false, 2.0)
		HudGlyphs.item(self, it.id, gb.get_center(), 64.0, Color(1, 1, 1, 0.95 * (1.0 if bright else 0.55)))
		if it.has("active"):
			# small key-cap marker for actives (bottom-right of the glyph box)
			draw_rect(Rect2(gb.end - Vector2(22, 22), Vector2(22, 22)), INK)
			draw_rect(Rect2(gb.end - Vector2(22, 22), Vector2(22, 22)), GOLD_C * Color(k, k, k, 1.0), false, 2.0)
		if owned:
			# corner stamp: gold triangle with a tick (top-right)
			draw_colored_polygon(PackedVector2Array([Vector2(size.x - 48, 0), Vector2(size.x, 0), Vector2(size.x, 48)]), GOLD_C)
			draw_polyline(PackedVector2Array([Vector2(size.x - 30, 12), Vector2(size.x - 22, 21), Vector2(size.x - 8, 6)]), INK, 4.0, true)

# ---------------------------------------------------------------------------------------------------------------
class InvestBar extends Control:
	# 5 steps for the current category: filled = reached. Drawn at 5 x (64 x 14) + gaps.
	var steps := 0
	var col := Color.WHITE
	func _draw() -> void:
		for i in 5:
			var r := Rect2(Vector2(i * 72.0, 0), Vector2(64, 14))
			draw_rect(r, col if i < steps else Color(0.16, 0.18, 0.23))
			draw_rect(r, col.darkened(0.2), false, 1.5)

class TabMini extends Control:
	# the small 5-step bar inside each category tab
	var steps := 0
	var col := Color.WHITE
	func _draw() -> void:
		for i in 5:
			var r := Rect2(Vector2(i * 22.0, 0), Vector2(18, 8))
			draw_rect(r, col if i < steps else Color(0.2, 0.22, 0.27))

# ---------------------------------------------------------------------------------------------------------------
func setup(h, p) -> void:
	hud = h; player = p
	process_mode = Node.PROCESS_MODE_ALWAYS
	# anchors alone left this Control 0 x 0 under the CanvasLayer (the dim backdrop then had no size): set offsets too
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = h.theme_
	var bg := ColorRect.new(); bg.color = Color(0.02, 0.03, 0.06, 0.94)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_header()
	_build_tabs()
	if TABS[hud.shop_tab] == "Abilities":
		_build_abilities()
	else:
		_build_grid(TABS[hud.shop_tab])
	_build_slots()
	_build_detail()
	if tiles.size() > 0:
		var pick: ShopTile = null
		for t in tiles:
			if t.it.id == hud.shop_sel: pick = t
		if pick == null:
			for t in tiles:
				if not t.owned and t.afford and not t.full: pick = t; break
		if pick == null: pick = tiles[0]
		select_tile(pick)

func _lbl(parent: Node, txt: String, px: int, col: Color, pos := Vector2.ZERO, w := 0.0) -> Label:
	var l: Label = hud.label(parent, txt, px, col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if pos != Vector2.ZERO or w > 0.0:
		l.position = pos
	if w > 0.0:
		# autowrap does not wrap a Label outside a container here (its minimum width stays the whole text), so break
		# the text into lines by hand at the last space that fits
		l.text = wrap_text(txt, l.get_theme_font("font"), px, w - 8.0)   # 8 = the outline on both sides
		l.custom_minimum_size.x = w; l.size.x = w
	return l

static func wrap_text(txt: String, font: Font, px: int, w: float) -> String:
	if font == null: return txt
	var lines: Array[String] = []
	for para in txt.split("\n"):
		if font.get_string_size(para, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= w:
			lines.append(para)
		else:
			lines.append_array(_wrap_para(para, font, px, w))
	return "\n".join(lines)

static func _wrap_para(txt: String, font: Font, px: int, w: float) -> Array[String]:
	var lines: Array[String] = []
	var cur := ""
	for word in txt.split(" ", false):
		var t2 := word if cur == "" else cur + " " + word
		if cur != "" and font.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
			lines.append(cur); cur = word
		else:
			cur = t2
	if cur != "": lines.append(cur)
	return lines

static func fmt(n: int) -> String:
	var s := str(absi(n)); var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out; s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out

func _build_header() -> void:
	_lbl(self, "SHOP", 40, Color(0.9, 0.95, 1.0), Vector2(HEAD_X, 26))
	_lbl(self, "◆ %s shards     ◇ %d AP     items %d / %d     actives %d / 3" % [fmt(player.shards), player.ap,
		player.items_owned.size(), Data.MAX_ITEMS, player.actives().size()], 24, GameHUD.TEAL, Vector2(220, 40))

func _spent() -> Dictionary:
	return Data.spent_by_cat(player.items_owned)

func _build_tabs() -> void:
	var spent := _spent()
	tab_buttons.clear()
	for i in TABS.size():
		var cat: String = TABS[i]
		var col: Color = GameHUD.GOLD if cat == "Abilities" else Data.cat_color(cat)
		var b := Button.new()
		b.text = "%d  %s" % [i + 1, cat.to_upper()]
		b.position = Vector2(HEAD_X + i * 262.0, 92); b.size = Vector2(250, 60); b.custom_minimum_size = b.size
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 24)
		var on: bool = i == hud.shop_tab
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = col.darkened(0.55) if on else (SLATE_HI if st == "hover" else SLATE)
			sb.border_color = col if on else col.darkened(0.35)
			sb.set_border_width_all(2); sb.border_width_bottom = 5 if on else 2
			sb.corner_detail = 1; sb.content_margin_left = 16; sb.content_margin_bottom = 14
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_color_override("font_color", TEXT if on else col.lightened(0.15))
		b.add_theme_color_override("font_hover_color", TEXT)
		b.pressed.connect(func(): set_tab(i))
		hud._click(b)
		add_child(b)
		tab_buttons.append(b)
		if cat != "Abilities":
			var mini := TabMini.new(); mini.steps = Data.invest_step(int(spent[cat])); mini.col = col
			mini.position = Vector2(140, 40); mini.size = Vector2(108, 8); mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(mini)
	# the current category's spending bar, with the next threshold in numbers
	var cat: String = TABS[hud.shop_tab]
	if cat != "Abilities":
		var sp := int(spent[cat]); var st := Data.invest_step(sp)
		var cur := Data.invest_bonus(cat, sp)
		var col := Data.cat_color(cat)
		_lbl(self, "%s BONUS" % cat.to_upper(), 22, col, Vector2(HEAD_X, 166))
		invest_bar = InvestBar.new(); invest_bar.steps = st; invest_bar.col = col
		invest_bar.position = Vector2(HEAD_X + 190, 174); invest_bar.size = Vector2(356, 14)
		invest_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(invest_bar)
		var nxt := ""
		if st < Data.INVEST_STEPS.size():
			nxt = "next +%d %% at %s spent" % [roundi(Data.INVEST_BONUS[cat][st] * 100.0), fmt(Data.INVEST_STEPS[st])]
		else:
			nxt = "max"
		_lbl(self, "+%d %% %s  ·  spent %s  ·  %s" % [roundi(cur * 100.0), Data.INVEST_WHAT[cat], fmt(sp), nxt], 22, DIM_TEXT, Vector2(HEAD_X + 566, 166))

func _build_grid(cat: String) -> void:
	tiles.clear()
	var full: bool = player.items_owned.size() >= Data.MAX_ITEMS
	for tier in [1, 2, 3, 4]:
		var y: float = GRID_Y + (tier - 1) * ROW_H
		# row header: "TIER n" + the price once per row
		var hp := Panel.new(); hp.position = Vector2(HEAD_X, y); hp.size = Vector2(164, TILE.y); hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hsb := StyleBoxFlat.new(); hsb.bg_color = Color(0.05, 0.06, 0.09, 0.9); hsb.border_color = Data.cat_color(cat).darkened(0.4)
		hsb.border_width_left = 4
		hp.add_theme_stylebox_override("panel", hsb)
		add_child(hp)
		_lbl(hp, "TIER %d" % tier, 26, TEXT, Vector2(18, 58))
		_lbl(hp, "◆ %s" % fmt(Data.TIER_COST[tier]), 24, GameHUD.GOLD, Vector2(18, 98))
		var k := 0
		for it in Data.ITEMS:
			if it.cat != cat or it.tier != tier: continue
			var t := ShopTile.new()
			t.shop = self; t.it = it
			t.owned = player.owns(it.id)
			t.afford = player.shards >= it.cost
			t.full = full or (it.has("active") and player.actives().size() >= Data.ACTIVE_KEYS.size())
			t.position = Vector2(GRID_X + k * (TILE.x + GAP), y)
			hud._click(t)
			add_child(t)
			t.size = TILE
			var nm := _lbl(t, it.name, 20, TEXT if (t.owned or (t.afford and not t.full)) else DIM_TEXT.darkened(0.35), Vector2(6, 100), TILE.x - 12)
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nm.max_lines_visible = 2
			t.price_lbl = _lbl(t, "◆ %s" % fmt(it.cost), 20, GameHUD.GOLD, Vector2(6, 164), TILE.x - 12)
			t.price_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			t.price_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			t.price_lbl.visible = false
			if t.owned:
				var o := _lbl(t, "OWNED", 20, GameHUD.GOLD, Vector2(6, 164), TILE.x - 12)
				o.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				o.autowrap_mode = TextServer.AUTOWRAP_OFF
			tiles.append(t)
			k += 1
	if full:
		_lbl(self, "%d / %d slots — sell an item (right click) to buy another" % [player.items_owned.size(), Data.MAX_ITEMS], 22, RED, Vector2(GRID_X, GRID_Y + 4 * ROW_H - 4))

func _build_abilities() -> void:
	tiles.clear()
	var kit := Data.hero(player.hero_id)
	_lbl(self, "Spend AP (1 / 2 / 5). AP come from total shards. A locked ability cannot be upgraded.", 22, DIM_TEXT, Vector2(HEAD_X, GRID_Y))
	for i in 4:
		var ab = kit.abilities[i]
		var p := PanelContainer.new(); p.position = Vector2(HEAD_X + (i % 2) * 640.0, GRID_Y + 44 + (i / 2) * 300.0)
		p.custom_minimum_size = Vector2(620, 280); p.size = p.custom_minimum_size
		var sb := StyleBoxFlat.new(); sb.bg_color = SLATE; sb.border_color = GameHUD.GOLD.darkened(0.3); sb.set_border_width_all(2)
		sb.content_margin_left = 14; sb.content_margin_right = 14; sb.content_margin_top = 10; sb.content_margin_bottom = 10
		p.add_theme_stylebox_override("panel", sb)
		add_child(p)
		var pv := VBoxContainer.new(); p.add_child(pv)
		var lv: int = player.ab_level[i]
		var locked: bool = player.has_method("ability_unlocked") and not player.ability_unlocked(i)
		hud.label(pv, "%s  %s   %s%s" % [ab.key, ab.name, "●".repeat(lv) + "○".repeat(3 - lv), "   (locked)" if locked else ""], 24, DIM_TEXT if locked else TEXT)
		hud.label(pv, ab.desc, 20, DIM_TEXT).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if lv < 3:
			hud.label(pv, "Next: " + ab.up[lv], 20, GameHUD.GOLD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var b := Button.new(); b.text = "Upgrade (%d AP)" % player.upgrade_cost(i)
			b.disabled = locked or player.ap < player.upgrade_cost(i)
			b.add_theme_font_size_override("font_size", 22)
			b.pressed.connect(func():
				if player.upgrade_ability(i): hud.open_shop())
			hud._click(b)
			pv.add_child(b)

func _build_slots() -> void:
	# your items: 12 slots (4 x 3), small glyphs, between the grid and the detail card
	var x0 := 830.0
	var y0 := GRID_Y
	_lbl(self, "YOUR ITEMS  %d / %d" % [player.items_owned.size(), Data.MAX_ITEMS], 22, DIM_TEXT, Vector2(x0, y0))
	for i in Data.MAX_ITEMS:
		var r := Rect2(Vector2(x0 + (i % 4) * 128.0, y0 + 44 + (i / 4) * 128.0), Vector2(116, 116))
		var g := Control.new(); g.position = r.position; g.size = r.size; g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var it: Dictionary = player.items_owned[i] if i < player.items_owned.size() else {}
		g.draw.connect(func():
			g.draw_rect(Rect2(Vector2.ZERO, g.size), Color(0.05, 0.06, 0.09, 0.9))
			if it.is_empty():
				g.draw_rect(Rect2(Vector2(1, 1), g.size - Vector2(2, 2)), Color(0.22, 0.24, 0.3), false, 1.5)
			else:
				var cc := Data.cat_color(it.cat)
				g.draw_rect(Rect2(Vector2(1, 1), g.size - Vector2(2, 2)), cc, false, 2.0)
				HudGlyphs.item(g, it.id, g.size * 0.5, 70.0, Color(1, 1, 1, 0.92)))
		add_child(g)
	_lbl(self, "Left click: buy   ·   Right click: sell (50 %)\nArrows + Enter: buy selected   ·   1 - 4: tabs", 20, DIM_TEXT, Vector2(x0, y0 + 44 + 3 * 128 + 12), 500)
	var close := Button.new(); close.text = "Close  (B / Esc)"; close.position = Vector2(x0, 1080 - 60 - 56); close.size = Vector2(260, 56)
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(func(): hud.main.close_panel())
	hud._click(close)
	add_child(close)

func _build_detail() -> void:
	var p := PanelContainer.new(); p.position = Vector2(PANEL_X, GRID_Y); p.custom_minimum_size = Vector2(PANEL_W, 4 * ROW_H - GAP)
	p.size = p.custom_minimum_size
	var sb := StyleBoxFlat.new(); sb.bg_color = SLATE; sb.border_color = Color(0.3, 0.34, 0.42); sb.set_border_width_all(2)
	sb.border_width_top = 5
	sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 16; sb.content_margin_bottom = 16
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	detail.panel = p; detail.sb = sb
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); p.add_child(v)
	detail.glyph = Control.new(); detail.glyph.custom_minimum_size = Vector2(120, 120); detail.glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(detail.glyph)
	detail.glyph.draw.connect(func():
		var it: Dictionary = detail.get("it", {})
		if it.is_empty(): return
		var g: Control = detail.glyph
		var cc := Data.cat_color(it.cat)
		g.draw_rect(Rect2(Vector2.ZERO, Vector2(120, 120)), cc.darkened(0.55))
		g.draw_rect(Rect2(Vector2(1, 1), Vector2(118, 118)), cc, false, 2.0)
		HudGlyphs.item(g, it.id, Vector2(60, 60), 92.0, Color(1, 1, 1, 0.95)))
	detail.name = hud.label(v, "", 30, TEXT); detail.name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.name.custom_minimum_size.x = PANEL_W - 40
	detail.tier = hud.label(v, "", 22, DIM_TEXT)
	detail.cost = hud.label(v, "", 26, GameHUD.GOLD)
	detail.stats = hud.label(v, "", 22, TEXT); detail.stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.stats.custom_minimum_size.x = PANEL_W - 40
	detail.status = hud.label(v, "", 22, DIM_TEXT); detail.status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.status.custom_minimum_size.x = PANEL_W - 40
	var b := Button.new(); b.custom_minimum_size = Vector2(PANEL_W - 40, 60)
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(func():
		var it: Dictionary = detail.get("it", {})
		if it.is_empty(): return
		if player.owns(it.id): sell(it)
		else: buy(it))
	hud._click(b)
	v.add_child(b)
	detail.buy = b
	if TABS[hud.shop_tab] == "Abilities":
		p.visible = false

const STAT_TEXT := {
	"gun_damage_pct": ["%+d %% weapon damage", 100.0], "fire_rate_pct": ["%+d %% fire rate", 100.0],
	"reload_pct": ["%+d %% reload time", 100.0], "mag_pct": ["%+d %% ammo", 100.0],
	"crit_add": ["%+d %% headshot damage", 100.0], "max_health_add": ["%+d health", 1.0],
	"regen_add": ["%+d health regen / s", 1.0], "move_speed_add": ["%+.1f m/s move speed", 1.0],
	"stamina_add": ["%+d stamina", 1.0], "damage_reduction": ["%+d %% damage taken", -100.0],
	"arcane_pct": ["%+d %% ability power", 100.0], "cdr": ["%+d %% cooldowns", -100.0],
	"lifesteal": ["%+d %% weapon lifesteal", 100.0], "arcane_lifesteal": ["%+d %% ability lifesteal", 100.0],
}

static func stat_lines(it: Dictionary) -> Array:
	var out := []
	for key in it.get("effect", {}):
		var spec = STAT_TEXT.get(key)
		if spec == null: continue
		var v: float = float(it.effect[key]) * spec[1]
		out.append(spec[0] % (v if spec[0].contains(".1f") else roundi(v)))
	if it.has("active"):
		var b: String = it.blurb
		var at := b.find("ACTIVE:")
		out.append(("ACTIVE (Z / X / V): " + b.substr(at + 7).strip_edges()) if at >= 0 else "ACTIVE item (Z / X / V)")
	return out

func select_tile(t: ShopTile) -> void:
	for o in tiles: if o != t and o.selected: o.selected = false; o.queue_redraw()
	t.selected = true; t.queue_redraw()
	hud.shop_sel = t.it.id
	_show(t.it)

func selected_tile() -> ShopTile:
	for t in tiles: if t.selected: return t
	return null

func _show(it: Dictionary) -> void:
	if detail.is_empty(): return
	detail.it = it
	var cc := Data.cat_color(it.cat)
	detail.sb.border_color = cc
	detail.glyph.queue_redraw()
	detail.name.text = it.name
	detail.tier.text = "TIER %d  ·  %s" % [it.tier, it.cat.to_upper()]
	detail.tier.add_theme_color_override("font_color", cc)
	detail.cost.text = "◆ %s" % fmt(it.cost)
	detail.stats.text = "\n".join(stat_lines(it))
	var b: Button = detail.buy
	var owned: bool = player.owns(it.id)
	var full: bool = player.items_owned.size() >= Data.MAX_ITEMS
	var act_full: bool = it.has("active") and player.actives().size() >= Data.ACTIVE_KEYS.size()
	if owned:
		b.text = "Sell %s" % fmt(int(it.cost * 0.5)); b.disabled = false
		detail.status.text = "Owned. Right click the tile or press here to sell for 50 %."
	else:
		b.text = "◆ %s" % fmt(it.cost)
		b.disabled = player.shards < it.cost or full or act_full
		if full: detail.status.text = "%d / %d slots: sell an item first." % [player.items_owned.size(), Data.MAX_ITEMS]
		elif act_full: detail.status.text = "3 / 3 actives: sell an active first."
		elif player.shards < it.cost: detail.status.text = "Need %s more shards." % fmt(it.cost - player.shards)
		else: detail.status.text = "Left click the tile, Enter, or press here to buy."
	detail.status.add_theme_color_override("font_color", RED if (b.disabled and not owned) else DIM_TEXT)

func buy(it: Dictionary) -> void:
	if player.owns(it.id): return
	if player.buy_item(it):
		hud.shop_sel = it.id
		hud.refresh_items(); hud.open_shop()
	else:
		Audio.play_ui("click", -16.0)

func sell(it: Dictionary) -> void:
	if not player.owns(it.id): return
	player.sell_item(it)
	hud.shop_sel = it.id
	hud.refresh_items(); hud.open_shop()

func set_tab(i: int) -> void:
	if i < 0 or i >= TABS.size() or i == hud.shop_tab: return
	hud.shop_tab = i
	hud.shop_sel = ""
	hud.open_shop()

func _input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo: return
	var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	var handled := true
	match k:
		KEY_1, KEY_2, KEY_3, KEY_4: set_tab(k - KEY_1)
		KEY_ENTER, KEY_KP_ENTER:
			var t := selected_tile()
			if t: buy(t.it)
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN: _move(k)
		_: handled = false
	if handled and is_inside_tree(): get_viewport().set_input_as_handled()

func _move(k: int) -> void:
	var t := selected_tile()
	if t == null:
		if tiles.size() > 0: select_tile(tiles[0])
		return
	var best: ShopTile = null; var bd := 1e9
	var dir := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}[k] as Vector2
	for o in tiles:
		if o == t: continue
		var d: Vector2 = o.position - t.position
		if d.dot(dir) <= 1.0: continue
		var score := d.length() + absf(d.dot(Vector2(dir.y, dir.x))) * 2.0
		if score < bd: bd = score; best = o
	if best: select_tile(best)

## layout check for --hudcheck / selftest: "" = every tile, row header and the detail panel inside the base canvas
## and no two of them overlapping (spec SIDE A 1 acceptance; 1280x720 is the same layout scaled, stretch "expand")
func layout_fails() -> Array:
	var fails := []
	var rects := []
	for c in get_children():
		if c is ShopTile or c is Panel or c is PanelContainer:
			if c.is_visible_in_tree(): rects.append([c, Rect2(c.position, c.size)])
	var canvas := Rect2(Vector2.ZERO, Vector2(1920, 1080))
	for i in rects.size():
		var r: Rect2 = rects[i][1]
		if not canvas.encloses(r): fails.append("%s %s leaves 1920x1080" % [rects[i][0].get_class(), str(r)])
		for j in range(i + 1, rects.size()):
			if r.intersects(rects[j][1]): fails.append("overlap %s x %s" % [str(r), str(rects[j][1])])
	# round 6 render check: the backdrop must cover the screen and every tile text must stay inside its tile
	if size.x < 1900.0 or size.y < 1000.0: fails.append("board %s does not cover the screen" % str(size))
	for t in tiles:
		for c in t.get_children():
			if c is Label and c.visible and c.get_combined_minimum_size().x > TILE.x - 4.0:
				fails.append("text '%s' wider than its tile" % c.text.replace("\n", " "))
	return fails
