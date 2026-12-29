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
	var move := InputEventMouseMotion.new()  # no button held
	move.relative = Vector2(50, 0)
	var before: float = scene.yaw
	scene._input(move)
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
	if not scene.playing:
		quit(1)
		return
	# Capture worked before but is refused now: one click may be spent asking, the next must fire.
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	scene.can_capture = true
	for fires in [false, true]:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		scene.armed = true
		scene._input(click)
		if scene.armed != fires:
			quit(1)
			return
	quit()
