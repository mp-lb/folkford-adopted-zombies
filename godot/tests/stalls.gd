extends SceneTree
## Bullets take market stalls apart, and what is left hides nobody.
## Run: Godot --headless --fixed-fps 60 --path game -s tests/stalls.gd

var fails := 0

func _initialize() -> void: _go.call_deferred()

func check(what: String, ok: bool, got = "") -> void:
	if not ok: fails += 1
	print(("ok    " if ok else "FAIL  ") + what + "   " + str(got))

func _go() -> void:
	Street.load_info()
	root.add_child(Camera3D.new())
	var d := District.new(); root.add_child(d)
	var n := 1
	while true:  # a town with a stall in it
		d.build(n)
		if d.pieces.any(func(p): return p.kind == "stall"): break
		d.free(); d = District.new(); root.add_child(d); n += 1
	Fitted.fit(d)
	var city := City.new(); d.add_child(city); city.dress(d, n)
	var sq := Squad.new(d); root.add_child(sq)
	await physics_frame; await physics_frame
	var s: Stall = city.stalls[0]
	var whole: int = Stall._parts.reduce(func(n_, q): return n_ + q.faces.size(), 0)
	check("the model comes apart", Stall._parts.size() > 50, Stall._parts.size())
	check("36 vegetables", Stall._parts.filter(func(q): return q.goods).size() == 36)
	var box := AABB(Stall._parts[0].mid, Vector3.ZERO)
	for q in Stall._parts: box = box.merge(AABB(q.mid - q.size / 2, q.size))
	check("its parts fill the same space", box.position.distance_to(s._model.mesh.get_aabb().position) < 0.02 and box.size.distance_to(s._model.mesh.get_aabb().size) < 0.02, box)
	var a := s.transform * Vector3(0.3, 0.6, 3.0); var b := s.transform * Vector3(0.3, 0.6, -3.0)
	check("it hides what is behind it", not sq.clear(a, b))
	check("nobody walks through it", not d.walkable(s.position))
	var near := d.covers.filter(func(c): return c.at.distance_to(s.position) < 1.8)
	check("soldiers use it as cover", near.size() > 0, near.size())
	var f := Foe.new(sq, 0, near[0].at); sq.foes.append(f); f.take(near[0], true)
	var along := -s.transform.basis.z
	s.hit(s.transform * Stall._parts.filter(func(q): return q.goods)[4].mid, along)
	check("a hit knocks goods off", s._left.size() < Stall._parts.size() and s._loose.size() > 0, s._loose.size())
	check("bullets pass where they were", s._shape.get_faces().size() < whole and not s.broken, [s._shape.get_faces().size(), whole])
	for i in Stall.HEALTH - 2: s.hit(s.transform * Vector3(0.3, 0.6, 0.5), along)
	check("it stands until the last bullet", not s.broken)
	s.hit(s.transform * Vector3(0.3, 0.6, 0.5), along)
	check("then it falls", s.broken)
	var gone := d.remove(s.piece); sq.bared(gone)
	check("whoever hid there looks for another place", sq._orders.has(f))
	await physics_frame; await physics_frame
	check("nothing hides behind the wreck", sq.clear(a, b))
	check("people walk where it stood", d.walkable(s.position) and d.path(a, b).size() > 0)
	check("no cover is left there", not d.covers.any(func(c): return c.at.distance_to(s.position) < 1.4))
	for i in 220: await physics_frame
	var high := 0.0; var low := 0.0; var wide := 0.0; var pace := 0.0
	for q in s._loose:
		high = maxf(high, q.position.y); low = minf(low, q.position.y); wide = maxf(wide, Vector2(q.position.x, q.position.z).length()); pace = maxf(pace, q.linear_velocity.length())
	check("the pieces lie on the ground, near by", high < 0.8 and low > -0.05 and wide < 9.0, [high, low, wide, pace])
	for i in 60: await physics_frame
	check("the wreck is drawn as one", s._loose.is_empty() and s._wreck != null and s._wreck.mesh.get_surface_count() == 2)
	print("FAILED %d" % fails if fails else "ALL PASSED"); quit(1 if fails else 0)
