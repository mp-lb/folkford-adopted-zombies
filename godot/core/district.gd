class_name District
extends Yard
## The mission map: part of an old town. A main street with a back street on each side, a square across all three,
## and the network's compound closing off the far end. Rows of joined buildings stand between the streets.
## The seed picks the buildings, shops, collapsed plots, parked cars and checkpoints, but the street plan stays the same.

const BANDS := [[-6.0, -40.0], [-60.0, -94.0]]
const LANES := ["the west side", "main street", "the east side"]
const PLATES := ["WEST SIDE", "MAIN STREET", "EAST SIDE"]
const MID := [-21.5, 0.0, 21.5]
const ROAD := 6.0  # half of main street, walls included
const DEEP := 11.0  # a row of buildings, from main street to the back street
const WIDE := 34.0 / 3.0  # one building along the street
const HEIGHTS := {row0 = 11.2, row1 = 14.7, row2 = 17.4, row3 = 10.8, shop0 = 11.2, shop1 = 14.1}
const KERB := 0.12  # how far the roads lie below everything else
const PAVED := [  # everything that is not road: x, z, width, depth. Same as in art/scripts/district.py
	[-27, 6.2, 54, 1.8], [3.5, -40.8, 14.8, 36.4], [-18.3, -40.8, 14.8, 36.4], [3.5, -94.8, 14.8, 35.6], [-18.3, -94.8, 14.8, 35.6],
	[-18.3, -55.6, 36.6, 11.2], [25, -94.8, 2, 90.4], [-27, -94.8, 2, 90.4], [-27, -114, 54, 16.6]]
const SIDE_STREETS := [0, 4]  # which 12 m stretches of the town's edge are streets, closed off with containers
var gates := [[], []]  # per band and lane, where a barrier would close it: at, size
var posts := [[], []]  # per band and lane, sentry places at both ends: near end, far end
var closed := [-1, -1]
var relay := {}
var core := {}
var hatch := {}
var junctions := []
var signs := []  # street plates: at, out, text
var gantries := []
var rows := []  # buildings: at, model, side (-1 west, 1 east), ends (toward +z, toward -z): "end", "party" or "" if hidden
var fences := []  # the compound wall: at, size

static func lane(x: float) -> int: return 0 if x < -11.5 else 2 if x > 11.5 else 1
static func band(z: float) -> int: return 0 if z < -3.0 and z > -42.0 else 1 if z < -58.0 and z > -96.0 else -1

func build(seed_: int) -> void:
	rng.seed = seed_
	half = 26.0; far = -113.0; start = Vector3(0, 0.1, 4.6); flank = 21.5
	var mid := (near + far) / 2
	_box(Vector3(0, -0.5 - KERB, mid), Vector3(half * 2 + 2, 1, near - far + 2), "floor")
	for p in PAVED: _box(Vector3(p[0] + p[2] / 2.0, -0.25, p[1] + p[3] / 2.0), Vector3(p[2], 0.5, p[3]), "floor")
	for s in [-1, 1]: _box(Vector3(s * (half + 0.5), 3, mid), Vector3(1, 6, near - far + 2), "edge")
	_box(Vector3(0, 3, near + 0.5), Vector3(half * 2, 6, 1), "edge"); _box(Vector3(0, 3, far - 0.5), Vector3(half * 2, 6, 1), "edge")
	hatch = _site("hatch", Vector3(4.2, -KERB, 5.0), Vector3(1.5, 0.16, 1.5))
	_barricade()
	for b in 2: _band(b)
	_square()
	_compound()
	for i in crates.size(): crates[i].y = ground(crates[i])
	for c in crates: _box(c + Vector3(0, 0.45, 0), Vector3(1.5, 0.9, 0.8), "crate")
	_grid()
	_covers()

func ground(p: Vector3) -> float:
	for r in PAVED: if p.x >= r[0] and p.x <= r[0] + r[2] and p.z >= r[1] and p.z <= r[1] + r[3]: return 0.0
	return -KERB

func _side() -> float: return -1.0 if rng.randf() < 0.5 else 1.0

func _site(kind: String, at: Vector3, size: Vector3) -> Dictionary:
	_box(at + Vector3.UP * size.y / 2, size, kind)
	return {at = at, size = size, kind = kind}

## Metres from a point to the edge of a site, along the ground.
static func gap(site: Dictionary, p: Vector3) -> float:
	return Vector2(maxf(absf(p.x - site.at.x) - site.size.x / 2, 0), maxf(absf(p.z - site.at.z) - site.size.z / 2, 0)).length()

## Where the rebels come up from the sewer: a cross street, blocked with a van and sandbags.
func _barricade() -> void:
	var s := _side()
	_stand("van", Vector3(-0.4 * s, 0, -1.4), false, s)
	_stand("sandbags", Vector3(s * 4.6, 0, -1.9)); _stand("crates", Vector3(-s * 5.4, 0, -1.2), false, -s)
	for x in [-1.0, 1.0]:
		_stand("jersey", Vector3(x * 19.3, 0, -2.2)); _stand("sandbags", Vector3(x * 23.7, 0, -0.4))
		_stand("car", Vector3(x * rng.randf_range(11, 14), 0, 2.4), false, _side())

func _band(b: int) -> void:
	var z0: float = BANDS[b][0]
	var z1: float = BANDS[b][1]
	var zs := [z0 - WIDE * 0.5, z0 - WIDE * 1.5, z0 - WIDE * 2.5]
	# The network can only close a street between two solid buildings, so one row is solid on both sides.
	var shut := rng.randi_range(0, 2)
	var wired := rng.randi_range(0, 1)
	var fallen := rng.randi_range(0, 2)  # which side has a collapsed building; 2 is both
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var free := [0, 1, 2].filter(func(r): return r != shut)
		var shop: int = free[rng.randi_range(0, 1)]
		var what := []
		for r in 3: what.append("shop%d" % rng.randi_range(0, 1) if r == shop else "ruin" if r != shut and (fallen == i or fallen == 2) else "row%d" % ([0, 3, 0, 3, 1][rng.randi_range(0, 4)] if side < 0 else rng.randi_range(0, 3)))
		for r in 3:
			var at := Vector3(side * (ROAD + DEEP / 2), 0, zs[r])
			if what[r] == "ruin": _ruin(at, side); continue
			var ends := []
			for e in [-1, 1]:
				var n: int = r + e
				ends.append("end" if n < 0 or n > 2 else "" if what[n] != "ruin" and HEIGHTS[what[n]] >= HEIGHTS[what[r]] and not what[n].begins_with("shop") else "party")
			rows.append({at = at, model = what[r], side = side, ends = ends})
			var h: float = HEIGHTS[what[r]]
			if r != 1:  # street plates on the corner
				var z := z0 if r == 0 else z1
				for p in [[7.3, 1], [15.7, 1 + int(side)]]: signs.append({at = Vector3(side * p[0], 3.5, z), out = Vector3(0, 0, 1 if r == 0 else -1), text = PLATES[p[1]]})
			if r == shop: _shop(at, side, h, i == wired, ends)
			else: _box(at + Vector3.UP * h / 2, Vector3(DEEP, h, WIDE), "tower")
	for l in 3:
		gates[b].append({at = Vector3(MID[l], 1.5, zs[shut]), size = Vector3(12.0 if l == 1 else 9.0, 3, 0.5)})
		posts[b].append([Vector3(MID[l], 0, z0 + 1.5), Vector3(MID[l], 0, z1 + 0.5)])
	_checkpoint(z1 + 5.0)
	_kerbs(z0, z1 + 9.5, zs[shut])

## Cars along the kerbs, bins and crates by the walls, trees on the pavement. Nothing stands where the street can be closed.
func _kerbs(z0: float, z1: float, shut: float) -> void:
	var clear := func(z: float, r: float) -> bool: return absf(z - shut) > r + 0.6
	for s in [-1.0, 1.0]:
		var z := z0 - 3.6 - rng.randf_range(0, 2)
		while z > z1:
			if clear.call(z, 2.4) and rng.randf() < 0.62: _stand("van" if rng.randf() < 0.22 else "car", Vector3(s * 2.55, 0, z), true, s)
			z -= rng.randf_range(5.6, 7.0)
		z = z0 - 5.0
		while z > z1 - 2.0:
			if clear.call(z, 0.4): _stand("tree", Vector3(s * 4.25, 0, z))
			z -= 8.5
		# Back streets: cars on the far kerb, deliveries and rubbish behind the buildings
		z = z0 - 4.0 - rng.randf_range(0, 3)
		while z > z1:
			if clear.call(z, 2.4) and rng.randf() < 0.55: _stand("van" if rng.randf() < 0.3 else "car", Vector3(s * 24.1, 0, z), true, -s)
			z -= rng.randf_range(6.0, 7.5)
		z = z0 - 2.2 - rng.randf_range(0, 2)
		while z > z1:
			var door := houses.any(func(h): return signf(h.at.x) == s and absf(h.door - z) < 2.4)
			if clear.call(z, 1.6) and not door and rng.randf() < 0.7:
				if rng.randf() < 0.6: _stand("dumpster", Vector3(s * 17.75, 0, z), true, s)
				else: _stand("box", Vector3(s * 17.66, 0, z), true, s)
			z -= rng.randf_range(4.6, 6.0)

## The network checks everyone who enters or leaves the square.
func _checkpoint(z: float) -> void:
	var s := _side()
	_stand("jersey", Vector3(-s * 1.75, 0, z)); _stand("jersey", Vector3(s * 1.75, 0, z + 3.0))
	gantries.append(Vector3(0, 0, z + 1.5))
	_box(Vector3(0, 4.5, z + 1.5), Vector3(8.4, 0.9, 0.16), "sign")
	for x in [-4.1, 4.1]: _box(Vector3(x, 2.02, z + 1.5), Vector3(0.18, 4.04, 0.18), "steel")
	for x in [-1.0, 1.0]:
		_stand("jersey", Vector3(x * 20.1, 0, z)); _stand("sandbags" if rng.randf() < 0.5 else "jersey", Vector3(x * 23.2, 0, z + 2.6))

## A building you can walk through: a shop on main street, with a store room behind it on the back street.
func _shop(c: Vector3, side: float, h: float, wired: bool, ends: Array) -> void:
	var d := WIDE
	var j := _side()
	var door := j * rng.randf_range(3.2, 3.9)
	var back := -j * rng.randf_range(1.8, 3.4)
	houses.append({at = c, side = side, walls = [], door = c.z + back})
	house = Rect2(c.x - DEEP / 2, c.z - d / 2, DEEP, d)
	var front := [[door, 1.4, "door"], [door - j * 3.1, 2.4, "window"], [door - j * 6.3, 2.4, "window"]]
	var rear := [[back, 1.4, "door"], [back + j * 3.4, 1.5, "window"]]
	for g in [front, rear]: g.sort_custom(func(a, b): return a[0] < b[0])
	_wall(c + Vector3(-side * (DEEP / 2 - 0.15), 0, 0), false, d, front)
	_wall(c + Vector3(side * (DEEP / 2 - 0.15), 0, 0), false, d, rear)
	for e in 2: _wall(c + Vector3(0, 0, (d / 2 - 0.15) * (1 if e == 0 else -1)), true, DEEP - 0.6, [[-side * 2.2, 1.5, "window"]] if ends[e] == "end" else [])
	_wall(c + Vector3(side * 1.2, 0, 0), false, d - 0.6, [[-j * rng.randf_range(-0.5, 0.8), 1.4, "door"]])
	_box(c + Vector3.UP * (2.8 + (h - 2.8) / 2), Vector3(DEEP, h - 2.8, d), "roof")
	_stand("counter", c + Vector3(-side * 1.2, 0, -j * 2.6), true, side)
	_stand("shelf", c + Vector3(side * 0.8, 0, -j * 3.9), true, side)
	_stand("crates", c + Vector3(side * 3.8, 0, j * 4.1), false, side)
	if wired:
		junctions.append(_site("junction", c + Vector3(side * 2.4, 0, -j * (d / 2 - 0.46)), Vector3(0.7, 1.4, 0.3)))
		junctions[-1].face = j  # it hangs on the wall away from the crates

## A plot where a building came down: what is left of its two street walls, a few columns and heaps of brick.
func _ruin(c: Vector3, side: float) -> void:
	var j := _side()
	_stand("window", c + Vector3(-side * (DEEP / 2 - 0.2), 0, j * 2.9), true, side); _stand("stub", c + Vector3(-side * (DEEP / 2 - 0.2), 0, -j * 3.7), true, side)
	_stand("stub", c + Vector3(side * (DEEP / 2 - 0.2), 0, j * 3.7), true, side); _stand("window", c + Vector3(side * (DEEP / 2 - 0.2), 0, -j * 2.9), true, side)
	_stand("pillars", c + Vector3(rng.randf_range(-0.6, 0.6), 0, j * rng.randf_range(1.6, 2.4)), false, j)
	_stand("rubble", c + Vector3(-side * 1.9, 0, -j * 2.6), rng.randf() < 0.5, _side()); _stand("rubble", c + Vector3(side * 2.7, 0, -j * 0.2), rng.randf() < 0.5, _side())

## The town square. A plinth in the middle, hedges, trees, benches and a news stand. The network has put its relay here.
func _square() -> void:
	var s := _side()
	relay = _site("relay", Vector3(s * rng.randf_range(6.5, 11), 0, -50), Vector3(1.5, 2.0, 1.1))
	crates = [Vector3(-5.0, 0, 5.4), Vector3(-s * 17.0, 0, -50)]
	_stand("monument", Vector3(0, 0, -50))
	_stand("kiosk", Vector3(-s * rng.randf_range(7.5, 9.5), 0, -50 + _side() * 1.2), false, -s)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_stand("hedge", Vector3(x * 10.0, 0, -50 + z * 4.7)); _stand("tree", Vector3(x * 13.2, 0, -50 + z * 4.7)); _stand("tree", Vector3(x * 6.8, 0, -50 + z * 4.7))
			if rng.randf() < 0.7: _stand("bench", Vector3(x * 10.0, 0, -50 + z * 3.65), false, z)
			if rng.randf() < 0.6: _stand("van" if rng.randf() < 0.3 else "car", Vector3(x * 24.1, 0, -50 + z * 4.4), true, -x)
			if rng.randf() < 0.75: _stand("stall", Vector3(x * 14.8, 0, -50 + z * 1.9), true, -x)
		_stand("jersey", Vector3(x * 21.6, 0, -50 + _side() * 2.0), false, x)

## The network's own ground: a wall across the town with a gate for each street, and the core behind it.
func _compound() -> void:
	for w in [[-26.0, -24.6], [-18.4, -3.6], [3.6, 18.4], [24.6, 26.0]]:
		fences.append({at = Vector3((w[0] + w[1]) / 2, 1.5, -97.4), size = Vector3(w[1] - w[0], 3.0, 0.4)}); _box(fences[-1].at, fences[-1].size, "fence")
	core = _site("core", Vector3(0, 0, -107), Vector3(5, 3.4, 3))
	var s := _side()
	for x in [-1.0, 1.0]:
		_stand("jersey", Vector3(x * 4.0, 0, -101.6)); _stand("block", Vector3(x * 9.0, 0, -106.8)); _stand("jersey", Vector3(x * 9.6, 0, -101.6)); _stand("jersey", Vector3(x * 21.5, 0, -101.8))
		if x == s: _stand("container", Vector3(x * 16.2, 0, -105.2), true, x); _stand("crates", Vector3(x * 20.6, 0, -107.2), false, x)
		else: _stand("container", Vector3(x * 16.6, 0, -109.4), false, x); _stand("block", Vector3(x * 16.0, 0, -103.4)); _stand("sandbags", Vector3(x * 21.8, 0, -106.8))

## The network closes a lane. Returns the new box.
func close(b: int, l: int) -> Dictionary:
	closed[b] = l
	_box(gates[b][l].at, gates[b][l].size, "barrier")
	_block(boxes[-1])
	covers = covers.filter(func(c): return c.by != null or (walkable(c.at) and walkable(c.peek)))
	return boxes[-1]
