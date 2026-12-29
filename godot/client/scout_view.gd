class_name ScoutView
extends Node3D
## Shows the drone. Its eye goes from white to red as it locks on.

var scout: Scout
var sfx: Sfx
var _rotors: Array[Node3D] = []
var _eye := ShaderMaterial.new()
var _hum := AudioStreamPlayer3D.new()
var _beep := 0.0
var _drop := Vector3.ZERO
var _floor := 0.1

func _init(sounds: Sfx) -> void:
	sfx = sounds
	var n: Node3D = load("res://content/drone/drone.glb").instantiate()
	_eye.shader = load("res://shaders/glow.gdshader")
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i).resource_name
			mi.set_surface_override_material(i, _eye if mat == "glow" else Soldier._mat(mat, false))
		if mi.name == "rotor":
			for p in [Vector3(-0.27, 0.05, -0.25), Vector3(0.27, 0.05, -0.25), Vector3(-0.27, 0.05, 0.25), Vector3(0.27, 0.05, 0.25)]:
				var r: MeshInstance3D = mi.duplicate()
				r.position = p; add_child(r); _rotors.append(r)
			mi.visible = false
	add_child(n)
	var w: AudioStreamWAV = load("res://content/audio/drone.wav").duplicate()
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_begin = 0; w.loop_end = roundi(w.get_length() * w.mix_rate)
	_hum.stream = w; _hum.unit_size = 5.0; _hum.max_distance = 70.0; _hum.volume_db = -3.0
	add_child(_hum)

func wear(s: Scout) -> void:
	scout = s; visible = true; _drop = Vector3.ZERO; _beep = 0.0
	position = s.pos; rotation = Vector3.ZERO
	_hum.play()

func rest() -> void: visible = false; _hum.stop(); scout = null

func update(dt: float) -> void:
	if scout.hp > 0:
		position = scout.was.lerp(scout.pos, Engine.get_physics_interpolation_fraction())  # exactly where it can be hit
		var v := Basis(Vector3.UP, -scout.yaw) * scout.vel
		rotation = Vector3(lerpf(rotation.x, v.z * 0.07, dt * 6.0), lerp_angle(rotation.y, scout.yaw, dt * 8.0), lerpf(rotation.z, -v.x * 0.07, dt * 6.0))
		for i in _rotors.size(): _rotors[i].rotation.y += dt * (47.0 if i % 3 == 0 else -47.0)
		_hum.pitch_scale = 1.0 + minf(scout.vel.length(), 5.0) * 0.03
		_eye.set_shader_parameter("tint", Vector3(0.55, 0.85, 1.0).lerp(Vector3(1.0, 0.06, 0.02), scout.lock))
		_eye.set_shader_parameter("power", 3.0 + scout.lock * 5.0)
		_beep -= dt
		if scout.lock > 0.05 and _beep <= 0.0: _beep = lerpf(0.42, 0.10, scout.lock) if not scout.marked else 0.9; sfx.play_at("lock", position, -2.0, 0.0, 0.8 + scout.lock * 0.4)
	elif position.y > _floor:
		if _drop == Vector3.ZERO: _hum.stop(); _drop = scout.vel * 0.6 + Vector3.UP; _eye.set_shader_parameter("power", 0.0)
		_drop.y -= 9.8 * dt; position += _drop * dt
		rotation += Vector3(5.0, 8.0, 3.0) * dt
		if position.y <= _floor: position.y = _floor; rotation = Vector3(0.5, rotation.y, 2.6); sfx.play_at("fall", position, 3.0, 0.05, 1.5); sfx.play_at("steel", position, -8.0, 0.05, 0.7)
