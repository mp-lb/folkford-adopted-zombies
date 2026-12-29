class_name Life
extends Node3D
## The small things that make a street feel lived in: wind, birds, loose paper, dust, and the sounds of the place.
## Nothing here is part of the rules. It only watches the game.

const WIND := Vector3(0.35, 0, 0.94)
const BIRDS := 20
const CROWS := 5
const PAPERS := 26
enum {REST, FLY, AWAY}
var gust := 0.4
var plays := 0  # sounds started, for tests
var _d: District
var _city: City
var _sfx: Sfx
var _squad: Squad
var _t := 0.0
var _seen := 0  # frames drawn
var _rng := RandomNumberGenerator.new()
var _birds := []
var _flock: MultiMesh
var _papers := []
var _litter: MultiMesh
var _dust := CPUParticles3D.new()
var _beds := {}
var _hums := []  # {kind, at, reach, db, player}
var _next := {far = 5.0, bird = 8.0, near = 4.0}
var _inside := 0.0
var _check := 0.0
var _far := 0

func _init(d: District, city: City, sfx: Sfx, seed_: int) -> void:
	_d = d; _city = city; _sfx = sfx; _rng.seed = seed_ + 131

func watch(squad: Squad) -> void:
	_squad = squad
	squad.fired.connect(func(_f, at, _dir): startle(at, 45.0))

func _ready() -> void:
	_make_birds(); _make_papers(); _make_dust(); _make_sounds()

## The wind drops and rises over about half a minute. Everything that moves or whistles in it follows this.
func _wind() -> float:
	return clampf(0.42 + 0.30 * sin(_t * 0.23) + 0.20 * sin(_t * 0.61 + 1.7) + 0.13 * sin(_t * 1.37 + 0.4), 0.05, 1.0)

func _process(dt: float) -> void:
	_t += dt; _seen += 1
	gust = _wind()
	_city.blow(gust)
	var cam := get_viewport().get_camera_3d()
	if not cam: return
	var ear := cam.global_position
	_inside = move_toward(_inside, 1.0 if _city.indoors(ear) else 0.0, dt * 2.5)
	_fly(dt, ear); _tumble(dt); _listen(dt, ear)
	_dust.global_position = ear; _dust.visible = _inside > 0.0 or _t < 0.5
	_dust.mesh.material.albedo_color.a = 0.28 * maxf(_inside, 0.02)

# --- Birds

func _shader(gain := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/loose.gdshader"); m.set_shader_parameter("gain", gain)
	_city.light_up([m])
	return m

func _multi(mesh: Mesh, n: int, gain := 1.0) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true
	mm.mesh = mesh; mm.instance_count = n; mm.custom_aabb = AABB(Vector3(-60, -1, -150), Vector3(120, 60, 190))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm; mi.material_override = _shader(gain); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)
	return mm

func _make_birds() -> void:
	_flock = _multi(City._kit.pigeon.mesh, BIRDS + CROWS)
	# Three flocks on ground that nobody guards, and a few on the ledge of the monument
	var homes := [_quiet(-13.0, -7.0, 3.0), _quiet(-57.0, -43.0, 17.0), _quiet(-90.0, -64.0, 21.0)]
	for i in BIRDS:
		var ledge := i >= BIRDS - 3
		var home: Vector3 = Vector3([-0.72, 0.1, 0.75][i % 3], 3.35, -50 + [0.7, 0.78, 0.6][i % 3]) if ledge else homes[0 if i < 7 else 1 if i < 13 else 2]
		var at := home if ledge else _landing(home)
		_birds.append({at = at, home = home, ledge = ledge, yaw = _rng.randf() * TAU, state = REST, wait = _rng.randf_range(0.2, 3.0), peck = 0.0, to = at, beat = _rng.randf() * TAU, vel = Vector3.ZERO, open = 0.0})
		_flock.set_instance_color(i, Color.WHITE * _rng.randf_range(0.9, 1.6))
	for i in CROWS: _flock.set_instance_color(BIRDS + i, Color(0.10, 0.10, 0.11))

## The spot furthest from any guard, out of a few.
func _quiet(z0: float, z1: float, x: float) -> Vector3:
	var best := Vector3(x, 0, z0)
	var far := -1.0
	for i in 14:
		var p := Vector3(_rng.randf_range(-x, x), 0, _rng.randf_range(z0, z1))
		if not _d.walkable(p) or _city.indoors(p): continue
		var d := 99.0
		for band in _d.posts: for lane in band: for q in lane: d = minf(d, Vector2(q.x - p.x, q.z - p.z).length())
		if d > far: far = d; best = p
	return best

func _landing(home: Vector3) -> Vector3:
	for i in 8:
		var p := home + Vector3(_rng.randf_range(-2.6, 2.6), 0, _rng.randf_range(-1.6, 1.6))
		if _d.walkable(p): p.y = _d.ground(p); return p
	var q := _d.free_near(home)
	q.y = _d.ground(q)
	return q

## Pigeons leave when anybody comes close or a shot is fired. They treat soldiers and the player alike.
func startle(at: Vector3, reach: float) -> void:
	var gone := 0
	var from := Vector3.ZERO
	for b in _birds:
		if b.state != REST or b.at.distance_to(at) > reach: continue
		var away: Vector3 = b.at - at
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
		b.state = FLY; b.vel = (away * _rng.randf_range(2.0, 4.0) + Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(3.0, 4.6), _rng.randf_range(-1.5, 1.5)))
		b.to = b.at + away * _rng.randf_range(20, 34) + Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6)); b.to.y = _rng.randf_range(21, 27); b.wait = _rng.randf_range(35.0, 70.0)
		gone += 1; from = b.at
	if gone: _say("wings", from, -2.0 if gone > 3 else -8.0)

func _fly(dt: float, ear: Vector3) -> void:
	_check -= dt
	if _check <= 0.0 and _seen > 60:  # the camera is not in its place yet when a map opens
		_check = 0.2
		startle(ear, 5.5)
		if _squad: for f in _squad.alive(): startle(f.pos, 2.2)
	for i in BIRDS:
		var b: Dictionary = _birds[i]
		b.wait -= dt
		match b.state:
			REST:
				b.open = move_toward(b.open, 0.0, dt * 5.0)
				if b.wait <= 0.0:  # peck, look about, or take a few steps
					b.wait = _rng.randf_range(0.25, 1.6)
					if _rng.randf() < 0.55: b.peck = 1.0
					elif b.ledge: b.yaw += _rng.randf_range(-0.9, 0.9)
					else: b.yaw += _rng.randf_range(-1.4, 1.4); b.step = _rng.randf_range(0.0, 0.5)
				b.peck = maxf(b.peck - dt * 2.6, 0.0)
				if b.get("step", 0.0) > 0.0:
					var p: Vector3 = b.at + Basis(Vector3.UP, b.yaw) * Vector3.FORWARD * dt * 0.45
					b.step -= dt * 0.45
					if _d.walkable(p) and absf(_d.ground(p) - b.at.y) < 0.01: b.at = p
			FLY:
				b.open = move_toward(b.open, 1.0, dt * 8.0); b.beat += dt * 46.0
				b.vel = b.vel.lerp((b.to - b.at).normalized() * 9.5, 1.0 - exp(-dt * 1.3)); b.at += b.vel * dt; b.yaw = atan2(-b.vel.x, -b.vel.z)
				if b.at.distance_to(b.to) < 3.0: b.state = AWAY
			AWAY:  # on a roof out of sight, until the street has been quiet for a while
				if b.wait <= 0.0:
					var p: Vector3 = b.home if b.ledge else _landing(b.home)
					if ear.distance_to(p) > 14.0 and not (_squad and _squad.alive().any(func(f): return f.pos.distance_to(p) < 6.0)): b.to = p; b.state = REST; b.at = p; b.wait = 1.0
					else: b.wait = 10.0
		var up := Basis(Vector3.UP, b.yaw)
		if b.state == FLY: up = up * Basis(Vector3.RIGHT, clampf(b.vel.y * 0.09, -0.4, 0.6))
		_flock.set_instance_transform(i, Transform3D(up if b.state != AWAY else Basis.from_scale(Vector3.ONE * 0.001), b.at))
		_flock.set_instance_custom_data(i, Color(b.open, fmod(b.beat, TAU), sin(minf(b.peck, 1.0) * PI), 1.0))
	for i in CROWS:  # crows ride the wind over the square
		var a := _t * (0.16 + i * 0.013) + i * 1.9
		var r := 15.0 + i * 5.0
		var at := Vector3(cos(a) * r, 27.0 + i * 1.7 + sin(_t * 0.3 + i) * 1.5, -52.0 + sin(a) * r * 0.8)
		var glide := smoothstep(-0.2, 0.3, sin(_t * 0.7 + i * 2.1))
		_flock.set_instance_transform(BIRDS + i, Transform3D(Basis(Vector3.UP, atan2(sin(a), -cos(a) * 0.8)) * Basis(Vector3.BACK, 0.25) * Basis.from_scale(Vector3.ONE * 2.1), at))
		_flock.set_instance_custom_data(BIRDS + i, Color(1.0, fmod(_t * 15.0 + i, TAU) * glide, 0.0, 1.0))

# --- Paper and dust

func _make_papers() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:  # a sheet with a curl in it
		var a := -0.15 + i * 0.1
		var ya := absf(a) * 0.22
		var yb := absf(a + 0.1) * 0.22
		for q in [[-0.105, a, ya], [0.105, a, ya], [0.105, a + 0.1, yb], [-0.105, a, ya], [0.105, a + 0.1, yb], [-0.105, a + 0.1, yb]]:
			st.set_normal(Vector3.UP); st.set_color(Color(0.72, 0.70, 0.64)); st.add_vertex(Vector3(q[0], q[2], q[1]))
	_litter = _multi(st.commit(), PAPERS)
	for i in PAPERS:
		var lane: float = [0.0, 0.0, -21.5, 21.5][i % 4]
		var at := _d.free_near(Vector3(lane + _rng.randf_range(-4, 4), 0, _rng.randf_range(-92, 3)))
		at.y = _d.ground(at) + 0.02
		var leaf := i % 3 == 0
		_papers.append({at = at, yaw = _rng.randf() * TAU, roll = 0.0, hop = 0.0, lift = _rng.randf_range(0.55, 0.85), size = 0.42 if leaf else 1.0, still = true, moved = true})
		_litter.set_instance_color(i, Color(0.42, 0.27, 0.13) if leaf else Color.WHITE * _rng.randf_range(0.75, 1.1))
		_litter.set_instance_custom_data(i, Color(0, 0, 0, 0))

func _tumble(dt: float) -> void:
	for i in PAPERS:
		var p: Dictionary = _papers[i]
		if gust > p.lift and not _city.indoors(p.at):
			p.still = false
			var v := WIND * (gust - 0.35) * 3.4 + Vector3(sin(_t * 1.1 + i) * 0.5, 0, 0)
			var to: Vector3 = p.at + v * dt
			if to.z > 3.5: to = _d.free_near(Vector3(to.x, 0, _rng.randf_range(-94, -88))); p.hop = 0.0  # another one comes down the street
			if _d.walkable(to): p.at.x = to.x; p.at.z = to.z
			p.roll += dt * v.length() * 3.0; p.yaw += dt * sin(_t * 1.7 + i * 2.0) * 2.0
			p.hop = lerpf(p.hop, absf(sin(p.roll * 0.7)) * gust * 0.45, 1.0 - exp(-dt * 5.0)); p.moved = true
		elif not p.still:  # settles flat
			p.hop = move_toward(p.hop, 0.0, dt * 0.5); p.roll = lerp_angle(p.roll, 0.0, 1.0 - exp(-dt * 6.0)); p.moved = true
			if p.hop < 0.001 and absf(angle_difference(p.roll, 0.0)) < 0.02: p.still = true
		if not p.moved: continue
		p.moved = false
		var y: float = _d.ground(p.at) + 0.02 + p.hop + absf(sin(p.roll)) * 0.12 * p.size
		_litter.set_instance_transform(i, Transform3D(Basis(Vector3.UP, p.yaw) * Basis(Vector3.RIGHT, p.roll) * Basis.from_scale(Vector3.ONE * p.size), Vector3(p.at.x, y, p.at.z)))

## Dust hanging in the air of a closed-up shop.
func _make_dust() -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.011
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.albedo_color = Color(0.95, 0.88, 0.74, 0.35)
	var soft := GradientTexture2D.new()
	soft.gradient = Gradient.new(); soft.gradient.set_color(0, Color.WHITE); soft.gradient.set_color(1, Color(1, 1, 1, 0))
	soft.width = 16; soft.height = 16; soft.fill = GradientTexture2D.FILL_RADIAL; soft.fill_from = Vector2(0.5, 0.5); soft.fill_to = Vector2(0.5, 0.0)
	m.albedo_texture = soft; m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA; m.distance_fade_min_distance = 0.4; m.distance_fade_max_distance = 1.2
	q.material = m
	_dust.mesh = q; _dust.amount = 70; _dust.lifetime = 7.0; _dust.preprocess = 5.0; _dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; _dust.emission_box_extents = Vector3(3.2, 1.1, 3.2)
	_dust.gravity = Vector3(0, -0.004, 0); _dust.direction = Vector3(1, 0.2, 0); _dust.spread = 180.0; _dust.initial_velocity_min = 0.01; _dust.initial_velocity_max = 0.06
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)

# --- Sound

func _make_sounds() -> void:
	if DisplayServer.get_name() == "headless": return
	for n in Sfx.LOOPS: _sfx.loop(n)  # decoded now, not when somebody walks up to one
	for n in ["bed_wind", "bed_city", "bed_room"]:
		var p := AudioStreamPlayer.new()
		p.stream = _sfx.loop(n); p.volume_db = -60.0; add_child(p); p.play(_rng.randf() * 5.0); _beds[n] = p
	_hum("hum_net", _d.relay.at + Vector3.UP * 1.5, 16.0, -23.0, "relay"); _hum("hum_net", _d.core.at + Vector3.UP * 2.0, 24.0, -18.0, "core")
	for i in _d.junctions.size(): _hum("hum_box", _d.junctions[i].at + Vector3.UP, 7.0, -25.0, "junction%d" % i)
	for s in _city.shops:
		_hum("clock", s.clock, 7.0, -22.0)
		if s.lit: _hum("hum_lamp", s.lamp, 6.0, -33.0)
	var radios := _city.shops.filter(func(s): return s.has("radio"))
	if radios: _hum("radio_song", radios[_rng.randi() % radios.size()].radio, 17.0, -13.0)

func _hum(n: String, at: Vector3, reach: float, db: float, key := "") -> void: _hums.append({n = n, at = at, reach = reach, db = db, key = key, player = null})

## A machine that is cut goes quiet.
func hush(key: String) -> void:
	for h in _hums: if h.key == key and key:
		h.reach = 0.0
		if h.player: h.player.queue_free(); h.player = null

func _say(n: String, at: Vector3, db: float, spread := 0.06) -> void:
	plays += 1; _sfx.play_at(n, at, db, spread)

func _around(ear: Vector3, r: float, y: float) -> Vector3:
	var a := _rng.randf() * TAU
	return Vector3(ear.x + cos(a) * r, y, ear.z + sin(a) * r)

func _listen(dt: float, ear: Vector3) -> void:
	if DisplayServer.get_name() == "headless": return
	var out := 1.0 - _inside
	_beds.bed_wind.volume_db = linear_to_db(maxf((0.018 + 0.060 * gust * gust) * lerpf(0.30, 1.0, out), 0.001))
	_beds.bed_wind.pitch_scale = 0.92 + gust * 0.16
	_beds.bed_city.volume_db = linear_to_db(0.055 * lerpf(0.45, 1.0, out)); _beds.bed_room.volume_db = linear_to_db(maxf(0.06 * _inside, 0.001))
	for h in _hums:
		var near: bool = ear.distance_to(h.at) < h.reach
		if near and not h.player:
			var p := AudioStreamPlayer3D.new()
			p.stream = _sfx.loop(h.n); p.unit_size = h.reach * 0.22; p.max_distance = h.reach; p.volume_db = h.db; p.attenuation_filter_cutoff_hz = 20500; p.position = h.at
			add_child(p); p.play(); h.player = p
		elif h.player and ear.distance_to(h.at) > h.reach + 2.0: h.player.queue_free(); h.player = null
	for k in _next: _next[k] -= dt
	if _next.far <= 0.0:  # one voice at a time from the rest of the city, and never the same kind twice running
		_next.far = _rng.randf_range(11.0, 24.0); _far = (_far + _rng.randi_range(1, 2)) % 3
		_say(["dog", "faraway", "speaker"][_far], _around(ear, 60.0, 8.0), [4.0, 5.0, 5.0][_far] - 7.0 * _inside)
	if _next.bird <= 0.0:
		_next.bird = _rng.randf_range(7.0, 17.0)
		var calm: Array = _birds.filter(func(b): return b.state == REST and b.at.distance_to(ear) < 22.0)
		if calm and _rng.randf() < 0.6: _say("coo", calm[_rng.randi() % calm.size()].at, -7.0)
		else: _say("crow", Vector3(_rng.randf_range(-18, 18), 26, -52 + _rng.randf_range(-14, 14)), 3.0)
	if _next.near <= 0.0:
		_next.near = _rng.randf_range(3.5, 8.0)
		if _inside > 0.5: _say("drip" if _rng.randf() < 0.6 else "creak", _around(ear, 4.5, 2.4), -19.0)
		elif gust > 0.55: _say(["flap", "flap", "creak", "paper"][_rng.randi_range(0, 3)], _around(ear, _rng.randf_range(6, 11), 3.0), -13.0 + gust * 5.0)

## What somebody's boots land on.
func underfoot(at: Vector3) -> String:
	if _city.indoors(at): return "tile"
	return "grit" if _city.ruins.any(func(r): return absf(r.x - at.x) < 5.4 and absf(r.z - at.z) < 5.4) else "step"

## For automated tests.
func report() -> Dictionary:
	var kinds := [0, 0, 0]
	for b in _birds: kinds[b.state] += 1
	return {gust = snappedf(gust, 0.01), inside = snappedf(_inside, 0.1), birds = kinds, relay = [_d.relay.at.x, _d.relay.at.z], flocks = [0, 7, 13].map(func(i): return [snappedf(_birds[i].home.x, 0.1), snappedf(_birds[i].home.z, 0.1)]), blowing = _papers.filter(func(p): return not p.still).size(), hums = _hums.filter(func(h): return h.player != null).map(func(h): return h.n), plays = plays, shops = _city.shops.map(func(s): return [s.trade, s.lit, snappedf(s.lamp.x, 0.1), snappedf(s.lamp.z, 0.1)])}
