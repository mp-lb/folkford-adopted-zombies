class_name Viewmodel
extends Node3D
## The rifle and hands in front of the camera. All motion is springs and short key lists, not baked clips.

class Spring:
	var x := Vector3.ZERO
	var v := Vector3.ZERO
	var k: float
	var d: float
	func _init(stiffness: float, damping: float) -> void: k = stiffness; d = damping
	func step(dt: float, target := Vector3.ZERO) -> Vector3:
		var n := maxi(1, ceili(dt / 0.004))
		for i in n:
			v += ((target - x) * k - v * d) * dt / n
			x += v * dt / n
		return x

const HIP := Vector3(0.105, -0.142, -0.285)
const SIGHT := 0.066
const ADS := Vector3(0, -SIGHT, -0.160)
const MUZZLE := Vector3(0, 0, -0.615)
const PORT := Vector3(0.022, 0.006, -0.106)
const AT_MAG := Vector3(0.004, -0.085, 0.215)  # left hand, moved from the handguard to the magazine

var gun := Node3D.new()
var parts := {}
var ads := 0.0
var lowered := 0.0  # sprinting, or the muzzle is against something
var aim_offset := Vector2.ZERO  # free aim: the rifle leads the view a little from the hip
var sway_scale := 1.0
var case_mat: Material
var _kick_pos := Spring.new(420.0, 27.0)
var _kick_rot := Spring.new(330.0, 22.0)
var _lag := Spring.new(170.0, 19.0)
var _step := Spring.new(120.0, 12.0)
var _t := 0.0
var _bob := 0.0
var _bolt := 0.0
var _flash_left := 0.0
var _flash: Array[MeshInstance3D] = []
var _light := OmniLight3D.new()
var warming := false
var _can := MeshInstance3D.new()  # suppressor

func _init(ambient: float) -> void:
	add_child(gun)
	var s: Node3D = load("res://content/rifle/rifle.glb").instantiate()
	var sheet: ShaderMaterial
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		mi.owner = null
		mi.get_parent().remove_child(mi)
		var pivot := Node3D.new()
		gun.add_child(pivot); pivot.add_child(mi)
		parts[String(mi.name)] = pivot
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i).resource_name
			var m: ShaderMaterial
			if mat == "lens":
				m = ShaderMaterial.new(); m.shader = load("res://shaders/reticle.gdshader")
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				if not sheet: sheet = Soldier.painted(mat, ambient)
				m = sheet
			mi.set_surface_override_material(i, m)
		if mi.name != "body": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # the rifle's own shadow is enough
		if mi.name == "casing": case_mat = mi.get_surface_override_material(0)
	s.free()
	parts.casing.visible = false
	var tube := CylinderMesh.new()
	tube.top_radius = 0.019; tube.bottom_radius = 0.019; tube.height = 0.17; tube.radial_segments = 20; tube.rings = 1
	var tm: ShaderMaterial = Street.surface(load("res://shaders/actor.gdshader"), "dark")
	tm.set_shader_parameter("probe_tex", Street.tex("res://content/street/lm_probe.png")); tm.set_shader_parameter("ambient", ambient); tm.set_shader_parameter("tint", Color(0.16, 0.165, 0.17))
	_can.mesh = tube; _can.material_override = tm; _can.rotation.x = PI / 2; _can.position = MUZZLE + Vector3(0, 0, -0.055); _can.visible = false
	gun.add_child(_can)
	for i in 3:
		var f := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.24, 0.24) if i == 0 else Vector2(0.36, 0.13)
		var fm := ShaderMaterial.new()
		fm.shader = load("res://shaders/flash.gdshader"); fm.set_shader_parameter("star", 1.0 if i == 0 else 0.0)
		q.material = fm; f.mesh = q; f.visible = false
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.position = MUZZLE + Vector3(0, 0, -0.02 if i == 0 else -0.13)
		if i: f.rotation = Vector3(0, PI / 2, 0) if i == 1 else Vector3(PI / 2, 0, PI / 2)
		gun.add_child(f); _flash.append(f)
	_light.light_color = Color(1.0, 0.72, 0.42); _light.omni_range = 7.0; _light.light_energy = 0.0
	_light.position = MUZZLE + Vector3(0, 0.02, -0.15)
	gun.add_child(_light)

func case_mesh() -> Mesh: return (parts.casing.get_child(0) as MeshInstance3D).mesh

## Everything that needs to know the light around it.
func materials() -> Array:
	var out := [_can.material_override]
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false): for i in mi.get_surface_override_material_count(): out.append(mi.get_surface_override_material(i))
	return out.filter(func(m): return m)

func suppress(on: bool) -> void: _can.visible = on

func shot(steady: float) -> void:
	var a := lerpf(1.0, 0.62, ads) * steady
	_kick_pos.v += Vector3(randf_range(-0.05, 0.05), randf_range(0.0, 0.10), 0.98) * a
	_kick_rot.v += Vector3(randf_range(0.42, 0.56), randf_range(-0.24, 0.24), randf_range(-0.75, 0.75)) * a * lerpf(1.35, 0.55, ads)
	_bolt = 1.0
	_flash_left = 0.0 if _can.visible else 0.034
	for f in _flash:
		(f.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("seed", randf() * 6.0)
		f.scale = Vector3.ONE * randf_range(0.75, 1.25)
	_flash[0].rotation.z = randf() * TAU

func jolt(pos: Vector3, rot: Vector3) -> void:
	_kick_pos.v += pos
	_kick_rot.v += rot

func footfall(side: float, speed: float) -> void: _step.v += Vector3(side * 0.03, -0.055, 0.0) * speed * lerpf(1.0, 0.35, ads)

## c: aim, low, speed, look (mouse movement, radians), steady (0 best), rifle
func update(dt: float, c: Dictionary) -> void:
	_t += dt
	var busy: bool = c.rifle.action != ""
	var want := 1.0 if c.aim and not c.low and not busy else 0.0
	ads = move_toward(ads, want, dt / (0.24 if want else 0.19))
	lowered = move_toward(lowered, 1.0 if c.low and not busy else 0.0, dt / 0.20)
	var a := smoothstep(0.0, 1.0, ads)
	var low := smoothstep(0.0, 1.0, lowered)
	var look: Vector2 = c.look
	aim_offset = (aim_offset + look * 0.38 * (1.0 - a)).clamp(Vector2(-0.062, -0.045), Vector2(0.062, 0.045))
	aim_offset *= exp(-dt * lerpf(0.55, 14.0, maxf(a, low)))
	var inertia := _lag.step(dt, Vector3(-look.y, -look.x, look.x * 0.8) / maxf(dt, 0.001) * lerpf(0.011, 0.0045, a))
	# Breathing drift: slow, uneven, and never quite still
	sway_scale = lerpf(sway_scale, c.steady, 1.0 - exp(-dt * 5.0))
	var s := sway_scale * lerpf(0.0085, 0.0034, a)
	var drift := Vector3(sin(_t * 1.13) * 0.8 + sin(_t * 2.71 + 1.0) * 0.35, sin(_t * 0.83 + 2.0) * 0.9 + sin(_t * 1.97) * 0.4, sin(_t * 0.7) * 0.6) * s
	_bob += dt * c.speed * 2.0
	var bob: float = minf(c.speed, 5.5) * lerpf(1.0, 0.25, a) * lerpf(1.0, 1.7, low)
	var pos := HIP.lerp(ADS, a) + Vector3(0, 0.012, -0.02) * sin(a * PI)
	pos += Vector3(sin(_bob) * 0.0040, -absf(cos(_bob)) * 0.0042, 0) * bob + _step.step(dt)
	pos += Vector3(-0.045, -0.055, 0.07) * low + _kick_pos.step(dt)
	var rot := drift + inertia + Vector3(aim_offset.y, aim_offset.x, 0) + _kick_rot.step(dt)
	rot += Vector3(-0.42, 0.62, 0.20) * low + Vector3(0, 0, -0.05) * (1.0 - a) + Vector3(0, sin(_bob) * 0.0025, sin(_bob) * 0.004) * bob
	var act := _action(c.rifle)
	gun.position = pos + act[0]
	gun.rotation = rot + act[1]
	parts.hand_l.position = act[2]; parts.hand_l.rotation = act[3]
	parts.mag.position = act[4]; parts.mag.visible = act[5]
	# The bolt snaps back, then returns. It locks open on an empty rifle.
	_bolt = move_toward(_bolt, 0.0, dt / 0.055)
	var open := 1.0 if not c.rifle.chamber and c.rifle.mag <= 0 else 0.0
	if c.rifle.action == "reload" and c.rifle.empty_start and c.rifle.t < c.rifle.timing().bolt: open = 1.0
	parts.bolt.position.z = maxf(sin(_bolt * PI) * 0.055, open * 0.050)
	_flash_left -= dt
	for f in _flash: f.visible = _flash_left > 0.0 or warming
	parts.casing.visible = warming
	_light.light_energy = 3.2 if _flash_left > 0.0 else 0.01 if warming else 0.0
	_light.omni_range = 80.0 if warming else 7.0

static func _key(t: float, keys: Array) -> Vector3:
	for i in range(1, keys.size()):
		if t <= keys[i][0]: return keys[i - 1][1].lerp(keys[i][1], smoothstep(keys[i - 1][0], keys[i][0], t))
	return keys[-1][1]

## Offsets for the current action: gun position and turn, left hand position and turn, magazine, and whether it shows.
func _action(r: Rifle) -> Array:
	var o := Vector3.ZERO
	var t := r.t
	var k := r.timing()
	if r.action == "check":
		var tilt := Vector3(0.22, 0.30, -0.52)
		var pull := AT_MAG + Vector3(0, -0.052, 0.006)
		var hand := _key(t, [[0, o], [0.30, AT_MAG], [k.out, AT_MAG], [0.55, pull], [0.95, pull], [k.inn, AT_MAG], [1.24, AT_MAG], [k.end, o]])
		return [_key(t, [[0, o], [0.4, Vector3(-0.045, 0.055, 0.03)], [1.15, Vector3(-0.045, 0.055, 0.03)], [k.end, o]]), _key(t, [[0, o], [0.4, tilt], [1.15, tilt], [k.end, o]]), hand, _key(t, [[0, o], [0.3, Vector3(-0.3, 0, 0)], [1.24, Vector3(-0.3, 0, 0)], [k.end, o]]), hand - AT_MAG if t > k.out and t < k.inn else o, true]
	if r.action == "refill":
		var g := _key(t, [[0, o], [0.3, Vector3(0.02, -0.09, 0.03)], [0.8, Vector3(0.02, -0.09, 0.03)], [k.end, o]])
		return [g, _key(t, [[0, o], [0.3, Vector3(-0.25, 0.2, 0.2)], [0.8, Vector3(-0.25, 0.2, 0.2)], [k.end, o]]), _key(t, [[0, o], [0.25, Vector3(-0.1, -0.35, 0.2)], [0.85, Vector3(-0.1, -0.35, 0.2)], [k.end, o]]), o, o, true]
	if r.action != "reload": return [o, o, o, o, o, true]
	var gone := AT_MAG + Vector3(-0.09, -0.40, 0.12)
	var near := AT_MAG + Vector3(-0.012, -0.085, 0.022)
	var up := Vector3(-0.035, 0.050, 0.035)
	var turn := Vector3(0.20, 0.13, -0.34)
	var mid: float = lerpf(k.out, k.inn, 0.45)
	var hk := [[0, o], [k.out - 0.10, AT_MAG], [k.out, AT_MAG], [k.out + 0.24, gone], [mid + 0.06, gone], [k.inn - 0.13, near], [k.inn, AT_MAG], [k.inn + 0.10, AT_MAG]]
	if r.fast: hk = [[0, o], [k.out + 0.16, gone], [mid, gone], [k.inn - 0.12, near], [k.inn, AT_MAG], [k.inn + 0.08, AT_MAG]]
	var gk := [[0, o], [k.out - 0.08, up], [k.out, up + Vector3(0, 0.004, 0)], [k.out + 0.09, up + Vector3(0, -0.012, 0)], [k.out + 0.25, up], [k.inn - 0.05, up], [k.inn + 0.04, up + Vector3(0, 0.020, 0)], [k.inn + 0.17, up]]
	var tk := [[0, o], [k.out - 0.08, turn], [k.inn - 0.1, turn + Vector3(0.05, 0, -0.05)], [k.inn + 0.04, turn + Vector3(-0.05, 0, 0.03)], [k.inn + 0.17, turn]]
	if k.has("bolt"):
		var slap := Vector3(-0.030, 0.012, 0.262)
		hk += [[k.bolt - 0.06, slap], [k.bolt, slap + Vector3(0.014, 0, 0)], [k.bolt + 0.05, slap]]
		gk += [[k.bolt - 0.02, up], [k.bolt + 0.05, up + Vector3(0.010, -0.006, -0.012)]]
		tk += [[k.bolt - 0.02, turn], [k.bolt + 0.05, turn * 0.8]]
	hk.append([k.end, o]); gk.append([k.end, o]); tk.append([k.end, o])
	var hand := _key(t, hk)
	var mag := o
	var show := true
	if t >= k.out and t < k.inn:
		if r.fast and t < mid:
			var f: float = t - k.out
			mag = Vector3(-0.05 * f, -0.3 * f - 4.9 * f * f, 0.03 * f)
			show = f < 0.32
		else: mag = hand - AT_MAG
	return [_key(t, gk), _key(t, tk), hand, _key(t, [[0, o], [k.out, Vector3(-0.35, 0, 0)], [k.inn, Vector3(-0.35, 0, 0)], [k.end, o]]), mag, show]
