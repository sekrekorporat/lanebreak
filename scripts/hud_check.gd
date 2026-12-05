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
	# no process_mode set by the HUD itself (MAIN owns that, rule of spec 3)
	return fails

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
