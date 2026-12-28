extends SceneTree
## Rule tests without graphics. Run: Godot --headless --path game -s tests/rules.gd

var fails := 0
const DT := 1.0 / 60.0
func check(what: String, ok: bool, got = "") -> void:
	if not ok: fails += 1
	print(("ok    " if ok else "FAIL  ") + what + ("" if ok else "   got " + str(got)))
func run(r: Rifle, secs: float, held := {}, tap := {}) -> Array:
	var all := []
	for i in roundi(secs / DT):
		var c := held.duplicate()
		if i == 0: c.merge(tap)
		all += r.tick(c, true, DT)
	return all

func _initialize() -> void: _go.call_deferred()

func _go() -> void:
	var r := Rifle.new()
	var n := run(r, 1.0, {trigger = true}).count("shot")
	check("fires 750 rounds a minute", n in [12, 13], n)
	run(r, 5.0, {trigger = true})
	check("31 rounds: 30 plus one chambered", r.mag == 0 and not r.chamber, [r.mag, r.chamber])
	run(r, 0.1); check("empty rifle clicks once", run(r, 0.5, {trigger = true}).count("dry") == 1)
	var e := run(r, 4.0, {}, {reload = true})
	check("empty reload works the bolt", e.has("bolt") and r.chamber and r.mag == 29 and r.spares.size() == 3, [e, r.mag, r.spares])
	r = Rifle.new(); r.auto = false
	check("single shot fires once per pull", run(r, 1.0, {trigger = true}).count("shot") == 1)
	r = Rifle.new(); r.mag = 11
	run(r, 4.0, {}, {reload = true})
	check("careful reload keeps the part-used magazine and the chambered round", r.mag == 30 and r.chamber and r.spares.has(11) and r.spares.size() == 4, r.spares)
	r = Rifle.new(); r.mag = 11
	run(r, 0.15, {}, {reload = true}); run(r, 3.0, {}, {reload = true})
	check("speed reload drops it", r.mag == 30 and r.spares.size() == 3 and not r.spares.has(11) and r.dropped == 11, r.spares)
	r = Rifle.new(); r.mag = 0; r.spares = [4, 22, 9]
	run(r, 4.0, {}, {reload = true}); check("picks the fullest spare", r.mag == 22 and r.spares == ([4, 9] as Array[int]), [r.mag, r.spares])
	r = Rifle.new(); check("cannot fire mid-reload", run(r, 1.5, {trigger = true}, {reload = true}).count("shot") <= 0)
	r = Rifle.new(); r.spares = []; run(r, 1.0, {}, {reload = true}); check("no spares: keeps the magazine", r.mag == 30 and r.action == "")
	# Ballistics against walls at known distances, sighted in at 50 m
	var world := Node3D.new(); root.add_child(world)
	var b := Ballistics.new(); world.add_child(b)
	var hits := []
	b.hit.connect(func(_c, at, _n, v): hits.append([at, v.length()]))
	for d in [10.0, 50.0, 100.0]:
		var w := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bs := BoxShape3D.new()
		bs.size = Vector3(4, 4, 0.05); cs.shape = bs; w.add_child(cs); w.position = Vector3(0, 0, -d); world.add_child(w)
		await physics_frame; await physics_frame
		var z := Ballistics.zero(0.066, 50.0)
		b.fire(Vector3(0, -0.066, 0), Vector3(0, sin(z), -cos(z)))
		for i in 20: b.tick(DT)
		w.free()
	check("three bullets, three hits", hits.size() == 3, hits.size())
	if hits.size() == 3:
		check("5 cm low at 10 m", absf(hits[0][0].y + 0.053) < 0.006, hits[0][0].y)
		check("on the dot at 50 m", absf(hits[1][0].y) < 0.004, hits[1][0].y)
		check("3 cm high at 100 m, as calculated", absf(hits[2][0].y - 0.031) < 0.005, hits[2][0].y)
		check("slows with distance", hits[2][1] < hits[0][1] - 50, [hits[0][1], hits[2][1]])
	print("FAILED %d" % fails if fails else "ALL PASSED"); quit(1 if fails else 0)
