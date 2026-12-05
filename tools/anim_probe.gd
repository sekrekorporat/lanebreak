extends SceneTree
func _init():
	var cm = load("res://scripts/char_model.gd").new()
	root.add_child(cm)
	cm.build(Color.ORANGE, Color.BLUE, Color.BLUE)
	print("names=", cm.anim.get_animation_list().slice(0, 60))
	quit()
