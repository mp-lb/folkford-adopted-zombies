class_name Foe
extends RefCounted
## One collaborator soldier: senses, movement, cover and shooting. The squad tells it where to go. No graphics.

enum { PATROL, MOVE, COVER, DEAD }
const RUN := 4.2
const WALK := 1.5
const EYE := 1.62
const DROP := 0.62  # how far the eyes sink when hiding
const INTERVAL := 0.092
const MAG := 30
const HP := 100.0
const DAMAGE := [100.0, 58.0, 36.0]  # head, body, legs

var squad: Squad
var id := 0
var mode := PATROL
var role := ""  # base, flank, push, hold, break, search
var post := Vector3.INF  # where this soldier is stationed, if anywhere
var side := 0.0  # which way a flanker goes
var pos := Vector3.ZERO
var was := Vector3.ZERO  # one tick ago, so that it can be drawn between the two
var yaw := 0.0
var pitch := 0.0
var speed := 0.0
var low := 0.0  # 0 standing, 1 hiding
var hp := HP
var supp := 0.0  # suppression, 0 to 1
var notice := 0.0
var sees := false
var see_t := 0.0
var cover := {}
var peek := false
var path := PackedVector2Array()
var step := 0
var run := false
var mag := MAG
var reload := 0.0
var aiming := false
var body := AnimatableBody3D.new()
var struck := Vector3.INF  # where the last shot hit, if one did
var blow := Vector3.ZERO
var nerve := 1.0
var _look := 0.0
var _wait := 0.0
var _burst := 0
var _gap := 0.0
var _react := 0.4
var _peek_t := 0.0
var _shapes: Array[CollisionShape3D] = []  # head, body, legs: rough boxes, for fights without graphics
var _zones := [0, 1, 2]  # what each shape counts as, for DAMAGE
var _aim := Vector3.ZERO

func _init(s: Squad, n: int, at: Vector3) -> void:
	squad = s; id = n; pos = at; was = at; _look = n * 0.03; nerve = randf_range(0.75, 1.25)
	body.collision_layer = 4; body.collision_mask = 0; body.sync_to_physics = false
	body.set_meta("foe", self)
	for d in [[Vector3(0.25, 0.29, 0.30), 1.70], [Vector3(0.44, 0.62, 0.32), 1.24], [Vector3(0.36, 0.90, 0.32), 0.46]]:
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = d[0]; c.shape = b; c.position.y = d[1]
		body.add_child(c); _shapes.append(c)
	s.add_child(body); body.position = at

## Swaps the rough boxes for ones that follow a drawn body. Its view moves them with place().
func fit(boxes: Array[BoxShape3D], zones: Array) -> void:
	for c in _shapes: c.free()
	_shapes.clear(); _zones = zones
	for b in boxes: PhysicsServer3D.body_add_shape(body.get_rid(), b.get_rid())
func place(i: int, at: Transform3D) -> void: PhysicsServer3D.body_set_shape_transform(body.get_rid(), i, at)

func alive() -> bool: return mode != DEAD
func eye() -> Vector3: return pos + Vector3.UP * (EYE - low * DROP)
func forward() -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))
func muzzle() -> Vector3: return pos + Vector3.UP * (1.24 - low * DROP * 0.8) + Basis(Vector3.UP, yaw) * Vector3(0.06, 0, -0.80)

func go(to: Vector3, running: bool) -> void:
	path = squad.yard.path(pos, to); step = 0; run = running; peek = false; mode = MOVE

func take(c: Dictionary, running: bool) -> void:
	leave()
	cover = c; c.by = self
	go(c.at, running)

func leave() -> void:
	if cover: cover.by = null
	cover = {}

func tick(dt: float) -> void:
	was = pos
	supp = maxf(supp - dt * (0.16 if supp > 0.7 else 0.26), 0.0)
	if reload > 0.0:
		reload -= dt
		if reload <= 0.0: mag = MAG
	_sense(dt)
	aiming = false
	speed = 0.0
	match mode:
		PATROL, MOVE: _travel(dt)
		COVER: _hold(dt)
	if _burst > 0: _shoot(dt)
	else: _gap -= dt
	pos.y = move_toward(pos.y, squad.yard.ground(pos), dt * 0.8)
	body.position = pos; body.rotation.y = yaw
	if not _shapes: return
	var sink := low * DROP
	_shapes[0].position = Vector3(0, 1.70 - sink * 1.08, -0.05 - low * 0.12); _shapes[1].position = Vector3(0, 1.24 - sink * 0.92, -low * 0.06); _shapes[2].position.y = 0.46 - sink * 0.40

func _sense(dt: float) -> void:
	var p: Dictionary = squad.player
	_look -= dt
	if _look <= 0.0:
		_look = 0.12
		var to: Vector3 = p.eye - eye()
		var d := to.length()
		sees = p.alive and d < 70.0 and (forward().dot(to / d) > (0.35 if squad.aware else 0.5) or d < 3.0) and (squad.clear(eye(), p.eye) or squad.clear(eye(), p.chest))
		if sees:
			var k := clampf(pow(13.0 / d, 1.5), 0.06, 4.0) * (0.35 if p.stance & PlayerMotor.PRONE else 0.65 if p.stance else 1.0) * (1.4 if p.speed > 2.0 else 1.0)
			notice = minf(notice + 0.12 * k * (5.0 if squad.aware else 1.1) * (1.0 - supp * 0.5), 1.0)
		else: notice = maxf(notice - 0.03, 0.0)
	if sees and notice >= 1.0:
		if see_t <= 0.0: _react = randf_range(0.30, 0.60) + supp * 0.4
		see_t += dt
		squad.report(p.eye, self)
	else: see_t = maxf(see_t - dt * 2.0, 0.0) if not sees else see_t

func _face(at: Vector3, dt: float, rate := 7.0) -> void:
	var d := at - pos
	yaw = rotate_toward(yaw, atan2(-d.x, -d.z), dt * rate)
	pitch = lerpf(pitch, atan2(at.y - pos.y - 1.3, maxf(Vector2(d.x, d.z).length(), 0.5)), 1.0 - exp(-dt * 10.0))

func _travel(dt: float) -> void:
	low = move_toward(low, 0.0, dt / 0.3)
	var fight := see_t > 0.0 and squad.aware
	# Caught in the open at close range: stand and shoot, then carry on.
	var stop: bool = fight and supp < 0.75 and mag > 0 and reload <= 0.0 and pos.distance_to(squad.player.pos) < (16.0 if role != "break" else 5.0)
	if fight and _try_burst(): pass
	if step < path.size() and not stop:
		var to := Vector3(path[step].x, pos.y, path[step].y)
		var d := to - pos
		var want := RUN if run else WALK
		if fight and _burst > 0: want = WALK
		speed = want
		var move := want * dt
		if d.length() <= move + 0.05: pos = to if d.length() < 0.3 else pos + d; step += 1
		else: pos += d.normalized() * move + squad.shove(self) * dt
		if fight and want == WALK: _face(squad.player.chest, dt)
		else:
			yaw = rotate_toward(yaw, atan2(-d.x, -d.z), dt * 8.0) if d.length() > 0.1 else yaw
			pitch = lerpf(pitch, 0.0, dt * 6.0)
	elif stop: _face(squad.player.chest, dt, 9.0); aiming = true
	elif cover: mode = COVER; _peek_t = randf_range(0.2, 0.7); peek = false
	else: mode = PATROL

## Behind cover: hide, rise or step out, shoot, hide again.
func _hold(dt: float) -> void:
	var target: Vector3 = squad.player.chest if see_t > 0.0 else squad.known.pos + Vector3.DOWN * 0.35
	var spot: Vector3 = cover.peek if peek else cover.at
	spot.y = pos.y
	var d := spot - pos
	if d.length() > 0.02:
		speed = 2.0; pos = pos.move_toward(spot, 2.2 * dt)
	low = move_toward(low, 0.0 if peek else 1.0 if cover.low or supp > 0.3 else 0.35, dt / 0.28)
	_face(target, dt)
	_peek_t -= dt
	if peek:
		aiming = low < 0.25
		if reload <= 0.0 and mag <= 0: _reload()
		var pressed := supp > 0.62 / nerve or reload > 0.0
		if aiming and not pressed: _try_burst()
		if (_peek_t <= 0.0 and _burst <= 0) or pressed: peek = false; _burst = 0; _peek_t = randf_range(0.6, 1.7) + supp * 2.0
	elif _peek_t <= 0.0 and reload <= 0.0:
		if mag < 9: _reload()
		elif supp < 0.45 * nerve and squad.may_peek(self): peek = true; _peek_t = randf_range(1.6, 3.4) * (1.5 if role == "base" else 1.0)
		else: _peek_t = 0.25

func _reload() -> void:
	reload = randf_range(2.4, 3.2); _burst = 0; peek = false
	squad.say(self, "reload")

func _try_burst() -> bool:
	if _burst > 0: return true
	if _gap > 0.0 or mag <= 0 or reload > 0.0 or supp > 0.8: return false
	var seen := see_t > _react
	if seen: _aim = squad.player.chest
	elif role == "base" and squad.wants_fire() and see_t <= 0.0: _aim = squad.known.pos + Vector3(randf_range(-0.7, 0.7), -0.25, 0)
	else: return false
	if not squad.may_fire(self) or not squad.lane(self, _aim, seen): return false
	_burst = mini(randi_range(3, 5) if seen else randi_range(3, 6), mag); _gap = 0.0
	return true

func _shoot(dt: float) -> void:
	_gap -= dt
	aiming = true
	if see_t > 0.0: _aim = _aim.lerp(squad.player.chest, 1.0 - exp(-dt * 7.0))  # the aim trails a moving target
	if _gap > 0.0 or low > 0.3: return
	var to := _aim - muzzle()
	if forward().dot(Vector3(to.x, 0, to.z).normalized()) < 0.94: return
	# The first rounds go wide. Staying in view gets you killed.
	var err := deg_to_rad(0.95 + (3.4 if see_t > 0.0 else 1.8) * exp(-see_t / 1.3) + supp * 2.6 + (1.2 if speed > 0.5 else 0.0))
	var dir := to.normalized()
	var r := dir.cross(Vector3.UP).normalized()
	dir = (dir + r * randfn(0.0, err) + r.cross(dir) * randfn(0.0, err * 0.8)).normalized()
	squad.bullets.fire(muzzle(), dir).foe = self
	squad.fired.emit(self, muzzle(), dir)
	mag -= 1; _burst -= 1
	_gap = INTERVAL if _burst > 0 else randf_range(0.35, 0.95)

func scare(by: float) -> void: supp = clampf(supp + by / nerve, 0.0, 1.0)

## at and blow: where the shot struck and its push in newton seconds, for the falling body.
func hurt(shape: int, from: Vector3, at := Vector3.INF, push := Vector3.ZERO) -> void:
	if mode == DEAD: return
	hp -= DAMAGE[_zones[shape]]; supp = minf(supp + 0.45, 1.0)
	if hp > 0.0: _burst = 0; peek = false; _peek_t = maxf(_peek_t, 1.2); return
	mode = DEAD; speed = 0.0; aiming = false; leave()
	struck = at; blow = push
	body.queue_free()
	squad.lost(self)
