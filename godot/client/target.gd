class_name Target
extends StaticBody3D
## Steel that rings and swings, or a pop-up that falls after two body hits or one to the head.

signal struck(t: Target, head: bool)
signal fell(t: Target)
var steel := false
var up := true
var hits := 0
var _pivot := Node3D.new()
var _angle := 0.0
var _spin := 0.0
var _shapes: Array[CollisionShape3D] = []
var _marks: Array[MeshInstance3D] = []
static var _mark_mat: StandardMaterial3D

func _init(is_steel: bool, colour: Color, scale_ := 1.0) -> void:
	steel = is_steel
	collision_layer = 4; collision_mask = 0
	add_child(_pivot)
	var m := StandardMaterial3D.new()
	m.albedo_color = colour; m.roughness = 0.45 if steel else 0.8; m.metallic = 0.3 if steel else 0.0
	var blocks := [[Vector3(0, 1.12, 0), Vector3(0.46, 0.74, 0.03)], [Vector3(0, 1.62, 0), Vector3(0.20, 0.25, 0.03)]]
	if scale_ < 0.6: blocks = [[Vector3(0, 1.2, 0), Vector3(0.3, 0.3, 0.03)]]
	for b in blocks:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[1]; bm.material = m; mi.mesh = bm; mi.position = b[0]
		_pivot.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b[1] + Vector3(0, 0, 0.02); cs.shape = bs; cs.position = b[0]
		add_child(cs); _shapes.append(cs)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.05, 0.8 if scale_ >= 0.6 else 1.1, 0.03); post.mesh = pm; post.position.y = pm.size.y / 2
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color(0.16, 0.16, 0.17); pm.material = dark
	_pivot.add_child(post)

func set_up(v: bool) -> void:
	up = v; hits = 0
	for s in _shapes: s.set_deferred("disabled", not v)

func take(at: Vector3) -> void:
	var p := to_local(at)
	var head := p.y > 1.5
	_mark(p)
	struck.emit(self, head)
	if steel: _spin += 5.5; return
	hits += 2 if head else 1
	if hits >= 2 and up: set_up(false); fell.emit(self)

func _mark(p: Vector3) -> void:
	if not _mark_mat:
		_mark_mat = StandardMaterial3D.new()
		_mark_mat.albedo_texture = Effects._hole_tex(); _mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if _marks.size() < 14:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 0.06; q.material = _mark_mat; mi.mesh = q
		_pivot.add_child(mi); _marks.append(mi)
	else: _marks.append(_marks.pop_front())
	_marks[-1].position = Vector3(p.x, p.y, 0.019)

func clear_marks() -> void:
	for m in _marks: m.queue_free()
	_marks.clear()

func _process(dt: float) -> void:
	if steel:
		dt = minf(dt, 0.03)
		_spin += (-_angle * 90.0 - _spin * 3.0) * dt; _angle += _spin * dt
		_pivot.position.y = 1.55 * (1.0 - cos(_angle)); _pivot.position.z = sin(_angle) * 0.35; _pivot.rotation.x = -_angle * 0.6
	else:
		_angle = move_toward(_angle, 0.0 if up else 1.54, dt * 7.5)
		_pivot.rotation.x = -_angle
