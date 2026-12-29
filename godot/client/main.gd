extends Node3D
## Player, camera and maps. URL options: map (mission, yard, range or street), seed (repeats one yard), patrol (starts at that one), lineup (soldier poses), falls (soldiers dying over and over), empty (a mission town without soldiers), leg (starts the mission at 1 the core or 2 the charge), safe, menu, room, lat, loss, bot, cam, stats, shove, test.

const CAMS := [[Vector3(1.6, 1.65, 23), Vector3(0.6, 3.0, 0)], [Vector3(-5.6, 1.75, 7.2), Vector3(9, 4.2, -9)], [Vector3(-2.6, 1.5, 4.6), Vector3(1.2, 1.1, -6)], [Vector3(6.2, 1.75, 5.5), Vector3(-10, 3.0, -3)]]
const MENU := """Click to deploy · Move the mouse to look

Left mouse  fire            Right mouse  aim
R  reload   (twice quickly: drop the magazine)
T  check magazine           B  single / automatic
WASD  move                  Shift  sprint, or hold breath while aiming
C  crouch   Z  prone        Q  E  lean
F  supplies, or hold to work    H  dress a wound
Tab  show the objective     -  =  mouse speed (%.1f)
F3  stats                   Esc  pause and free the mouse
Arrow keys  look around while the mouse is free

Go to:  1  Mission   2  Yard   3  Firing range   4  Street"""
const MAPS := {KEY_1: "mission", KEY_2: "yard", KEY_3: "range", KEY_4: "street"}
const TITLES := {mission = "CUT THE SIGNAL", yard = "THE YARD", range = "FIRING RANGE", street = "DISTRICT 9"}
const LOOK := [
	{id = "look.speed", group = "Look", label = "Mouse look speed", type = "number", min = 0.1, max = 5.0, step = 0.1, default = 1.0},
	{id = "look.vertical", group = "Look", label = "Up and down look speed", type = "number", min = 0.1, max = 3.0, step = 0.1, default = 1.0},
	{id = "look.aim", group = "Look", label = "Look speed while aiming", type = "number", min = 0.1, max = 3.0, step = 0.1, default = 1.0},
	{id = "look.invert", group = "Look", label = "Invert mouse up and down", type = "boolean", default = false},
	{id = "look.arrows", group = "Look", label = "Arrow key turn speed", type = "number", min = 0.0, max = 6.0, step = 0.1, default = 2.0}]
static var declared := false  # declaring again would reset the player's edits
static var can_capture := false  # the last capture was granted, so the next request is likely to work
static var next_map := ""  # chosen in the menu, kept while the scene reloads
const KEYS := {KEY_R: "reload", KEY_T: "check", KEY_B: "mode", KEY_F: "refill", KEY_H: "dress"}
const BOT_PATH := [Vector2(0, 14), Vector2(5.9, 8), Vector2(2, -3), Vector2(-7, 0), Vector2(-2.6, 9)]

var opt := {}
var hud := Hud.new()
var cam := Camera3D.new()
var body: CharacterBody3D
var link: NetLink
var host: Authority
var pred: Prediction
var men: Array[Soldier] = []
var other: Soldier
var yaw := 0.0
var pitch := 0.0
var playing := false
var had_mouse := false  # browsers grant mouse capture late, or never
var tick := 0
var bot_i := 0
var prev_pos := Vector3.ZERO
var eye := PlayerMotor.EYE
var bob := 0.0
var times := PackedFloat32Array()
var last_us := 0
var shooter: Shooter
var range_: FiringRange
var fight: Fight
var way := []
var way_n := 0
var map := "mission"
var _down := 0.0  # how far the player has fallen, 0 to 1
var stance := 0  # 0, PlayerMotor.CROUCH or PlayerMotor.PRONE
var lean := 0.0
var lean_to := 0.0
var look := Vector2.ZERO  # view turned since the last frame
var taps := {}  # keys pressed since the last tick
var inp := {}
var buttons := 0
var _aimed := []
var armed := false
var mouse_speed := 1.0
var _eye := []
var web := OS.has_feature("web")
var framed := false
var scripted := false  # a bot, fixed camera or test plays, so the mouse stays free
var _told := []

func _ready() -> void:
	Folkford.loading_start("Zombie")
	if not declared: declared = true; Folkford.define_parameters(LOOK)
	var browser = Folkford.host()
	framed = browser != null and (browser.folkfordSignal != null or str(browser.location.protocol) == "about:")
	if framed: web = false
	if web:
		for p in str(JavaScriptBridge.eval("location.search.slice(1)")).split("&", false):
			var kv := p.split("=")
			opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if next_map: opt.map = next_map; opt.erase("room"); opt.erase("cam")
	map = "street" if opt.has("room") or opt.has("cam") else opt.get("map", "mission")
	var street := map == "street"
	Soldier.ambient = -1.0 if street else 1.0
	if street: add_child(Street.new())
	elif map == "range": range_ = FiringRange.new(); add_child(range_)
	add_child(hud)
	cam.fov = 68; cam.near = 0.05; cam.far = 600
	add_child(cam)
	body = PlayerMotor.make_body()
	add_child(body)
	body.position = Vector3(0.4, 0.1, 21) if street else Vector3(-0.6, 0.1, 2.2)
	prev_pos = body.position
	for i in (Patrol.COUNT if street else 0):
		men.append(Soldier.new()); add_child(men[i])
	# The linked test has no shooting yet: that needs the host to judge hits.
	if not opt.has("room") and not opt.has("cam"):
		shooter = Shooter.new(); add_child(shooter)
		shooter.setup(cam, body, -1.0 if street else 1.0)
		shooter.said.connect(hud.say)
		if range_:
			range_.sfx = shooter.sfx; range_.shooter = shooter
			shooter.near_supply = range_.near_supply
			shooter.hit.connect(func(c, at, _n, _v): range_.on_hit(c, at))
		if map in ["yard", "mission"]:
			fight = Mission.new() if map == "mission" else Fight.new()
			fight.safe = opt.has("safe")
			if fight is Mission: fight.from_leg = int(opt.get("leg", "0"))
			fight.shooter = shooter; fight.body = body; fight.hud = hud; fight.fixed_seed = int(opt.get("seed", "0")); fight.first_patrol = int(opt.get("patrol", "1"))
			add_child(fight)
			if opt.has("lineup"): fight.lineup()
			if opt.has("falls"): fight.falls()
			if opt.has("empty") and fight is Mission: fight.empty()
			prev_pos = body.position
			fight.over.connect(func(title, text):
				_release()
				hud.show_menu(title, text)
				if fight is Mission: fight.refit(); hud.shop(fight.kit))
			fight.shop.connect(func():
				_release()
				hud.show_menu("SUPPLIES", "Choose what to take, then click here to go on.")
				hud.shop(fight.kit))
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK: mouse_speed = cfg.get_value("mouse", "speed", 1.0)
	hud.stats.visible = opt.has("stats")
	hud.deploy.connect(func():
		_capture()
		playing = true; hud.menu.visible = false
		if fight and (fight.dead or fight.finished): _again()
		elif fight: fight.fit())
	scripted = (opt.has("bot") or opt.has("cam") or opt.has("test")) and not opt.has("menu")
	if scripted: playing = true; hud.menu.visible = false
	else:
		hud.show_menu(TITLES[map], MENU % mouse_speed)
		if fight is Mission: hud.shop(fight.kit)
	if opt.has("room"): _connect(opt.room)
	Folkford.expose({"scenes": MAPS.values(), "scene": map})
	Folkford.scene_enter(map)
	Folkford.loading_complete()

## Call from a click: browsers only grant capture during one. Browsers can drop it by themselves, so clear the old mode first or the request may be skipped.
func _capture() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _release() -> void: playing = false; had_mouse = false; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _again() -> void:
	hud.cover()
	fight.restart(); prev_pos = body.position
	yaw = 0.0; pitch = 0.0; stance = 0; _down = 0.0

func _connect(room: String) -> void:
	if not web: return
	var base := str(JavaScriptBridge.eval("location.origin"))
	var r := HTTPRequest.new()
	add_child(r)
	r.request("%s/join?room=%s" % [base, room], [], HTTPClient.METHOD_POST)
	var res: Array = await r.request_completed
	r.queue_free()
	var role := (res[3] as PackedByteArray).get_string_from_utf8()
	if role != "host" and role != "client":
		hud.note.text = "Room is full"
		return
	hud.note.text = "Waiting for another player in room '%s'" % room
	link = NetLink.new()
	add_child(link)
	link.fake_rtt_ms = float(opt.get("lat", "0")); link.fake_loss = float(opt.get("loss", "0"))
	link.received.connect(_on_packet)
	link.opened.connect(_on_open)
	link.start(base, room, role == "host")

func _on_open() -> void:
	hud.note.text = "Connected as " + ("host" if link.is_host else "client")
	other = Soldier.new(true)
	add_child(other)
	if link.is_host:
		host = Authority.new(); add_child(host)
		host.link = link; host.local = body; host.shove = opt.has("shove")
		host.body = PlayerMotor.make_body(); add_child(host.body)
		host.body.position = Vector3(-1.2, 0.1, 21)
	else:
		body.position = Vector3(-1.2, 0.1, 21); body.velocity = Vector3.ZERO
		prev_pos = body.position
		tick = 0
		pred = Prediction.new(); add_child(pred)
		pred.link = link; pred.body = body

func _on_packet(data: PackedByteArray) -> void:
	var s := StreamPeerBuffer.new()
	s.data_array = data
	var kind := s.get_u8()
	if kind == 1 and host: host.on_packet(s)
	elif kind == 2 and pred:
		var before := body.position
		pred.on_packet(s)
		prev_pos += body.position - before

func _input(e: InputEvent) -> void:
	# Moving the mouse turns the view even while the browser withholds capture.
	if e is InputEventMouseMotion and playing and (not scripted or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or e.button_mask):
		var k := 0.0021 * mouse_speed * tan(deg_to_rad(cam.fov / 2)) / tan(deg_to_rad(34.0))
		k *= float(Folkford.parameter("look.speed", 1.0))
		if inp.get("aim", false): k *= float(Folkford.parameter("look.aim", 1.0))
		var up := float(Folkford.parameter("look.vertical", 1.0)) * (-1.0 if Folkford.parameter("look.invert", false) else 1.0)
		_turn(-e.relative * Vector2(k, k * up))
	elif e is InputEventMouseButton and e.pressed and e.button_index <= MOUSE_BUTTON_RIGHT and playing and not scripted and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Browsers refuse capture for about a second after Esc, so any later click asks again.
		# The click that takes the mouse back must not fire. If it is refused, the next click fires as usual.
		if can_capture: armed = false; can_capture = false
		_capture()
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: Key = e.physical_keycode
		if playing and k == KEY_ESCAPE:
			_release()
			hud.show_menu("PAUSED", MENU % mouse_speed)
		elif k == KEY_F3: hud.stats.visible = not hud.stats.visible
		elif k == KEY_MINUS or k == KEY_EQUAL:
			mouse_speed = clampf(snappedf(mouse_speed + (0.1 if k == KEY_EQUAL else -0.1), 0.1), 0.1, 5.0)
			hud.say("Mouse speed %.1f" % mouse_speed)
			var cfg := ConfigFile.new()
			cfg.set_value("mouse", "speed", mouse_speed); cfg.save("user://settings.cfg")
		elif not playing and MAPS.has(k): next_map = MAPS[k]; get_tree().reload_current_scene()
		elif playing and k == KEY_C: _stance(PlayerMotor.CROUCH)
		elif playing and k == KEY_Z: _stance(PlayerMotor.PRONE)
		elif playing and k == KEY_SPACE: stance = 0
		elif playing and KEYS.has(k): taps[KEYS[k]] = true

func _turn(by: Vector2) -> void:
	if fight and fight.dead: return
	var was := pitch
	yaw = wrapf(yaw + by.x, -PI, PI)
	pitch = clampf(pitch + by.y, -1.5, 1.5)
	look += Vector2(by.x, pitch - was)

func _stance(to: int) -> void:
	stance = 0 if stance == to else to
	if shooter: shooter.sfx.play("cloth", -2.0)

## Held controls for this tick. Automated tests set window.__in and window.__tap instead of using a mouse.
func _read() -> void:
	var k := func(a: Key) -> bool: return playing and Input.is_physical_key_pressed(a)
	var m := func(a: MouseButton) -> bool: return playing and Input.is_mouse_button_pressed(a)
	if not playing: armed = false
	elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): armed = true  # the click that deploys must not fire
	inp = {trigger = m.call(MOUSE_BUTTON_LEFT) and armed, aim = m.call(MOUSE_BUTTON_RIGHT), shift = k.call(KEY_SHIFT), use = k.call(KEY_F), show = k.call(KEY_TAB), lean = float(k.call(KEY_E)) - float(k.call(KEY_Q)),
		x = float(k.call(KEY_D)) - float(k.call(KEY_A)), y = float(k.call(KEY_W)) - float(k.call(KEY_S))}
	if web and opt.has("test"):
		var d = JSON.parse_string(str(JavaScriptBridge.eval("(()=>{const t=window.__tap||'';window.__tap='';return JSON.stringify({...(window.__in||{}),tap:t})})()")))
		inp.merge(d, true)
		if d.tap: taps[d.tap] = true
		if d.has("stance"): stance = int(d.stance)
		# Aim is set once per change, so recoil can still move the view.
		if [d.get("yaw"), d.get("pitch")] != _aimed:
			_aimed = [d.get("yaw"), d.get("pitch")]
			yaw = d.get("yaw", yaw); pitch = d.get("pitch", pitch)
		if d.get("follow") and way:
			var to := Vector2(way[0][0] - body.position.x, way[0][1] - body.position.z)
			if to.length() < 0.35: way.pop_front()
			yaw = rotate_toward(yaw, atan2(-to.x, -to.y), 0.15); pitch = lerpf(pitch, 0.0, 0.1)
			inp.y = 1.0 if absf(angle_difference(yaw, atan2(-to.x, -to.y))) < 0.5 else 0.0

func _command() -> PlayerMotor.Cmd:
	var c := PlayerMotor.Cmd.new()
	tick += 1
	c.tick = tick
	if opt.has("bot"):
		var to: Vector2 = BOT_PATH[bot_i] - Vector2(body.position.x, body.position.z)
		if to.length() < 0.8 or tick % 420 == 0: bot_i = (bot_i + 1) % BOT_PATH.size()
		yaw = rotate_toward(yaw, atan2(-to.x, -to.y), 0.05)
		c.move = Vector2(sin(tick * 0.02) * 0.4, 1)
	else:
		c.move = Vector2(inp.x, inp.y)
		if inp.shift and inp.y > 0 and not inp.aim:
			c.buttons |= PlayerMotor.SPRINT
			if stance == PlayerMotor.CROUCH: stance = 0
		if inp.aim: c.buttons |= PlayerMotor.AIM
		c.buttons |= stance
		if inp.lean: c.buttons |= PlayerMotor.LEFT if inp.lean < 0 else PlayerMotor.RIGHT
	buttons = c.buttons
	c.yaw = yaw; c.pitch = pitch
	return c

func _physics_process(_dt: float) -> void:
	if link: link.poll()
	_read()
	if playing and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		var turn := Vector2(float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT)), float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN)))
		if turn != Vector2.ZERO: _turn(turn.normalized() * _dt * mouse_speed * float(Folkford.parameter("look.arrows", 2.0)) * (0.35 if inp.aim else 1.0))
	if fight:
		if not playing: prev_pos = body.position; fight.squad.settle(); taps.clear(); return  # paused
		if fight.dead or fight.finished: inp.merge({trigger = false, aim = false, x = 0.0, y = 0.0, lean = 0.0, shift = false}, true); taps.clear()
	var c := _command()
	prev_pos = body.position
	if pred: pred.tick(c)
	else: PlayerMotor.step(body, c)
	if host: host.local_yaw = yaw; host.tick()
	# Eyes follow the body's real height, so a low ceiling keeps you down.
	var tall: float = (body.get_child(0).shape as CapsuleShape3D).height
	eye = lerpf(eye, PlayerMotor.EYE if tall > 1.5 else 1.05 if tall > 1.0 else 0.42, 0.16)
	lean_to = 0.0 if stance == PlayerMotor.PRONE or c.buttons & PlayerMotor.SPRINT else float(inp.get("lean", 0.0))
	if lean_to:
		var from := body.position + Vector3.UP * eye
		var side := Basis(Vector3.UP, yaw) * Vector3(lean_to, 0, 0)
		var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + side * 0.55, Yard.WALKS))
		if wall: lean_to *= clampf((from.distance_to(wall.position) - 0.2) / 0.35, 0.0, 1.0)
	if shooter:
		var g := taps.duplicate()
		g.trigger = inp.trigger
		shooter.tick(g, stance, bool(c.buttons & PlayerMotor.SPRINT), 1.0 / 60.0)
	if fight:
		fight.hold = inp.get("use", false)
		if fight is Mission: fight.peek = inp.get("show", false); fight.dress(taps.has("dress"))
		fight.tick(body.position + Vector3.UP * eye + Basis(Vector3.UP, yaw) * Vector3(lean * 0.36, 0, 0), stance, taps.has("refill"), 1.0 / 60.0)
	taps.clear()

func _process(dt: float) -> void:
	hud.reveal(not fight or fight.lit(), dt)
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if playing and captured: had_mouse = true; can_capture = true
	elif playing and had_mouse:
		_release()
		hud.show_menu("PAUSED", MENU % mouse_speed)
	if _told != [captured, mouse_speed]:
		_told = [captured, mouse_speed]
		Folkford.expose({"values": [
			{"id": "mouse_captured", "group": "Controls", "label": "Mouse captured", "value": captured},
			{"id": "mouse_speed", "group": "Controls", "label": "Saved mouse speed", "value": mouse_speed}]})
	var t := Time.get_ticks_msec() / 1000.0
	var view := pred.sample() if pred else {}
	for i in men.size():
		var p: Vector4 = view.men[i] if view else Patrol.pose(i, t)
		men[i].pose(Vector3(p.x, p.y, p.z), p.w, dt)
	if host: other.pose(host.body.position, host.yaw, dt)
	elif view: other.pose(view.host_pos, view.host_yaw, dt)
	var off := Vector3.ZERO
	if pred: pred.view_offset *= exp(-dt * 10.0); off = pred.view_offset
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	bob += dt * speed * 2.0
	cam.position = prev_pos.lerp(body.position, Engine.get_physics_interpolation_fraction()) + off + Vector3(0, eye + sin(bob * 2.0) * 0.012 * minf(speed, 3.0), 0)
	lean = lerpf(lean, lean_to, 1.0 - exp(-dt * 11.0))
	cam.rotation = Vector3(pitch, yaw, sin(bob) * 0.0016 * minf(speed, 3.0) - lean * 0.19)
	cam.position += Basis(Vector3.UP, yaw) * Vector3(lean * 0.36, 0, 0) + Vector3.DOWN * absf(lean) * 0.06
	if fight:
		_down = move_toward(_down, 1.0 if fight.dead else 0.0, dt / 0.7)
		var f := smoothstep(0.0, 1.0, _down)
		cam.position.y = lerpf(cam.position.y, body.position.y + 0.22, f); cam.rotation.z += f * 1.25
	if shooter and (not fight or playing or fight.settling()):
		var by := shooter.frame(dt, look, inp.get("aim", false), inp.get("shift", false), stance, lean)
		look = Vector2.ZERO
		_turn(by)
		look = Vector2.ZERO
		cam.fov = lerpf(68.0, shooter.zoom, smoothstep(0.0, 1.0, shooter.view.ads))
	if _eye.size() == 6:  # a test script holds the camera somewhere
		cam.look_at_from_position(Vector3(_eye[0], _eye[1], _eye[2]), Vector3(_eye[3], _eye[4], _eye[5])); cam.fov = 68; shooter.view.visible = false
	if opt.has("cam"):
		var v: Array = CAMS[int(opt.cam)]
		cam.look_at_from_position(v[0], v[1])
	_measure()

func _measure() -> void:
	if Engine.get_process_frames() % 12 == 0: Folkford.report(body.position.x, body.position.z)
	var now := Time.get_ticks_usec()
	if last_us: times.append((now - last_us) / 1000.0)
	last_us = now
	if times.size() < (12 if opt.has("test") else 60): return
	var s := times.duplicate(); s.sort()
	var sum := 0.0
	for x in times: sum += x
	var R := RenderingServer
	var d := {fps = snappedf(1000.0 * times.size() / sum, 0.1), p95_ms = snappedf(s[int(s.size() * 0.95)], 0.1), max_ms = snappedf(s[-1], 0.1),
		script_ms = snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01), physics_ms = snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
		draws = R.get_rendering_info(R.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), tris = R.get_rendering_info(R.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		vram_mb = snappedf(R.get_rendering_info(R.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1), size = str(get_viewport().size), playing = playing, yaw = snappedf(yaw, 0.01), pos = str(body.position.snapped(Vector3.ONE * 0.01))}
	if link: d.net = {role = "host" if link.is_host else "client", connected = link.ready_state, error = link.error, in_kb = link.bytes_in / 1024, out_kb = link.bytes_out / 1024, packets_in = link.packets_in, fake_dropped = link.dropped}
	if host: d.net.merge({ack = host.ack, starved = host.starved, client_pos = str(host.body.position.snapped(Vector3.ONE * 0.01))})
	if pred: d.net.merge({input_rtt_ms = snappedf(pred.rtt_ms, 1), snapshots = pred.snapshots, gaps = pred.gaps, corrections = pred.corrections, after_join = pred.corrections_settled, worst_error_m = snappedf(pred.worst_error, 0.001), late_pct = snappedf(100.0 * pred.late_frames / maxf(pred.frames, 1), 0.01)})
	if shooter:
		var g := shooter.rifle
		d.gun = {chamber = g.chamber, mag = g.mag, spares = g.spares, auto = g.auto, action = g.action, shots = shooter.shots, ads = snappedf(shooter.view.ads, 0.01), rested = shooter.rested, blocked = snappedf(shooter.blocked, 0.01)}
		d.pitch = snappedf(pitch, 0.001); d.eye = snappedf(eye, 0.01)
	if fight: d.fight = {hp = fight.hp, dead = fight.dead, patrol = fight.round_, kills = fight.kills, pressure = snappedf(fight.pressure, 0.01), aware = fight.squad.aware, slow = fight.slow, plans = fight.squad.plans, drone = [fight.squad.scouts[0].pos.x, fight.squad.scouts[0].pos.y, fight.squad.scouts[0].pos.z] if fight.squad.scouts else null, points = fight.kit.points, have = fight.kit.have, foes = fight.squad.alive().map(func(f): return [f.pos.x, f.eye().y - 0.25, f.pos.z, f.mode, int(fight.squad.clear(cam.global_position, f.eye()))])}
	if fight is Mission:
		d.mission = fight.report()
		if web and opt.has("test"):  # a test script asks for the way to a place
			var w = JSON.parse_string(str(JavaScriptBridge.eval("(()=>{const w=window.__want||null;window.__want=null;return JSON.stringify(w)})()")))
			if w: way = Array(fight.yard.path(body.position, Vector3(w[0], 0, w[1]))).map(func(q): return [snappedf(q.x, 0.01), snappedf(q.y, 0.01)]); way_n += 1
			var e = JSON.parse_string(str(JavaScriptBridge.eval("JSON.stringify(window.__eye||null)")))
			_eye = e if e else []
		d.way = way; d.way_n = way_n
	if range_: d.drill = {state = range_.state, last = range_.last, best = range_.best, live = range_.live_at()}
	if web:
		JavaScriptBridge.eval("window.__stats=" + JSON.stringify(d))
		if opt.has("cam"): opt.cam = JavaScriptBridge.eval("window.__cam ?? %d" % int(opt.cam))
	hud.stats.text = "%s fps   95%% under %s ms\n%s draws   %sk triangles   %s MB video memory" % [d.fps, d.p95_ms, d.draws, int(d.tris / 1000.0), d.vram_mb]
	if d.has("net"): hud.stats.text += "\n" + JSON.stringify(d.net, " ")
	times.clear()
