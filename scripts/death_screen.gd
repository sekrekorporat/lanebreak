extends CanvasLayer
class_name DeathScreen
# LANEBREAK round 6 MAIN 3: you notice dying. While the player is down the world greys out (environment saturation
# 0.15: 0.4 s fade in, 0.3 s fade out at respawn, through World.set_world_saturation), and a centred plate counts
# "DOWN — back in 12", offers the shop ("B — spend shards while you wait") and names what hit you last.
# Own shape and wording; neutral greys + one red rule so the grey world stays grey (lookcheck sat <= 0.06).

const SAT_DEAD := 0.15
const FADE_IN := 0.4
const FADE_OUT := 0.3
const C_PLATE := Color(0.06, 0.065, 0.075, 0.84)
const C_RULE := Color(0.78, 0.24, 0.2, 0.95)
const C_TEXT := Color(0.93, 0.92, 0.9)
const C_DIM := Color(0.72, 0.72, 0.72)

var main: Node
var env: Environment
var base_sat := 1.0
var base_adj := false
var k := 0.0                 # 0 = alive look, 1 = dead look
var root: Control
var plate: PanelContainer
var count: Label
var shop_line: Label
var hit_line: Label

func setup(m: Node, e: Environment) -> void:
	main = m
	env = e
	name = "DeathScreen"
	layer = 12                # over the HUD (10), under the shop (28) and the pause / result panels
	process_mode = Node.PROCESS_MODE_ALWAYS
	if env:
		base_adj = env.adjustment_enabled
		base_sat = env.adjustment_saturation if env.adjustment_enabled else 1.0
	_build()

func _label(parent: Node, txt: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hud = main.get("hud") if main else null
	if hud and hud.get("theme_"): root.theme = hud.theme_
	add_child(root)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	plate = PanelContainer.new()
	plate.name = "DeathPlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PLATE
	sb.border_color = C_RULE
	sb.border_width_top = 4
	sb.corner_radius_top_left = 3; sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_left = 10; sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 34; sb.content_margin_right = 34
	sb.content_margin_top = 14; sb.content_margin_bottom = 16
	plate.add_theme_stylebox_override("panel", sb)
	center.add_child(plate)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	plate.add_child(col)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	_label(row, "DOWN", 40, C_TEXT)
	_label(row, "—  back in", 26, C_DIM)
	count = _label(row, "12", 46, C_TEXT)          # digits >= 28 px at 1280 x 720 (spec MAIN 3)
	count.name = "DeathCount"
	count.custom_minimum_size = Vector2(56, 0)
	shop_line = _label(col, "B — spend shards while you wait", 21, C_DIM)
	shop_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit_line = _label(col, "Last hit: Hollow grunt", 21, C_DIM)
	hit_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit_line.name = "DeathLastHit"
	plate.visible = false

func is_dead() -> bool:
	if main == null: return false
	var p = main.get("player")
	return p != null and is_instance_valid(p) and not p.alive and not main.call("match_over")

func _process(delta: float) -> void:
	step(delta)

# one frame of the death look (the selftest calls it directly)
func step(delta: float) -> void:
	var dead := is_dead()
	if dead:
		k = minf(1.0, k + delta / FADE_IN)
	else:
		k = maxf(0.0, k - delta / FADE_OUT)
	if env:
		World.set_world_saturation(env, lerpf(base_sat, SAT_DEAD, k), base_adj or k > 0.0)
	var shop_open: bool = main != null and main.call("shop_is_open")
	plate.visible = dead and not shop_open
	if dead:
		var p = main.player
		count.text = "%d" % int(ceil(p.respawn_left()))
		hit_line.text = "Last hit: %s" % str(main.get("last_hit_name"))
		# the HUD's own small respawn text sits under the plate: hide it while this plate shows
		var hud = main.get("hud")
		if hud and hud.get("h") is Dictionary and hud.h.has("respawn_plate") and is_instance_valid(hud.h.respawn_plate):
			hud.h.respawn_plate.modulate.a = 0.0

func world_saturation() -> float:
	return env.adjustment_saturation if env and env.adjustment_enabled else 1.0
