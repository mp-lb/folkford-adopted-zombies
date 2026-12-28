class_name Ragdoll
extends Node3D
## A soldier's body once nobody is holding it up. Made at the moment of death from the pose the soldier was in. Bodies fall
## on each other and pile up. One that lies still is frozen: it costs next to nothing, but others can still land on it.
## Every part keeps the axes of the whole body at rest (x right, y up, z back). A part's origin is the joint it hangs from.

const LAYER := 32  # only the dead look for the dead: bullets, sight and feet pass
const REACH := 1.8  # metres between two trunks within which one body may lie on the other
const LIMIT := 7.0  # seconds after which it stops, still or not
const TIRED := 3.0  # seconds after which rocking to and fro is held back
const STILL := 0.12  # metres per second
const LETS_GO := [0.10, 0.45]  # seconds until the hand opens and the rifle drops
## Bone, mass in kg, then shapes: a capsule from one point to another with a radius, or a box from corner to corner. Places are on the body at rest.
const PARTS := [
	["hips", 13.0, [[Vector3(-0.08, 0.95, 0), Vector3(0.08, 0.95, 0), 0.13]]],
	["chest", 25.0, [[Vector3(-0.19, 1.10, -0.14), Vector3(0.19, 1.46, 0.13)], [Vector3(-0.12, 1.09, 0.13), Vector3(0.12, 1.38, 0.30)]]],
	["head", 5.5, [[Vector3(0, 1.67, 0.02), Vector3(0, 1.71, 0.01), 0.125]]],
	["arm.L", 3.0, [[Vector3(-0.212, 1.405, 0.012), Vector3(-0.262, 1.165, -0.180), 0.062]]],
	["arm.R", 3.0, [[Vector3(0.212, 1.405, 0.012), Vector3(0.300, 1.135, -0.015), 0.062]]],
	["fore.L", 2.2, [[Vector3(-0.262, 1.165, -0.180), Vector3(-0.025, 1.168, -0.440), 0.045]]],
	["fore.R", 2.2, [[Vector3(0.300, 1.135, -0.015), Vector3(0.095, 1.135, -0.235), 0.045]]],
	["thigh.L", 8.5, [[Vector3(-0.100, 0.90, 0), Vector3(-0.112, 0.51, -0.01), 0.078]]],
	["thigh.R", 8.5, [[Vector3(0.100, 0.90, 0), Vector3(0.112, 0.51, -0.01), 0.078]]],
	["shin.L", 4.0, [[Vector3(-0.112, 0.51, -0.01), Vector3(-0.114, 0.12, 0.01), 0.062]]],
	["shin.R", 4.0, [[Vector3(0.112, 0.51, -0.01), Vector3(0.114, 0.12, 0.01), 0.062]]],
	["foot.L", 1.5, [[Vector3(-0.165, 0.0, -0.18), Vector3(-0.065, 0.10, 0.09)]]],
	["foot.R", 1.5, [[Vector3(0.065, 0.0, -0.18), Vector3(0.165, 0.10, 0.09)]]],
	["gun", 3.8, []]]
## Joints that swing: part, parent, middle of the range (degrees forward, turned, and sideways), swing and twist to either side of it.
const SWINGS := [
	["chest", "hips", Vector3(-10, 0, 0), 32.0, 22.0], ["head", "chest", Vector3(-5, 0, 0), 38.0, 45.0],
	["arm.L", "chest", Vector3(5, 0, -30), 68.0, 40.0], ["arm.R", "chest", Vector3(20, 0, 30), 68.0, 40.0],
	["thigh.L", "hips", Vector3(38, 0, -8), 54.0, 18.0], ["thigh.R", "hips", Vector3(38, 0, 8), 54.0, 18.0]]
## Joints that only bend: part, parent, and how far back and forward, in degrees from the pose at rest.
const HINGES := [["shin.L", "thigh.L", -135.0, 0.0], ["shin.R", "thigh.R", -135.0, 0.0], ["foot.L", "shin.L", -45.0, 25.0], ["foot.R", "shin.R", -45.0, 25.0]]
const STRETCH := 3.0  # degrees an elbow stays short of straight

static var _forms := {}  # shapes, shared by everybody
var bodies := {}
var landed := false  # true once the trunk has come down
var _sk: Skeleton3D
var _bone := {}  # name: index
var _turned := {}  # name: basis of the bone at rest
var _joints: Array[RID] = []
var _grip := RID()
var asleep := false
var _was := {}
var _t := 0.0
var _still := 0.0
var _drop := randf_range(LETS_GO[0], LETS_GO[1])

static func bone(sk: Skeleton3D, n: String) -> int:
	var i := sk.find_bone(n)
	return i if i >= 0 else sk.find_bone(n.replace(".", "_"))

## pace: how fast the body was going. at and blow: where it was struck, and how hard in newton seconds. Without a place the blow takes all of it.
func _init(sk: Skeleton3D, pace: Vector3, at: Vector3, blow: Vector3) -> void:
	_sk = sk; top_level = true
	_pace = pace; _at = at; _blow = blow

var _pace: Vector3
var _at: Vector3
var _blow: Vector3

func _ready() -> void:
	global_transform = Transform3D()
	var m := _sk.global_transform.orthonormalized()
	for p in PARTS:
		var n: String = p[0]
		_bone[n] = bone(_sk, n)
		_turned[n] = _sk.get_bone_global_rest(_bone[n]).basis.orthonormalized()
		var g := _sk.get_bone_global_pose(_bone[n])
		var b := RigidBody3D.new()
		b.mass = p[1]; b.collision_layer = LAYER; b.collision_mask = Yard.WALKS | LAYER; b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.can_sleep = false
		b.transform = m * Transform3D(g.basis.orthonormalized() * _turned[n].inverse(), g.origin)
		for f in _form(n, p[2]):
			var c := CollisionShape3D.new()
			c.shape = f[0]; c.transform = f[1]; b.add_child(c)
		var rough := PhysicsMaterial.new()
		rough.friction = 0.9; b.physics_material_override = rough
		bodies[n] = b; add_child(b); _was[n] = b.transform
		b.linear_velocity = pace_at(n)
	var all := bodies.values()
	for i in all.size(): for j in i: all[i].add_collision_exception_with(all[j])
	_clear_gun()
	_part_from_others()
	add_to_group("fallen")
	_calm(false)
	_tie()
	var hand := _origin("fore.R") + Vector3(-0.182, 0, -0.19)
	_grip = PhysicsServer3D.joint_create()
	PhysicsServer3D.joint_make_pin(_grip, bodies["fore.R"].get_rid(), hand - _origin("fore.R"), bodies.gun.get_rid(), hand - _origin("gun"))
	_strike()

func _tie() -> void:
	for s in SWINGS: _swing(s)
	for h in HINGES: _hinge(h[0], h[1], Vector3.RIGHT, h[2], h[3])
	for s in ["L", "R"]:
		var up := _dir("arm." + s); var down := _dir("fore." + s)
		var bend := rad_to_deg(up.angle_to(down))
		_hinge("fore." + s, "arm." + s, up.cross(down).normalized(), STRETCH - bend, 140.0 - bend)

func _calm(on: bool) -> void:
	for b: RigidBody3D in bodies.values(): b.linear_damp = 1.0 if on else 0.05; b.angular_damp = 7.0 if on else 1.6

func _untie() -> void:
	for j in _joints: PhysicsServer3D.free_rid(j)
	_joints.clear()
	if _grip.is_valid(): PhysicsServer3D.free_rid(_grip); _grip = RID()

## The living walk through the dead. Whoever dies standing in a body would be thrown out of it, so the parts that touch
## at that moment ignore each other. The rest still land on it.
func _part_from_others() -> void:
	var space := get_world_3d().direct_space_state
	for n in bodies:
		for f in _forms[n]:
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = f[0]; q.transform = bodies[n].transform * f[1]; q.collision_mask = LAYER
			for r in space.intersect_shape(q, 32):
				if r.collider and r.collider.get_parent() != self: bodies[n].add_collision_exception_with(r.collider)

## Lies still from now on, but stays solid.
func settle() -> void:
	asleep = true; set_physics_process(false); _untie()
	for b: RigidBody3D in bodies.values(): b.freeze = true

func wake() -> void:
	if not asleep: return
	asleep = false; _t = 0.0; _still = 0.0; set_physics_process(true)
	for b: RigidBody3D in bodies.values(): b.freeze = false
	_calm(false); _tie(); disturb()

## Whatever may lie on this body has to find a new place.
func disturb() -> void:
	for r: Ragdoll in get_tree().get_nodes_in_group("fallen"):
		if r != self and r.asleep and r.bodies.chest.position.distance_to(bodies.chest.position) < REACH: r.wake()

func pace_at(n: String) -> Vector3: return _pace * (0.6 if n.begins_with("foot") else 1.0)

func _origin(n: String) -> Vector3: return _sk.get_bone_global_rest(_bone[n]).origin
func _dir(n: String) -> Vector3: return _turned[n].y  # bones point along their y

func _form(n: String, shapes: Array) -> Array:
	if _forms.has(n): return _forms[n]
	var out := []
	var o := _origin(n)
	for s in shapes:
		if s.size() == 3:
			var c := CapsuleShape3D.new(); var d: Vector3 = s[1] - s[0]
			c.radius = s[2]; c.height = d.length() + s[2] * 2.0
			out.append([c, Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (s[0] + s[1]) / 2 - o)])
		else:
			var b := BoxShape3D.new()
			b.size = s[1] - s[0]; out.append([b, Transform3D(Basis(), (s[0] + s[1]) / 2 - o)])
	if n == "gun":
		var b := BoxShape3D.new()
		b.size = Vector3(0.05, 0.12, 0.98)
		out.append([b, Transform3D(_level(), _level() * Vector3(0, -0.02, -0.24))])
	_forms[n] = out
	return out

## The rifle's own axes at rest: z runs back along the barrel.
func _level() -> Basis:
	var z: Vector3 = -_dir("gun"); var x := Vector3.UP.cross(z).normalized()
	return Basis(x, z.cross(x), z)

## A rifle that reaches through a wall is pulled back, or the wall would throw it.
func _clear_gun() -> void:
	var g: RigidBody3D = bodies.gun
	var along: Vector3 = g.transform.basis * _dir("gun")
	var from: Vector3 = g.position - along * 0.25
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + along * 1.05, Yard.WALKS))
	if r: g.position -= along * (1.05 - from.distance_to(r.position))

func _joint(n: String, parent: String, frame: Basis, middle := Basis()) -> Array:
	var j := PhysicsServer3D.joint_create(); _joints.append(j)
	return [j, bodies[parent].get_rid(), Transform3D(middle * frame, _origin(n) - _origin(parent)), bodies[n].get_rid(), Transform3D(frame, Vector3.ZERO)]

func _swing(s: Array) -> void:
	var x := _dir(s[0]); var y := x.cross(Vector3.RIGHT).normalized()
	var mid: Vector3 = s[2] * PI / 180.0
	var j := _joint(s[0], s[1], Basis(x, y, x.cross(y)), Basis.from_euler(mid))
	PhysicsServer3D.joint_make_cone_twist(j[0], j[1], j[2], j[3], j[4])
	PhysicsServer3D.cone_twist_joint_set_param(j[0], PhysicsServer3D.CONE_TWIST_JOINT_SWING_SPAN, deg_to_rad(s[3]))
	PhysicsServer3D.cone_twist_joint_set_param(j[0], PhysicsServer3D.CONE_TWIST_JOINT_TWIST_SPAN, deg_to_rad(s[4]))

func _hinge(n: String, parent: String, axis: Vector3, back: float, on: float) -> void:
	var y := _dir(n); y = (y - axis * y.dot(axis)).normalized()
	var j := _joint(n, parent, Basis(y.cross(axis), y, axis))
	PhysicsServer3D.joint_make_hinge(j[0], j[1], j[2], j[3], j[4])
	# The engine counts a hinge's angle the other way round.
	PhysicsServer3D.hinge_joint_set_param(j[0], PhysicsServer3D.HINGE_JOINT_LIMIT_LOWER, deg_to_rad(-on))
	PhysicsServer3D.hinge_joint_set_param(j[0], PhysicsServer3D.HINGE_JOINT_LIMIT_UPPER, deg_to_rad(-back))
	PhysicsServer3D.hinge_joint_set_flag(j[0], PhysicsServer3D.HINGE_JOINT_FLAG_USE_LIMIT, true)

func _strike() -> void:
	if not _at.is_finite():
		for n in bodies: bodies[n].linear_velocity += _blow / 80.0
		bodies.chest.angular_velocity += Vector3.UP.cross(_blow / 80.0) * 0.8
		return
	var best := "chest"; var near := INF
	for n in bodies:
		if n == "gun": continue
		for f in _forms[n]:
			var d: float = (bodies[n].transform * f[1].origin).distance_to(_at)
			if d < near: near = d; best = n
	# Part of the blow goes into the trunk, so that a struck hand does not fly off on its own.
	var hit: RigidBody3D = bodies[best]
	hit.apply_impulse((_blow * 0.5).limit_length(hit.mass * 4.0), (_at - hit.position).limit_length(0.3))
	bodies.chest.apply_central_impulse(_blow * 0.5)
	# The knees give way
	for s in ["L", "R"]: bodies["thigh." + s].angular_velocity += bodies.hips.transform.basis.x * randf_range(0.5, 3.0)

func _physics_process(dt: float) -> void:
	if _t < TIRED and _t + dt >= TIRED: _calm(true)
	_t += dt
	# A rifle caught on something is let go, or it would pull the arm apart.
	if _grip.is_valid() and (_t > _drop or _pull() > 0.03): PhysicsServer3D.free_rid(_grip); _grip = RID()
	var fast := 0.0
	for n in bodies: _was[n] = _now(n); fast = maxf(fast, bodies[n].linear_velocity.length())
	_still = _still + dt if fast < STILL else 0.0

func _pull() -> float:
	var arm: RigidBody3D = bodies["arm.R"]
	return (arm.transform * (_origin("fore.R") - _origin("arm.R"))).distance_to(bodies["fore.R"].position)

var _seen := {}
func _now(n: String) -> Transform3D:
	var last: Transform3D = _seen.get(n, _was[n]); _seen[n] = bodies[n].transform
	return last

func done() -> bool: return _still > 0.4 or _t > LIMIT

## Puts the drawn body where the parts are. part: how far between the last two steps of the simulation.
func show_on(part: float) -> void:
	var back := _sk.global_transform.affine_inverse()
	for p in PARTS:
		var n: String = p[0]
		var t: Transform3D = _was[n].interpolate_with(_seen.get(n, _was[n]), part)
		_sk.set_bone_global_pose(_bone[n], back * Transform3D(t.basis * _turned[n], t.origin))
	if not landed and minf(bodies.chest.position.y, bodies.hips.position.y) < _floor() + 0.45: landed = true

func _floor() -> float: return minf(bodies["foot.L"].position.y, bodies["foot.R"].position.y) - 0.08

func _exit_tree() -> void: _untie()
