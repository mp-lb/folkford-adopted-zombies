class_name Soldier
extends Node3D
## Visuals only. Walk speed follows how far the body actually moved.

const LIGHTER := 0.35  # how soon lighter versions of the body take over: half the triangles from 9 m, a quarter from about 35 m
static var _mats := {}
static var ambient := -1.0  # set by maps without baked light
var _anim: AnimationPlayer
var _clip := ""
var _last := Vector3.INF

func _init(friendly := false) -> void:
	var s: Node3D = load("res://content/soldier/soldier.glb").instantiate()
	add_child(s)
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		# A plain stand-in casts the shadow, for a tenth of the triangles.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if mi.name == "shadow" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.name != "shadow": mi.lod_bias = LIGHTER
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _mat(mi.mesh.surface_get_material(i).resource_name, friendly))
	_anim = s.find_children("*", "AnimationPlayer", true, false)[0]
	_clip = _anim.get_animation_list()[0]
	_anim.get_animation(_clip).loop_mode = Animation.LOOP_LINEAR
	_anim.play(_clip)
	_anim.seek(randf() * 1.0)

static func _mat(mat: String, friendly: bool) -> ShaderMaterial:
	var key := mat + str(friendly) + str(ambient)
	if not _mats.has(key):
		var m: ShaderMaterial
		if mat == "glow":
			m = ShaderMaterial.new(); m.shader = load("res://shaders/glow.gdshader")
			if friendly: m.set_shader_parameter("tint", Vector3(1.0, 0.45, 0.12))
		else:
			m = painted(mat, ambient)
			if friendly: m.set_shader_parameter("tint", Color(0.85, 0.42, 0.18)); m.set_shader_parameter("lamp", Vector3(3.0, 1.35, 0.36))
		_mats[key] = m
	return _mats[key]

## Every figure and weapon has one painted sheet of its own, made by art/scripts/actor.py.
static func painted(n: String, light: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/figure.gdshader")
	for t in [["albedo_tex", "a"], ["normal_tex", "n"], ["orm_tex", "o"]]: m.set_shader_parameter(t[0], load("res://content/%s/%s_%s.png" % [n, n, t[1]]))
	m.set_shader_parameter("pano_tex", Street.tex("res://content/street/pano.png")); m.set_shader_parameter("probe_tex", Street.tex("res://content/street/lm_probe.png")); m.set_shader_parameter("ambient", light)
	return m

## Hands the skeleton over to code.
func freeze() -> void: _anim.stop(); _anim.active = false

func pose(p: Vector3, yaw: float, delta: float) -> void:
	if _last != Vector3.INF and delta > 0.0:
		var v := (p - _last).length() / delta
		_anim.speed_scale = lerpf(_anim.speed_scale, clampf(v / 1.35, 0.0, 2.6), 0.2)
	_last = p
	position = p
	rotation.y = yaw
