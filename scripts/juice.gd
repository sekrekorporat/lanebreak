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

func _process(delta: float) -> void:
	if trauma > 0.0:
		trauma = max(0.0, trauma - delta * 1.8)
	if _hitstop_t > 0.0:
		# round 3 fix: delta is already scaled by time_scale (0.02 here), so the 0.08 s ult hitstop used to last 4 s
		_hitstop_t -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_t <= 0.0:
			Engine.time_scale = 1.0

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
	if not by_player:
		return
	if not is_instance_valid(cam) or not is_instance_valid(overlay):
		return
	if cam.is_position_behind(world_pos):
		return
	var lbl := Label.new()
	lbl.text = str(int(round(amount))) if amount > 0.0 else "BLOCKED"
	var c := color
	if crit:
		c = Color(1.0, 0.33, 0.22)          # crits: bigger and red-orange
	elif amount <= 0.0:
		c = Color(0.6, 0.8, 1.0)
	lbl.add_theme_color_override("font_color", c)
	lbl.add_theme_color_override("font_outline_color", Color(0,0,0,0.9))
	lbl.add_theme_constant_override("outline_size", 8)
	lbl.add_theme_font_size_override("font_size", 40 if crit else (22 if amount <= 0.0 else 28))
	# beside the target (right of it, like the reference's numbers next to the enemy), stepping down with fast hits
	var key := Vector2i(int(world_pos.x * 2.0), int(world_pos.z * 2.0))
	var now := Time.get_ticks_msec() / 1000.0
	var st: Array = _stack.get(key, [0, -9.0])
	var n: int = 0 if now - float(st[1]) > 0.6 else int(st[0]) + 1
	_stack[key] = [n, now]
	var sp := cam.unproject_position(world_pos)
	lbl.position = sp + Vector2(34 + randf_range(0, 22) + (n % 3) * 10, -30 + (n % 4) * 22)
	lbl.z_index = 50
	overlay.add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	if crit:
		lbl.pivot_offset = Vector2(20, 20)
		lbl.scale = Vector2(1.5, 1.5)
		tw.tween_property(lbl, "scale", Vector2.ONE, 0.18)
	tw.tween_property(lbl, "position", lbl.position + Vector2(randf_range(4, 16), -34), 0.8)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5).set_delay(0.45)
	tw.chain().tween_callback(lbl.queue_free)
