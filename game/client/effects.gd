class_name Effects
extends Node3D
## Bullet holes, blood, dust, sparks, tracers and spent cases. Everything is pooled.

const HOLES := 128
const STAINS := 256  # blood on walls and ground. The oldest makes way
var sfx: Sfx
var hole_mat := ShaderMaterial.new()
var _holes := MultiMeshInstance3D.new()
var _n := 0
var _puffs: Array[CPUParticles3D] = []
var _sparks: Array[CPUParticles3D] = []
var _p := 0
var _chips: Array[CPUParticles3D] = []
var _k := 0
var _hole_at := PackedVector3Array()
var _stain_at := PackedVector3Array()
var stain_mat := ShaderMaterial.new()
var _stains := MultiMeshInstance3D.new()
var _s := 0
var _mists: Array[CPUParticles3D] = []
var _m := 0
var _drops: Array[CPUParticles3D] = []
var _d := 0
var _q := 0
var _tracers: Array[Dictionary] = []
var _cases: Array[Dictionary] = []
var _c := 0

func _ready() -> void:
	_marks(_holes, hole_mat, _hole_tex(), 0.075, HOLES)
	_marks(_stains, stain_mat, _stain_tex(), 1.0, STAINS)
	for i in 8:
		_puffs.append(_burst(12, Color(0.62, 0.60, 0.56, 0.5), 0.10, 1.9, 0.55, -1.2, true))
		_sparks.append(_burst(9, Color(4.0, 2.2, 0.8), 0.011, 6.5, 0.22, -9.0, false))
	for i in 5: _chips.append(_burst(14, Color(0.40, 0.31, 0.21), 0.028, 4.2, 0.7, -9.8, false))
	_hole_at.resize(HOLES); _hole_at.fill(Vector3.INF); _stain_at.resize(STAINS); _stain_at.fill(Vector3.INF)
	for i in 10: _mists.append(_burst(20, Color(0.26, 0.025, 0.02, 0.8), 0.10, 2.8, 0.5, -3.5, true))
	for i in 5: _drops.append(_burst(26, Color(0.22, 0.012, 0.01), 0.022, 4.8, 0.6, -9.8, false))
	for i in 9:
		var t := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.018, 0.018, 1.0)
		var tm := StandardMaterial3D.new()
		tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tm.albedo_color = Color(4.0, 1.9, 0.7)
		tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		b.material = tm; t.mesh = b; t.visible = false
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)
		_tracers.append({node = t, bullet = {}, from = Vector3.ZERO})

## Many flat marks, drawn in one go. They start out unseen.
func _marks(to: MultiMeshInstance3D, m: ShaderMaterial, tex: Texture2D, size: float, count: int) -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	m.shader = load("res://shaders/hole.gdshader"); m.set_shader_parameter("albedo_tex", tex)
	q.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q; mm.instance_count = count
	for i in count: mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	to.multimesh = mm
	to.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 60, 400))
	add_child(to)

## A ragged blot with droplets flung around it.
static func _stain_tex() -> ImageTexture:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var blots := []
	for i in 26:
		var far := rng.randf_range(0.25, 0.88)
		blots.append([Vector2.from_angle(rng.randf() * TAU) * far, rng.randf_range(0.03, 0.11) * (1.25 - far)])
	var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := (Vector2(x, y) - Vector2(31.5, 31.5)) / 32.0
			var a := p.angle()
			var edge := 0.34 + 0.07 * sin(a * 3.0 + 1.0) + 0.05 * sin(a * 7.0) + 0.04 * sin(a * 13.0 + 2.0)
			var wet := 1.0 - smoothstep(edge - 0.05, edge + 0.03, p.length())
			for b in blots: wet = maxf(wet, 1.0 - smoothstep(b[1] * 0.7, b[1] * 1.2, p.distance_to(b[0])))
			im.set_pixel(x, y, Color(0.24, 0.018, 0.014, wet * 0.9))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

static func _hole_tex() -> ImageTexture:
	var im := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var p := (Vector2(x, y) - Vector2(15.5, 15.5)) / 16.0
			var r := p.length() * (1.0 + 0.22 * sin(p.angle() * 5.0) + 0.12 * sin(p.angle() * 11.0 + 1.0))
			var core := 1.0 - smoothstep(0.20, 0.30, r)
			var chip := (1.0 - smoothstep(0.45, 0.85, r)) * 0.75
			im.set_pixel(x, y, Color(0.74, 0.72, 0.68, chip).lerp(Color(0.05, 0.05, 0.05, 1.0), core))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _burst(n: int, col: Color, size: float, speed: float, life: float, grav: float, soft: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false; p.one_shot = true; p.explosiveness = 0.95; p.amount = n; p.lifetime = life
	p.direction = Vector3.FORWARD; p.spread = 32.0 if soft else 55.0
	p.initial_velocity_min = speed * 0.3; p.initial_velocity_max = speed
	p.gravity = Vector3(0, grav, 0); p.damping_min = 3.0 if soft else 0.0; p.damping_max = 5.0 if soft else 0.0
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if soft:
		var g := GradientTexture2D.new()
		g.fill = GradientTexture2D.FILL_RADIAL; g.fill_from = Vector2(0.5, 0.5); g.fill_to = Vector2(1.0, 0.5); g.width = 32; g.height = 32
		g.gradient = Gradient.new(); g.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		m.albedo_texture = g
		p.scale_amount_min = 0.6; p.scale_amount_max = 2.4
		var c := Curve.new(); c.add_point(Vector2(0, 0.3)); c.add_point(Vector2(1, 1)); p.scale_amount_curve = c
	q.material = m; p.mesh = q
	var r := Gradient.new()
	r.colors = PackedColorArray([col, Color(col, 0.0)])
	p.color_ramp = r
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func impact(at: Vector3, n: Vector3, metal: bool, mark := true) -> void:
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT
	if mark:
		var b := Basis.looking_at(-n, up).rotated(n, randf() * TAU).scaled(Vector3.ONE * randf_range(0.8, 1.25))
		_holes.multimesh.set_instance_transform(_n, Transform3D(b, at + n * 0.004)); _hole_at[_n] = at
		_n = (_n + 1) % HOLES
	var e: CPUParticles3D
	if metal: e = _sparks[_q]; _q = (_q + 1) % _sparks.size()
	else: e = _puffs[_p]; _p = (_p + 1) % _puffs.size()
	e.look_at_from_position(at + n * 0.02, at + n, up)
	e.restart()

## Bits of wood that fly from where a bullet struck.
func splinter(at: Vector3, n: Vector3) -> void: _spray(_chips[_k], at, n); _k = (_k + 1) % _chips.size()

## Removes the marks in a box, because what they were on has gone.
func lift(place: Transform3D, box: AABB) -> void:
	var back := place.affine_inverse()
	for m in [[_holes, _hole_at], [_stains, _stain_at]]:
		for i in m[1].size():
			if m[1][i] != Vector3.INF and box.has_point(back * m[1][i]): m[0].multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))

## Blood from where a bullet went in, more of it out of the far side, and stains on whatever is behind and below.
## Without a direction nothing is stained.
func wound(at: Vector3, n: Vector3, along := Vector3.ZERO, deadly := false) -> void:
	_spray(_mists[_m], at, n); _m = (_m + 1) % _mists.size()
	var out := along if along else -n
	_spray(_mists[_m], at + out * 0.25, out); _m = (_m + 1) % _mists.size()
	_spray(_drops[_d], at + out * 0.25, out); _d = (_d + 1) % _drops.size()
	if not along: return
	for i in 9 if deadly else 5:
		var to := (along + Vector3(randfn(0, 0.22), randfn(-0.10, 0.20), randfn(0, 0.22))).normalized() * 4.5
		_stain(at, to, randf_range(0.14, 0.60 if deadly else 0.42))
	for i in 5 if deadly else 3:
		_stain(at, Vector3(randfn(0, 0.3), -1.0, randfn(0, 0.3)) * 2.5, randf_range(0.10, 0.45 if deadly else 0.28))

func _spray(e: CPUParticles3D, at: Vector3, to: Vector3) -> void:
	e.look_at_from_position(at, at + to, Vector3.UP if absf(to.y) < 0.95 else Vector3.RIGHT)
	e.restart()

func _stain(from: Vector3, way: Vector3, size: float) -> void:
	var space := get_world_3d().direct_space_state
	var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way, Yard.SHOTS))
	if not r or r.normal == Vector3.ZERO: return
	var n: Vector3 = r.normal
	var b := Basis.looking_at(-n, Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).rotated(n, randf() * TAU)
	# Nothing may hang in the air past an edge: smaller, or not at all.
	for t in 3:
		var held := true
		for c in [Vector3(1, 1, 0), Vector3(-1, 1, 0), Vector3(1, -1, 0), Vector3(-1, -1, 0)]:
			var p: Vector3 = r.position + b * c * size * 0.42
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(p + n * 0.04, p - n * 0.04, Yard.SHOTS)).is_empty(): held = false; break
		if held:
			_stains.multimesh.set_instance_transform(_s, Transform3D(b.scaled(Vector3.ONE * size), r.position + n * 0.006)); _stain_at[_s] = r.position
			_s = (_s + 1) % STAINS
			return
		size *= 0.5

## For a new place, where the old stains would hang in the air.
func clean() -> void:
	for i in STAINS: _stains.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_s = 0

func tracer(bullet: Dictionary, from: Vector3) -> void:
	for t in _tracers:
		if not t.node.visible:
			t.bullet = bullet; t.from = from; t.born = bullet.age; return

## Draws one of everything in view, so the browser compiles the shaders before the first shot needs them.
func warm(cam: Camera3D) -> void:
	var at := cam.global_transform * Vector3(0, 0, -1.5)
	splinter(at, cam.global_basis.z)
	for metal in [true, false]: impact(at, cam.global_basis.z, metal, metal)
	_stains.multimesh.set_instance_transform(0, Transform3D(cam.global_basis.scaled(Vector3.ONE * 0.1), at))
	for t in _tracers: t.node.position = at; t.node.visible = true; t.node.scale = Vector3.ONE * 0.1

func cool() -> void:
	for t in _tracers: t.node.visible = false
	_holes.multimesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_n = 0
	clean()

func eject(xf: Transform3D, vel: Vector3, mesh: Mesh, mat: Material) -> void:
	if _cases.size() < 24:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh; mi.set_surface_override_material(0, mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_cases.append({node = mi})
	var c := _cases[_c % _cases.size()] if _cases.size() == 24 else _cases[-1]
	_c += 1
	var q := PhysicsRayQueryParameters3D.create(xf.origin, xf.origin + Vector3.DOWN * 4.0, Yard.WALKS)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	c.floor = r.position.y + 0.006 if r else -100.0
	c.vel = vel; c.spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(18, 34); c.left = 3
	c.node.global_transform = xf

func _process(dt: float) -> void:
	for c in _cases:
		if c.left <= 0: continue
		var n: MeshInstance3D = c.node
		c.vel.y -= 9.81 * dt
		n.global_position += c.vel * dt
		n.global_basis = Basis(c.spin.normalized(), c.spin.length() * dt) * n.global_basis
		if n.global_position.y < c.floor and c.vel.y < 0.0:
			if c.left == 3: sfx.play_at("casing", n.global_position, -6.0, 0.08)
			n.global_position.y = c.floor
			c.vel = Vector3(c.vel.x * 0.5, -c.vel.y * 0.35, c.vel.z * 0.5); c.spin *= 0.5; c.left -= 1
	for t in _tracers:
		if not t.bullet: continue
		var n: MeshInstance3D = t.node
		var b: Dictionary = t.bullet
		if n.visible and b.age == t.get("seen", -1.0) and b.age > 0.0 and Time.get_ticks_msec() - t.at > 40:
			n.visible = false; t.bullet = {}; continue
		if b.age != t.get("seen", -1.0): t.at = Time.get_ticks_msec()
		t.seen = b.age
		var d: Vector3 = b.vel.normalized()
		var length := minf(b.pos.distance_to(t.from) * 0.6, 9.0)
		if length < 1.0: n.visible = true; n.scale = Vector3.ZERO; continue
		n.visible = true
		n.look_at_from_position(b.pos - d * length * 0.5, b.pos, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
		n.scale = Vector3(1, 1, length)
