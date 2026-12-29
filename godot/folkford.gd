class_name Folkford
extends RefCounted

static func host():
	return JavaScriptBridge.get_interface("window") if OS.has_feature("web") else null

# Each supplied section replaces just that section of the inspector.
static func expose(data: Dictionary):
	var web = host()
	if web != null and web.folkfordExpose != null:
		web.folkfordExpose(JSON.stringify(data))
	elif web != null and data.has("parameters") and web.folkfordParameters != null:
		web.folkfordParameters(JSON.stringify(data.parameters))

static func define_parameters(items: Array):
	expose({"parameters":items})

static func parameter(id: String, fallback):
	var web = host()
	if web != null and web.folkfordParameter != null:
		return web.folkfordParameter(id, fallback)
	return fallback

static func send_event(action: String, value = null):
	var web = host()
	if web != null and web.folkfordSignal != null:
		web.folkfordSignal(action, value)

static func loading_start(label := ""):
	send_event("start", label)

static func loading_progress(fraction: float):
	send_event("progress", fraction)

static func loading_complete():
	send_event("complete")

static func scene_enter(label: String):
	send_event("scene", label)

static func start_scene(tree: SceneTree, label: String):
	loading_start(label)
	scene_enter(label)
	await tree.process_frame
	loading_complete()

static func report(x: float, y: float, online := 1):
	var web = host()
	if web != null and web.movePlayer != null:
		web.movePlayer(x, y, online)

static func presence(x: float, y: float) -> Array:
	var web = host()
	if web != null and web.movePlayer != null:
		web.movePlayer(x, y)
		if web.peers:
			var players = JSON.parse_string(web.peers)
			if players is Array:
				return players
	return []

# Each call returns a result dictionary or {"error": message}.
static func request(tree: SceneTree, command: Dictionary, web = null) -> Dictionary:
	if web == null:
		web = host()
		if web == null or web.folkfordRequest == null:
			return {"error": "Open in Folkford to use the backend."}
	var ticket = web.folkfordRequest(JSON.stringify(command))
	var deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		var reply = web.folkfordResult(ticket)
		if reply is String and not reply.is_empty():
			var packet = JSON.parse_string(reply)
			if packet is Dictionary:
				if packet.get("result") is Dictionary:
					return packet.result
				if packet.get("error") is String:
					return {"error": packet.error}
			return {"error": "Invalid reply."}
	return {"error": "Folkford timed out."}

static func session(tree: SceneTree):
	return await request(tree, {"op":"session"})

static func sync(tree: SceneTree, room: String, state: String):
	return await request(tree, {"op":"sync", "room":room, "state":state})

static func save(tree: SceneTree, data: String):
	return await request(tree, {"op":"save", "data":data})

static func load_save(tree: SceneTree):
	return await request(tree, {"op":"load"})

static func score(tree: SceneTree, points: int):
	return await request(tree, {"op":"score", "score":points})

static func top(tree: SceneTree):
	return await request(tree, {"op":"top"})

static func config(tree: SceneTree):
	return await request(tree, {"op":"config"})
