extends Node
# LANEBREAK — B (shop) / Esc (pause) handling. It processes ALWAYS, so it keeps working while the shop or the
# pause menu pauses the tree (QA 2 bugs 1-2: before round 3 both keys died with the paused tree and the match
# soft-locked). The world itself (main, units) stays pausable.

var main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _input(event: InputEvent) -> void:
	if main == null or main.demo:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		main.on_pause_key()
	elif event.is_action_pressed("shop"):
		get_viewport().set_input_as_handled()
		main.on_shop_key()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and main.has_method("on_restart_key"):
		main.on_restart_key()   # round 6: "R — play again" on the result screen
