class_name Scout
extends RefCounted
## The scout drone. It finds you, holds you in sight, and tells the squad exactly where you are.

const ROTORS := [Vector3(-0.27, 0.03, -0.25), Vector3(0.27, 0.03, -0.25), Vector3(-0.27, 0.03, 0.25), Vector3(0.27, 0.03, 0.25)]
const LOCK := 1.5  # seconds in view before it marks you
var squad: Squad
var pos := Vector3.ZERO
var was := Vector3.ZERO  # one tick ago
var vel := Vector3.ZERO
var yaw := 0.0
var hp := 2
var lock := 0.0
var marked := false
var sees := false
var body := AnimatableBody3D.new()
var home := Vector3.INF  # patrols around this place, if it has one
var _look := 0.0
var _spin := 1.0
var _t := 0.0
var _goal := Vector3.ZERO

func _init(s: Squad, at: Vector3) -> void:
	squad = s; pos = at; was = at; _spin = [-1.0, 1.0].pick_random()
	body.collision_layer = 4; body.collision_mask = 0; body.sync_to_physics = false
	body.set_meta("scout", self)
	for q in [[Vector3.ZERO, Vector3(0.26, 0.22, 0.62)]] + ROTORS.map(func(r): return [r, Vector3(0.30, 0.07, 0.30)]):
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = q[1]; c.shape = b; c.position = q[0]; body.add_child(c)
	s.add_child(body)

func tick(dt: float) -> void:
	was = pos
	_t += dt; _look -= dt
	var p: Dictionary = squad.player
	if _look <= 0.0:
		_look = 0.15
		var d := pos.distance_to(p.eye)
		sees = p.alive and d < 30.0 and squad.clear(pos, p.eye)
	lock = clampf(lock + (dt / (LOCK * p.get("jam", 1.0)) * (0.5 if p.stance & PlayerMotor.PRONE else 1.0) if sees else -dt * 0.5), 0.0, 1.0)
	if lock >= 1.0:
		if not marked: marked = true; squad.say(self, "marked")
		if sees: squad.report(p.eye, self)
	elif lock < 0.4: marked = false
	# Circles whatever it is watching, or sweeps ahead of the squad.
	if sees or (squad.aware and (home == Vector3.INF or home.distance_to(squad.known.pos) < 48.0)):
		var c: Vector3 = p.pos if sees else squad.known.pos
		var a := atan2(pos.x - c.x, pos.z - c.z) + _spin * 0.35
		_goal = Vector3(c.x + sin(a) * 11.0, 0, c.z + cos(a) * 11.0)
	elif Vector2(_goal.x - pos.x, _goal.z - pos.z).length() < 2.0 or _t > 9.0:
		_t = 0.0; _goal = (home if home != Vector3.INF else Vector3(0, 0, squad.front() + 4.0)) + Vector3(randf_range(-15, 15), 0, randf_range(-9, 9))
	_goal.x = clampf(_goal.x, 2.0 - squad.yard.half, squad.yard.half - 2.0); _goal.z = clampf(_goal.z, squad.yard.far + 2, squad.yard.near - 2)
	_goal.y = 4.6 + sin(_t * 0.9) * 0.35
	vel = vel.move_toward((_goal - pos).limit_length(1.0) * (4.2 if squad.aware else 3.0), dt * 5.0)
	pos += vel * dt
	var at: Vector3 = p.eye if sees else _goal
	yaw = rotate_toward(yaw, atan2(pos.x - at.x, pos.z - at.z), dt * 3.0)
	body.position = pos; body.rotation.y = yaw

func hurt() -> void:
	hp -= 1; vel += Vector3(randf_range(-3, 3), 1.5, randf_range(-3, 3)); lock *= 0.3
	if hp == 0: body.queue_free(); squad.scouts.erase(self); squad.say(self, "down")
