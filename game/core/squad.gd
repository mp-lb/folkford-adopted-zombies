class_name Squad
extends Node3D
## Shares what its members know, picks a plan, and hands out roles and cover. No graphics.

signal fired(foe: Foe, at: Vector3, dir: Vector3)
signal called(who: RefCounted, what: String)
signal fell(foe: Foe)
signal joined(who: RefCounted)
signal gun(who: Sentry, at: Vector3)

const PLANS := {"flank left": 3.0, "flank right": 3.0, "pincer": 2.6, "bound": 2.4, "hold": 1.0}
var yard: Yard
var bullets := Ballistics.new()
var foes: Array[Foe] = []
var scouts: Array[Scout] = []
var bias := {}  # how the network has told them to fight: plan weights, and distance to keep
var reach := 0.0
var player := {pos = Vector3.ZERO, eye = Vector3.UP, chest = Vector3.UP, stance = 0, speed = 0.0, alive = true}
var aware := false
var known := {pos = Vector3.ZERO, age = 99.0}
var plan := ""
var plans: Array[String] = []  # every plan used, for the tests and the results screen
var shooters := 3  # how many may shoot at once
var _plan_t := 0.0
var _think := 0.0
var _axis := 0.0
var _size := 0
var _last_shot := {}
var _orders := {}  # soldiers waiting to be given a place, one per tick so that no tick is slow
var _scan := 0
var _scan_eye := Vector3.INF

func _init(y: Yard) -> void:
	yard = y
	bullets.mask = Yard.SHOTS | 2
	add_child(bullets)

## A fresh squad knows nothing. Reinforcements know what the others know. Soldiers with a post stay near it until a fight comes close.
func spawn(count: int, drones: int, at: Vector3, fresh := true, post := Vector3.INF) -> void:
	if fresh: _orders.clear(); aware = false; known = {pos = Vector3.ZERO, age = 99.0}; plan = ""; _scan_eye = Vector3.INF
	for i in count:
		var p := yard.free_near(at + Vector3(float(i % 3 - 1) * 1.8, 0, float(i / 3) * -1.8))
		var f := Foe.new(self, i, p)
		f.yaw = PI; f.post = post
		foes.append(f); joined.emit(f)
	for i in drones:
		var d := Scout.new(self, Vector3(at.x + i * 4.0, 4.6, at.z))
		d.home = post
		scouts.append(d); joined.emit(d)
	_size = alive().size()

func alive() -> Array[Foe]: return foes.filter(func(f): return f.alive())
func front() -> float: return alive().reduce(func(a, f): return maxf(a, f.pos.z), yard.far)

func clear(a: Vector3, b: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, Yard.SHOTS)).is_empty()

func say(who: RefCounted, what: String) -> void: called.emit(who, what)

## Nobody moves while the game is paused.
func settle() -> void:
	for f in foes: f.was = f.pos
	for d in scouts: d.was = d.pos

func tick(p: Dictionary, dt: float) -> void:
	player = p
	known.age += dt
	for f in foes: if f.alive(): f.tick(dt)
	for d in scouts.duplicate(): d.tick(dt)
	bullets.tick(dt)
	if aware: _expose()
	_plan_t -= dt; _think -= dt
	if _think <= 0.0: _think = 0.5; _decide()
	if _orders:
		var f: Foe = _orders.keys()[0]
		_orders.erase(f)
		if f.alive() and aware: _place(f, true)

# --- What the squad knows

func report(at: Vector3, who: RefCounted) -> void:
	var first := not aware
	var lost_him: bool = known.age > 6.0
	aware = true; known.pos = at; known.age = 0.0
	if first or lost_him: say(who, "contact"); _plan_t = 0.0; _think = minf(_think, 0.15)

## A noise gives away roughly where it came from.
func hear(at: Vector3, radius: float) -> void:
	for f in alive():
		var d := f.pos.distance_to(at)
		if d > radius: continue
		if known.age > 1.0:
			var err := d * 0.10
			known.pos = at + Vector3(randf_range(-err, err), 0, randf_range(-err, err)); known.age = 0.6
			if not aware: aware = true; _plan_t = 0.0; say(f, "contact")
		return

## Called for every stretch a player's bullet flies.
func passed(from: Vector3, to: Vector3) -> void:
	for f in alive():
		var c := Geometry3D.get_closest_point_to_segment(f.eye() + Vector3.DOWN * 0.3, from, to)
		var d := c.distance_to(f.eye() + Vector3.DOWN * 0.3)
		if d < 1.8: f.scare(0.10 + 0.20 * (1.0 - d / 1.8))

func lost(f: Foe) -> void:
	fell.emit(f)
	for m in alive(): if m.pos.distance_to(f.pos) < 12.0: m.scare(0.25)
	if alive(): say(alive().pick_random(), "man down")
	if randf() < 0.4: _plan_t = minf(_plan_t, randf_range(1.0, 3.0))  # a loss often breaks the plan, not always

# --- Permission to act

## Cover was shot to pieces: whoever hid there needs another place.
func bared(gone: Array[Dictionary]) -> void: for c in gone: if c.by: _orders[c.by] = true

func may_peek(f: Foe) -> bool:
	if known.age > 25.0: return true
	return alive().filter(func(m): return m.peek).size() < shooters + 1

func may_fire(f: Foe) -> bool:
	var now := Time.get_ticks_msec() if not Engine.has_meta("sim") else Engine.get_physics_frames() * 16
	var n := 0
	for m in _last_shot: if m != f and m.alive() and now - _last_shot[m] < 700: n += 1
	if n >= shooters: return false
	_last_shot[f] = now
	return true

## Suppressing fire covers a flank or an advance, on a position no more than a few seconds old.
func wants_fire() -> bool: return known.age < 6.0 and alive().any(func(m): return m.mode == Foe.MOVE)

## Is the way free of friends, and of the shooter's own cover?
func lane(f: Foe, at: Vector3, seen: bool) -> bool:
	var a := f.muzzle()
	for m in alive():
		if m == f: continue
		var c := Geometry3D.get_closest_point_to_segment(m.pos + Vector3.UP * 1.1, a, at)
		if c.distance_to(m.pos + Vector3.UP * 1.1) < 0.55: return false
	var to := a.lerp(at, 1.0 if seen else 0.6)
	return clear(a, to)

func shove(f: Foe) -> Vector3:
	var v := Vector3.ZERO
	for m in alive():
		var d := f.pos - m.pos
		if m != f and d.length() < 0.9: v += d.normalized() * 1.2
	return v if yard.walkable(f.pos + v * 0.25) else Vector3.ZERO

# --- Plans

func _decide() -> void:
	var up := alive()
	if up.is_empty(): return
	if not aware: _patrol(up); return
	# Those posted far from the fight stay where they are.
	var idle: Array[Foe] = up.filter(func(f): return f.post != Vector3.INF and f.post.distance_to(known.pos) > 44.0 and f.pos.distance_to(known.pos) > 34.0)
	if idle: _patrol(idle); up = up.filter(func(f): return f not in idle)
	if up.is_empty(): return
	if known.age > 11.0: _search(up); return
	if _plan_t <= 0.0: _new_plan(up)
	for f in up:
		if f.mode == Foe.MOVE and f.role != "search": continue
		# Morale: alone, pinned and hurt, a soldier runs for it.
		var spirit := f.nerve - f.supp * 0.45 - (1.0 - float(up.size()) / _size) * 0.55 - (0.25 if f.hp < Foe.HP else 0.0)
		if spirit < 0.10 and f.role != "break" and randf() < 0.35:
			f.role = "break"; _orders[f] = true; say(f, "falling back"); continue
		if f.mode == Foe.PATROL or not f.cover or f.role == "search": _orders[f] = true; continue
		var threat: Vector3 = known.pos - f.pos
		threat.y = 0.0
		if f.cover.face.dot(threat.normalized()) < 0.15 and f.supp < 0.8: _orders[f] = true; continue
		if f.role in ["push", "flank"] and f.supp < 0.4 and threat.length() > 9.0 and randf() < 0.14: _orders[f] = true

func _new_plan(up: Array[Foe]) -> void:
	var mid := Vector3.ZERO
	for f in up: mid += f.pos / up.size()
	_axis = atan2(mid.x - known.pos.x, mid.z - known.pos.z)
	var opts := {}
	for k in PLANS:
		var w: float = PLANS[k] * bias.get(k, 1.0)
		if k == plan: w *= 0.3
		if k == "pincer" and up.size() < 4: w = 0.0
		if k == "hold": w *= 1.0 + 4.0 * (1.0 - float(up.size()) / _size)
		opts[k] = w
	var pick: float = randf() * opts.values().reduce(func(a, b): return a + b)
	for k in opts:
		pick -= opts[k]
		if pick <= 0.0: plan = k; break
	plans.append(plan)
	_plan_t = randf_range(11.0, 19.0)
	var order := up.duplicate()
	var n := up.size()
	var movers := {"flank left": ceili(n * 0.4), "flank right": ceili(n * 0.4), "pincer": maxi(2, n / 2), "bound": ceili(n * 0.5), "hold": 0}
	if n <= 1 and randf() < 0.5: movers[plan] = 0
	# Whoever already stands furthest to that side goes round.
	var sgn := 1.0 if plan == "flank left" else -1.0
	order.sort_custom(func(a, b): return angle_difference(_axis, _bearing(a.pos)) * sgn > angle_difference(_axis, _bearing(b.pos)) * sgn)
	if movers[plan]: say(order[0], plan)
	for i in n:
		var f: Foe = order[i]
		f.side = 0.0
		if i < movers[plan]:
			f.role = "push" if plan == "bound" else "flank"
			if plan == "pincer": f.side = 1.0 if i % 2 == 0 else -1.0
			elif plan != "bound": f.side = sgn
		else: f.role = "hold" if plan == "hold" else "base"
		if f.supp < 0.7 or f.role in ["base", "hold"]:
			if f.role in ["flank", "push"] or not f.cover or f.mode != Foe.COVER: _orders[f] = true

func _bearing(p: Vector3) -> float: return atan2(p.x - known.pos.x, p.z - known.pos.z)

func _patrol(up: Array[Foe]) -> void:
	for f in up:
		if f.mode == Foe.MOVE: continue
		f.role = "patrol"
		if f.post != Vector3.INF:
			f.leave(); f.go(yard.free_near(f.post + Vector3(randf_range(-11, 11), 0, randf_range(-8, 8))), false); continue
		var team := f.id % 2
		f.go(Vector3((-yard.flank if team else yard.flank) + randf_range(-7, 7), 0, clampf(front() + randf_range(4, 10), yard.far, yard.near - 2)), false)

func _search(up: Array[Foe]) -> void:
	for f in up:
		if f.mode == Foe.MOVE or (f.role == "search" and randf() < 0.82): continue
		f.role = "search"
		var reach := minf(5.0 + known.age * 0.4, 22.0)
		var free := yard.covers.filter(func(c): return c.by == null and c.at.distance_to(known.pos) < reach)
		if free: f.take(free.pick_random(), f.pos.distance_to(known.pos) > 18.0)

## Finds a cover point that suits the soldier's role, and sends them there.
func _place(f: Foe, running: bool) -> void:
	var threat: Vector3 = known.pos
	threat.y = 0.0
	var now := f.pos.distance_to(threat)
	var dist: float = {"base": clampf(now, 13.0, 24.0), "hold": clampf(now, 16.0, 28.0), "push": maxf(now - 7.0, 6.0), "flank": clampf(now * 0.75, 7.0, 15.0), "break": now + 14.0}.get(f.role, 16.0)
	if f.role != "break": dist = maxf(dist + reach, 5.5)
	var scored := []
	for c in yard.covers:
		if c.by != null and c.by != f: continue
		var v: Vector3 = c.at - threat
		var d := v.length()
		if d < 5.0 or d > 60.0 or c.face.dot(-v / d) < 0.5: continue
		var s := absf(d - dist) * 1.0 + f.pos.distance_to(c.at) * (0.15 if f.role == "flank" else 0.40) + randf() * 3.0
		if f.role == "flank": s += absf(angle_difference(_bearing(c.at), _axis + f.side * 1.35)) * 11.0
		if c == f.cover and f.role in ["push", "flank"]: s += 5.0
		for m in foes: if m != f and m.cover and m.cover.at.distance_to(c.at) < 2.5: s += 4.0
		scored.append([s, c])
	scored.sort_custom(func(a, b): return a[0] < b[0])
	var best := {}
	var top := INF
	for i in mini(10, scored.size()):
		var c: Dictionary = scored[i][1]
		var s: float = scored[i][0]
		if clear(threat + Vector3.UP * 1.5, c.at + Vector3.UP * 0.7): s += 14.0
		if f.role != "break" and not clear(threat + Vector3.UP * 1.3, c.peek + Vector3.UP * 1.45): s += 7.0
		if s < top: top = s; best = c
	if best:
		if best != f.cover or f.mode != Foe.COVER: f.take(best, running)
	else: f.leave(); f.go(yard.free_near(f.pos + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))), running)

## Ground the player can see costs more to cross, so runners look for a hidden way round. A few cells per tick.
func _expose() -> void:
	var W := yard.grid.region.size.x / 2
	var H := yard.grid.region.size.y / 2
	if _scan >= W * H:
		if known.age < 1.0 and _scan_eye.distance_to(known.pos) > 4.0: _scan = 0
		else: return
	if _scan == 0: _scan_eye = known.pos
	var space := get_world_3d().direct_space_state
	for i in 60:
		if _scan >= W * H: return
		var c := Vector2i(_scan % W, _scan / W) * 2
		_scan += 1
		var q := yard.grid.get_point_position(c)
		var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(_scan_eye, Vector3(q.x + 0.25, 1.2, q.y + 0.25), Yard.SHOTS)).is_empty()
		for o in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]: yard.grid.set_point_weight_scale(c + o, 3.5 if seen else 1.0)
