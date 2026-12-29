class_name Sentry
extends RefCounted
## A fixed gun. It sweeps its lane, needs a moment to lock on, and fires long bursts. Its eye is the weak point.

const RANGE := 44.0
const HEAD := 1.05  # height the head turns at
const SWEEP := 0.62
const LOCK := 0.9
var squad: Squad
var pos := Vector3.ZERO
var home := 0.0  # the direction it watches
var yaw := 0.0
var pitch := 0.0
var hp := 6
var lock := 0.0
var sees := false
var on := true
var band := 0
var body := AnimatableBody3D.new()
var head := AnimatableBody3D.new()  # only in use once fitted
var _t := 0.0
var _look := 0.0
var _burst := 0
var _gap := 0.0

func _init(s: Squad, at: Vector3, facing: float, b: int) -> void:
	squad = s; pos = at; home = facing; yaw = facing; band = b; _t = randf() * TAU
	body.collision_layer = 4 | 1; body.collision_mask = 0; body.sync_to_physics = false; body.set_meta("sentry", self)
	for d in [[Vector3(0.45, 1.25, 0.60), Vector3(0, 0.62, 0)], [Vector3(0.20, 0.18, 0.10), Vector3(0, 1.13, -0.34)]]:
		var c := CollisionShape3D.new()
		var q := BoxShape3D.new()
		q.size = d[0]; c.shape = q; c.position = d[1]; body.add_child(c)
	s.add_child(body); body.position = at; body.rotation.y = yaw

## Swaps the rough box for the shapes of the drawn gun. The box still stops walkers. The view turns the head.
func fit(base: Shape3D, top: Shape3D) -> void:
	body.collision_layer = Yard.WALK_ONLY
	var foot := StaticBody3D.new()
	var lens := BoxShape3D.new()
	lens.size = Vector3(0.13, 0.13, 0.10)
	for q in [[foot, base, Vector3.ZERO], [head, top, Vector3.ZERO], [head, lens, Vector3(0, 0.085, -0.33)]]:  # the lens is shape 1, as in the rough one
		var c := CollisionShape3D.new()
		c.shape = q[1]; c.position = q[2]; q[0].add_child(c)
	for b: CollisionObject3D in [foot, head]: b.collision_layer = 4; b.collision_mask = 0; b.set_meta("sentry", self); squad.add_child(b)
	head.sync_to_physics = false; foot.position = pos; head.position = pos + Vector3.UP * HEAD

func eye() -> Vector3: return pos + Vector3.UP * 1.13 + Vector3(-sin(yaw), 0, -cos(yaw)) * 0.55
func muzzle() -> Vector3: return pos + Vector3.UP * 1.02 + Vector3(-sin(yaw), 0, -cos(yaw)) * 0.85

func tick(dt: float) -> void:
	if not on: pitch = lerpf(pitch, -0.45, dt * 3.0); return
	var p: Dictionary = squad.player
	_t += dt; _look -= dt
	if _look <= 0.0:
		_look = 0.1
		var to: Vector3 = p.chest - eye()
		sees = p.alive and to.length() < RANGE and absf(angle_difference(home, atan2(-to.x, -to.z))) < SWEEP + 0.35 and absf(angle_difference(yaw, atan2(-to.x, -to.z))) < 0.55 and (squad.clear(eye(), p.chest) or squad.clear(eye(), p.eye))
	lock = clampf(lock + (dt / LOCK if sees else -dt * 0.8), 0.0, 1.0)
	var to: Vector3 = p.chest - muzzle()
	if lock > 0.05: yaw = rotate_toward(yaw, atan2(-to.x, -to.z), dt * 1.5); pitch = lerpf(pitch, atan2(to.y, Vector2(to.x, to.z).length()), dt * 6.0)
	else: yaw = rotate_toward(yaw, home + sin(_t * 0.7) * SWEEP, dt * 0.8); pitch = lerpf(pitch, 0.0, dt * 3.0)
	body.rotation.y = yaw
	_gap -= dt
	if lock >= 1.0: squad.report(p.eye, self)
	if _burst <= 0 and lock >= 1.0 and sees and _gap <= 0.0: _burst = 9
	if _burst > 0 and _gap <= 0.0:
		_burst -= 1; _gap = 0.095 if _burst > 0 else 1.3
		var e := deg_to_rad(1.25)
		var d := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
		d = (d + Vector3(randfn(0, e), randfn(0, e * 0.8), randfn(0, e))).normalized()
		squad.bullets.fire(muzzle(), d, [body.get_rid()] as Array[RID])
		squad.gun.emit(self, muzzle())

func hurt(shape: int) -> void:
	if not on: return
	hp -= 3 if shape == 1 else 1
	if hp <= 0: off()

func off() -> void:
	if on: on = false; lock = 0.0; sees = false; squad.say(self, "sentry down")
