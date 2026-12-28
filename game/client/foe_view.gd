class_name FoeView
extends Node3D
## Shows one soldier. All movement is posed in code, so walking, hiding and aiming blend freely. The dead fall by themselves: see ragdoll.gd.

## What can be hit: bone, then two opposite corners on the body at rest, then the zone. The rifle does not count.
const PARTS := [["head", Vector3(-0.125, 1.55, -0.165), Vector3(0.125, 1.845, 0.14), 0],
	["chest", Vector3(-0.21, 0.99, -0.19), Vector3(0.21, 1.55, 0.19), 1], ["chest", Vector3(-0.14, 1.05, 0.19), Vector3(0.14, 1.42, 0.30), 1],
	["chest", Vector3(-0.33, 1.08, -0.24), Vector3(-0.21, 1.50, 0.10), 1], ["chest", Vector3(0.21, 1.05, -0.20), Vector3(0.36, 1.50, 0.10), 1], ["chest", Vector3(-0.29, 1.08, -0.33), Vector3(0.18, 1.27, -0.19), 1],
	["hips", Vector3(-0.215, 0.62, -0.165), Vector3(0.215, 1.03, 0.195), 1],
	["thigh.L", Vector3(-0.22, 0.50, -0.15), Vector3(-0.025, 0.88, 0.16), 2], ["thigh.R", Vector3(0.025, 0.50, -0.15), Vector3(0.22, 0.88, 0.16), 2],
	["shin.L", Vector3(-0.19, 0.11, -0.10), Vector3(-0.04, 0.57, 0.10), 2], ["shin.R", Vector3(0.04, 0.11, -0.10), Vector3(0.19, 0.57, 0.10), 2],
	["foot.L", Vector3(-0.17, 0.0, -0.18), Vector3(-0.06, 0.13, 0.10), 2], ["foot.R", Vector3(0.06, 0.0, -0.18), Vector3(0.17, 0.13, 0.10), 2]]
static var _boxes: Array[BoxShape3D] = []
var _rest: Array[Transform3D] = []  # each part, as seen from its bone
var foe: Foe
var _s := Soldier.new()
var _sk: Skeleton3D
var _b := {}
var _flash := MeshInstance3D.new()
var _flash_t := 0.0
var _phase := randf() * TAU
var _aim := 0.0
var _hunch := 0.0
var _pace := 0.0
var _kick := 0.0
var _flinch := 0.0
var _doll: Ragdoll
var _thud := false
var _limp := [randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)]
var _hp := Foe.HP
var _stride := 0.0
var sfx: Sfx

func _init(sounds: Sfx) -> void:
	sfx = sounds
	add_child(_s)
	_s.freeze()
	_sk = _s.find_children("*", "Skeleton3D", true, false)[0]
	for n in ["hips", "chest", "head", "thigh.L", "thigh.R", "shin.L", "shin.R", "foot.L", "foot.R"]:
		var i := _sk.find_bone(n)
		if i < 0: i = _sk.find_bone(n.replace(".", "_"))
		_b[n] = [i, _sk.get_bone_global_rest(i).basis.orthonormalized(), _sk.get_bone_rest(i)]
	for p in PARTS:
		if _boxes.size() < PARTS.size(): _boxes.append(BoxShape3D.new()); _boxes[-1].size = p[2] - p[1]
		_rest.append(_sk.get_bone_global_rest(_b[p[0]][0]).affine_inverse() * Transform3D(Basis(), (p[1] + p[2]) / 2))
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.55
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/flash.gdshader")
	q.material = m; _flash.mesh = q; _flash.visible = false
	add_child(_flash)

## Takes the place of a soldier. Views are built once and reused, because building one stalls the game.
func wear(f: Foe) -> void:
	rest(); foe = f; visible = true
	_hp = Foe.HP; _flinch = 0.0; _kick = 0.0; _aim = 0.0; _pace = 0.0; _hunch = 0.0
	position = f.pos; rotation = Vector3(0, f.yaw, 0)
	f.fit(_boxes, PARTS.map(func(p): return p[3]))
	_pose(f.low); _place()

## Puts the hit boxes where the body is drawn.
func _place() -> void:
	var to := Transform3D(Basis(Vector3.UP, rotation.y - foe.yaw)) * global_transform.affine_inverse() * _sk.global_transform
	for i in PARTS.size(): foe.place(i, (to * _sk.get_bone_global_pose(_b[PARTS[i][0]][0]) * _rest[i]).orthonormalized())

## Turns a bone, in degrees, about the body's own axes: pitch (forward and up is positive), yaw, roll.
func _turn(n: String, rx: float, ry := 0.0, rz := 0.0) -> void:
	var g: Basis = _b[n][1]
	var q := Basis.from_euler(Vector3(deg_to_rad(rx), deg_to_rad(ry), deg_to_rad(rz)))
	_sk.set_bone_pose_rotation(_b[n][0], (_b[n][2].basis.orthonormalized() * g.inverse() * q * g).get_rotation_quaternion())

func flash() -> void:
	_flash_t = 0.045; _kick = 1.0
	_flash.position = Vector3(0.05, 1.27 - foe.low * Foe.DROP * 0.85, -0.98)
	_flash.scale = Vector3.ONE * randf_range(0.7, 1.3); _flash.rotation.z = randf() * TAU

func update(dt: float) -> void:
	_flash_t -= dt; _flash.visible = _flash_t > 0.0
	_kick = maxf(_kick - dt * 14.0, 0.0); _flinch = maxf(_flinch - dt * 3.0, 0.0)
	if not foe.alive(): _die(); return
	if foe.hp < _hp: _hp = foe.hp; _flinch = 1.0
	var k := 1.0 - exp(-dt * 16.0)
	position = foe.was.lerp(foe.pos, Engine.get_physics_interpolation_fraction())  # exactly where it can be hit
	rotation.y = lerp_angle(rotation.y, foe.yaw, k)
	_pace = lerpf(_pace, foe.speed, 1.0 - exp(-dt * 9.0))
	_aim = lerpf(_aim, 1.0 if foe.aiming else 0.35 if foe.mode == Foe.COVER else 0.0, 1.0 - exp(-dt * 9.0))
	_hunch = lerpf(_hunch, 1.0 if foe.mode == Foe.COVER and not foe.peek else 0.0, 1.0 - exp(-dt * 8.0))
	_phase += dt * _pace * (4.65 if _pace < 2.5 else 2.75)
	_stride += _pace * dt
	if _stride > (0.75 if _pace < 2.5 else 1.25): _stride = 0.0; sfx.play_at(sfx.underfoot.call(foe.pos), foe.pos, -9.0 + _pace * 2.2, 0.07, 0.92)
	_pose(foe.low); _place()

func _pose(low: float) -> void:
	var go := clampf(_pace / 1.35, 0.0, 1.0)
	var run := smoothstep(1.8, 4.0, _pace)
	var swing := lerpf(25.0, 42.0, run) * go * (1.0 - low)
	var lift := lerpf(50.0, 88.0, run) * go * (1.0 - low)
	for s in [["L", 0.0, 88.0, -100.0], ["R", PI, 6.0, -98.0]]:
		var p: float = _phase + s[1]
		var stand := 3.0 if s[0] == "L" else -5.0  # one foot ahead when standing still
		var th := lerpf(lerpf(stand * 1.3, 4.0 + run * 8.0, go) + swing * sin(p), s[2], low)
		var kn := lerpf(4.0 + 3.0 * go + run * 8.0 * go + lift * pow(maxf(0.0, cos(p + 0.35)), 1.6), -s[3], low)
		_turn("thigh." + s[0], th, 0.0, (4.0 if s[0] == "R" else -4.0) * (1.0 - go))
		_turn("shin." + s[0], -kn)
		_turn("foot." + s[0], lerpf(-(th - kn) * 0.75, 12.0 if s[0] == "L" else -42.0, low))
	var drop := lerpf(0.018 * (1.0 - cos(2.0 * _phase)) * go * (1.0 + run), 0.47, low)
	_sk.set_bone_pose_position(_b.hips[0], _b.hips[2].origin + Vector3(0, -drop, 0))
	_turn("hips", -2.0 - run * 6.0, 5.0 * sin(_phase) * go)
	var up := rad_to_deg(foe.pitch) if foe else 0.0
	var scared := foe.supp if foe else 0.0
	_turn("chest", -5.0 - run * 9.0 - _hunch * low * 34.0 - scared * 8.0 + up * _aim + _aim * 10.0 + _kick * 2.5 - _flinch * 16.0, -14.0 * _aim - 7.0 * sin(_phase) * go * (1.0 - _aim), _flinch * 9.0 * _limp[0])
	_turn("head", 4.0 + _hunch * low * 12.0 - _aim * 3.0, 14.0 * _aim * 0.8, _aim * 5.0)

## Hands the body to the physics engine.
func _die() -> void:
	if _doll and _doll.asleep: return
	if not _doll:
		_doll = Ragdoll.new(_sk, foe.forward() * _pace, foe.struck, foe.blow)
		add_child(_doll)
	_doll.show_on(Engine.get_physics_interpolation_fraction())
	if _doll.landed and not _thud: _thud = true; sfx.play_at("fall", _doll.bodies.chest.position, 2.0)
	if _doll.done(): _doll.settle()

## Out of use: no body on the ground. Those that lay on it fall.
func rest() -> void:
	visible = false; _thud = false
	if _doll: _doll.disturb(); _doll.free(); _doll = null
	_sk.reset_bone_poses()
