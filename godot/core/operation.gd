class_name Operation
extends RefCounted
## The mission: cut the relay, destroy the core, get out. Decides who is where and applies the network's counters. No graphics.

signal goal_set(text: String)
signal spoke(text: String)  # the network, talking to the player
signal happened(what: String, data: Variant)

const HOLD := {relay = 4.0, core = 4.0, hatch = 3.0, junction = 2.5}
const FUSE := 7.0
var map: District
var squad: Squad
var net := Network.new()
var kit: Kit
var leg := 0  # 0 to the relay, 1 to the core, 2 charge burning, 3 getting out, 4 done
var goal := ""
var target := {}
var holding := {}  # the site being worked on
var held := 0.0
var fuse := 0.0
var sentries: Array[Sentry] = []
var cut := [false, false]
var counters: Array = []  # what the network has done so far
var secs := 0.0
var _waves: Array = []

func _init(m: District, s: Squad, k: Kit) -> void: map = m; squad = s; kit = k

func begin() -> void:
	squad.shooters = 2
	var lane := Network.last_lane
	squad.spawn(3, 0, map.relay.at + Vector3(0, 0, -4), true, map.relay.at)
	squad.spawn(3, 0, Vector3(District.MID[randi() % 3], 0, -32), false, Vector3(0, 0, -30))
	# Another attempt: it remembers the way you came last time.
	if lane >= 0: spoke.emit("Welcome back. You came by %s last time. It is now supervised." % District.LANES[lane]); _apply({what = "sentry", lane = lane}, 0, true)
	else: spoke.emit("Good evening. This district is closed for your safety. Please return home.")
	_goal("Cut the relay in the square", map.relay)

## For tests: carries out the first objectives at once.
func skip(to: int) -> void:
	_finish(map.relay)
	if to > 1: net.lanes = [1.0, 9.0, 0.0]; _finish(map.core)

func _goal(text: String, site: Dictionary) -> void: goal = text; target = site; goal_set.emit(text)

## The site within reach that can be worked on, if any.
func near(p: Vector3) -> Dictionary:
	if target and leg != 2 and District.gap(target, p) < 1.7: return target
	for i in 2: if not cut[i] and District.gap(map.junctions[i], p) < 1.7: return map.junctions[i]
	return {}

func tick(p: Dictionary, use: bool, dt: float) -> void:
	secs += dt
	net.watch(p, squad.aware and squad.known.age < 8.0, dt)
	for s in sentries: s.tick(dt)
	var site := near(p.pos) if p.alive and use else {}
	if site != holding: holding = site; held = 0.0
	if site:
		held += dt
		if held >= HOLD[site.kind]: held = 0.0; holding = {}; _finish(site)
	if leg == 2:
		fuse -= dt
		if fuse <= 0.0: _blow(p)
	for w in _waves.duplicate():
		w[0] -= dt
		if w[0] <= 0.0 and squad.alive().size() + w[1] <= 12: _waves.erase(w); _wave(w[1], w[2], p.pos)

## Call when the player dies, too: the next attempt starts with what this one showed.
func remember() -> void: if net.habit() > 0.0: Network.last_lane = net.favourite()

func kill(range_: float) -> void: net.ranges.append(range_)

func _finish(site: Dictionary) -> void:
	match site.kind:
		"junction":
			var i := map.junctions.find(site)
			cut[i] = true; kit.points += 2
			for s in sentries: if s.band == i: s.off()
			happened.emit("junction", site)
			spoke.emit("Something is wrong with our eyes here. Please stay where you are.")
		"relay":
			leg = 1; kit.points += 3; remember()
			happened.emit("relay", site)
			squad.hear(site.at, 60.0)
			_counter(2 - int(cut[0]), 1, false)
			squad.spawn(3, 0, Vector3(0, 0, -101), false, Vector3(0, 0, -102))
			squad.spawn(2, 1, Vector3(District.MID[randi() % 3], 0, -88), false, Vector3(0, 0, -82))
			_goal("Plant a charge on the core", map.core)
		"core":
			leg = 2; fuse = FUSE; happened.emit("planted", site)
			_goal("Get clear of the core", {})
		"hatch":
			leg = 4; happened.emit("won", site)

func _blow(p: Dictionary) -> void:
	leg = 3; kit.points += 3; squad.shooters = 3
	happened.emit("boom", map.core)
	for f in squad.alive(): if District.gap(map.core, f.pos) < 7.0: f.hurt(0, map.core.at, Vector3.INF, ((f.pos - map.core.at) * Vector3(1, 0, 1)).normalized() * 330.0 + Vector3.UP * 230.0)
	squad.hear(p.pos, 200.0)
	_counter(3 - int(cut[1]), 0, true)
	_waves = [[4.0, 3, "ahead"], [28.0, 3, "behind"], [52.0, 2, "ahead"]]
	if counters[-1].any(func(c): return c.what == "more"): _waves.append([40.0, 2, "ahead"])
	_goal("Get out through the hatch where you came in", map.hatch)

## Reinforcements come from out of sight: between the player and the way out, or on their heels.
func _wave(n: int, from: String, at: Vector3) -> void:
	var z := clampf(at.z + (46.0 if from == "ahead" else -40.0), map.far + 4, -4.0)
	var best := Vector3(0, 0, z)
	for i in 8:
		var q := map.free_near(Vector3(randf_range(-22, 22), 0, z + randf_range(-3, 3)))
		if q.distance_to(at) > 24.0 and not squad.clear(q + Vector3.UP * 1.5, squad.player.eye): best = q; break
	squad.spawn(n, 0, best, false, Vector3.INF)

## Counters go up in the stretch the player is about to cross. A cut junction box in the last one spares them a counter.
func _counter(most: int, b: int, homeward: bool) -> void:
	var picks := net.answer(maxi(most, 1))
	counters.append(picks)
	squad.bias = {}; squad.reach = 0.0
	for c in picks: _apply(c, b, not homeward)
	spoke.emit("\n".join(picks.map(func(c): return c.say)))
	net.forget()

func _apply(c: Dictionary, b: int, towards_start: bool) -> void:
	match c.what:
		"barrier": happened.emit("barrier", map.close(b, c.lane))
		"sentry":
			var at := map.free_near(map.posts[b][c.lane][1 if towards_start else 0])
			at.y = map.ground(at)
			sentries.append(Sentry.new(squad, at, PI if towards_start else 0.0, b))
			happened.emit("sentry", sentries[-1])
		"drone": squad.spawn(0, 1, Vector3(randf_range(-10, 10), 0, (District.BANDS[b][0] + District.BANDS[b][1]) / 2), false, Vector3(0, 0, (District.BANDS[b][0] + District.BANDS[b][1]) / 2))
		"more": squad.spawn(2, 0, Vector3(District.MID[randi() % 3], 0, District.BANDS[b][1] + 3.0), false, Vector3(0, 0, District.BANDS[b][1] + 8.0))
		"close": squad.bias = {"flank left": 1.8, "flank right": 1.8, "bound": 2.2, "hold": 0.2}; squad.reach = -5.0
		"far": squad.bias = {"hold": 3.0, "bound": 0.3}; squad.reach = 7.0
