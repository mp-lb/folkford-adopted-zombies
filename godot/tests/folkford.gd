extends SceneTree

func _initialize() -> void:
	check_play.call_deferred()

func check_play() -> void:
	var scene = load("res://client/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.framed = true
	scene.hud.deploy.emit()
	await physics_frame
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	drag.relative = Vector2(50, 0)
	var before: float = scene.yaw
	scene._input(drag)
	if not scene.playing or is_equal_approx(before, scene.yaw):
		quit(1)
		return
	var pause := InputEventKey.new()
	pause.pressed = true
	pause.physical_keycode = KEY_ESCAPE
	scene._input(pause)
	if scene.playing or not scene.hud.menu.visible:
		quit(1)
		return
	scene.hud.deploy.emit()
	quit(0 if scene.playing else 1)
