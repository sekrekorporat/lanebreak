extends Node
# LANEBREAK — screen juice: shake, hitstop, floating damage numbers, screen flash.
# main.gd registers the active camera + an overlay CanvasLayer.

var cam: Camera3D = null
var overlay: CanvasLayer = null
var trauma := 0.0
var _hitstop_t := 0.0
var _flash: ColorRect = null
# Damage numbers show only the player's own damage, like the reference (you see what YOU hit, not bots/grunts hitting
# each other behind a wall). The player and its projectiles/patches set this around their take_damage calls.
var by_player := false
var _stack := {}   # target key -> [count, last time] so quick hits step outward instead of piling on one spot

var _gt := 0.0     # game time for the number stacking (pauses with the game; no wall clock)

func _process(delta: float) -> void:
	_gt += delta
	if trauma > 0.0:
		trauma = max(0.0, trauma - delta * 1.8)
	if _hitstop_t > 0.0:
		# round 3 fix: delta is already scaled by time_scale (0.02 here), so the 0.08 s ult hitstop used to last 4 s
		_hitstop_t -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_t <= 0.0:
			Engine.time_scale = 1.0

# round 5 MAIN 3f item 5 (QA 4: five "BLOCKED" stacked on one Bulwark in V7): at most one per target per second.
# Keyed by the target's spot on a 2 m grid (towers report from a fixed point above themselves); game time.
var _blocked := {}
func blocked_ok(world_pos: Vector3) -> bool:
	var key := Vector2i(int(floor(world_pos.x * 0.5)), int(floor(world_pos.z * 0.5)))
	if _gt - float(_blocked.get(key, -99.0)) < 1.0:
		return false
	_blocked[key] = _gt
	return true

func register(c: Camera3D, o: CanvasLayer) -> void:
	cam = c
	overlay = o
	if is_instance_valid(_flash) and _flash.get_parent():
		_flash.get_parent().remove_child(_flash)
	_flash = ColorRect.new()
	_flash.color = Color(1,1,1,0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(_flash)

func shake(amount: float) -> void:
	trauma = min(1.0, trauma + amount)

func shake_offset() -> Vector3:
	if trauma <= 0.0:
		return Vector3.ZERO
	var t := trauma * trauma
	return Vector3(randf_range(-1,1), randf_range(-1,1), 0.0) * t * 0.35

func hitstop(seconds: float) -> void:
	# only deepen, never shorten an active hitstop
	if seconds > _hitstop_t:
		_hitstop_t = seconds
		Engine.time_scale = 0.02

func flash(color: Color, alpha := 0.5) -> void:
	if not is_instance_valid(_flash):
		return
	_flash.color = Color(color.r, color.g, color.b, alpha)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.25)

func damage_number(world_pos: Vector3, amount: float, color := Color(1,1,1), crit := false) -> void:
	# round 3 (spec MAIN 2d): body 24 px #E6E6E6, crit 40 px #FF5A3C (1920 base); each new number within 0.4 s of the
	# last one on the same target starts 22 px above where that one is now, alternating sides, so two never overlap
	# by more than 20 % of their area. Game time (_gt), not the wall clock. Real game: small grey body numbers and a
	# big crit number beside the target (IGN_FhJDzbVRSgE @ 0:50, 2:40).
	if not by_player:
		return
	if not is_instance_valid(cam) or not is_instance_valid(overlay):
		return
	if cam.is_position_behind(world_pos):
		return
	if amount <= 0.0 and not blocked_ok(world_pos):
		return
	var lbl := Label.new()
	lbl.text = str(int(round(amount))) if amount > 0.0 else "BLOCKED"
	var c := Color("#E6E6E6")
	if crit:
		c = Color("#FF5A3C")
	elif amount <= 0.0:
		c = Color(0.6, 0.8, 1.0)
	lbl.add_theme_color_override("font_color", c)
	lbl.add_theme_color_override("font_outline_color", Color(0,0,0,0.9))
	lbl.add_theme_constant_override("outline_size", 6)
	lbl.add_theme_font_size_override("font_size", 40 if crit else (20 if amount <= 0.0 else 24))
	var key := Vector2i(int(world_pos.x * 2.0), int(world_pos.z * 2.0))
	var st: Array = _stack.get(key, [0, -9.0, null])
	var prev = st[2]
	var stacked: bool = _gt - float(st[1]) <= 0.4 and is_instance_valid(prev)
	var n: int = int(st[0]) + 1 if stacked else 0
	var sp := cam.unproject_position(world_pos)
	var sz := lbl.get_minimum_size()
	if stacked:
		var pl: Label = prev
		var x0 := sp.x + 34.0 + (float(n % 2) * maxf(sz.x, pl.size.x) * 0.9)
		lbl.position = Vector2(x0, pl.position.y - 22.0 - maxf(0.0, sz.y - 22.0) * 0.75)
	else:
		lbl.position = sp + Vector2(34.0, -30.0)
	_stack[key] = [n, _gt, lbl]
	lbl.z_index = 50
	# round 10 SIDE A 2 item 4: only at the hit point on screen (no default (0,0,0) hit, not at the corner, not off
	# the frame), at most GameHUD.DMG_CAP on screen (hud.gd)
	if not GameHUD.dmg_number_ok(world_pos, sp, overlay.get_viewport().get_visible_rect()):
		lbl.free()
		return
	GameHUD.dmg_number_cap(overlay)
	lbl.add_to_group("dmg_number")
	overlay.add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	if crit:
		lbl.pivot_offset = sz * 0.5
		lbl.scale = Vector2(1.3, 1.3)
		tw.tween_property(lbl, "scale", Vector2.ONE, 0.15)
	tw.tween_property(lbl, "position", lbl.position + Vector2(0, -24), 0.8)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.4).set_delay(0.5)
	tw.chain().tween_callback(lbl.queue_free)
