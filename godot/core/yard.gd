class_name Yard
extends Node3D
## A walled yard whose cover is rearranged by a seed: collision, walkable grid and cover points. No graphics.

const CELL := 0.5
# Collision layers. Most things are plain solids on layer 1. Where a model is not a box, the box only stops walkers, and Fitted adds the model's own shape for bullets and sight.
const WALK_ONLY := 8
const SHOT_ONLY := 16
const WALKS := 1 | WALK_ONLY
const SHOTS := 1 | SHOT_ONLY
const XS := [-16.0, -8.0, 0.0, 8.0, 16.0]
const ZS := [-7.0, -15.0, -23.0, -31.0, -39.0, -47.0]
const LOW := 1.3  # anything lower can be shot over while standing
## Collision of the parked cars, in metres: length, width and height of the body, then middle, length and width of the cabin, and height of the roof.
const CARS := {
	sedan = [4.5, 1.78, 0.97, -0.45, 2.1, 1.38, 1.46], stationwagon = [4.5, 1.78, 0.97, -0.70, 2.6, 1.40, 1.50], hatchback = [3.9, 1.72, 0.95, -0.52, 2.2, 1.36, 1.47],
	suv = [4.5, 1.84, 1.10, -0.66, 2.7, 1.48, 1.72], sports = [4.3, 1.84, 0.87, -0.42, 1.7, 1.32, 1.26], taxi = [4.5, 1.78, 0.97, -0.45, 2.1, 1.38, 1.46], police = [4.5, 1.78, 0.97, -0.45, 2.1, 1.38, 1.46]}
const PARKED := ["sedan", "hatchback", "stationwagon", "suv", "sedan", "hatchback", "taxi", "stationwagon", "hatchback", "suv", "police", "sports", "sedan"]

var half := 21.0
var near := 7.0
var far := -55.0
var crates: Array[Vector3] = [Vector3(-5.0, 0, 5.4)]
var start := Vector3(0, 0.1, 5.0)
var flank := 9.0  # how far to each side patrols walk
var boxes: Array[Dictionary] = []  # at, size, kind
var covers: Array[Dictionary] = []  # at, peek, face (towards the cover), low, by (who holds it)
var grid := AStarGrid2D.new()
var rng := RandomNumberGenerator.new()
var house := Rect2()
var pieces: Array[Dictionary] = []  # kind, at, turn, flip: so that models can stand in for the boxes
var houses: Array[Dictionary] = []  # at, walls: each has mid, along_x, len, gaps

func build(seed_: int) -> void:
	rng.seed = seed_
	_box(Vector3(0, -0.5, (near + far) / 2), Vector3(half * 2 + 2, 1, near - far + 2), "floor")
	for s in [-1, 1]: _box(Vector3(s * (half + 0.5), 2, (near + far) / 2), Vector3(1, 4, near - far + 2), "edge")
	_box(Vector3(0, 2, near + 0.5), Vector3(half * 2, 4, 1), "edge"); _box(Vector3(0, 2, far - 0.5), Vector3(half * 2, 4, 1), "edge")
	_box(crates[0] + Vector3(0, 0.45, 0), Vector3(1.5, 0.9, 0.8), "crate")
	# Screens at both ends, so nobody is seen the moment they arrive
	for x in [-13.5, 0.0, 13.5]: _box(Vector3(x, 1.4, -51.3), Vector3(9.0, 2.8, 0.3))
	for x in [-11.0, 11.0]: _box(Vector3(x, 1.4, 0.8), Vector3(8.0, 2.8, 0.3))
	_box(Vector3(rng.randf_range(-2.0, 2.0), 0.525, 0.8), Vector3(5.0, 1.05, 0.4))
	var hc := rng.randi_range(0, 3)
	var hr := rng.randi_range(1, 3)
	_house(Vector3((XS[hc] + XS[hc + 1]) / 2, 0, (ZS[hr] + ZS[hr + 1]) / 2))
	var bag := []
	for r in ZS.size():
		for c in XS.size():
			if (c == hc or c == hc + 1) and (r == hr or r == hr + 1): continue
			if bag.is_empty():
				bag = ["low", "low", "corner", "corner", "block", "container", "window", "window", "pillars", "crates", "low", "none"]
				for i in range(bag.size() - 1, 0, -1): var j := rng.randi_range(0, i); var t = bag[i]; bag[i] = bag[j]; bag[j] = t
			_piece(bag.pop_back(), Vector3(XS[c] + rng.randf_range(-1.2, 1.2), 0, ZS[r] + rng.randf_range(-1.2, 1.2)))
	_grid()
	_covers()

func _box(at: Vector3, size: Vector3, kind := "wall") -> void:
	var b := StaticBody3D.new()
	boxes.append({at = at, size = size, kind = kind, body = b})
	var s := CollisionShape3D.new()
	var q := BoxShape3D.new()
	q.size = size; s.shape = q; b.add_child(s); b.position = at
	add_child(b)

func _piece(kind: String, at: Vector3) -> void:
	var turn := rng.randf() < 0.45
	_stand(kind, at, turn, -1.0 if rng.randf() < 0.5 else 1.0)

## Stands a piece somewhere. It is laid out along x, or along z if turned.
func _stand(kind: String, at: Vector3, turn := false, flip := 1.0) -> void:
	var put := func(x: float, y: float, z: float, w: float, h: float, d: float, k := "wall") -> void:
		x *= flip
		_box(at + (Vector3(z, y + h / 2, x) if turn else Vector3(x, y + h / 2, z)), Vector3(d, h, w) if turn else Vector3(w, h, d), k)
	at.y = ground(at)
	if kind == "car": kind = "car_" + parked(at)
	pieces.append({kind = kind, at = at, turn = turn, flip = flip, from = boxes.size()})  # and from, to: its boxes
	match kind:
		"low", "jersey", "sandbags", "stub": put.call(0.0, 0.0, 0.0, 3.4, 1.05, 0.4)
		"corner": put.call(0.0, 0.0, 0.0, 3.2, 1.05, 0.4); put.call(1.4, 0.0, 1.3, 0.4, 1.05, 2.2)
		"car_sedan", "car_stationwagon", "car_hatchback", "car_suv", "car_sports", "car_taxi", "car_police":
			var c: Array = CARS[kind.trim_prefix("car_")]
			put.call(0.0, 0.0, 0.0, c[0], c[2], c[1], "steel"); put.call(c[3], c[2], 0.0, c[4], c[6] - c[2], c[5], "steel")
		"van": put.call(0.0, 0.0, 0.0, 4.6, 2.1, 1.8, "steel")
		"box": put.call(0.0, 0.0, 0.0, 1.15, 1.05, 1.1, "wood")
		"stall": put.call(0.0, 0.0, 0.0, 2.2, 1.05, 1.0, "wood")
		"dumpster": put.call(0.0, 0.0, 0.0, 1.8, 1.2, 0.95, "steel")
		"rubble": put.call(0.0, 0.0, 0.0, 2.6, 0.95, 1.6)
		"hedge": put.call(0.0, 0.0, 0.0, 4.0, 1.05, 1.2, "wood")
		"bench": put.call(0.0, 0.0, 0.0, 1.7, 0.45, 0.5, "wood")
		"tree": put.call(0.0, 0.0, 0.0, 0.3, 3.0, 0.3, "wood")
		"kiosk": put.call(0.0, 0.0, 0.0, 2.2, 2.7, 2.2, "steel")
		"monument": put.call(0.0, 0.0, 0.0, 4.2, 0.5, 4.2, "block"); put.call(0.0, 0.5, 0.0, 2.2, 3.0, 2.2, "block")
		"counter": put.call(0.0, 0.0, 0.0, 2.8, 1.05, 0.6, "wood")
		"shelf": put.call(0.0, 0.0, 0.0, 2.4, 2.0, 0.45, "wood")
		"block": put.call(0.0, 0.0, 0.0, 2.4, 2.5, 2.4, "block")
		"container": put.call(0.0, 0.0, 0.0, 6.0, 2.6, 2.4, "steel")
		"window": put.call(0.0, 0.0, 0.0, 4.4, 1.05, 0.3); put.call(0.0, 2.05, 0.0, 4.4, 0.55, 0.3); put.call(-1.9, 1.05, 0.0, 0.6, 1.0, 0.3); put.call(1.9, 1.05, 0.0, 0.6, 1.0, 0.3)
		"pillars":
			for s in [-1.0, 1.0]: put.call(s * 1.7, 0.0, s * 0.8, 0.8, 2.6, 0.8, "block")
		"crates": put.call(-0.6, 0.0, 0.0, 1.2, 1.05, 1.2, "wood"); put.call(0.62, 0.0, 0.1, 1.2, 1.9, 1.2, "wood"); put.call(-1.3, 0.0, 1.3, 1.0, 1.05, 1.0, "wood")
	pieces[-1].to = boxes.size()

## Which car stands at a place. It depends on the place alone, so that it never changes the rest of a seed's layout.
static func parked(at: Vector3) -> String: return PARKED[posmod(hash(Vector2i(roundi(at.x * 100.0), roundi(at.z * 100.0))), PARKED.size())]

## Two rooms, a roof, doors on at least two sides. The drone cannot see in.
func _house(c: Vector3) -> void:
	var w := 9.0
	var d := 8.0
	houses.append({at = c, walls = []})
	house = Rect2(c.x - w / 2, c.z - d / 2, w, d)
	var doors := [0, 1, 2, 3]
	for i in 2: doors.remove_at(rng.randi_range(0, doors.size() - 1))
	for side in 4:
		var along_x := side < 2
		var s := -1.0 if side % 2 == 0 else 1.0
		var mid := c + (Vector3(0, 0, s * d / 2) if along_x else Vector3(s * w / 2, 0, 0))
		var len_: float = w if along_x else d - 0.3
		var a := rng.randf_range(0.24, 0.32) * len_ - len_ / 2
		var b := rng.randf_range(0.68, 0.76) * len_ - len_ / 2
		var gaps := [[a, 1.3, "door" if doors.has(side) else "window"], [b, 1.5, "window"]]
		_wall(mid, along_x, len_, gaps)
	_wall(c + Vector3(rng.randf_range(-0.8, 0.8), 0, 0), false, d - 0.3, [[rng.randf_range(-2.2, 2.2), 1.4, "door"]])
	_box(c + Vector3(0, 2.9, 0), Vector3(w + 0.6, 0.2, d + 0.6), "roof")

func _wall(mid: Vector3, along_x: bool, len_: float, gaps: Array) -> void:
	houses[-1].walls.append({mid = mid, along_x = along_x, len = len_, gaps = gaps})
	var put := func(from: float, to: float, y0: float, y1: float) -> void:
		if to - from < 0.05: return
		var o := (from + to) / 2
		_box(mid + (Vector3(o, 0, 0) if along_x else Vector3(0, 0, o)) + Vector3.UP * (y0 + y1) / 2, Vector3(to - from, y1 - y0, 0.3) if along_x else Vector3(0.3, y1 - y0, to - from), "house")
	var x := -len_ / 2
	for g in gaps:
		put.call(x, g[0] - g[1] / 2, 0.0, 2.8)
		put.call(g[0] - g[1] / 2, g[0] + g[1] / 2, 2.1, 2.8)
		if g[2] == "window": put.call(g[0] - g[1] / 2, g[0] + g[1] / 2, 0.0, 1.05)
		x = g[0] + g[1] / 2
	put.call(x, len_ / 2, 0.0, 2.8)

func _grid() -> void:
	grid.region = Rect2i(0, 0, int(half * 2 / CELL), int((near - far) / CELL))
	grid.cell_size = Vector2.ONE * CELL
	grid.offset = Vector2(-half + CELL / 2, far + CELL / 2)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for b in boxes: _block(b)

## Marks the ground under a box as impassable.
func _block(b: Dictionary) -> void:
	if b.kind in ["floor", "roof"] or b.at.y - b.size.y / 2 > 1.7: return
	var r := Rect2(b.at.x - b.size.x / 2, b.at.z - b.size.z / 2, b.size.x, b.size.z).grow(0.34)
	var lo := cell(Vector3(r.position.x, 0, r.position.y))
	var hi := cell(Vector3(r.end.x, 0, r.end.y))
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if r.has_point(grid.get_point_position(Vector2i(x, y))): grid.set_point_solid(Vector2i(x, y))

## Takes a piece out of the way: people walk where it stood. Returns the cover points that are gone.
func remove(p: Dictionary) -> Array[Dictionary]:
	var gone: Array[Dictionary] = []
	for i in range(p.from, p.to):
		var b := boxes[i]
		b.gone = true; b.body.collision_layer = 0; b.body.queue_free()
		var r := Rect2(b.at.x - b.size.x / 2, b.at.z - b.size.z / 2, b.size.x, b.size.z)
		var lo := cell(Vector3(r.position.x - 0.34, 0, r.position.y - 0.34))
		var hi := cell(Vector3(r.end.x + 0.34, 0, r.end.y + 0.34))
		for y in range(lo.y, hi.y + 1): for x in range(lo.x, hi.x + 1): grid.set_point_solid(Vector2i(x, y), false)
		for o in boxes:
			if not o.has("gone") and Rect2(o.at.x - o.size.x / 2, o.at.z - o.size.z / 2, o.size.x, o.size.z).intersects(r.grow(1.4)): _block(o)
		gone.append_array(covers.filter(func(c): return r.grow(0.7).has_point(Vector2(c.at.x, c.at.z))))
	covers = covers.filter(func(c): return c not in gone)
	return gone

func cell(p: Vector3) -> Vector2i:
	return Vector2i(((Vector2(p.x, p.z) - Vector2(-half, far)) / CELL).floor()).clamp(Vector2i.ZERO, grid.region.size - Vector2i.ONE)

## Height of the ground, for things that do not fall by themselves.
func ground(_p: Vector3) -> float: return 0.0

func walkable(p: Vector3) -> bool: return absf(p.x) < half and p.z < near and p.z > far and not grid.is_point_solid(cell(p))

## The nearest free spot, for anyone asked to go somewhere solid.
func free_near(p: Vector3) -> Vector3:
	var c := cell(p)
	for r in 10:
		var best := INF
		var out := p
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(y)) != r: continue
				var q := c + Vector2i(x, y)
				if grid.is_in_boundsv(q) and not grid.is_point_solid(q):
					var w := grid.get_point_position(q)
					var d := w.distance_squared_to(Vector2(p.x, p.z))
					if d < best: best = d; out = Vector3(w.x, 0, w.y)
		if best < INF: return out
	return p

func path(from: Vector3, to: Vector3) -> PackedVector2Array:
	var p := grid.get_point_path(cell(free_near(from)), cell(free_near(to)), true)
	# Skip corners that a straight walk can cut, unless that crosses costly ground.
	var out := PackedVector2Array()
	var i := 0
	while i < p.size():
		out.append(p[i])
		var j := mini(i + 8, p.size() - 1)
		while j > i + 1 and not _straight(p[i], p[j]): j -= 1
		i = maxi(j, i + 1)
	if out.size() > 1: out.remove_at(0)
	return out

func _straight(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 0.25)
	var w := grid.get_point_weight_scale(cell(Vector3(a.x, 0, a.y)))
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var c := cell(Vector3(p.x, 0, p.y))
		if grid.is_point_solid(c) or grid.get_point_weight_scale(c) > w + 0.1: return false
	return true

func _covers() -> void: for b in boxes: _cover_box(b)

func _cover_box(b: Dictionary) -> void:
	if b.kind in ["floor", "roof", "edge"] or b.at.y - b.size.y / 2 > 0.1 or b.size.y < 0.85: return
	var low: bool = b.size.y < LOW
	for f in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var side := Vector3(f.z, 0, f.x).abs()
		var half: float = b.size.dot(side) / 2
		var base: Vector3 = Vector3(b.at.x, 0, b.at.z) + f * (b.size.dot(f.abs()) / 2 + 0.58)
		if low:
			var n := maxi(1, roundi(half * 2 / 1.4))
			for i in n: _cover(base + side * ((i + 0.5) / n * 2.0 - 1.0) * half, Vector3.ZERO, -f, true)
		elif half > 0.35:
			for s in [-1.0, 1.0]: _cover(base + side * s * (half - 0.35), side * s * 0.85, -f, false)

func _cover(at: Vector3, step: Vector3, face: Vector3, low: bool) -> void:
	if not walkable(at) or not walkable(at + step): return
	for c in covers:
		if c.at.distance_to(at) < 0.8: return
	covers.append({at = at, peek = at + step, face = face, low = low, by = null})
