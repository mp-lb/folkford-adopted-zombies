class_name SentryView
extends Node3D
## Shows a sentry gun. Its eye goes from white to red as it locks on, and goes dark when it is out.

var sentry: Sentry
var sfx: Sfx
var _head := Node3D.new()
var _eye := ShaderMaterial.new()
var _flash := MeshInstance3D.new()
var _flash_t := 0.0
var _was := 0.0
var _whirr := 0.0
static var _solid := {}  # base and head, as shapes

func _init(sounds: Sfx) -> void:
	sfx = sounds
	var n: Node3D = load("res://content/sentry/sentry.glb").instantiate()
	_eye.shader = load("res://shaders/glow.gdshader")
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i).resource_name
			mi.set_surface_override_material(i, _eye if mat == "glow" else Soldier._mat(mat, false))
		if not _solid.has(String(mi.name)): _solid[String(mi.name)] = Fitted.concave(mi.mesh)
		mi.owner = null; mi.get_parent().remove_child(mi)
		if mi.name == "head": _head.add_child(mi); mi.position = Vector3.ZERO
		else: add_child(mi)
	n.free()
	_head.position.y = Sentry.HEAD; add_child(_head)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.6
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/flash.gdshader")
	q.material = m; _flash.mesh = q; _flash.position = Vector3(0, -0.03, -0.9); _flash.visible = false
	_head.add_child(_flash)

func wear(s: Sentry) -> void: sentry = s; visible = true; position = s.pos; _was = 0.0; s.fit(_solid.base, _solid.head)
func flash() -> void: _flash_t = 0.045; _flash.scale = Vector3.ONE * randf_range(0.7, 1.3); _flash.rotation.z = randf() * TAU

func update(dt: float) -> void:
	_flash_t -= dt; _flash.visible = _flash_t > 0.0; _whirr -= dt
	_head.rotation = Vector3(sentry.pitch, sentry.yaw, 0); sentry.head.rotation = _head.rotation
	if sentry.on and sentry.lock > 0.05 and _was <= 0.05 and _whirr <= 0.0: _whirr = 1.5; sfx.play_at("servo", position + Vector3.UP, 4.0)
	_was = sentry.lock
	_eye.set_shader_parameter("tint", Vector3(0.55, 0.85, 1.0).lerp(Vector3(1.0, 0.06, 0.02), sentry.lock))
	_eye.set_shader_parameter("power", 3.0 + sentry.lock * 5.0 if sentry.on else 0.02)
