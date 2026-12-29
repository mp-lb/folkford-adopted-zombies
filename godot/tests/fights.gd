extends SceneTree
## Plays whole fights without graphics and checks that they differ. A simple stand-in shoots back from cover.
## Run: Godot --headless --fixed-fps 60 --path game -s tests/fights.gd -- first=1 count=4

const DT := 1.0 / 60.0

func _initialize() -> void: Engine.set_meta("sim", true); _go.call_deferred()

func _go() -> void:
	var o := {first = 1, count = 4}
	for a in OS.get_cmdline_user_args(): var kv := a.split("="); o[kv[0]] = int(kv[1])
	for s in range(o.first, o.first + o.count):
		var r := await _fight(s)
		print("FIGHT ", JSON.stringify(r))
	quit()

func _fight(s: int) -> Dictionary:
	seed(s)
	var y := Yard.new(); root.add_child(y); y.build(s)
	var sq := Squad.new(y); root.add_child(sq)
	var me := PlayerMotor.make_body(); root.add_child(me); me.position = y.start
	var mine := Ballistics.new(); root.add_child(mine)
	var st := {hp = Kit.HEALTH, hits = 0, near = 0, shots = 0, marked = 0, calls = {}}
	sq.bullets.hit.connect(func(c, _a, _n, _v): if c == me: st.hits += 1; st.hp -= 42.0)
	sq.bullets.flew.connect(func(a, b, _k): if Geometry3D.get_closest_point_to_segment(me.position + Vector3.UP * 1.5, a, b).distance_to(me.position + Vector3.UP * 1.5) < 1.2: st.near += 1)
	sq.fired.connect(func(_f, _a, _d): st.shots += 1)
	sq.called.connect(func(_w, what): st.calls[what] = st.calls.get(what, 0) + 1)
	mine.flew.connect(func(a, b, _k): sq.passed(a, b))
	mine.hit.connect(func(c, _a, _n, _v): if c.has_meta("foe"): c.get_meta("foe").hurt(mine.last_shape, me.position)
	elif c.has_meta("scout"): c.get_meta("scout").hurt())
	await physics_frame; await physics_frame
	sq.spawn(6, 1 if s % 2 == 0 else 0, Vector3(randf_range(-12, 12), 0, -50))
	# The stand-in walks to a cover point in the near half, then ducks and shoots from it.
	var spots := y.covers.filter(func(c): return c.at.z > -20 and c.at.z < -4 and c.face.z < -0.5)
	var spot: Dictionary = spots.pick_random() if spots else {at = y.start, peek = y.start}
	var way := y.path(me.position, spot.at)
	var i := 0
	var t := 0.0
	var first := 0.0
	var angles := {}
	var up := true
	var cool := 2.0
	var stuck := 0.0
	var closest := 99.0
	while t < 150.0 and st.hp > 0.0 and sq.alive():
		var c := PlayerMotor.Cmd.new()
		if i < way.size():
			var d := way[i] - Vector2(me.position.x, me.position.z)
			if d.length() < 0.35: i += 1
			c.yaw = atan2(-d.x, -d.y); c.move = Vector2(0, 1)
		else:
			cool -= DT
			if cool < 0.0: up = not up; cool = randf_range(1.0, 2.2) if up else randf_range(0.8, 2.0)
			c.buttons = 0 if up else PlayerMotor.CROUCH
		PlayerMotor.step(me, c)
		var eye := me.position + Vector3.UP * (1.66 if c.buttons == 0 else 1.05)
		sq.tick({pos = me.position, eye = eye, chest = eye + Vector3.DOWN * 0.35, stance = c.buttons, speed = me.velocity.length(), alive = true}, DT)
		mine.tick(DT)
		if up and i >= way.size() and Engine.get_physics_frames() % 14 == 0:
			for f in sq.alive():
				if sq.clear(eye, f.eye()):
					var dir := (f.eye() + Vector3.DOWN * 0.25 - eye).normalized() + Vector3(randfn(0, 0.013), randfn(0, 0.013), randfn(0, 0.013))
					mine.fire(eye, dir.normalized(), [me.get_rid()] as Array[RID]); sq.hear(eye, 90.0); break
		if sq.aware:
			if first == 0.0: first = t
			for f in sq.alive():
				var d := f.pos - me.position
				closest = minf(closest, d.length())
				if d.length() < 22.0 and f.see_t > 0.0: angles[posmod(roundi(rad_to_deg(atan2(d.x, d.z)) / 45.0), 8)] = true
		for f in sq.alive(): if f.mode == Foe.MOVE and f.step < f.path.size() and f.speed == 0.0 and f.see_t <= 0.0: stuck += DT
		t += DT
		await physics_frame
	var r := {seed = s, won = sq.alive().is_empty(), secs = snappedf(t, 0.1), contact = snappedf(first, 0.1), left = sq.alive().size(), plans = sq.plans, seen_from = angles.size(), closest = snappedf(closest, 0.1), shots = st.shots, near = st.near, hits = st.hits, stuck = snappedf(stuck, 0.1), covers = y.covers.size(), calls = st.calls}
	for n in [y, sq, me, mine]: n.queue_free()
	await physics_frame
	return r
