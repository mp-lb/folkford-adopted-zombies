class_name PlayerMotor
## Movement rules. The host and the predicting client must run exactly this code.

const STAND := 1.8
const EYE := 1.66
const HEIGHTS := {0: 1.8, CROUCH: 1.2, PRONE: 0.7}
enum { SPRINT = 1, CROUCH = 2, PRONE = 4, LEFT = 8, RIGHT = 16, AIM = 32 }
const DT := 1.0 / 60.0

## One tick of input. [code]move[/code] is right/forward in -1..1.
class Cmd:
	var tick := 0
	var move := Vector2.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var buttons := 0  # flags from the enum above

static func make_body() -> CharacterBody3D:
	var b := CharacterBody3D.new()
	var s := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = STAND
	s.shape = cap
	s.position.y = STAND / 2
	b.add_child(s)
	b.floor_max_angle = deg_to_rad(66)  # lets the capsule ride over kerbs
	b.floor_snap_length = 0.25
	b.collision_layer = 2
	b.collision_mask = Yard.WALKS
	return b

static func step(b: CharacterBody3D, c: Cmd) -> void:
	# Stance. Standing up needs headroom, otherwise the body stays low.
	var cap: CapsuleShape3D = b.get_child(0).shape
	var h: float = HEIGHTS[PRONE if c.buttons & PRONE else c.buttons & CROUCH]
	if h > cap.height + 0.01:
		var up := PhysicsRayQueryParameters3D.create(b.global_position + Vector3.UP * 0.3, b.global_position + Vector3.UP * (h + 0.05), Yard.WALKS)
		if b.get_world_3d().direct_space_state.intersect_ray(up): h = cap.height
	if h != cap.height:
		cap.height = h
		b.get_child(0).position.y = h / 2
	var speed := 3.3
	if h < 1.0: speed = 0.8
	elif h < 1.5: speed = 1.7
	elif c.buttons & SPRINT and c.move.y > 0.0: speed = 5.4
	if c.buttons & AIM: speed *= 0.6
	var want := Basis(Vector3.UP, c.yaw) * Vector3(c.move.x, 0, -c.move.y).limit_length() * speed
	var v := b.velocity
	var flat := Vector3(v.x, 0, v.z).move_toward(want, (28.0 if want != Vector3.ZERO else 22.0) * DT)
	b.velocity = Vector3(flat.x, v.y - 14.0 * DT, flat.z)
	b.move_and_slide()
