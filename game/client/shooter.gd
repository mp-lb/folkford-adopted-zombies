class_name Shooter
extends Node3D
## Ties the player's input to the rifle rules, bullets, recoil, sound and effects.

signal hit(collider: Object, at: Vector3, normal: Vector3, velocity: Vector3)
signal said(text: String)

var rifle := Rifle.new()
var bullets := Ballistics.new()
var sfx := Sfx.new()
var fx := Effects.new()
var view: Viewmodel
var cam: Camera3D
var body: CharacterBody3D
var shots := 0
var climb := Vector2.ZERO  # recoil still to be fed into the view: yaw, pitch
var settle := Vector2.ZERO  # part of it that comes back by itself
var rested := false
var blocked := 0.0
var breath := 1.0
var near_supply := func() -> bool: return false
var busy := false  # hands full: dressing a wound, cutting a cable
var quiet := false  # suppressor fitted
var zoom := 50.0  # field of view when aiming
var pressure := 0.0  # fear and wounds, which make the rifle wander
var _burst := 0.0
var _zero := Ballistics.zero(Viewmodel.SIGHT, 50.0)
var _eject := 0
var _stride := 0.0
var _foot := 1.0
var _low := false
var _winded := false
var _warm := 0

func setup(c: Camera3D, b: CharacterBody3D, ambient: float) -> void:
	cam = c; body = b
	view = Viewmodel.new(ambient)
	cam.add_child(view)
	add_child(sfx); add_child(fx); add_child(bullets)
	fx.sfx = sfx
	bullets.hit.connect(_on_hit)

## Runs once per physics tick, after movement.
func tick(c: Dictionary, stance: int, sprint: bool, dt: float) -> void:
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	_probe(speed, stance)
	_low = (sprint and speed > 3.8) or blocked > 0.55 or busy
	var cmd := c.duplicate()
	if c.get("refill", false) and not near_supply.call(): cmd.refill = false
	_burst = maxf(_burst - dt * 5.0, 0.0)
	for e in rifle.tick(cmd, view.lowered < 0.25, dt):
		match e:
			"shot": _fire(stance)
			"dry": sfx.play("dry", -4.0); view.jolt(Vector3(0, 0, 0.03), Vector3(-0.03, 0, 0))
			"selector": sfx.play("selector", -4.0); said.emit("Automatic" if rifle.auto else "Single shot")
			"reload", "check": sfx.play("cloth", -4.0)
			"refill": sfx.play("pouch"); said.emit("Magazines topped up")
			"out": sfx.play("mag_out", -3.0)
			"look": said.emit(rifle.feel())
			"inn":
				sfx.play("mag_in", -2.0 if rifle.action == "reload" else -8.0)
				view.jolt(Vector3(0, 0.10, 0), Vector3(0.12, 0, 0.05))
			"bolt": sfx.play("bolt", -2.0); view.jolt(Vector3(0, 0, -0.12), Vector3(-0.10, 0.03, 0))
	if _eject > 0:
		_eject -= 1
		if _eject == 0:
			var g := view.gun.global_transform
			var v := g.basis * Vector3(randf_range(2.6, 3.6), randf_range(0.9, 1.5), randf_range(-0.2, 0.5)) + body.velocity
			fx.eject(g * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Viewmodel.PORT), v, view.case_mesh(), view.case_mat)
	bullets.tick(dt)
	if speed > 0.4 and body.is_on_floor():
		_stride += speed * dt
		if _stride > (1.9 if speed > 4.0 else 1.45 if stance == 0 else 1.1):
			_stride = 0.0; _foot = -_foot
			sfx.play(sfx.underfoot.call(body.position), -16.0 + minf(speed, 5.5) * 2.0, 0.07); view.footfall(_foot, minf(speed, 5.0))

func _probe(speed: float, stance: int) -> void:
	var space := get_world_3d().direct_space_state
	var o := cam.global_position
	var f := -cam.global_basis.z
	var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + f * 0.95, Yard.SHOTS))
	blocked = clampf(1.0 - (o.distance_to(r.position) - 0.35) / 0.6, 0.0, 1.0) if r else 0.0
	# Something solid just under the handguard steadies the rifle.
	var h := o + f * 0.55 + Vector3.DOWN * 0.08
	var was := rested
	rested = speed < 0.3 and (stance & PlayerMotor.PRONE or not space.intersect_ray(PhysicsRayQueryParameters3D.create(h, h + Vector3.DOWN * 0.30, Yard.SHOTS)).is_empty())
	if rested and not was and not (stance & PlayerMotor.PRONE): sfx.play("raise", -10.0); view.jolt(Vector3(0, -0.10, 0), Vector3(-0.05, 0, 0))

func _fire(stance: int) -> void:
	shots += 1
	var g := view.gun.global_transform
	var dir := (g.basis * Vector3(0, sin(_zero), -cos(_zero))).normalized()
	# Start behind the muzzle so nothing can hide inside the barrel's length.
	var b := bullets.fire(g * Vector3(0, 0, -0.10), dir, [body.get_rid()])
	if shots % 4 == 0: fx.tracer(b, g * Viewmodel.MUZZLE)
	var steady := 0.55 if rested else 0.82 if stance else 1.0
	view.shot(steady)
	sfx.play("hush" if quiet else "shot", -3.0 if quiet else -1.0, 0.025)
	_eject = 2
	# The first shot jumps most, then the climb settles into something you can hold down.
	var up := deg_to_rad(randf_range(0.50, 0.64) * (1.25 if _burst < 0.5 else 0.92)) * steady
	var side := deg_to_rad(randf_range(-0.24, 0.30) + sin(shots * 0.55) * 0.13) * steady
	_burst += 1.0
	climb += Vector2(side, up)
	settle += Vector2(side, up) * 0.42

## The first few frames, hidden by the menu, show every effect once.
func _warm_up() -> void:
	_warm += 1
	if _warm == 2: view.warming = true; fx.warm(cam)
	elif _warm == 12: view.warming = false; fx.cool()

## Returns how far to turn the view this frame: yaw and pitch, in radians.
func frame(dt: float, look: Vector2, aim: bool, hold: bool, stance: int, lean: float) -> Vector2:
	if _warm < 12: _warm_up()
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	var holding := hold and aim and view.ads > 0.6 and not _winded
	breath = clampf(breath + (-dt / 4.5 if holding else dt / 6.0), 0.0, 1.0)
	if breath <= 0.0: _winded = true; sfx.play("breath")
	elif breath > 0.45 and not hold: _winded = false
	var steady := (0.25 if rested else 0.75 if stance else 1.0) * (1.0 + speed * 0.55) * (1.0 + absf(lean) * 0.3)
	steady *= 1.0 + pressure * 1.3
	steady *= 0.22 if holding else 1.9 if _winded else 1.0
	view.update(dt, {aim = aim, low = _low, speed = speed, look = look, steady = steady, rifle = rifle})
	view.position = Vector3(0, 0, blocked * 0.16 * (1.0 - view.lowered))
	var k := 1.0 - exp(-dt * 30.0)
	var turn := climb * k
	climb -= turn
	if _burst < 0.35:
		var s := settle * (1.0 - exp(-dt * 7.0))
		settle -= s; turn -= s
	return turn

func _on_hit(c: Object, at: Vector3, n: Vector3, v: Vector3) -> void:
	if c.has_meta("foe"): hit.emit(c, at, n, v); return
	var target := c is Target or c.has_meta("scout")
	fx.impact(at, n, target and (c is not Target or c.steel), not target)
	if c.has_meta("stall"): fx.splinter(at, n)
	if not target: sfx.play_at("wood" if c.has_meta("stall") else "impact", at, 1.0)
	hit.emit(c, at, n, v)
