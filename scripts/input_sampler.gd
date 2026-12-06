extends Node
class_name InputSampler
## The ONLY gameplay script that reads Input or input events (NET-READY rule 1, William msg 38597).
## Once per physics tick the local hero asks it for one HeroCommand: keyboard state as button bits and a
## move vector, plus the mouse turn summed since the last tick (Deadlock's 0.044 deg per count x the
## sensitivity, from screen_relative, through Hero.mouse_turn; unchanged since round 7).
## UI code (shop, pause, Tab board, menus) still reads its own input: that is presentation.

var hero: Node = null          # the local Hero (set by Hero._ready)
var _look := Vector2.ZERO      # mouse turn summed since the last sample (rad, x = yaw, y = pitch)
var samples := 0

func _unhandled_input(event: InputEvent) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	if hero.get("bot_mode") == true or hero.get("alive") == false:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_look += Hero.mouse_turn(event)

## One command for this tick. yaw/pitch are absolute: the hero's current look minus the summed mouse turn.
func sample(tick: int) -> HeroCommand:
	var c := HeroCommand.new()
	c.tick = tick
	var cur_yaw: float = float(hero.get("yaw")) if hero else 0.0
	var cur_pitch: float = float(hero.get("pitch")) if hero else 0.0
	c.yaw = cur_yaw - _look.x
	c.pitch = clampf(cur_pitch - _look.y, -1.25, 0.9)
	_look = Vector2.ZERO
	var iv := Input.get_vector("move_left", "move_right", "move_fwd", "move_back")
	c.move = Vector2(iv.x, -iv.y)
	c.quantize()
	# a tap shorter than one tick still counts: pressed OR just pressed
	if _down("fire"): c.press(HeroCommand.FIRE)
	if _down("dash"): c.press(HeroCommand.DASH)
	if _down("jump"): c.press(HeroCommand.JUMP)
	if _down("slide"): c.press(HeroCommand.SLIDE)
	if _down("reload"): c.press(HeroCommand.RELOAD)
	for i in 4:
		if _down("ability_%d" % (i + 1)): c.press(HeroCommand.AB[i])
	for k in 4:
		if _down("item_%d" % (k + 1)): c.press(HeroCommand.ITEM[k])
	if Input.is_key_pressed(KEY_ALT): c.press(HeroCommand.ALT)
	samples += 1
	return c

func _down(action: String) -> bool:
	if not InputMap.has_action(action):
		return false
	return Input.is_action_pressed(action) or Input.is_action_just_pressed(action)

## Selftest / ruler helper: forget the summed mouse turn.
func clear() -> void:
	_look = Vector2.ZERO
