class_name Fight
extends Node3D
## The yard, patrol after patrol: builds what you see, passes bullets and noises around, and tracks your wounds.

signal over(title: String, text: String)  # dead, or finished
signal shop  # the player asked for the supply list
const PUSH := 45.0  # how hard a bullet shoves a dying soldier, in newton seconds. A real one manages 4
const SIZES := [4, 5, 6, 7, 8]
const SHADE := {floor = Color(0.46, 0.46, 0.47), edge = Color(0.52, 0.52, 0.53), wall = Color(0.60, 0.60, 0.61), house = Color(0.60, 0.60, 0.61), block = Color(0.50, 0.51, 0.53), steel = Color(0.24, 0.35, 0.40), wood = Color(0.52, 0.41, 0.29), roof = Color(0.36, 0.36, 0.37), crate = Color(0.25, 0.25, 0.26), tower = Color(0.42, 0.43, 0.45), sign = Color(0.80, 0.82, 0.84), relay = Color(0.72, 0.74, 0.76), core = Color(0.70, 0.73, 0.76), junction = Color(0.30, 0.31, 0.33), hatch = Color(0.45, 0.30, 0.16), barrier = Color(0.78, 0.80, 0.82)}
var shooter: Shooter
var body: CharacterBody3D
var hud: Hud
var yard: Yard
var squad: Squad
var hp := Kit.HEALTH
var dead := false
var finished := false
var kit := Kit.new()
var hold := false  # the use key is held
var safe := false  # automated tests: wounds never kill
var pressure := 0.0  # how suppressed the player is
var round_ := 0
var kills := 0
var pain := 0.0
var fixed_seed := 0
var first_patrol := 1
var _views: Array[FoeView] = []
var _pool: Array[FoeView] = []
var _drones: Array[ScoutView] = []
var slow := {}  # longest time spent in each part, in milliseconds
var _mats := {}
var _next := 3.0
var _noise := 0.0
var _shots := 0
var _from := 0  # shots fired before this attempt
var _secs := 0.0
var _radio := 0.0
var _told := false
var _warm: Array[Node3D] = []
var _frames := 0

func _ready() -> void:
	Street.add_light(self, 0.62)
	shooter.bullets.flew.connect(func(a, b, _k): squad.passed(a, b))
	shooter.near_supply = func() -> bool: return yard.crates.any(func(c): return Vector2(body.position.x - c.x, body.position.z - c.z).length() < 1.9)
	shooter.hit.connect(_mine)
	for i in 18: _pool.append(FoeView.new(shooter.sfx)); add_child(_pool[i]); _pool[i].visible = false
	for i in _drone_views(): _drones.append(ScoutView.new(shooter.sfx)); add_child(_drones[i]); _drones[i].visible = false
	restart()

## Puts what the player carries on the rifle.
func fit() -> void:
	var r := shooter.rifle
	while r.pouches < 4 + 2 * kit.count("mags"): r.pouches += 1; r.spares.append(Rifle.MAG)
	while r.pouches > 4 + 2 * kit.count("mags"):
		r.pouches -= 1
		if r.spares.size() > r.pouches: r.spares.pop_back()
	shooter.quiet = kit.count("quiet") > 0; shooter.view.suppress(shooter.quiet)
	shooter.zoom = 34.0 if kit.count("scope") else 50.0

func _drone_views() -> int: return 1
func _make() -> Yard: return Yard.new()

func restart() -> void:
	for v in _views: v.rest(); _pool.append(v)
	_views.clear()
	for d in _drones: d.rest()
	if yard: yard.queue_free(); squad.queue_free()
	yard = _make(); add_child(yard)
	yard.build(fixed_seed if fixed_seed else randi())
	_draw_yard()
	shooter.fx.clean()
	squad = Squad.new(yard); add_child(squad)
	squad.fired.connect(_fired); squad.called.connect(_called)
	squad.fell.connect(func(_f): kills += 1)
	squad.joined.connect(func(w): if w is Foe: _show(w)
	else: _show_drone(w))
	squad.bullets.hit.connect(_theirs); squad.bullets.flew.connect(_near)
	hp = Kit.HEALTH; dead = false; finished = false; pressure = 0.0; round_ = first_patrol - 1; kills = 0; pain = 0.0; _next = 3.0; _secs = 0.0; _shots = shooter.shots; _from = _shots
	shooter.rifle = Rifle.new()
	fit()
	body.position = yard.start; body.velocity = Vector3.ZERO

func _mat(kind: String) -> ShaderMaterial:
	if not _mats.has(kind):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/graybox.gdshader"); m.set_shader_parameter("colour", SHADE[kind]); _mats[kind] = m
	return _mats[kind]

## All boxes of one kind are drawn in one go.
func _draw_yard() -> void:
	var kinds := {}
	for b in yard.boxes: kinds.get_or_add(b.kind, []).append(b)
	for k in kinds:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = BoxMesh.new(); mm.instance_count = kinds[k].size()
		for i in mm.instance_count: mm.set_instance_transform(i, Transform3D(Basis.from_scale(kinds[k][i].size), kinds[k][i].at))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm; mi.material_override = _mat(k)
		if k in ["floor", "edge"]: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		yard.add_child(mi)
	for c in yard.crates: _crate(c)

func _crate(at: Vector3) -> void:
	for s in [[0.405, 0.0], [-0.405, PI]]:
		var l := Label3D.new()
		l.text = "SUPPLIES  [F]"; l.font_size = 40; l.pixel_size = 0.005; l.modulate = Color(0.95, 0.55, 0.2); l.outline_size = 0
		l.position = at + Vector3(0, 0.62, s[0]); l.rotation.y = s[1]
		yard.add_child(l)

## One physics tick. The player's eye height and stance decide how visible they are.
func tick(eye: Vector3, stance: int, use: bool, dt: float) -> void:
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	_secs += dt if not dead else 0.0
	_noise -= dt
	if shooter.shots != _shots: _shots = shooter.shots; squad.hear(body.position, kit.noise())
	elif _noise <= 0.0 and speed > 2.0 and not dead: _noise = 0.5; squad.hear(body.position, 13.0 if speed > 4.0 else 5.0)
	var t0 := Time.get_ticks_usec()
	var p := {pos = body.position, eye = eye, chest = eye + Vector3.DOWN * (0.12 if stance & PlayerMotor.PRONE else 0.36), stance = stance, speed = speed, alive = not dead and not finished, jam = kit.jam()}
	squad.tick(p, dt)
	_time("squad", t0)
	pressure = maxf(pressure - dt * 0.30, 0.0); pain = maxf(pain - dt * 0.9, 0.0); _radio -= dt
	shooter.pressure = pressure + (1.0 - hp / Kit.HEALTH) * 0.5
	if use and not dead and hp < Kit.HEALTH and shooter.near_supply.call(): hp = Kit.HEALTH; shooter.sfx.play("bandage"); hud.say("Wounds dressed, magazines topped up")
	t0 = Time.get_ticks_usec()
	_direct(p, use, dt)
	_time("director", t0)

## Decides what happens next. In the yard: another patrol, once the last one is down.
func _direct(_p: Dictionary, _use: bool, dt: float) -> void:
	if not dead and squad.alive().is_empty() and not squad.scouts:
		_next -= dt
		if _next <= 0.0: _send()

func _time(what: String, from: int) -> void: slow[what] = maxf(slow.get(what, 0.0), (Time.get_ticks_usec() - from) / 1000.0)

func _send() -> void:
	var n: int = SIZES[mini(round_, SIZES.size() - 1)]
	round_ += 1; _next = 12.0
	squad.foes.clear()
	for d in _drones: d.rest()
	squad.shooters = mini(1 + round_, 4)
	# They come in at whichever end is farther away.
	var far := body.position.z > (yard.near + yard.far) / 2
	squad.spawn(n, 1 if round_ > 1 else 0, Vector3(randf_range(-13, 13), 0, yard.far + 2.4 if far else yard.near - 3))
	if not far: for f in squad.foes: f.yaw = 0.0
	hud.say("Patrol %d: %d soldiers%s" % [round_, n, " and a drone" if round_ > 1 else ""])

## The oldest body makes way when there are no spare soldiers left.
func _show(f: Foe) -> void:
	var v: FoeView
	if _pool: v = _pool.pop_back()
	else:
		var i := _views.find_custom(func(w): return not w.foe.alive())
		v = _views[maxi(i, 0)]; _views.erase(v)
	v.wear(f); _views.append(v)

func _show_drone(s: Scout) -> void:
	for d in _drones: if not d.scout or d.scout.hp <= 0: d.rest(); d.wear(s); return

func _mine(c: Object, at: Vector3, n: Vector3, v: Vector3) -> void:
	if c.has_meta("foe"):
		var f: Foe = c.get_meta("foe")
		f.hurt(shooter.bullets.last_shape, body.position, at, v.normalized() * PUSH)
		shooter.fx.wound(at, n, v.normalized(), not f.alive()); shooter.sfx.play_at("flesh", at, 1.0)
		_cleared()
	elif c.has_meta("sentry"):
		c.get_meta("sentry").hurt(shooter.bullets.last_shape)
		shooter.sfx.play_at("steel", at, 0.0)
	elif c.has_meta("scout"):
		c.get_meta("scout").hurt()
		shooter.sfx.play_at("steel", at, 0.0)
		_cleared()

func _cleared() -> void:
	if squad.alive().is_empty() and not squad.scouts: hud.say("Yard clear. Next patrol in 12 seconds")

func _fired(f: Foe, at: Vector3, _dir: Vector3) -> void:
	for v in _views: if v.foe == f: v.flash()
	if f.mag % 3 == 0: shooter.fx.tracer(squad.bullets.live[-1], at)
	shooter.sfx.play_at("shot", at, 3.0, 0.03, 0.86)

func _theirs(c: Object, at: Vector3, n: Vector3, _v: Vector3) -> void:
	if c == body: _hurt(75.0 if at.y > shooter.cam.global_position.y - 0.10 else 42.0, squad.bullets.last.from); return
	shooter.fx.impact(at, n, false)
	if c.has_meta("stall"): shooter.fx.splinter(at, n)
	shooter.sfx.play_at("wood" if c.has_meta("stall") else "impact", at, 1.0)

func _near(a: Vector3, b: Vector3, bullet: Dictionary) -> void:
	if dead or bullet.has("heard"): return
	var ear := shooter.cam.global_position
	var c := Geometry3D.get_closest_point_to_segment(ear, a, b)
	var d := c.distance_to(ear)
	if d > 2.2 or c.distance_to(b) < 0.01: return
	bullet.heard = true
	pressure = minf(pressure + 0.20 * (1.0 - d / 2.6), 1.0)
	shooter.sfx.play_at("crack", c + (c - ear).normalized() * 0.6, -1.0)

func _hurt(by: float, from: Vector3) -> void:
	if dead or finished: return
	by = kit.wound(by, by > 60.0)
	hp = maxf(hp - by, Kit.HEALTH * 0.58) if safe else hp - by; pain = 1.0; pressure = minf(pressure + 0.4, 1.0)
	shooter.sfx.play("hurt", 0.0)
	# The blow turns the view away from where it came from, which is also the only pointer to the shooter.
	var side := signf((shooter.cam.global_basis.inverse() * (from - body.position)).x)
	shooter.climb += Vector2(side * 0.05, 0.035)
	if hp > 0.0: return
	dead = true
	shooter.sfx.play("fall", 0.0)
	await get_tree().create_timer(1.8).timeout
	_end()

func _end() -> void: over.emit("KILLED", "Patrol %d, %d down, %d seconds in the yard.\nClick for a new yard." % [round_, kills, int(_secs)])

func _called(who: RefCounted, what: String) -> void:
	if what == "marked":
		shooter.sfx.play("marked", -4.0)
		if not _told: _told = true; hud.say("The drone has marked you. Shoot it, or get under a roof")
	elif who is Foe and _radio <= 0.0: _radio = 0.7; shooter.sfx.play_at("radio", who.eye(), 3.0)

## The first moments behind the menu, when the rifle finds its place and effects are shown once.
func settling() -> bool: return _frames < 40

## Whether the place looks as it should: its light is in, and the things shown once by _warm_up are away again.
func lit() -> bool: return _frames > 14

func _process(dt: float) -> void:
	_frames += 1
	if _frames == 2: _warm_up()
	elif _frames == 14: for n in _warm: if not _in_use(n): n.visible = false
	for v in _views: v.update(dt)
	for d in _drones: if d.scout: d.update(dt)
	hud.wounds(1.0 - hp / Kit.HEALTH, pain, pressure)

func _in_use(n: Node3D) -> bool: return n is ScoutView and n.scout or n is FoeView and n in _views

func _samples() -> Array[Node3D]: return [_pool[0], _drones[0]]

## Shows one of everything behind the menu, so nothing has to compile in the middle of a fight.
func _warm_up() -> void:
	for n: Node3D in _samples():
		_warm.append(n); n.visible = true
		n.global_transform = shooter.cam.global_transform * Transform3D(Basis(), Vector3(0.8 * _warm.size() - 1.2, -1.2, -3.5))
	(_warm[0] as FoeView)._flash.visible = true
	shooter.fx.wound(shooter.cam.global_transform * Vector3(0, 0, -2), Vector3.BACK)
	hud.wounds(0.5, 0.5, 0.5)

## Art check: every pose side by side, with the patrols switched off.
func lineup(z := 1.9) -> void:
	_next = INF
	for i in 8:
		var f := Foe.new(squad, i, Vector3(-3.6 + i * 1.05, 0, z))
		f.yaw = PI * 0.78
		_show(f)
		match i:
			1: f.aiming = true
			2: f.speed = Foe.WALK
			3: f.speed = Foe.RUN
			4: f.low = 1.0; f.mode = Foe.COVER
			5: f.low = 1.0; f.mode = Foe.COVER; f.peek = true; f.aiming = true
			6: f.mode = Foe.DEAD
			7: f.mode = Foe.DEAD; f.struck = f.pos + Vector3(0.1, 1.35, 0); f.blow = f.forward() * PUSH
	var d := Scout.new(squad, Vector3(-1.5, 2.6, z - 1.1)); d.yaw = PI * 0.8; d.lock = 0.6
	_drones[0].wear(d); _warm.clear()

## Art check: soldiers in several poses fall in front of you, each struck differently, again and again. They pile up until the oldest are needed again.
func falls(z := 1.9) -> void:
	_next = INF
	while true:
		var shown: Array[Foe] = []
		for i in 5:
			var f := Foe.new(squad, i, Vector3(-2.8 + i * 1.4, yard.ground(Vector3(0, 0, z)), z))
			f.yaw = [PI, PI * 0.75, PI, PI * 0.5, PI][i]; f.speed = [0.0, 0.0, 0.0, Foe.RUN, 0.0][i]; f.low = float(i == 2); f.aiming = i < 2
			if i == 2: f.mode = Foe.COVER
			_show(f); shown.append(f)
		await get_tree().create_timer(1.5).timeout
		for f in shown:
			var i := f.id
			var away: Vector3 = [Vector3.FORWARD, Vector3(0.7, 0, -0.7), Vector3.FORWARD, Vector3.LEFT, Vector3(0.8, 0.9, -1.2)][i]
			f.struck = Vector3.INF if i == 4 else f.pos + Vector3(0.1, [1.35, 1.68, 0.8, 1.2, 0.0][i], 0); f.blow = away * (260.0 if i == 4 else PUSH)
			f.speed = 0.0; f.mode = Foe.DEAD; f.body.queue_free()
		await get_tree().create_timer(4.5).timeout
