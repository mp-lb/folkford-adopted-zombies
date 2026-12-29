class_name City
extends Node3D
## Dresses a district: puts models from the art kit where its collision boxes are, and traces its light.

const DIR := "res://content/district/"
const CELLS := Vector2i(108, 248)
const WALLS := ["tall0", "tall1", "tall2", "low0t", "low1t"]
const PLAIN := ["ground", "far", "machine", "wires", "graffiti", "poster0", "poster1", "poster2", "poster3", "tiles0", "tiles1", "washing0", "washing1", "pigeon"]
const SHOP := ["fit0", "fit1", "store", "fit0_m", "fit1_m", "store_m"]
## How each thing moves in the wind: how far, from what height, how the bend grows, and whether it hangs outdoors.
const SWAY := {tree = [0.0022, 0.0, 2.3, 1.0], washing = [0.30, 0.0, 1.0, 1.0], wires = [0.10, 0.0, 1.0, 1.0], ceiling_lamp = [0.10, 2.8, 1.0, 0.0]}
const SUN_MAP := Vector2i(4096, 2048)  # about 3 cm of town to a pixel
const TILE := {brick = 2.0, plaster = 3.0, concrete = 3.0}
const PAINT := [Color(0.30, 0.42, 0.50), Color(0.40, 0.17, 0.13), Color(0.36, 0.46, 0.36), Color(0.66, 0.58, 0.40), Color(0.55, 0.56, 0.55)]
const CAR_PAINT := {taxi = Color(0.80, 0.50, 0.06), police = Color(0.78, 0.79, 0.78)}  # the others take any PAINT
const SHADED := 1 << 1  # render layer that the sun does not light
const CAR_NEAR := 30.0  # metres within which a car is drawn in full. Much closer and the change shows
const STEP := 0.4  # metres the eye moves before the town checks again what is hidden
const LOOK := {cloth = {dirt = 0.5}, setts = {wet = 0.8, dirt = 0.5}, slabs = {wet = 0.4, dirt = 0.6}}
const HEIGHT := {tall0 = 17.4, tall1 = 14.7, tall2 = 14.7, low0t = 11.2, low1t = 10.8}
static var _kit := {}
static var _mats := {}
var glows := {}  # relay, core, junction0, junction1, hatch
var _d: District
var _rng := RandomNumberGenerator.new()
var _view := SubViewport.new()  # light straight from sky and sun, and off one wall
var _view2 := SubViewport.new()  # the same, with light that went from wall to wall
var _lit: Array[ShaderMaterial] = []
var _tile := 0
var _paint := 0
var shops := []  # {trade, lamp, clock, lit}, and radio in a bakery
var ruins := []
var _windy: Array[ShaderMaterial] = []
var _bad: OmniLight3D  # a lamp with a loose contact
var _bad_glow: ShaderMaterial
var _time := 0.0
var _vistas := []  # the side streets beyond the edge: mesh, side, z
var _zones := {}
var _walls: Array[AABB] = []  # solid blocks of buildings, which hide what is behind them
var _things := []  # what they can hide: mesh, corners
var _seen_from := Vector3.INF
var _sun := SubViewport.new()
var _sun_from: Transform3D
var _to_sun: Vector3
var _cast: Array[MeshInstance3D] = []  # everything whose shadow the sun map holds
var _solid := []  # plain boxes inside the buildings, so that no light gets through them
var _shades := SurfaceTool.new()  # the shapes that cast the shadows of cars, all in one mesh
var stalls: Array[Stall] = []
var _twins := {}  # model: its copy in the sun's picture
var _edge := []  # side, from, to, height of each building at the edge

static func _mat(mat: String, atlas := "", paint := Color.WHITE) -> Material:
	var key := mat + atlas + paint.to_html()
	if _mats.has(key): return _mats[key]
	var m := ShaderMaterial.new()
	if mat == "glow": m.shader = load("res://shaders/glow.gdshader"); m.set_shader_parameter("tint", Vector3(0.45, 0.80, 1.0)); m.set_shader_parameter("power", 2.5)
	else:
		m = Street.surface(load("res://shaders/%s.gdshader" % ("poster" if mat == "graffiti" else "city")), mat)
		m.set_shader_parameter("grime_tex", Street.tex(Street.TEX + "grime.png"))
		if mat == "graffiti": m.set_shader_parameter("albedo_tex", Street.tex(Street.TEX + "graffiti.png"))
		if mat == "plaster": m.set_shader_parameter("under_tex", Street.tex(Street.TEX + "brick_a.png"))
		var look: Dictionary = LOOK.get(mat, Street.LOOK.get(mat, {}))
		for k in look: m.set_shader_parameter(k, look[k])
		if atlas: m.set_shader_parameter("lightmap", Street.tex(DIR + atlas + ".png"))
		m.set_shader_parameter("paint", paint)
	if mat == "cloth" and atlas == "ao_walls": m.set_shader_parameter("valance", Vector2(2.26, 2.42))
	_mats[key] = m
	return m

static func _car_paint(colour: Color) -> Material:
	var key := "car" + colour.to_html()
	if _mats.has(key): return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/car.gdshader")
	m.set_shader_parameter("albedo_tex", load(DIR + "cars_a.png")); m.set_shader_parameter("orm_tex", load(DIR + "cars_o.png"))
	m.set_shader_parameter("grime_tex", Street.tex(Street.TEX + "grime.png")); m.set_shader_parameter("pano_tex", Street.tex(Street.DIR + "pano.png"))
	m.set_shader_parameter("paint", colour)
	_mats[key] = m
	return m

static func load_kit() -> void:
	if _kit: return
	var s: Node3D = load(DIR + "kit.glb").instantiate()
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		var names := []
		for i in mi.mesh.get_surface_count():
			names.append(mi.mesh.surface_get_material(i).resource_name)
			mi.mesh.surface_set_material(i, _mat(names[i], "" if n in PLAIN else "ao_shop" if n in SHOP else "ao_walls" if n in WALLS or n.begins_with("row") or n.begins_with("shop") else "ao_kit"))
		_kit[n] = {mesh = mi.mesh, mats = names}
	s.free()
	s = load(DIR + "cars.glb").instantiate()
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false): _kit[String(mi.name)] = {mesh = mi.mesh, mats = ["car"]}
	s.free()

func put(n: String, at: Vector3, basis_ := Basis(), far := 0.0, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _kit[n].mesh; mi.transform = Transform3D(basis_, at)
	if not shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if far > 0.0: mi.visibility_range_end = far; mi.visibility_range_end_margin = 4.0
	add_child(mi)
	return mi

## Gives one model its own light, which can change colour or go out.
func _own_glow(mi: MeshInstance3D, n: String, key: String) -> void:
	var g: ShaderMaterial = _mat("glow").duplicate()
	glows[key] = g
	for i in _kit[n].mats.size(): if _kit[n].mats[i] == "glow": mi.set_surface_override_material(i, g)

func _painted(mi: MeshInstance3D, n: String, colour: Color) -> void:
	for i in _kit[n].mats.size(): if _kit[n].mats[i] == "metal": mi.set_surface_override_material(i, _mat("metal", "ao_kit", colour))

func dress(d: District, seed_: int) -> void:
	load_kit()
	_d = d; _rng.seed = seed_ + 77
	put("ground", Vector3.ZERO, Basis(), 0.0, false); put("machine", Vector3.ZERO, Basis(), 0.0, false); put("far", Vector3.ZERO, Basis(), 0.0, false)
	_terraces()
	for r in d.rows: _row(r)
	for h in d.houses: _house(h)
	for p in d.pieces: _piece(p)
	_merge()
	_only_cast(_blocks(_solid, "brick", Color.WHITE))
	if d.pieces.any(func(p): return p.kind == "van" or p.kind.begins_with("car_")):
		var cars := MeshInstance3D.new()
		cars.mesh = _shades.commit(); add_child(cars); _only_cast(cars)
	ruins = d.pieces.filter(func(p): return p.kind == "pillars").map(func(p): return p.at)
	_sites()
	_trimmings()
	_washing()
	_windy.assign(_mats.values().filter(func(m): return m is ShaderMaterial and (m.get_shader_parameter("sway") or m.get_shader_parameter("valance"))))
	_find_walls()
	_shine()
	_trace()

## Casts a shadow without being seen.
func _only_cast(mi: MeshInstance3D) -> void: mi.visible = false; _cast.append(mi)

## Adds a model to one big mesh for its part of town, so that a whole row of buildings is drawn at once.
func _join(n: String, at: Vector3, b: Basis, vista := false) -> void:
	var zone: Dictionary = _zones.get_or_add(Vector2i(4 * int(signf(at.x)) if vista else clampi(floori((at.x + 26.0) / 13.0), 0, 3), floori((at.z + 20.0) / 40.0) if vista else floori(at.z / 34.0)), {})
	for i in _kit[n].mats.size():
		var m: Material = _kit[n].mesh.surface_get_material(i)
		if not zone.has(m): zone[m] = SurfaceTool.new()
		zone[m].append_from(_kit[n].mesh, i, Transform3D(b, at))

func _merge() -> void:
	for key: Vector2i in _zones:
		var zone: Dictionary = _zones[key]
		var mesh := ArrayMesh.new()
		for m in zone: zone[m].set_material(m); zone[m].commit(mesh)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)
		if absi(key.x) == 4: _vistas.append([mi, key.x / 4, _d.near - 6.0 - 12.0 * District.SIDE_STREETS[0 if key.y >= 0 else 1]])
		else: _cast.append(mi)
	_zones.clear()

## Neighbouring buildings count together, as high as the lowest of them. A walk-in shop only counts above its ground floor.
func _find_walls() -> void:
	const SHY := 0.3 + STEP + 0.2  # the walls' own depth, then how far the eye can get before the next check
	for i in _d.rows.size():
		var low := INF; var lo := 0.0
		for j in range(i, _d.rows.size()):
			var r: Dictionary = _d.rows[j]
			if r.side != _d.rows[i].side or absf(r.at.z - _d.rows[i].at.z + (j - i) * District.WIDE) > 0.1: break
			low = minf(low, District.HEIGHTS[r.model])
			if r.model.begins_with("shop"): lo = 2.8
			var long := District.WIDE * (j - i + 1)
			_walls.append(AABB(Vector3(r.at.x - District.DEEP / 2, lo - (0.0 if lo else SHY + 1.0), r.at.z - District.WIDE / 2), Vector3(District.DEEP, low - lo + (0.0 if lo else SHY + 1.0), long)).grow(-SHY))
	for mi in get_children():
		if not mi is MeshInstance3D or not mi.visible or _vistas.any(func(v): return v[0] == mi): continue
		var b: AABB = (mi.transform * mi.get_aabb()).grow(0.3)  # room to sway
		if b.size.z < 60.0: _things.append([mi, range(8).map(func(k): return b.get_endpoint(k))])

## A thing is hidden only if one solid block stands between the eye and every corner of the box around it, so nothing in sight can vanish.
func _hide(eye: Vector3) -> void:
	_seen_from = eye
	for t in _things:
		var reach: float = t[0].visibility_range_end
		if reach > 0.0 and eye.distance_squared_to(t[0].position) > (reach + 8.0) ** 2: continue  # too far off to be drawn anyway
		var hidden := false
		for w in _walls:
			hidden = true
			for c: Vector3 in t[1]:
				if w.intersects_segment(eye, c) == null: hidden = false; break
			if hidden: break
		t[0].visible = not hidden

func _terraces() -> void:
	var low := ["low0t", "low1t", "low0t", "tall2", "low1t"]
	var tall := ["tall0", "tall1", "tall2", "tall1", "tall0"]
	var a := _rng.randi_range(0, 4)
	var k := Basis.from_scale(Vector3(12.0 / 12.2, 1, 1))
	for i in 10:
		if i in District.SIDE_STREETS: _side_street(_d.near - 12.0 * i); continue
		# The sun comes from the west, so that side is lower and lets it in.
		var w: String = low[(i + a) % 5]
		var e: String = tall[(i * 2 + a) % 5]
		_join(w, Vector3(-d_half(), 0, _d.near - 12.0 * i), Basis(Vector3.UP, PI / 2) * k); _edge.append([-1, _d.near - 12.0 * (i + 1), _d.near - 12.0 * i, HEIGHT[w]])
		_join(e, Vector3(d_half(), 0, _d.near - 12.0 * (i + 1)), Basis(Vector3.UP, -PI / 2) * k); _edge.append([1, _d.near - 12.0 * (i + 1), _d.near - 12.0 * i, HEIGHT[e]])
	for e in _edge:
		if e[3] < 3.0: _solid.append({at = Vector3(e[0] * 27.35, 1.3, (e[1] + e[2]) / 2), size = Vector3(2.2, 2.4, 12)}); continue
		_solid.append({at = Vector3(e[0] * 28.7, e[3] / 2, (e[1] + e[2]) / 2), size = Vector3(5, e[3], 12)}); _solid.append({at = Vector3(e[0] * 28.5, e[3] - 0.2, (e[1] + e[2]) / 2), size = Vector3(5.6, 0.3, 12)})
	for i in 9: if _rng.randf() < 0.5: put("pod", Vector3(25.95 * (1 if i % 2 else -1), 5.3, -8.0 - i * 11.5), Basis(Vector3.UP, -PI / 2 if i % 2 else PI / 2), 80.0, false)
	for i in 4:
		var n: String = ["tall2", "low0t", "low1t", "tall0"][i]
		var x := d_half() - 13.0 * i
		_join(n, Vector3(x, 0, _d.near), Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(13.0 / 12.2, 1, 1)))
		_solid.append({at = Vector3(x - 6.5, HEIGHT[n] / 2, _d.near + 2.7), size = Vector3(13, HEIGHT[n], 5)}); _solid.append({at = Vector3(x - 6.5, HEIGHT[n] - 0.2, _d.near + 2.5), size = Vector3(13, 0.3, 5.6)})

## A street that leads on into the city, with two containers across it.
func _side_street(z: float) -> void:
	for s in [-1, 1]:
		_edge.append([s, z - 12.0, z, 2.6])
		for i in 2: _painted(put("container", Vector3(s * 27.35, -District.KERB if z > 0.0 else 0.0, z - 3.0 - i * 6.0), Basis(Vector3.UP, PI / 2)), "container", PAINT[_rng.randi_range(0, 4)])
		for i in 3:
			var x: float = s * (27.0 + 12.2 * (i + (0 if s > 0 else 1)))
			# Fronts facing each other across it. The nearest corner belongs to the edge's own buildings.
			_join(["low1t", "tall1", "low0t"][i], Vector3(x, 0, z - 12.0), Basis(), true)
			_join(["tall2", "low0t", "tall1"][i], Vector3(x + 12.2, 0, z), Basis(Vector3.UP, PI), true)
		_join("tall0", Vector3(s * 65.0, 0, z if s < 0 else z - 12.0), Basis(Vector3.UP, s * -PI / 2), true)

func d_half() -> float: return _d.half

func _piece(p: Dictionary) -> void:
	if p.kind == "none": return
	var m := Fitted.pose(p, _kit)
	var n: String = m[0]
	if p.kind == "tree": _swaying(put("tree%d" % _rng.randi_range(0, 1), p.at, Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.85, 1.1))), "tree"); return
	# Furniture is only seen from close by, the compound's stores only through its gates, and the back streets end in haze.
	var indoors: bool = n in ["counter", "shelf"] or _d.houses.any(func(h): return absf(h.at.x - p.at.x) < 5.5 and absf(h.at.z - p.at.z) < 5.7)
	var mi := put(n, p.at, m[1], 28.0 if indoors else 62.0 if p.at.z < -98.0 else 80.0 if absf(p.at.x) > 7.0 else 0.0)
	if n.begins_with("car_"): _car(mi, n); return
	if n == "stall": stalls.append(Stall.new(p, mi)); add_child(stalls[-1]); stalls[-1].fell.connect(_fell.bind(mi))
	if indoors: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if n == "container": _paint = (_paint + _rng.randi_range(1, 4)) % 5; _painted(mi, n, PAINT[_paint])

## A parked car or van: the full model close by, a light one further off, and a plain shape inside the body for its shadow.
func _car(near: MeshInstance3D, n: String) -> void:
	var far := put(n + "_far", near.position, near.basis, near.visibility_range_end, false)
	far.visibility_range_begin = CAR_NEAR; far.visibility_range_begin_margin = 0.5
	near.visibility_range_end = CAR_NEAR; near.visibility_range_end_margin = 0.5; near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var kind := n.trim_prefix("car_")
	_shades.append_from(_kit[n + "_shade"].mesh, 0, near.transform)
	if not CAR_PAINT.has(kind): _paint = (_paint + _rng.randi_range(1, 4)) % 5
	var m := _car_paint(CAR_PAINT.get(kind, PAINT[_paint]))
	near.material_override = m; far.material_override = m

## One building in a row, its bare side walls, and now and then some of the network's hardware on the front.
func _row(r: Dictionary) -> void:
	var b := Basis() if r.side < 0.0 else Basis(Vector3.UP, PI)
	_join(r.model, r.at, b)
	for e in 2:
		if r.ends[e]: _join(r.model + "_" + r.ends[e], r.at + Vector3(0, 0, District.WIDE / 2 * (1 if e == 0 else -1)), Basis() if e == 0 else Basis(Vector3.UP, PI))
	var h: float = District.HEIGHTS[r.model]
	var lo := 2.8 if r.model.begins_with("shop") else 0.0
	_solid.append({at = r.at + Vector3.UP * (h + lo) / 2, size = Vector3(District.DEEP - 0.2, h - lo, District.WIDE)}); _solid.append({at = r.at + Vector3.UP * (h - 0.2), size = Vector3(District.DEEP + 0.5, 0.3, District.WIDE)})
	for f in [-r.side, r.side]:  # main street, then the back street
		var out := Vector3(f, 0, 0)
		if _rng.randf() < 0.3: put("pod", r.at + out * (District.DEEP / 2 + 0.05) + Vector3(0, 5.3, _rng.randf_range(-3, 3)), Basis(Vector3.UP, f * PI / 2), 80.0, false)
		if _rng.randf() < 0.6: put("lamp", r.at + out * District.DEEP / 2 + Vector3(0, 4.3, 5.2 * (1 if _rng.randf() < 0.5 else -1)), Basis(Vector3.UP, f * PI / 2), 80.0, false)

func _house(h: Dictionary) -> void:
	var boxes := _d.boxes.filter(func(b): return b.kind == "house" and absf(b.at.x - h.at.x) < 5.6 and absf(b.at.z - h.at.z) < 5.8)
	_blocks(boxes, "plaster", [Color(0.86, 0.78, 0.62), Color(0.70, 0.74, 0.68), Color(0.84, 0.72, 0.64)][_rng.randi_range(0, 2)])
	_blocks([{at = h.at + Vector3(0, 2.79, 0), size = Vector3(District.DEEP - 0.5, 0.06, District.WIDE - 0.5)}], "plaster", Color(0.8, 0.78, 0.74))
	_fit_out(h)
	for w in h.walls:
		var b := Basis() if w.along_x else Basis(Vector3.UP, PI / 2)
		for g in w.gaps:
			var at: Vector3 = w.mid + (Vector3(g[0], 0, 0) if w.along_x else Vector3(0, 0, g[0]))
			var n := "door_frame" if g[2] == "door" else "window_frame"
			put(n, at, b * Basis.from_scale(Vector3(g[1] / (1.3 if g[2] == "door" else 1.5), 1, 1)), 42.0, false)

## Fills a shop with what its sign promises. Everything hangs on a wall, lies flat, or stands on the counter and shelf, so nothing new gets in anybody's way.
func _fit_out(h: Dictionary) -> void:
	var trade := 1 if _d.rows.any(func(r): return r.model == "shop1" and r.at.distance_to(h.at) < 1.0) else 0
	var j: float = signf(_d.pieces.filter(func(p): return p.kind == "shelf" and p.at.distance_to(h.at) < 6.0)[0].at.z - h.at.z)
	# The models are drawn for a shop with its back to +X and its counter towards -Z. A mirrored shop uses the mirrored model.
	var b := Basis(Vector3(h.side, 0, 0), Vector3.UP, Vector3(0, 0, -j))
	var flip: bool = b.determinant() < 0.0
	if flip: b.x = -b.x
	var place := func(v: Vector3) -> Vector3: return h.at + Vector3(v.x * h.side, v.y, -v.z * j)
	for n in ["fit%d" % trade, "store"]: put(n + ("_m" if flip else ""), h.at, b, 24.0, false)
	put("tiles%d" % trade, h.at, Basis(Vector3.UP, 0.0 if h.side > 0 else PI), 45.0, false)
	# The lower half of the walls is painted, as in most old shops
	var band := []
	for w in h.walls:
		var cuts: Array = w.gaps.filter(func(g): return g[2] == "door").map(func(g): return Vector2(g[0] - g[1] / 2 - 0.1, g[0] + g[1] / 2 + 0.1))
		var from: float = -w.len / 2
		for c in cuts + [Vector2(w.len / 2, 0)]:
			for s in [-1.0, 1.0]:
				var o := Vector3(0, 0, s * 0.153) if w.along_x else Vector3(s * 0.153, 0, 0)
				var at: Vector3 = w.mid + o + (Vector3((from + c.x) / 2, 0, 0) if w.along_x else Vector3(0, 0, (from + c.x) / 2)) + Vector3.UP * 0.5
				if absf(at.x - h.at.x) > 5.25 or absf(at.z - h.at.z) > 5.4 or c.x - from < 0.1: continue  # only on the inside
				band.append({at = at, size = Vector3(c.x - from, 0.98, 0.006) if w.along_x else Vector3(0.006, 0.98, c.x - from)})
			from = c.y
	_blocks(band, "plaster", [Color(0.50, 0.26, 0.20), Color(0.36, 0.50, 0.46)][trade])
	var lit := _rng.randf() < 0.85
	for x in [-2.6, 3.4]:
		var on: bool = lit and x < 0.0
		var mi := put("ceiling_lamp", h.at + Vector3(x * h.side, 0, 0), Basis(), 26.0, false)
		_swaying(mi, "ceiling_lamp")
		var g: ShaderMaterial = _mat("glow").duplicate()
		g.set_shader_parameter("tint", Vector3(1.0, 0.72, 0.38)); g.set_shader_parameter("power", 3.0 if on else 0.06)
		for i in _kit.ceiling_lamp.mats.size(): if _kit.ceiling_lamp.mats[i] == "glow": mi.set_surface_override_material(i, g)
		if not on: continue
		var l := OmniLight3D.new()
		l.position = h.at + Vector3(x * h.side, 2.05, 0); l.light_color = Color(1.0, 0.74, 0.44); l.light_energy = 1.5; l.omni_range = 6.0; l.omni_attenuation = 1.3; l.light_specular = 0.3
		l.distance_fade_enabled = true; l.distance_fade_begin = 26.0; l.distance_fade_length = 8.0; add_child(l)
		if not _bad and _rng.randf() < 0.5: _bad = l; _bad_glow = g
	var words: String = ["TODAY\nONE LOAF EACH\nTHANK YOU FOR WAITING", "YOUR DOSE IS READY\nYOU DO NOT NEED TO ASK"][trade]
	var t := Label3D.new()
	t.text = words; t.font_size = 64; t.pixel_size = 0.0021; t.outline_size = 0; t.shaded = trade == 0; t.modulate = [Color(0.86, 0.85, 0.78), Color(0.62, 0.86, 1.0)][trade]
	t.position = place.call(Vector3(0.978, 2.37, -3.9)); t.rotation.y = -h.side * PI / 2; t.visibility_range_end = 26.0; t.layers = SHADED; add_child(t)
	put("poster%d" % _rng.randi_range(0, 3), place.call(Vector3(-3.9, 0.95, 5.35)), Basis(Vector3.UP, 0.0 if j > 0.0 else PI), 20.0, false)
	shops.append({trade = trade, lamp = h.at + Vector3(-2.6 * h.side, 2.2, 0), clock = place.call(Vector3(-0.6, 2.15, 5.3)), lit = lit})
	if trade == 0: shops[-1].radio = place.call(Vector3(-1.2, 1.2, -3.8))

## Gives one model materials that move in the wind.
func _swaying(mi: MeshInstance3D, kind: String) -> void:
	for i in mi.mesh.get_surface_count():
		var was: Material = mi.mesh.surface_get_material(i)
		if was.shader.resource_path.ends_with("glow.gdshader"): continue
		var key := kind + str(was.get_rid().get_id())
		if not _mats.has(key):
			var m: ShaderMaterial = was.duplicate()
			var s: Array = SWAY[kind]
			m.set_shader_parameter("sway", s[0]); m.set_shader_parameter("sway_from", s[1]); m.set_shader_parameter("sway_pow", s[2]); m.set_shader_parameter("blow", s[3]); _mats[key] = m
		mi.set_surface_override_material(i, _mats[key])

## Washing that nobody came back for, on lines across the back streets.
func _washing() -> void:
	for b in District.BANDS:
		for s in [-1, 1]:
			var z: float = b[0] - _rng.randf_range(9.0, 14.0)
			for i in 2:
				if _rng.randf() < 0.75: _swaying(put("washing%d" % _rng.randi_range(0, 1), Vector3(s * 21.5, _rng.randf_range(6.3, 7.4), z), Basis(Vector3.UP, PI if _rng.randf() < 0.5 else 0.0), 60.0, false), "washing")
				z -= _rng.randf_range(8.0, 13.0)

func indoors(p: Vector3) -> bool: return p.y < 2.8 and _d.houses.any(func(h): return absf(h.at.x - p.x) < 5.4 and absf(h.at.z - p.z) < 5.5)

func blow(gust: float) -> void:
	for m in _windy: m.set_shader_parameter("gust", gust)

func _sites() -> void:
	_own_glow(put("relay", _d.relay.at), "relay", "relay")
	_own_glow(put("core", _d.core.at), "core", "core")
	_own_glow(put("hatch", _d.hatch.at), "hatch", "hatch")
	glows.hatch.set_shader_parameter("tint", Vector3(1.0, 0.5, 0.15)); glows.hatch.set_shader_parameter("power", 0.5)
	for i in 2: _own_glow(put("junction", _d.junctions[i].at, Basis(Vector3.UP, 0.0 if _d.junctions[i].face > 0 else PI)), "junction", "junction%d" % i)
	for c in _d.crates: put("supply", c)
	for g in _d.gantries: put("gantry", g)
	for s in _d.signs: put("plate", s.at, Basis(Vector3.UP, atan2(s.out.x, s.out.z)), 60.0, false)
	for f in _d.fences:
		var n := maxi(1, roundi(f.size.x / 2.0))
		for i in n: put("fence", Vector3(f.at.x + ((i + 0.5) / n - 0.5) * f.size.x, 0, f.at.z), Basis.from_scale(Vector3(f.size.x / n / 2.0, 1, 1)))

func _trimmings() -> void:
	for i in 5:
		for s in [-1, 1]: put("lamp", Vector3(s * d_half(), 4.3, -9.0 - i * 24.0), Basis(Vector3.UP, -s * PI / 2), 90.0, false)
	# Cables across the streets
	for b in District.BANDS:
		for i in 3:
			var z: float = b[0] - 6.0 - i * 10.0 + _rng.randf_range(-2, 2)
			if _rng.randf() < 0.8: _swaying(put("wires", Vector3(0, 6.7, z), Basis(), 0.0, false), "wires")
			for s in [-1, 1]: if _rng.randf() < 0.5: _swaying(put("wires", Vector3(s * 21.5, 6.5, z + 4.0), Basis.from_scale(Vector3(0.75, 1, 1)), 0.0, false), "wires")
	# Posters on the compound wall, slogans on bare side walls
	for f in _d.fences: if f.size.x > 5.0: for i in 3: put("poster%d" % _rng.randi_range(0, 3), f.at + Vector3((i - 1) * 4.0, -0.7, 0.24), Basis(), 60.0, false)
	for r in _d.rows: for e in 2: if r.ends[e] == "party" and not r.model.begins_with("shop"):
		var o := 1.0 if e == 0 else -1.0
		put("graffiti", r.at + Vector3(-0.3, 1.0, o * (District.WIDE / 2 + 0.03)), Basis(Vector3.UP, 0.0 if e == 0 else PI), 60.0, false)
	for i in 60:
		var at := Vector3(_rng.randf_range(-25, 25), 0, _rng.randf_range(-111, 5))
		at.y = _d.ground(at)
		if _d.walkable(at): put("debris%d" % (i % 3), at, Basis(Vector3.UP, _rng.randf() * TAU), 40.0, false)

## Plain boxes as one textured mesh.
func _blocks(boxes: Array, mat: String, tint: Color) -> MeshInstance3D:
	var t: float = TILE[mat]
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array(); var n := PackedVector3Array(); var g := PackedFloat32Array(); var uv := PackedVector2Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
	for b in boxes:
		var h: Vector3 = b.size / 2
		for f in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
			if f == Vector3.DOWN and b.at.y - h.y < 0.01: continue
			var up := Vector3.FORWARD if absf(f.y) > 0.5 else Vector3.UP
			var r := up.cross(f)
			var i := v.size()
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p: Vector3 = b.at + (f + r * q.x + up * q.y) * h
				v.append(p); n.append(f); g.append_array([r.x, r.y, r.z, 1.0]); c.append(tint)
				uv.append(Vector2(p.dot(r), -p.dot(up)) / t)
			ix.append_array([i, i + 2, i + 1, i, i + 3, i + 2])
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TANGENT] = g; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = m; mi.material_override = _mat(mat); add_child(mi)
	return mi

# --- Light

## Draws the town once as the sun sees it. Its shadows are read from that picture, so they never change with where the player stands.
func _shine() -> void:
	var sun: Array = Street.info.sun
	_to_sun = -Vector3(sun[0], sun[2], -sun[1]).normalized()
	var side := Vector3.UP.cross(_to_sun).normalized()
	var view := Transform3D(Basis(side, _to_sun.cross(side), _to_sun), Vector3.ZERO)
	var town := view.affine_inverse() * AABB(Vector3(-28, -1, -115), Vector3(56, 20, 124))
	var high := maxf(town.size.y, town.size.x * SUN_MAP.y / SUN_MAP.x)
	const ROOM := 30.0  # for what stands outside the town and shades it
	view.origin = view.basis * (town.get_center() + Vector3(0, 0, town.size.z / 2 + ROOM))
	var deep := town.size.z + ROOM * 2
	_sun_from = Transform3D(Basis.from_scale(Vector3(float(SUN_MAP.y) / SUN_MAP.x / high, -1.0 / high, -1.0 / deep)), Vector3(0.5, 0.5, 0.0)) * view.affine_inverse()
	_sun.size = SUN_MAP; _sun.own_world_3d = true; _sun.transparent_bg = true; _sun.positional_shadow_atlas_size = 0
	_sun.render_target_update_mode = SubViewport.UPDATE_ONCE
	var eye := Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL; eye.size = high; eye.near = 0.01; eye.far = deep; eye.transform = view
	_sun.add_child(eye); add_child(_sun)
	eye.make_current()
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and mi not in _cast: _cast.append(mi)
	var ink := ShaderMaterial.new()
	ink.shader = load("res://shaders/sun_depth.gdshader"); ink.set_shader_parameter("sun_from", _sun_from)
	for mi in _cast:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var twin := MeshInstance3D.new()
		twin.mesh = mi.mesh; twin.transform = mi.transform; twin.material_override = ink
		_sun.add_child(twin); _twins[mi] = twin
	_cast.clear()

## A stall came down: its model is never shown again, and the sun's picture is drawn once more without it.
func _fell(_s: Stall, mi: MeshInstance3D) -> void:
	_things = _things.filter(func(t): return t[0] != mi)
	_twins[mi].visible = false; _sun.render_target_update_mode = SubViewport.UPDATE_ONCE

## Lettering uses a built-in material that cannot read the sun map, so each board is wholly in the sun or wholly out of it.
func sign_light(l: Label3D) -> void:
	var from := l.position + l.basis.z * 0.1
	for b in _d.boxes:
		if b.kind != "edge" and AABB(b.at - b.size / 2, b.size).intersects_ray(from, _to_sun) != null: l.layers = SHADED; return


## Draws the district from above into a small picture, then traces light through it on the graphics chip.
func _trace() -> void:
	const W := 216
	const H := 496
	var px := PackedByteArray()
	px.resize(W * H * 4)
	for i in W * H: px[i * 4 + 1] = 255; px[i * 4 + 2] = 255; px[i * 4 + 3] = 90
	var fill := func(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, pale: int) -> void:
		for z in range(clampi(roundi((z0 + 115.0) * 4), 0, H), clampi(roundi((z1 + 115.0) * 4), 0, H)):
			for x in range(clampi(roundi((x0 + 27.0) * 4), 0, W), clampi(roundi((x1 + 27.0) * 4), 0, W)):
				var i := (z * W + x) * 4
				if y0 < 0.3: px[i] = maxi(px[i], int(y1 * 10.0))
				else:
					px[i + 2] = int(y1 * 10.0) if px[i + 1] == 255 else maxi(px[i + 2], int(y1 * 10.0))
					px[i + 1] = mini(px[i + 1], int(y0 * 10.0))
				px[i + 3] = pale
	for b in _d.boxes:
		if b.kind in ["floor", "edge"]: continue
		fill.call(b.at.x - b.size.x / 2, b.at.x + b.size.x / 2, b.at.z - b.size.z / 2, b.at.z + b.size.z / 2, b.at.y - b.size.y / 2, b.at.y + b.size.y / 2, 175 if b.kind in ["block", "relay", "core", "sign"] else 85)
	for e in _edge: fill.call(-27.0 if e[0] < 0 else 26.0, -26.0 if e[0] < 0 else 27.0, e[1], e[2], 0.0, e[3], 90)
	fill.call(-27.0, 27.0, 7.0, 9.0, 0.0, 9.0, 90); fill.call(-27.0, 27.0, -115.0, -113.0, 0.0, 9.0, 180)
	var map := ImageTexture.create_from_image(Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, px))
	for v: SubViewport in [_view, _view2]:
		v.size = CELLS * 6; v.transparent_bg = true; v.disable_3d = true; v.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE; add_child(v)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/trace.gdshader"); m.set_shader_parameter("map", map)
	m.set_shader_parameter("to_sun", _to_sun)
	for v: SubViewport in [_view, _view2]: for f in 6: for l in 6:
		var r := ColorRect.new()
		r.position = Vector2(CELLS * Vector2i(f, l)); r.size = Vector2(CELLS)
		var k: ShaderMaterial = m.duplicate()
		k.set_shader_parameter("face", f); k.set_shader_parameter("level", [0.2, 1.1, 2.3, 4.0, 7.0, 12.0][l])
		if v == _view2: k.set_shader_parameter("again", 1.0); k.set_shader_parameter("before", _view.get_texture())
		r.material = k; r.visible = false; v.add_child(r)
	light_up(_mats.values())

## A few tiles each frame, so that a slow graphics chip never stalls on one long job.
func _process(_dt: float) -> void:
	# A side street can only be seen from straight across, or from the back street it leaves.
	var eye := get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else Vector3.ZERO
	for v in _vistas: v[0].visible = eye.y > 9.0 or absf(eye.z - v[2]) < 15.0 or (eye.x * v[1] > 16.5 and absf(eye.z - v[2]) < 45.0)
	if eye.distance_to(_seen_from) > STEP: _hide(eye)
	_time += _dt
	if _bad:  # the loose lamp: mostly steady, with short fits
		var k := 1.0 if fmod(_time, 11.0) > 1.6 else float(sin(_time * 43.0) + sin(_time * 27.1) > -0.3) * 0.75 + 0.1
		_bad.light_energy = 1.5 * k; _bad_glow.set_shader_parameter("power", 3.0 * k)
	if _tile > 72: return
	if _tile == 72:
		for m in _lit: m.set_shader_parameter("vol_tex", _view2.get_texture())
		_tile += 1; return
	var v := _view if _tile < 36 else _view2
	for i in 36: v.get_child(i).visible = i >= _tile % 36 and i < _tile % 36 + 3
	_tile += 3
	v.render_target_update_mode = SubViewport.UPDATE_ONCE

## Whether the light has been everywhere, and the town is drawn with it.
func traced() -> bool: return _tile > 72

## Lets materials see this district's light.
func light_up(mats: Array) -> void:
	for m: Material in mats:
		if m is ShaderMaterial:
			m.set_shader_parameter("vol_tex", (_view2 if _tile > 72 else _view).get_texture()); m.set_shader_parameter("vol_on", 1.0); _lit.append(m)
			m.set_shader_parameter("sun_tex", _sun.get_texture()); m.set_shader_parameter("sun_from", _sun_from); m.set_shader_parameter("to_sun", _to_sun); m.set_shader_parameter("sun_on", 1.0)

static func lights_out(mats: Array) -> void: for m: Material in mats: if m is ShaderMaterial: m.set_shader_parameter("vol_on", 0.0); m.set_shader_parameter("vol_tex", null); m.set_shader_parameter("sun_on", 0.0); m.set_shader_parameter("sun_tex", null)
