extends SceneTree
## Dead soldiers must fall, stay in one piece, stay above the ground, bend only the right way, and come to rest.
## Run: Godot --headless --fixed-fps 60 --path game -s tests/ragdoll.gd

const DT := 1.0 / 60.0
var fails := 0

func _initialize() -> void: _go.call_deferred()

func check(what: String, ok: bool, got = "") -> void:
	if not ok: fails += 1
	print(("ok    " if ok else "FAIL  ") + what + "   " + str(got))

func box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new(); var c := CollisionShape3D.new(); var s := BoxShape3D.new()
	s.size = size; c.shape = s; b.add_child(c); b.position = at; root.add_child(b)

func _go() -> void:
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 1)
	root.add_child(Camera3D.new())
	box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	var yard := Yard.new(); root.add_child(yard)
	var sq := Squad.new(yard); root.add_child(sq)
	var sfx := Sfx.new(); root.add_child(sfx); sfx.underfoot = func(_p): return "step"
	var cases := []; var x := -40.0
	for pose in [["standing", 0.0, 0.0], ["running", Foe.RUN, 0.0], ["hiding", 0.0, 1.0]]:
		for blow in [["front", Vector3(0, 0, 1), 1.35], ["behind", Vector3(0, 0, -1), 1.35], ["side", Vector3(1, 0, 0), 1.2], ["head", Vector3(0, 0, 1), 1.7], ["leg", Vector3(0, 0, 1), 0.4], ["blast", Vector3(4, 5, 0), INF], ["wall", Vector3(0, 0, 1), 1.35]]:
			x += 4.0
			var f := Foe.new(sq, 0, Vector3(x, 0, 0)); var v := FoeView.new(sfx); root.add_child(v)
			if blow[0] == "wall": box(Vector3(x, 0.525, -0.78), Vector3(3.4, 1.05, 0.4))
			f.speed = pose[1]; f.low = pose[2]; f.aiming = true; v.wear(f)
			for i in 40: v._stride = -99.0; v.update(DT)
			cases.append({name = "%s, %s" % [pose[0], blow[0]], f = f, v = v, blow = blow, gap = 0.0, where = "", torn = 0, low = 0.0, knee = 0.0, back = 0.0, fast = 0.0, t = 0.0})
	await physics_frame
	for c in cases:
		var f: Foe = c.f; var b: Array = c.blow
		f.mode = Foe.DEAD
		f.struck = f.pos + Vector3(0.06, b[2] - f.low * 0.5, 0) if is_finite(b[2]) else Vector3.INF; f.blow = b[1] * (45.0 if is_finite(b[2]) else 70.0)
	var worst := 0
	for i in 460:
		await physics_frame
		var t0 := Time.get_ticks_usec()
		for c in cases: _look(c)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
	for c in cases:
		var v: FoeView = c.v; var sk := v._sk
		var chest := (sk.global_transform * sk.get_bone_global_pose(Ragdoll.bone(sk, "chest"))).origin; var head := (sk.global_transform * sk.get_bone_global_pose(Ragdoll.bone(sk, "head"))).origin
		var ok: bool = c.gap < (0.08 if c.blow[0] == "wall" else 0.05) and c.low > -0.06 and c.knee < 12.0 and c.back < 20.0 and v._doll.asleep and c.t < Ragdoll.LIMIT - 0.1 and c.fast < 14.0
		check(c.name, ok and (chest.y < 0.6 or c.blow[0] == "wall"), "joints open %.3f at %s, %d steps over 5 cm  lowest %.2f  knee wrong way %.0f  elbow %.0f  top speed %.1f  still after %.1f s  chest %.2f  head %.2f  moved %.1f %.1f" % [c.gap, c.where, c.torn, c.low, c.knee, c.back, c.fast, c.t, chest.y, head.y, chest.x - c.f.pos.x, chest.z])
	check("everybody is frozen in the end", root.find_children("*", "RigidBody3D", true, false).all(func(b): return b.freeze))
	await _pile(sq, sfx)
	cases[0].v.rest(); cases[0].v.wear(Foe.new(sq, 0, Vector3.ZERO))
	var sk: Skeleton3D = cases[0].v._sk
	check("a view can be worn again", sk.get_bone_global_pose(Ragdoll.bone(sk, "head")).origin.y > 1.4 and sk.get_bone_pose(Ragdoll.bone(sk, "gun")).is_equal_approx(sk.get_bone_rest(Ragdoll.bone(sk, "gun"))))
	print("slowest step, 21 bodies: %.1f ms of script" % (worst / 1000.0))
	print("FAILED %d" % fails if fails else "ALL PASSED"); quit(1 if fails else 0)

func _look(c: Dictionary) -> void:
	c.v.update(DT)
	var d: Ragdoll = c.v._doll
	if not d or d.asleep: return
	c.t += DT
	for s in Ragdoll.SWINGS + Ragdoll.HINGES + [["fore.L", "arm.L"], ["fore.R", "arm.R"]]:
		var a: RigidBody3D = d.bodies[s[1]]; var b: RigidBody3D = d.bodies[s[0]]
		var open := (a.transform * (d._origin(s[0]) - d._origin(s[1]))).distance_to(b.position)
		if open > 0.05: c.torn += 1
		if open > c.gap: c.gap = open; c.where = s[0]
	for n in d.bodies: c.low = minf(c.low, d.bodies[n].position.y); if n != "gun": c.fast = maxf(c.fast, d.bodies[n].linear_velocity.length())
	for s in ["L", "R"]:
		var q: Basis = d.bodies["thigh." + s].basis.inverse() * d.bodies["shin." + s].basis
		c.knee = maxf(c.knee, rad_to_deg(atan2(q.y.z, q.y.y)))  # forward is wrong
		var up := d._dir("arm." + s); var down := d._dir("fore." + s); var axis := up.cross(down).normalized()
		var e: Basis = d.bodies["arm." + s].basis.inverse() * d.bodies["fore." + s].basis
		c.back = maxf(c.back, -rad_to_deg(up.signed_angle_to(e * down, axis)))

func trunk(v: FoeView) -> Vector3: return v._doll.bodies.chest.transform * Vector3(0, 0.2, 0)

## How deep any part of one body is in another, in metres. Parts that touched at the moment of death do not count.
func sunk(a: Ragdoll, b: Ragdoll) -> float:
	var most := 0.0; var space := root.get_world_3d().direct_space_state
	for n in a.bodies: for f in Ragdoll._forms[n]:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = f[0]; q.transform = a.bodies[n].transform * f[1]; q.collision_mask = Ragdoll.LAYER
		var ex: Array[RID] = []
		for o in a.bodies.values() + a.bodies[n].get_collision_exceptions(): ex.append(o.get_rid())
		for d in root.get_tree().get_nodes_in_group("fallen"): if d != b: for o in d.bodies.values(): ex.append(o.get_rid())
		for o in b.bodies.values(): if a.bodies[n] in o.get_collision_exceptions(): ex.append(o.get_rid())
		q.exclude = ex
		var p := space.collide_shape(q, 8)
		var deep := 0.0
		for i in p.size() / 2: deep = maxf(deep, p[i * 2].distance_to(p[i * 2 + 1]))
		if deep > 0.06: print("      %s is %.2f m deep in %s" % [n, deep, space.intersect_shape(q, 8).map(func(r): return b.bodies.find_key(r.collider))])
		most = maxf(most, deep)
	return most

## Six soldiers die in a pit, one after another, each standing in the bodies of the others.
func _pile(sq: Squad, sfx: Sfx) -> void:
	var views: Array[FoeView] = []; var fast := 0.0
	for s in [-1, 1]: box(Vector3(s * 1.2, 0.6, 60), Vector3(0.4, 1.2, 2.8)); box(Vector3(0, 0.6, 60 + s * 1.2), Vector3(2.0, 1.2, 0.4))
	for i in 6:
		var f := Foe.new(sq, i, Vector3(0, 0, 60)); f.yaw = i * 1.1; var v := FoeView.new(sfx); root.add_child(v); v.wear(f); v.update(DT); views.append(v)
		f.mode = Foe.DEAD; f.struck = f.pos + Vector3(0, 1.35, 0); f.blow = f.forward() * -30.0
		for k in 150:
			await physics_frame
			for w in views:
				w.update(DT)
				if not w._doll.asleep: for n in w._doll.bodies: if n != "gun": fast = maxf(fast, w._doll.bodies[n].linear_velocity.length())
	for k in 500:
		await physics_frame
		for w in views: w.update(DT)
	var deep := 0.0; var high := 0.0
	for a in views: for b in views: if a != b: deep = maxf(deep, sunk(a._doll, b._doll))
	for v in views: high = maxf(high, trunk(v).y)
	check("a pile: comes to rest", views.all(func(v): return v._doll.asleep))
	check("a pile: bodies lie on each other", high > 0.45, "highest trunk %.2f m" % high)
	check("a pile: bodies stay out of each other", deep < 0.06, "deepest %.3f m" % deep)
	check("a pile: nobody is thrown about", fast < 9.0, "top speed %.1f" % fast)
	# Take away all but the highest body: it must come down.
	views.sort_custom(func(a, b): return trunk(a).y > trunk(b).y)
	for v in views.slice(1): v.rest()
	for k in 500: await physics_frame; views[0].update(DT)
	check("a body falls when what it lay on is gone", views[0]._doll.asleep and trunk(views[0]).y < 0.4, "%.2f m, was %.2f" % [trunk(views[0]).y, high])
