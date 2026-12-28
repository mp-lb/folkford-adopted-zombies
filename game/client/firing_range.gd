class_name FiringRange
extends Node3D
## Gray-box range: steel at known distances, cover to shoot from, and a timed drill.

const COUNT := 12
const PENALTY := 3.0
const SAVE := "user://drill.json"
const SPOTS := [Vector3(-3.0, 0, -9), Vector3(1.8, 0, -11), Vector3(4.6, 0, -14), Vector3(-5.2, 0, -16), Vector3(-0.6, 1.25, -18.6), Vector3(3.2, 0, -21), Vector3(-3.6, 0, -24), Vector3(6.0, 0, -27), Vector3(3.8, 0, -30), Vector3(-6.0, 1.25, -32.6), Vector3(5.0, 0, -38), Vector3(7.0, 0, -45)]
var sfx: Sfx
var shooter: Shooter
var state := "idle"
var last := {}
var best := 0.0
var _pop: Array[Target] = []
var _start: Target
var _board := Label3D.new()
var _order := []
var _live := {}
var _clock := 0.0
var _wait := 0.0
var _misses := 0
var _shots0 := 0
var _heads := 0
var _mats := {}

func _ready() -> void:
	Street.add_light(self, 0.62)
	_build()
	if FileAccess.file_exists(SAVE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if d is Dictionary: best = float(d.get("best", 0.0))
	_show("SHOOT THE ORANGE PLATE\nTO START THE DRILL")

func box(at: Vector3, size: Vector3, shade := 0.5, turn := 0.0) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size; cs.shape = bs; b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size; mi.mesh = bm
	if not _mats.has(shade):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/graybox.gdshader"); m.set_shader_parameter("colour", Color(shade, shade, shade * 1.02)); _mats[shade] = m
	mi.material_override = _mats[shade]
	if maxf(size.x, size.z) > 40.0: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # huge casters waste shadow precision
	b.add_child(mi); b.position = at; b.rotation.y = turn
	add_child(b)

func label(text: String, at: Vector3, size := 48, turn := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text; l.font_size = size; l.pixel_size = 0.005; l.position = at; l.rotation.y = turn
	l.modulate = Color(0.12, 0.13, 0.14); l.outline_size = 0
	add_child(l)
	return l

func _build() -> void:
	box(Vector3(0, -0.5, -50), Vector3(46, 1, 130), 0.46)
	box(Vector3(-23, 2.5, -50), Vector3(1, 5, 130), 0.54); box(Vector3(23, 2.5, -50), Vector3(1, 5, 130), 0.54)
	box(Vector3(0, 4, -110), Vector3(46, 8, 1), 0.40); box(Vector3(0, 2.5, 14), Vector3(46, 5, 1), 0.54)
	# Firing bay: bench, supply crate and roof
	box(Vector3(0, 3.1, 1.5), Vector3(13, 0.2, 5), 0.36)
	for x in [-6.4, 6.4]: box(Vector3(x, 1.5, -0.8), Vector3(0.25, 3, 0.25), 0.36); box(Vector3(x, 1.5, 3.8), Vector3(0.25, 3, 0.25), 0.36)
	box(Vector3(2.6, 0.5, -0.4), Vector3(3.0, 1.0, 0.55), 0.62)
	box(Vector3(-4.6, 0.45, 2.6), Vector3(1.5, 0.9, 0.8), 0.24); label("AMMO  [F]", Vector3(-4.6, 0.62, 2.195), 44, PI).modulate = Color(0.95, 0.55, 0.2)
	label("AMMO  [F]", Vector3(-4.6, 0.62, 3.005), 44).modulate = Color(0.95, 0.55, 0.2)
	# Drill lane: walls and windows in the middle
	for w in [[-3.6, -10, 2.2, 1.1], [2.4, -12.2, 2.6, 1.1], [5.4, -15, 1.2, 2.4], [-5.8, -17, 1.6, 1.2], [3.8, -22, 2.4, 1.1], [-3.0, -25, 1.8, 1.2], [6.4, -28, 1.4, 2.2], [4.0, -31, 2.8, 1.1], [5.4, -39, 2.0, 1.1], [7.4, -46, 2.2, 1.1]]:
		box(Vector3(w[0], w[3] / 2, w[1]), Vector3(w[2], w[3], 0.3), 0.58)
	for w in [[-0.6, -18.3, 3.6], [-6.0, -32.3, 3.4]]:
		box(Vector3(w[0], 1.1, w[1]), Vector3(w[2], 2.2, 0.3), 0.60); box(Vector3(w[0], 3.4, w[1]), Vector3(w[2], 0.5, 0.3), 0.60)
		for s in [-1, 1]: box(Vector3(w[0] + s * (w[2] / 2 - 0.35), 2.7, w[1]), Vector3(0.7, 1.0, 0.3), 0.60)
	# Steel lane on the left
	for d in [10, 25, 50, 100]:
		var x := -12.0 - log(d / 10.0) * 1.6
		for i in 2:
			var t := Target.new(true, Color(0.86, 0.86, 0.84) if i == 0 else Color(0.80, 0.24, 0.16), 1.0 if i == 0 else 0.5)
			t.position = Vector3(x + i * 1.3, 0, -d); add_child(t)
			t.struck.connect(_steel)
		label("%d m" % d, Vector3(x + 0.65, 0.35, -d + 0.8), 110)
	# Movement lane on the right: corner to lean round, wall to rest on, gap to crawl through
	box(Vector3(11, 1.4, -4), Vector3(3.0, 2.8, 0.4), 0.56); box(Vector3(17, 0.5, -4), Vector3(3.6, 1.0, 0.5), 0.62)
	box(Vector3(11, 1.95, -9), Vector3(4, 2.1, 2.5), 0.50); box(Vector3(9.2, 0.45, -9), Vector3(0.4, 0.9, 2.5), 0.50); box(Vector3(12.8, 0.45, -9), Vector3(0.4, 0.9, 2.5), 0.50)
	box(Vector3(17, 2.05, -9), Vector3(4, 1.4, 2.5), 0.50); box(Vector3(15.2, 0.7, -9), Vector3(0.4, 1.4, 2.5), 0.50); box(Vector3(18.8, 0.7, -9), Vector3(0.4, 1.4, 2.5), 0.50)
	label("LEAN  [Q] [E]", Vector3(11, 1.9, -3.79), 60); label("REST", Vector3(17, 0.6, -3.74), 60); label("CRAWL  [Z]", Vector3(11, 1.6, -7.74), 50); label("CROUCH  [C]", Vector3(17, 1.9, -7.74), 50)
	for i in 3:
		var t := Target.new(true, Color(0.86, 0.86, 0.84)); t.position = Vector3(10.5 + i * 3.2, 0, -20 - i * 7); add_child(t); t.struck.connect(_steel)
	_start = Target.new(true, Color(0.95, 0.42, 0.08), 0.5); _start.position = Vector3(-1.6, 0, -6); add_child(_start)
	_start.struck.connect(func(t, h): _steel(t, h); if state == "idle": _begin())
	for p in SPOTS:
		var t := Target.new(false, Color(0.13, 0.14, 0.15)); t.position = p; add_child(t)
		t.set_up(false); t.fell.connect(_down); t.struck.connect(_soft); _pop.append(t)
	box(Vector3(-4.1, 2.85, -3.4), Vector3(3.0, 1.7, 0.12), 0.16)
	_board.pixel_size = 0.0042; _board.font_size = 46; _board.position = Vector3(-4.1, 2.85, -3.33); _board.outline_size = 0; _board.modulate = Color(0.94, 0.93, 0.88)
	add_child(_board)

func near_supply() -> bool: return Vector2(shooter.body.position.x + 4.6, shooter.body.position.z - 2.6).length() < 1.9
func live_at() -> Array: return _live.keys().map(func(t): return [t.position.x, t.position.y + 1.2, t.position.z])
func _show(s: String) -> void: _board.text = s
func _steel(t: Target, _h: bool) -> void: sfx.play_at("steel", t.position + Vector3.UP * 1.2, 7.0)
func _soft(t: Target, head: bool) -> void:
	sfx.play_at("impact", t.position + Vector3.UP * 1.2, 2.0)
	if head and state == "run": _heads += 1

func on_hit(c: Object, at: Vector3) -> void: if c is Target: c.take(at)

func _begin() -> void:
	state = "ready"; _wait = randf_range(1.6, 3.0)
	_order = range(SPOTS.size()); _order.shuffle(); _order.resize(COUNT)
	for t in _pop: t.clear_marks()
	_show("READY")

func _down(t: Target) -> void:
	sfx.play_at("popup", t.position, 0.0)
	_live.erase(t)

func _process(dt: float) -> void:
	match state:
		"ready":
			_wait -= dt
			if _wait <= 0.0:
				state = "run"; _clock = 0.0; _misses = 0; _heads = 0; _shots0 = shooter.shots; _live = {}
				sfx.play("beep"); _show("GO")
		"run":
			_clock += dt
			for t: Target in _live.keys():
				_live[t] -= dt
				if _live[t] <= 0.0: t.set_up(false); _live.erase(t); _misses += 1; sfx.play_at("popup", t.position, -4.0)
			if _live.is_empty():
				if _order.is_empty(): _finish(); return
				for i in mini([1, 1, 2, 2, 3].pick_random(), _order.size()):
					var t: Target = _pop[_order.pop_back()]
					t.set_up(true); _live[t] = 4.5; sfx.play_at("popup", t.position, 2.0)

func _finish() -> void:
	state = "idle"
	sfx.play("beep", 0.0, 0.0)
	var fired := shooter.shots - _shots0
	var total := _clock + _misses * PENALTY
	last = {time = snappedf(total, 0.01), missed = _misses, fired = fired, heads = _heads}
	var record := _misses < COUNT and (best <= 0.0 or total < best)
	if record:
		best = total
		var f := FileAccess.open(SAVE, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify({best = best}))
	_show("%s%.2f s\n%d of %d down\n%d rounds, %d to the head\nBEST  %.2f s\nOrange plate to go again" % ["NEW BEST  " if record else "", total, COUNT - _misses, COUNT, fired, _heads, best])
