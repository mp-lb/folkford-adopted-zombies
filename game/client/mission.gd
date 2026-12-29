class_name Mission
extends Fight
## Cut the signal: shows the operation, its places and the network's voice, and handles the player's own work.

const PROMPT := {relay = "Hold F to cut the relay", core = "Hold F to plant the charge", hatch = "Hold F to climb out", junction = "Hold F to cut the junction box"}
const DRESS := 2.5
static var chosen := {vest = 1, dressing = 2, mags = 1}  # what the player took last time
var op: Operation
var from_leg := 0  # tests can start further in
var peek := false  # the objective key is held
var _dressing := 0.0
var _show_t := 0.0
var _begun := false
var _guns: Array[SentryView] = []
var _glows := {}
var city: City
var life: Life
var _boom := MeshInstance3D.new()
var _blast := OmniLight3D.new()
var _boom_t := 9.0
var _smoke: Array[CPUParticles3D] = []
var _walls := []
var _tick := 0.0
var _heard := 0

func _drone_views() -> int: return 4
func _make() -> Yard: return District.new()

func _ready() -> void:
	for i in 4: _guns.append(SentryView.new(shooter.sfx)); add_child(_guns[i]); _guns[i].visible = false
	var s := SphereMesh.new()
	s.radial_segments = 24; s.rings = 12
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fireball.gdshader")
	_boom.mesh = s; _boom.material_override = m; _boom.visible = false; _boom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_boom)
	for d in [[26, Color(0.10, 0.095, 0.09, 0.85), 3.2, 9.0, 5.0, 0.5], [30, Color(0.42, 0.39, 0.35, 0.7), 1.5, 13.0, 2.2, -1.0], [40, Color(1.0, 0.62, 0.22, 1.0), 0.10, 17.0, 1.3, -9.0]]:
		var e: CPUParticles3D = shooter.fx._burst(d[0], d[1], d[2], d[3], d[4], d[5], d[2] > 1.0)
		e.spread = 75.0; e.rotation.x = PI / 2; _smoke.append(e)
	_blast.light_color = Color(1.0, 0.65, 0.35); _blast.omni_range = 45.0; _blast.light_energy = 0.0; add_child(_blast)
	refit()
	super()

## A new attempt starts with the same points, spent the way they were last time.
func refit() -> void:
	kit = Kit.new()
	for id in chosen: for i in chosen[id]: kit.buy(id)

func restart() -> void:
	for g in _guns: g.visible = false; g.sentry = null
	super()
	_walls.clear(); _begun = false; _dressing = 0.0; _show_t = 0.0; _boom_t = 9.0
	op = Operation.new(yard, squad, kit)
	op.goal_set.connect(func(text): _show_t = 9.0; if op.leg: shooter.sfx.play("done", -8.0); hud.say("Objective: " + text) if op.leg == 0 else null)
	op.spoke.connect(func(text): shooter.sfx.play("chime", -8.0, 0.0); hud.voice(text))
	op.happened.connect(_happened)
	squad.gun.connect(func(s, at):
		for g in _guns: if g.sentry == s: g.flash()
		shooter.fx.tracer(squad.bullets.live[-1], at)
		shooter.sfx.play_at("shot", at, 4.0, 0.03, 0.72))
	life.watch(squad)
	squad.fell.connect(func(f): op.kill(f.pos.distance_to(body.position)))
	_furnish()

func _draw_yard() -> void:
	Fitted.fit(yard)
	city = City.new(); yard.add_child(city)
	city.dress(yard, yard.rng.seed)
	city.light_up(Soldier._mats.values() + shooter.view.materials() + [shooter.fx.hole_mat, shooter.fx.stain_mat])
	_glows = city.glows
	life = Life.new(yard, city, shooter.sfx, yard.rng.seed); yard.add_child(life)
	shooter.sfx.underfoot = life.underfoot

func _exit_tree() -> void: City.lights_out(Soldier._mats.values())

func _furnish() -> void:
	var d := yard as District
	for s in d.signs: _letters(s.text, s.at + s.out * 0.045, atan2(s.out.x, s.out.z), 0.0024, Color(0.90, 0.90, 0.86))
	for g in d.gantries: for f in [1.0, -1.0]: _letters("PLEASE SLOW DOWN AND BE SEEN", g + Vector3(0, 4.5, f * 0.1), 0.0 if f > 0.0 else PI, 0.0042, Color(0.10, 0.12, 0.14))

func _letters(text: String, at: Vector3, turn: float, size: float, ink: Color) -> void:
	var l := Label3D.new()
	l.text = text; l.font_size = 96; l.pixel_size = size; l.modulate = ink; l.outline_size = 0; l.shaded = true
	l.position = at; l.rotation.y = turn; l.visibility_range_end = 70.0; yard.add_child(l)
	city.sign_light(l)

func _mine(c: Object, at: Vector3, n: Vector3, v: Vector3) -> void: super(c, at, n, v); _splinter(c, at, v)
func _theirs(c: Object, at: Vector3, n: Vector3, v: Vector3) -> void: super(c, at, n, v); _splinter(c, at, v)

## Bullets take market stalls apart, no matter whose they are.
func _splinter(c: Object, at: Vector3, v: Vector3) -> void:
	if not c.has_meta("stall"): return
	var s: Stall = c.get_meta("stall")
	for b in s.hit(at, v.normalized()): shooter.fx.lift(s.transform, b)
	if not s.broken: return
	squad.bared(yard.remove(s.piece))
	shooter.sfx.play_at("crash", s.position + Vector3.UP * 0.7, 5.0)
	for i in 5: shooter.fx.impact(s.transform * Vector3(-0.9 + i * 0.45, randf_range(0.2, 1.2), 0), Vector3.UP, false, false)

func _direct(p: Dictionary, use: bool, dt: float) -> void:
	if not _begun:
		_begun = true
		chosen = kit.have.duplicate()
		op.begin()
		if from_leg:
			op.net.lanes = [9.0, 1.0, 0.0]
			op.skip(from_leg); body.position = yard.free_near((yard.relay if from_leg == 1 else yard.core).at + Vector3(0, 0, 3)) + Vector3.UP * 0.1
			from_leg = 0; return
	_show_t = maxf(_show_t - dt, 0.0)
	if op.goal == "": return  # art check
	if dead or finished: shooter.busy = false; hud.prompt(""); return
	if _dressing > 0.0:
		_dressing -= dt
		if p.speed > 4.0: _dressing = 0.0; hud.say("Stopped dressing")
		elif _dressing <= 0.0: _dressing = 0.0; kit.have.dressing -= 1; hp = minf(hp + Kit.HEALTH * 0.5, Kit.HEALTH); hud.say("Wounds dressed. %d left" % kit.count("dressing"))
	op.tick(p, hold and _dressing <= 0.0, dt)
	if use and shooter.near_supply.call() and Kit.ITEMS.any(func(i): return kit.room(i)): shop.emit()
	shooter.busy = _dressing > 0.0 or not op.holding.is_empty()
	if op.holding:
		_tick -= dt
		if _tick <= 0.0: _tick = 0.9; shooter.sfx.play("cloth" if op.holding.kind == "hatch" else "sparks", -14.0)
	var site := op.near(p.pos)
	if _dressing > 0.0: hud.prompt("Dressing wounds", 1.0 - _dressing / DRESS)
	elif op.holding: hud.prompt("", op.held / Operation.HOLD[op.holding.kind])
	elif site: hud.prompt(PROMPT[site.kind])
	elif op.leg == 2: hud.prompt("%d" % ceili(op.fuse))
	elif hp < Kit.HEALTH * 0.6 and kit.count("dressing"): hud.prompt("H  dress wounds")
	else: hud.prompt("")

func dress(asked: bool) -> void:
	if not asked or dead or _dressing > 0.0 or hp >= Kit.HEALTH: return
	if kit.count("dressing") == 0: hud.say("No dressings left"); return
	_dressing = DRESS; shooter.sfx.play("bandage")

func _happened(what: String, data: Variant) -> void:
	match what:
		"relay": _dark("relay"); shooter.sfx.play_at("sparks", data.at + Vector3.UP, 4.0); hud.say("Relay cut. 3 supply points")
		"junction": _dark("junction%d" % (yard as District).junctions.find(data)); shooter.sfx.play_at("sparks", data.at + Vector3.UP, 2.0); hud.say("Junction box cut. 2 supply points")
		"planted": _glows.core.set_shader_parameter("tint", Vector3(1.0, 0.1, 0.03)); shooter.sfx.play("beep", -4.0)
		"boom": _explode(data)
		"barrier": _raise(data)
		"sentry":
			for g in _guns: if not g.sentry: g.wear(data); break
		"won":
			finished = true; chosen = chosen.duplicate()
			hud.prompt(""); shooter.sfx.play("done")
			await get_tree().create_timer(1.4).timeout
			over.emit("SIGNAL CUT", "%s   %d down   %d shots\n\nWhat the network learned about you:\n%s\n\nClick for a new district." % [_clock(), kills, shooter.shots - _from, _lessons()])

func _clock() -> String: return "%d:%02d" % [int(op.secs) / 60, int(op.secs) % 60]
func _lessons() -> String: return "\n".join(op.net.notes) if op.net.notes else "Nothing. It never saw you coming."
func _dark(kind: String) -> void: life.hush(kind); _glows[kind].set_shader_parameter("power", 0.02)

func _end() -> void:
	op.remember()
	over.emit("KILLED", "%s   %d down\nYou were trying to: %s\n\nWhat the network learned about you:\n%s\n\nClick to try again in a rearranged district." % [_clock(), kills, op.goal.to_lower(), _lessons()])

func _explode(site: Dictionary) -> void:
	_dark("core"); _boom_t = 0.0; life.startle(site.at, 200.0)
	_boom.position = site.at + Vector3(0, 2, 0); _blast.position = _boom.position
	for e in _smoke: e.global_position = _boom.position - Vector3(0, 1.2, 0); e.restart()
	shooter.sfx.play_at("boom", _boom.position, 14.0, 0.02)
	for i in 10:
		var n := Vector3(randf_range(-1, 1), randf_range(0.1, 1), randf_range(-1, 1)).normalized()
		shooter.fx.impact(site.at + Vector3(0, 1.6, 0) + n * Vector3(2.7, 1.8, 1.7), n, i % 2 == 0, false)
	var d := District.gap(site, body.position)
	shooter.climb += Vector2(randf_range(-0.05, 0.05), 0.06) * clampf(20.0 / (d + 4.0), 0.2, 1.5)
	pressure = maxf(pressure, clampf(1.3 - d / 30.0, 0.2, 1.0))
	if d < 5.0: _hurt(150.0, site.at)
	elif d < 11.0 and squad.clear(shooter.cam.global_position, site.at + Vector3(0, 5.0, 0)): _hurt(42.0, site.at)

## A barrier slides up out of the ground. It is solid from the start.
func _raise(b: Dictionary) -> void:
	var mi := MeshInstance3D.new()
	mi.position = b.at - Vector3(0, b.size.y, 0); yard.add_child(mi)
	var n := roundi(b.size.x / 2.0)
	for i in n:
		var q := city.put("barrier", Vector3.ZERO)
		q.reparent(mi, false); q.position = Vector3((i + 0.5 - n / 2.0) * b.size.x / n, -b.size.y / 2, 0); q.scale.x = b.size.x / n / 2.0
	_walls.append([mi, b.at.y])
	for s in [0.27, -0.27]:
		var l := Label3D.new()
		l.text = "CLOSED FOR YOUR SAFETY"; l.font_size = 80; l.pixel_size = 0.008; l.modulate = Color(0.10, 0.12, 0.14); l.outline_size = 0
		l.position = Vector3(0, 0.4, s); l.rotation.y = 0.0 if s > 0.0 else PI; mi.add_child(l)
	shooter.sfx.play_at("barrier", b.at, 6.0)

func _in_use(n: Node3D) -> bool: return n is SentryView and n.sentry or super(n)
func _samples() -> Array[Node3D]: return [_pool[0], _drones[0], _guns[0], _lettering(), _plank()]

## A piece of a stall that casts a moving shadow, which nothing else made of these materials does.
func _plank() -> Node3D:
	var n := MeshInstance3D.new()
	n.mesh = City._kit.stall.mesh; n.scale = Vector3.ONE * 0.3; add_child(n)
	return n

## Both kinds of lettering, drawn once while loading. Otherwise the first shop board in sight costs two frames.
func _lettering() -> Node3D:
	var n := Node3D.new()
	for lit in [true, false]:
		var l := Label3D.new()
		l.text = "A"; l.outline_size = 0; l.shaded = lit; n.add_child(l)
	add_child(n)
	return n

func lit() -> bool: return super() and city.traced()

func _process(dt: float) -> void:
	super(dt)
	if shooter.shots != _heard:
		_heard = shooter.shots; life.startle(body.position, 18.0 if shooter.quiet else 45.0)
	for g in _guns: if g.sentry: g.update(dt)
	for w in _walls: w[0].position.y = move_toward(w[0].position.y, w[1], dt * 3.2)
	_boom_t += dt
	_boom.visible = _boom_t < 0.5 or _frames < 14
	_boom.scale = Vector3.ONE * (3.0 + 11.0 * (1.0 - exp(-_boom_t * 9.0)))
	_boom.material_override.set_shader_parameter("fade", clampf(1.0 - _boom_t / 0.5, 0.02, 1.0))
	_blast.light_energy = 14.0 * exp(-_boom_t * 5.0) if _boom_t < 1.5 else 0.0
	_blast.visible = _boom_t < 1.5 or _frames < 14
	var a := 1.0 if peek else clampf(_show_t, 0.0, 1.0)
	if not _begun or dead or finished: a = 0.0
	hud.goal(op.goal, a)
	hud.mark(shooter.cam, (op.target.at + Vector3.UP * (op.target.size.y + 0.6)) if op.target else Vector3.ZERO, a if op.target else 0.0)

## For automated tests.
func report() -> Dictionary:
	return {leg = op.leg, goal = op.goal, target = [op.target.at.x, op.target.at.z] if op.target else null, held = snappedf(op.held, 0.1), counters = op.counters.map(func(l): return l.map(func(c): return c.what)), closed = (yard as District).closed,
		sentries = op.sentries.filter(func(s): return s.on).map(func(s): return [s.pos.x, s.eye().y, s.pos.z, int(squad.clear(shooter.cam.global_position, s.eye()))]), finished = finished, junctions = (yard as District).junctions.map(func(j): return [j.at.x, j.at.z]), cut = op.cut, crate = [yard.crates[1].x, yard.crates[1].z], dressing = kit.count("dressing"), life = life.report(), stalls = city.stalls.map(func(s): return [s.position.x, s.position.z, s.hits, s.broken]), secs = snappedf(op.secs, 0.1)}

## Sound check: the town with nobody in it.
func empty() -> void: _begun = true

## Art check: a sentry, a barrier and the core's blast in view of the start, with nobody around.
func lineup(z := 0.6) -> void:
	_begun = true
	super(z)
	var s := Sentry.new(squad, Vector3(-1.6, 0, -1.6), PI * 0.86, 0)
	s.lock = 0.6; op.sentries.append(s); _guns[0].wear(s)
	_happened("barrier", {at = Vector3(5.0, 1.5, -9.0), size = Vector3(9.0, 3, 0.5)})
	await get_tree().create_timer(2.0).timeout
	while true: _explode({at = Vector3(-9, 0, -24), size = Vector3(2, 2, 2)}); shooter.climb = Vector2.ZERO; pressure = 0.0; await get_tree().create_timer(1.6).timeout
