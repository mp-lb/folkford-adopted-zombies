extends SceneTree
## Plays whole missions without graphics. A simple stand-in with a set habit takes the objectives, fights from cover and goes home.
## Run: Godot --headless --fixed-fps 60 --path game -s tests/missions.gd -- first=1 count=2     (or: maps=40 to check only the maps)

const DT := 1.0 / 60.0
const STYLES := ["west", "main", "east", "far", "camp", "rush"]

func _initialize() -> void: Engine.set_meta("sim", true); _go.call_deferred()

func _go() -> void:
	var o := {first = 1, count = 2, maps = 0}
	for a in OS.get_cmdline_user_args(): var kv := a.split("="); o[kv[0]] = int(kv[1])
	for s in range(1, o.maps + 1): _map(s)
	if o.maps == 0:
		for s in range(o.first, o.first + o.count): print("MISSION ", JSON.stringify(await _play(s)))
	quit()

## Whatever lanes get closed, the way in, the way out and every site must stay reachable.
func _map(s: int) -> void:
	var bad := []
	var n := 0
	for a in 3:
		for b in 3:
			var m := District.new(); m.build(s)
			var sites := [m.relay, m.core, m.hatch] + m.junctions
			if a + b == 0: n = m.covers.size()
			for i in 4:
				if i == 1: m.close(1, a)
				if i == 2: m.close(0, b)
				for site in sites:
					var p := m.path(m.start, site.at)
					if p.is_empty() or District.gap(site, Vector3(p[-1].x, 0, p[-1].y)) > 1.3: bad.append("%s after %d closed (%d,%d)" % [site.kind, i, a, b])
			for band in 2:
				for l in 3:
					for post in m.posts[band][l]:
						if m.path(m.start, m.free_near(post)).is_empty(): bad.append("post %d %d" % [band, l])
			m.free()
	print("MAP ", JSON.stringify({seed = s, covers = n, bad = bad}))

func _play(s: int) -> Dictionary:
	seed(s)
	Network.last_lane = -1
	var style: String = STYLES[s % STYLES.size()]
	var lane := {west = 0, main = 1, east = 2}.get(style, s / 6 % 3) as int
	var m := District.new(); root.add_child(m); m.build(s); Fitted.fit(m)
	var sq := Squad.new(m); root.add_child(sq)
	var kit := Kit.new(); kit.buy("vest")
	for i in 3: kit.buy("dressing")
	var op := Operation.new(m, sq, kit)
	var me := PlayerMotor.make_body(); root.add_child(me); me.position = m.start
	var mine := Ballistics.new(); root.add_child(mine)
	var st := {hp = Kit.HEALTH, hits = 0, by_gun = 0, said = [], events = [], legs = []}
	sq.bullets.hit.connect(func(c, _a, _n, _v): if c == me:
		st.hits += 1; st.hp -= kit.wound(42.0, false)
		if not sq.bullets.last.has("foe"): st.by_gun += 1)
	op.spoke.connect(func(t): st.said.append(t))
	op.happened.connect(func(what, _d): st.events.append(what); if what in ["relay", "boom", "won"]: st.legs.append(snappedf(op.secs, 1)))
	mine.flew.connect(func(a, b, _k): sq.passed(a, b))
	mine.hit.connect(func(c, _a, _n, _v):
		if c.has_meta("foe"): c.get_meta("foe").hurt(mine.last_shape, me.position)
		elif c.has_meta("scout"): c.get_meta("scout").hurt()
		elif c.has_meta("sentry"): c.get_meta("sentry").hurt(mine.last_shape))
	sq.fell.connect(func(f): op.kill(f.pos.distance_to(me.position)))
	await physics_frame; await physics_frame
	op.begin()
	var t := 0.0
	var way := PackedVector2Array()
	var i := 0
	var goal := Vector3.INF  # where the current path leads
	var spot := {}
	var quiet := 9.0  # seconds since the last enemy was in sight
	var engaged := 0.0
	var up := true
	var cool := 1.0
	var dress := 0.0
	var foe: Object = null
	var at := Vector3.ZERO
	var most := 0
	var slow := 0
	var still := 0.0
	var resupply := false
	var shopped := false
	var crowded := 0.0
	while t < 720.0 and st.hp > 0.0 and op.leg < 4:
		var eye := me.position + Vector3.UP * (1.66 if up else 1.05)
		if Engine.get_physics_frames() % 6 == 0:
			foe = null
			var best := 34.0 if style == "rush" else 60.0
			for f: Object in sq.alive() + sq.scouts + op.sentries.filter(func(g): return g.on):
				var q: Vector3 = f.pos if f is Scout else f.eye()
				var d := q.distance_to(eye)
				if d < best and sq.clear(eye, q): best = d; foe = f; at = q + (Vector3.DOWN * 0.22 if f is Foe else Vector3.ZERO)
		quiet = 0.0 if foe else quiet + DT
		# Contact: take the nearest cover that faces it. Otherwise head for the objective by the favourite lane.
		if foe and not spot and engaged <= 0.0:
			var to := (at - me.position).normalized()
			var near := m.covers.filter(func(c): return c.at.distance_to(me.position) < 9.0 and c.face.dot(to) > 0.4)
			near.sort_custom(func(a, b): return a.at.distance_to(me.position) < b.at.distance_to(me.position))
			if near: spot = near[0]; way = m.path(me.position, spot.at); i = 0; engaged = 40.0 if style == "camp" else 22.0
		if spot:
			engaged -= DT
			if quiet > (9.0 if style == "camp" else 3.0) or engaged <= 0.0: spot = {}; goal = Vector3.INF; engaged = 5.0
		else: engaged = maxf(engaged - DT, 0.0)
		if not spot:
			var want: Vector3 = op.target.at if op.target else Vector3(-12, 0, -99)
			if not (st.hp < Kit.HEALTH * 0.7 or op.leg == 1 and not shopped and kit.points > 2): resupply = false
			elif me.position.distance_to(m.crates[1]) < 22.0: resupply = true  # and stay decided
			if resupply: want = m.crates[1]
			else:
				var b := District.band(want.z - 3.0 if op.leg == 0 else me.position.z)
				var home := op.leg >= 3
				for q in [0, 1]:
					var mid: float = (District.BANDS[q][0] + District.BANDS[q][1]) / 2.0
					var ahead: bool = me.position.z < mid - 6.0 and want.z > mid if home else me.position.z > mid + 6.0 and want.z < mid
					if ahead and m.closed[q] != lane and (q == 0 or home or want.z < mid) and not (home and q == 0 and me.position.z < -62.0): want = Vector3(District.MID[lane], 0, mid); break
			if want.distance_to(goal) > 1.0: goal = want; way = m.path(me.position, want); i = 0
		var c := PlayerMotor.Cmd.new()
		var moving := i < way.size() and not (foe and not spot and foe is not Scout and op.leg < 3 and quiet == 0.0 and engaged <= 0.0) and dress <= 0.0
		if moving:
			up = true
			var d := way[i] - Vector2(me.position.x, me.position.z)
			if d.length() < 0.35: i += 1
			c.yaw = atan2(-d.x, -d.y); c.move = Vector2(0, 1)
			if op.leg == 3 and not foe or style == "rush" and not foe: c.buttons = PlayerMotor.SPRINT
			still = still + DT if me.velocity.length() < 0.3 else 0.0
			if still > 1.5: still = 0.0; me.position = m.free_near(me.position) + Vector3.UP * 0.1; goal = Vector3.INF; slow += 1
		elif spot:
			cool -= DT
			if cool < 0.0: up = not up; cool = randf_range(1.0, 2.2) if up else randf_range(0.8, 2.0)
			var to: Vector3 = (spot.peek if up else spot.at) - me.position
			to.y = 0.0
			if to.length() > 0.25: c.yaw = atan2(-to.x, -to.z); c.move = Vector2(0, 1)
			c.buttons = 0 if up else PlayerMotor.CROUCH
		if st.hp < Kit.HEALTH * 0.6 and quiet > 1.0 and kit.count("dressing") and dress <= 0.0: dress = 2.5
		if dress > 0.0:
			dress -= DT
			if dress <= 0.0: kit.have.dressing -= 1; st.hp = minf(st.hp + Kit.HEALTH * 0.5, Kit.HEALTH)
		for k in m.crates: if k.distance_to(me.position) < 1.9 and (st.hp < Kit.HEALTH or not shopped and kit.points > 2) and quiet > 1.0:
			st.hp = Kit.HEALTH; goal = Vector3.INF
			if k == m.crates[1] and op.leg > 0:
				shopped = true
				for id in ["dressing", "dressing", "dressing", "jammer"]: kit.buy(id)
		PlayerMotor.step(me, c)
		eye = me.position + Vector3.UP * (1.05 if c.buttons & PlayerMotor.CROUCH else 1.66)
		var p := {pos = me.position, eye = eye, chest = eye + Vector3.DOWN * 0.35, stance = c.buttons & PlayerMotor.CROUCH, speed = me.velocity.length(), alive = true, jam = kit.jam()}
		sq.tick(p, DT); op.tick(p, not foe or op.leg == 3, DT); mine.tick(DT)
		if foe and up and dress <= 0.0 and Engine.get_physics_frames() % 14 == 0 and not (c.buttons & PlayerMotor.SPRINT):
			var err := 0.013 if not moving else 0.03
			mine.fire(eye, ((at - eye).normalized() + Vector3(randfn(0, err), randfn(0, err), randfn(0, err))).normalized(), [me.get_rid()] as Array[RID]); sq.hear(eye, kit.noise())
		most = maxi(most, sq.alive().size())
		t += DT
		await physics_frame
	var r := {seed = s, style = style, lane = lane, used = Network.last_lane, leg = op.leg, won = op.leg == 4, secs = snappedf(t, 1), legs = st.legs, hits = st.hits, by_gun = st.by_gun, kills = sq.foes.size() - sq.alive().size(), foes = sq.foes.size(), most = most, freed = slow,
		counters = op.counters.map(func(l): return l.map(func(c): return c.what + (str(c.lane) if c.has("lane") else ""))), pos = str(me.position.snapped(Vector3.ONE * 0.1)), said = st.said.size()}
	for n in [m, sq, me, mine]: n.queue_free()
	await physics_frame
	return r
