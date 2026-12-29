class_name Stall
extends Node3D
## A market stall that bullets take apart. Hits knock its goods off, and enough of them bring it down. The wreck is no longer cover, for anyone.

signal fell(stall: Stall)
const HEALTH := 8  # bullets until it comes down
const LAYER := 64  # its pieces only meet each other and what people walk on
const NEAR := 0.13  # metres around a bullet within which goods always fly off
const SHAKE := 0.32  # and within which they may
const REST := 4.0  # seconds until loose pieces stop moving and are drawn as one
## Where long pieces break: the axis, then the places along it.
const CUTS := {top = [0, [-0.41, 0.37]], awning = [0, [-0.48, 0.24]], post = [1, [1.13]], cloth = [0, [0.18]], hem = [0, [-0.24, 0.48]]}

static var _parts := []  # {surface, index, faces, mesh, mid, size, goods, kind: cloth, hem, awning, post, top or nothing}
static var _arrays := []  # per surface, everything but the index
static var _mats := []

var piece: Dictionary
var hits := 0
var broken := false
var _model: MeshInstance3D
var _shape := ConcavePolygonShape3D.new()
var _body: StaticBody3D
var _left := []  # numbers of the parts still in place
var _loose: Array[RigidBody3D] = []
var _wreck: MeshInstance3D
var _t := 0.0

func _init(p: Dictionary, model: MeshInstance3D) -> void:
	piece = p; _model = model; _body = p.shot
	_split(model.mesh)
	transform = model.transform; _left = range(_parts.size())
	_body.set_meta("stall", self)
	set_process(false)

## Takes a bullet. Returns the marks' boxes, in the stall's own space, that no longer have anything to stick to.
func hit(at: Vector3, along: Vector3) -> Array[AABB]:
	var bare: Array[AABB] = []
	if broken: return bare
	hits += 1
	var here := transform.affine_inverse() * at
	if hits >= HEALTH:
		_fall(here, along)
		bare.append(_model.mesh.get_aabb().grow(0.1))
		return bare
	var off := []
	for i in _left:
		var q: Dictionary = _parts[i]
		var d: float = q.mid.distance_to(here)
		if q.goods and (d < NEAR or d < SHAKE and randf() < 0.3): off.append(i); bare.append(AABB(q.mid - q.size / 2, q.size).grow(0.02))
	if off:
		for i in off:
			_left.erase(i)
			_drop(i, along * randf_range(1.0, 2.6) + Vector3(randf_range(-0.8, 0.8), randf_range(0.8, 2.4), randf_range(-0.8, 0.8)))
		_redraw()
	return bare

func _fall(here: Vector3, along: Vector3) -> void:
	broken = true
	_body.collision_layer = 0; _body.queue_free(); _model.visible = false
	for i in _left:
		var q: Dictionary = _parts[i]
		var push := clampf(1.3 - q.mid.distance_to(here), 0.15, 1.0)
		_drop(i, along * push * 2.2 + Vector3(randf_range(-0.7, 0.7), randf_range(0.0, 1.0) * push, randf_range(-0.7, 0.7)))
	_left.clear()
	fell.emit(self)

## Lets go of one part.
func _drop(i: int, pace: Vector3) -> void:
	var q: Dictionary = _parts[i]
	var b := RigidBody3D.new()
	var c := CollisionShape3D.new()
	if q.goods:
		var s := SphereShape3D.new()
		s.radius = 0.06; c.shape = s; b.angular_damp = 2.5
	elif q.kind == "awning":  # a sloping sheet, which a box would hold up in the air
		var s := ConvexPolygonShape3D.new()
		s.points = q.mesh.get_faces(); c.shape = s
	else:
		var s := BoxShape3D.new()
		s.size = (q.size * 0.96).max(Vector3.ONE * 0.03); c.shape = s
	var limp: bool = q.kind in ["cloth", "hem"]  # nothing holds these up, so they fall flat
	b.collision_layer = 0 if limp else LAYER; b.collision_mask = Yard.WALKS if limp else Yard.WALKS | LAYER
	b.mass = 0.4 if q.goods else clampf(q.size.x * q.size.y * q.size.z * 300.0, 1.0, 12.0)
	if q.kind in ["cloth", "hem", "awning"]: b.linear_damp = 1.6; b.angular_damp = 1.5
	var mi := MeshInstance3D.new()
	mi.mesh = q.mesh; mi.visibility_range_end = 80.0
	if q.goods: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(c); b.add_child(mi); b.position = q.mid; b.set_meta("part", i)
	add_child(b)
	b.linear_velocity = pace
	b.angular_velocity = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * (6.0 if q.goods else 1.3)
	if limp: b.angular_velocity = transform.basis.x * (signf(q.mid.z) * randf_range(3.0, 4.5))
	_loose.append(b); _t = 0.0; set_process(true)

func _process(dt: float) -> void:
	_t += dt
	if _t > REST: _settle(); set_process(false)

## Draws everything that lies about as one mesh, which costs no more than the whole stall did.
func _settle() -> void:
	var mesh := ArrayMesh.new()
	for s in _mats.size():
		var st := SurfaceTool.new()
		var any := false
		if _wreck: for k in _wreck.mesh.get_surface_count(): if _wreck.mesh.surface_get_material(k) == _mats[s]: st.append_from(_wreck.mesh, k, Transform3D()); any = true
		for b in _loose:
			var q: Dictionary = _parts[b.get_meta("part")]
			if q.surface == s: st.append_from(q.mesh, 0, b.transform); any = true
		if any: st.set_material(_mats[s]); st.commit(mesh)
	if not _wreck: _wreck = MeshInstance3D.new(); _wreck.visibility_range_end = 80.0; add_child(_wreck)
	_wreck.mesh = mesh
	for b in _loose: b.queue_free()
	_loose.clear()

## The stall without the parts it has lost, for the eye and for bullets.
func _redraw() -> void:
	var index := []
	for s in _mats.size(): index.append(PackedInt32Array())
	var faces := PackedVector3Array()
	for i in _left: index[_parts[i].surface].append_array(_parts[i].index); faces.append_array(_parts[i].faces)
	var mesh := ArrayMesh.new()
	for s in _mats.size():
		var a: Array = _arrays[s].duplicate()
		a[Mesh.ARRAY_INDEX] = index[s]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); mesh.surface_set_material(s, _mats[s])
	_model.mesh = mesh
	_shape = ConcavePolygonShape3D.new()
	_shape.backface_collision = true; _shape.set_faces(faces)
	(_body.get_child(0) as CollisionShape3D).shape = _shape

# --- Taking the model apart, once

## Finds the parts of the model, which are not joined to each other, and saws the long ones up. A corner is [place, normal, tangent, colour, uv, uv2].
static func _split(mesh: Mesh) -> void:
	if _parts: return
	for s in mesh.get_surface_count():
		_mats.append(mesh.surface_get_material(s))
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var g: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		# Corners in the same place belong together.
		var ids := {}; var id := PackedInt32Array(); var top := []
		for p in v:
			var k := Vector3i((p * 2000.0).round())
			if not ids.has(k): ids[k] = top.size(); top.append(top.size())
			id.append(ids[k])
		var root := func(i: int) -> int:
			while top[i] != i: i = top[i]
			return i
		for t in range(0, ix.size(), 3):
			for j in [1, 2]: top[root.call(id[ix[t + j]])] = root.call(id[ix[t]])
		var groups := {}
		for t in range(0, ix.size(), 3):
			var tri := []
			for j in 3:
				var i := ix[t + j]
				tri.append([v[i], a[Mesh.ARRAY_NORMAL][i], Vector4(g[i * 4], g[i * 4 + 1], g[i * 4 + 2], g[i * 4 + 3]), a[Mesh.ARRAY_COLOR][i], a[Mesh.ARRAY_TEX_UV][i], a[Mesh.ARRAY_TEX_UV2][i]])
			var key = root.call(id[ix[t]])
			if tri.all(func(c): return c[0].y > 1.7) and _box([tri]).size.z > 0.0 and s == _cloth(): key = "hem" if tri.all(func(c): return c[0].y < 1.96) else "awning"  # its two sides are not joined
			groups.get_or_add(key, []).append(tri)
		_arrays.append([]); _arrays[s].resize(Mesh.ARRAY_MAX)
		var all := []
		for key in groups:
			var tris: Array = groups[key]
			var box := _box(tris)
			var goods: bool = s == _cloth() and box.size.x < 0.25
			var kind: String = "" if goods else key if key is String else "cloth" if s == _cloth() else "post" if box.size.y > 1.5 else "top" if box.size.x > 1.5 else ""
			if goods: _close(tris)
			if kind in ["cloth", "hem"]:  # it has one side only, and will be seen from both
				for t in tris.duplicate(): tris.append([t[0], t[2], t[1]].map(func(c): return [c[0] - c[1] * 0.004, -c[1], c[2], c[3], c[4], c[5]]))
			var bits := [tris]
			if kind: for at in CUTS[kind][1]:
				var two := _saw(bits.pop_back(), CUTS[kind][0], at)
				bits.append_array(two)
			for b in bits: _part(s, b, goods, kind, all)
		var arrays := _pack(all)
		for i in Mesh.ARRAY_MAX: if i != Mesh.ARRAY_INDEX: _arrays[s][i] = arrays[i]

static func _cloth() -> int: return _mats.find(City._mat("cloth", "ao_kit"))

static func _box(tris: Array) -> AABB:
	var b := AABB(tris[0][0][0], Vector3.ZERO)
	for t in tris: for c in t: b = b.expand(c[0])
	return b

static func _part(s: int, tris: Array, goods: bool, kind: String, all: Array) -> void:
	var box := _box(tris)
	var mid := box.get_center()
	var faces := PackedVector3Array()
	for t in tris: for c in t: faces.append(c[0])
	var a := _pack(tris)
	for i in a[Mesh.ARRAY_VERTEX].size(): a[Mesh.ARRAY_VERTEX][i] -= mid
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); mesh.surface_set_material(0, _mats[s])
	_parts.append({surface = s, index = PackedInt32Array(range(all.size() * 3, (all.size() + tris.size()) * 3)), faces = faces, mesh = mesh, mid = mid, size = box.size, goods = goods, kind = kind})
	all.append_array(tris)

static func _pack(tris: Array) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array(); var n := PackedVector3Array(); var g := PackedFloat32Array(); var c := PackedColorArray(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array()
	for t in tris: for k in t: v.append(k[0]); n.append(k[1]); g.append_array([k[2].x, k[2].y, k[2].z, k[2].w]); c.append(k[3]); uv.append(k[4]); uv2.append(k[5])
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TANGENT] = g; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = PackedInt32Array(range(v.size()))
	return a

## Cuts a part across one axis and closes both ends. Returns what is below the cut, then what is above.
static func _saw(tris: Array, axis: int, at: float) -> Array:
	var out := [[], []]
	var rim := []
	for t in tris:
		for side in 2:
			var keep := func(c: Array) -> bool: return c[0][axis] <= at if side == 0 else c[0][axis] > at
			var poly := []
			for j in 3:
				var c: Array = t[j]; var d: Array = t[(j + 1) % 3]
				if keep.call(c): poly.append(c)
				if keep.call(c) != keep.call(d):
					var k: float = (at - c[0][axis]) / (d[0][axis] - c[0][axis])
					var e := range(6).map(func(i): return c[i].lerp(d[i], k))
					poly.append(e)
					if side == 0: rim.append(e)
			for j in range(1, poly.size() - 1): out[side].append([poly[0], poly[j], poly[j + 1]])
	if rim:
		for side in 2: _lid(out[side], rim, axis, 1.0 if side == 0 else -1.0)
	return out

## Vegetables are open at both ends, which nobody could see while they lay in their trays.
static func _close(tris: Array) -> void:
	var seen := {}
	for t in tris:
		for j in 3:
			var ends := [Vector3i((t[j][0] * 2000.0).round()), Vector3i((t[(j + 1) % 3][0] * 2000.0).round())]
			ends.sort()
			seen.get_or_add(ends, []).append([t[j], t[(j + 1) % 3]])
	var mid := _box(tris).get_center().y
	var rims := [[], []]
	for e in seen: if seen[e].size() == 1: for c in seen[e][0]: rims[int(c[0].y > mid)].append(c)
	for i in 2: if rims[i]: _lid(tris, rims[i], 1, 1.0 if i else -1.0)

## Closes an opening that lies across an axis. Its rim need not be in order.
static func _lid(to: Array, rim: Array, axis: int, way: float) -> void:
	var mid := Vector3.ZERO
	for e in rim: mid += e[0] / rim.size()
	var u := (axis + 1) % 3; var w := (axis + 2) % 3
	rim.sort_custom(func(a, b): return atan2(a[0][w] - mid[w], a[0][u] - mid[u]) < atan2(b[0][w] - mid[w], b[0][u] - mid[u]))
	var n := Vector3.ZERO; n[axis] = way
	var g := Vector3.ZERO; g[u] = 1.0
	var ends := rim.map(func(e): return [e[0], n, Vector4(g.x, g.y, g.z, 1.0), e[3], Vector2(e[0][u], e[0][w]), e[5]])
	for j in range(1, ends.size() - 1):  # Godot's front faces run clockwise
		to.append([ends[0], ends[j + 1], ends[j]] if way > 0.0 else [ends[0], ends[j], ends[j + 1]])
