class_name Fitted
extends RefCounted
## Gives a district the shapes that bullets and sight meet: those of the models. Walking keeps the plain boxes, which nobody can snag on.

const FILES := ["kit", "cars"]
const NAMES := {jersey = "low0", sandbags = "low1", stub = "low2", van = "car_van"}
const EDGE := 10.8  # the lowest building at the edge
static var _faces := {}
static var _shapes := {}

## Which model stands for a piece, and how it is turned. A mirror image uses the mirrored model, or turns a symmetrical one round.
static func pose(p: Dictionary, kit: Dictionary) -> Array:
	var n: String = NAMES.get(p.kind, p.kind)
	var x := Vector3(0, 0, p.flip) if p.turn else Vector3(p.flip, 0, 0)
	var z := Vector3(1, 0, 0) if p.turn else Vector3(0, 0, 1)
	if x.cross(z).y > 0.0:
		if kit.has(n + "_m"): n += "_m"; x = -x
		else: z = -z
	return [n, Basis(x, Vector3.UP, z)]

static func _load() -> void:
	if _faces: return
	for f in FILES:
		var s: Node3D = load("res://content/district/%s.glb" % f).instantiate()
		for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false): _faces[String(mi.name)] = mi.mesh
		s.free()

static func shape(n: String) -> Shape3D:
	if not _shapes.has(n):
		if n == "tree":  # the trunk. Twigs stop nothing
			var c := CylinderShape3D.new()
			c.radius = 0.1; c.height = 3.0; _shapes[n] = c
		else: _shapes[n] = concave(_faces[n])
	return _shapes[n]

static func concave(m: Mesh) -> ConcavePolygonShape3D:
	var c := ConcavePolygonShape3D.new()
	c.backface_collision = true; c.set_faces(m.get_faces())
	return c

static func _add(d: Yard, s: Shape3D, at: Vector3, turn := Basis()) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = s; b.add_child(c); b.transform = Transform3D(turn, at); b.collision_layer = Yard.SHOT_ONLY; b.collision_mask = 0
	d.add_child(b)
	return b

static func _add_box(d: Yard, at: Vector3, size: Vector3) -> void:
	var q := BoxShape3D.new()
	q.size = size; _add(d, q, at)

static func fit(d: District) -> void:
	_load()
	for p in d.pieces:
		if p.to == p.from: continue
		for i in range(p.from, p.to): d.boxes[i].body.collision_layer = Yard.WALK_ONLY
		if p.kind == "tree": _add(d, shape("tree"), p.at + Vector3.UP * 1.5); continue
		var m := pose(p, _faces)
		p.shot = _add(d, shape(m[0]), p.at, m[1])  # what bullets meet
	for b in d.boxes:
		var at: Vector3 = b.at - Vector3.UP * b.size.y / 2
		var turn := Basis()
		var n := ""
		match b.kind:
			"relay", "core", "hatch": n = b.kind
			"crate": n = "supply"
			"junction":
				n = "junction"
				for j in d.junctions: if j.at.is_equal_approx(at) and j.face < 0: turn = Basis(Vector3.UP, PI)
			"tower", "roof":
				# The front of a building has doors and windows set into it. A plain block inside keeps it solid.
				for r in d.rows: if absf(r.at.x - b.at.x) + absf(r.at.z - b.at.z) < 0.01: _add(d, shape(r.model), r.at, Basis() if r.side < 0.0 else Basis(Vector3.UP, PI))
				_add_box(d, b.at, b.size - Vector3(0.7, 0, 0)); b.body.collision_layer = Yard.WALK_ONLY
			"edge": if b.at.z > d.near or absf(b.at.x) > d.half: b.body.collision_layer = Yard.WALK_ONLY
		if n: b.body.collision_layer = Yard.WALK_ONLY; _add(d, shape(n), at, turn)
	for g in d.gantries:
		for b in d.boxes: if b.kind in ["sign", "steel"] and absf(b.at.z - g.z) < 0.01 and b.size.z < 0.2: b.body.collision_layer = Yard.WALK_ONLY
		_add(d, shape("gantry"), g)
	# The town's edge is as high as it looks: buildings, or two containers across a street.
	_add_box(d, Vector3(0, EDGE / 2, d.near + 0.5), Vector3(d.half * 2, EDGE, 1))
	for i in 10:
		var h := 2.6 if i in District.SIDE_STREETS else EDGE
		for s in [-1, 1]: _add_box(d, Vector3(s * (d.half + 0.5), h / 2, d.near - 12.0 * (i + 0.5)), Vector3(1, h, 12))
