extends Node
# LANEBREAK — screen juice: shake, hitstop, floating damage numbers, screen flash.
# main.gd registers the active camera + an overlay CanvasLayer.

var cam: Camera3D = null
var overlay: CanvasLayer = null
var trauma := 0.0
var _hitstop_t := 0.0
var _flash: ColorRect = null

func _process(delta: float) -> void:
	if trauma > 0.0:
		trauma = max(0.0, trauma - delta * 1.8)
	if _hitstop_t > 0.0:
		_hitstop_t -= delta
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
	if not is_instance_valid(cam) or not is_instance_valid(overlay):
		return
	if cam.is_position_behind(world_pos):
		return
	var lbl := Label.new()
	lbl.text = str(int(round(amount)))
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0,0,0,0.85))
	lbl.add_theme_constant_override("outline_size", 6)
	lbl.add_theme_font_size_override("font_size", 30 if crit else 22)
	var sp := cam.unproject_position(world_pos)
	lbl.position = sp + Vector2(randf_range(-14,14), -10)
	lbl.z_index = 50
	overlay.add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position", lbl.position + Vector2(randf_range(-8,8), -56), 0.7)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.chain().tween_callback(lbl.queue_free)
