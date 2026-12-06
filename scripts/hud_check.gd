extends RefCounted
class_name HudCheck
# LANEBREAK — static HUD acceptance check (round 3, SIDE A 1). Call after the HUD has been laid out
# (one frame into a match): `var fails := HudCheck.run(hud)`; an empty array = PASS.
# Sizes are in canvas units (base 1920x1080 = the spec's 1280x720 numbers x1.5).

static func _lum(c: Color) -> float:
	var f := func(v: float) -> float:
		return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)

static func contrast(a: Color, b: Color) -> float:
	var la := _lum(a); var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

# plate colour blended over the worst-case world behind it (white sky / pale stone)
static func plate_over(plate: Color, world := Color(1, 1, 1)) -> Color:
	return Color(plate.r * plate.a + world.r * (1.0 - plate.a), plate.g * plate.a + world.g * (1.0 - plate.a),
		plate.b * plate.a + world.b * (1.0 - plate.a))

static func run(hud) -> Array[String]:
	var fails: Array[String] = []
	var h: Dictionary = hud.h
	# a. stats plate contrast >= 4.5:1 over a white world
	var cr := contrast(GameHUD.STAT_TEXT, plate_over(GameHUD.STAT_PLATE))
	if cr < 4.5: fails.append("stats contrast %.2f < 4.5" % cr)
	var gr := contrast(GameHUD.GOLD, plate_over(GameHUD.STAT_PLATE))
	if gr < 4.5: fails.append("gold-on-plate contrast %.2f < 4.5" % gr)
	# b. 18 different item glyphs, 12 slots
	for it in Data.ITEMS:
		if not HudGlyphs.has_item(it.id): fails.append("no glyph for item " + it.id)
	if h.get("slots", []).size() < 12: fails.append("fewer than 12 item slots")
	# c. minimap >= 225 x 375 (150 x 250 at 1280), 2 lane lines, >= 6 diamonds
	var mm = h.minimap
	if mm.size.x < 225.0 - 0.5 or mm.size.y < 375.0 - 0.5: fails.append("minimap %s < 225x375" % str(mm.size))
	if mm.last.lanes < 2: fails.append("minimap lanes drawn %d < 2" % mm.last.lanes)
	if mm.last.diamonds < 6: fails.append("minimap diamonds %d < 6" % mm.last.diamonds)
	# d. 4 different pictograms per hero
	for hid in Data.HERO_ORDER:
		var names := {}
		for ab in Data.hero(hid).abilities:
			if not HudGlyphs.has_ability(ab.name): fails.append("no pictogram for " + ab.name)
			names[ab.name] = true
		if names.size() != 4: fails.append("%s has %d distinct pictograms" % [hid, names.size()])
	# no overlap between any two bottom HUD elements (visible ones)
	var boxes := {}
	for key in ["stats_plate", "shards_plate", "items", "hint_plate", "hp_plate", "ap_plate", "minimap"]:
		var c = h.get(key)
		if c and c is Control and c.is_visible_in_tree() and c.size.x > 0:
			boxes[key] = c.get_global_rect()
	var ab_rect := Rect2()
	for i in h.abil.size():
		var r: Rect2 = h.abil[i].icon.get_global_rect()
		ab_rect = r if i == 0 else ab_rect.merge(r)
	boxes["abilities"] = ab_rect
	var keys := boxes.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var r1: Rect2 = boxes[keys[i]]; var r2: Rect2 = boxes[keys[j]]
			if r1.intersects(r2):
				fails.append("HUD overlap: %s %s x %s %s" % [keys[i], str(r1), keys[j], str(r2)])
	# round 5 MAIN 3f: e. objective plate <= 630 x 69 (420 x 46 at 1280); f. toast on a dark plate >= 4.5:1;
	# g. "BLOCKED" at most once per target per second; h. watermark reads Data.VERSION
	var op: Control = h.obj_plate
	if op.size.x > 630.0 + 0.5 or op.size.y > 69.0 + 0.5: fails.append("objective plate %s > 630x69" % str(op.size))
	var tp = h.get("toast_plate")
	if not (tp is PanelContainer): fails.append("toast has no plate")
	var tc := contrast(GameHUD.TOAST_TEXT, plate_over(GameHUD.STAT_PLATE))
	if tc < 4.5: fails.append("toast contrast %.2f < 4.5" % tc)
	var jz := Vector3(-9999.0, 0.0, -9999.0)
	var b1: bool = Juice.blocked_ok(jz); var b2: bool = Juice.blocked_ok(jz)
	if not b1 or b2: fails.append("BLOCKED dedupe (%s, %s) != (true, false)" % [b1, b2])
	if not ("v" + Data.VERSION) in str(h.watermark.text): fails.append("watermark '%s' lacks v%s" % [h.watermark.text, Data.VERSION])
	# round 8 (SIDE A 1): i. minimap draws every lane and a mark for every objective kind on the map;
	# j. one top-bar disc per hero, discs + K/D line clear of the objective plate; k. Tab board fits the canvas with all
	# heroes, text >= 20 px; l. new text sizes >= 20 px canvas
	if mm.last.lanes < Data.LANE_NAMES.size(): fails.append("minimap lanes drawn %d < %d" % [mm.last.lanes, Data.LANE_NAMES.size()])
	# round 10 SIDE A 2: m. minimap lane polylines = 3 from Data.lane_polyline, colours distinct, outer lanes bow
	# (spread at the centre >= 2.0 x the spread at the gates, measured in minimap px)
	var bow := minimap_bow(mm)
	if bow.polylines != 3: fails.append("minimap lane polylines %d != 3" % bow.polylines)
	if not bow.distinct: fails.append("minimap lane colours not distinct")
	if bow.ratio < 2.0: fails.append("minimap outer lanes spread %.1f px at the centre vs %.1f px at the gates (ratio %.2f < 2.0)" % [bow.mid_px, bow.gate_px, bow.ratio])
	var kinds := {}
	for t in hud.get_tree().get_nodes_in_group("tower"):
		if is_instance_valid(t): kinds[t.kind] = true
	for kd in kinds:
		if not HudGlyphs.has_objective(kd): fails.append("no minimap mark for " + kd)
		elif int(mm.last.get("kinds", {}).get(kd, 0)) < 1: fails.append("minimap drew no " + kd)
	var heroes: Array = hud.main.all_heroes()
	var pr = h.get("portraits")
	if pr and pr.last.discs != heroes.size(): fails.append("top bar discs %d != heroes %d" % [pr.last.discs, heroes.size()])
	for hh in heroes:
		if is_instance_valid(hh) and not HudGlyphs.has_hero(hh.hero_id): fails.append("no hero glyph for " + str(hh.hero_id))
	var per_side := 0
	for side in [Data.BLUE, Data.RED]:
		per_side = maxi(per_side, heroes.filter(func(x): return is_instance_valid(x) and x.team == side).size())
	var pa: Rect2 = GameHUD.Portraits.area(per_side)
	var opr := Rect2(op.position, op.size)
	if pa.intersects(opr): fails.append("top bar %s overlaps objective plate %s" % [str(pa), str(opr)])
	var bd = h.get("board")
	if bd == null: fails.append("no Tab board")
	else:
		var bh: float = bd.board_height(heroes.size())
		if GameHUD.Board.BW > 1920.0 - 40.0 or bh > 1080.0 - 40.0: fails.append("board %.0f x %.0f does not fit 1920x1080" % [GameHUD.Board.BW, bh])
		if GameHUD.Board.TEXT_PX < 20: fails.append("board text %d px < 20" % GameHUD.Board.TEXT_PX)
	if GameHUD.Portraits.TEXT_PX < 20: fails.append("top bar text %d px < 20" % GameHUD.Portraits.TEXT_PX)
	var tk = h.get("obj_tick")
	if tk == null or not Rect2(h.obj_bar.position - Vector2(0, 4), h.obj_bar.size + Vector2(0, 8)).encloses(Rect2(tk.position, tk.size)):
		fails.append("Keystone 60/40 tick missing or off the objective bar")
	# no process_mode set by the HUD itself (MAIN owns that, rule of spec 3)
	return fails

# round 10 SIDE A 2: the minimap's three lane polylines (as last drawn): count, distinct colours, and the bow of the
# outer lanes = their px distance at z = 0 over their px distance at the gate row (|z| = GATE_Z, both ends averaged)
static func minimap_bow(mm) -> Dictionary:
	var out := {"polylines": 0, "distinct": false, "mid_px": 0.0, "gate_px": 0.0, "ratio": 0.0}
	var pts: Array = mm.last.get("lane_pts", [])
	var cols: Array = mm.last.get("lane_cols", [])
	out.polylines = pts.size()
	var distinct := cols.size() == 3
	for i in cols.size():
		for j in range(i + 1, cols.size()):
			var a: Color = cols[i]; var b: Color = cols[j]
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.3: distinct = false
	out.distinct = distinct
	if pts.size() == 3:
		var mid: float = (mm._w2m(Data.lane_pos(2, 0.0)) - mm._w2m(Data.lane_pos(0, 0.0))).length()
		var g1: float = (mm._w2m(Data.lane_pos(2, Data.GATE_Z)) - mm._w2m(Data.lane_pos(0, Data.GATE_Z))).length()
		var g2: float = (mm._w2m(Data.lane_pos(2, -Data.GATE_Z)) - mm._w2m(Data.lane_pos(0, -Data.GATE_Z))).length()
		out.mid_px = mid
		out.gate_px = (g1 + g2) * 0.5
		out.ratio = mid / maxf(0.001, out.gate_px)
	return out

# Shop must fit the base canvas (round 3: wider cards once pushed the ABILITIES column off screen).
# Call while the shop is open; returns "" when every visible control lies inside 1920x1080.
static func shop_fits(hud) -> String:
	if hud.shop_layer == null or not is_instance_valid(hud.shop_layer): return "shop not open"
	var w := float(ProjectSettings.get_setting("display/window/size/viewport_width", 1920))
	var hh := float(ProjectSettings.get_setting("display/window/size/viewport_height", 1080))
	var st: Array = [hud.shop_layer]
	while not st.is_empty():
		var n: Node = st.pop_back()
		st.append_array(n.get_children())
		if n is Control and n.is_visible_in_tree() and not (n is ColorRect) and n.get_parent() is Control:
			var r: Rect2 = n.get_global_rect()
			if r.end.x > w + 0.5 or r.end.y > hh + 0.5:
				return "%s '%s' ends at (%.0f, %.0f), canvas %.0fx%.0f" % [n.get_class(), str(n.get("text")).left(24), r.end.x, r.end.y, w, hh]
	return ""
