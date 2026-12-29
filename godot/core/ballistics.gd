class_name Ballistics
extends Node3D
## Bullets with travel time, drop and drag, checked against the world one tick at a time.

signal hit(collider: Object, at: Vector3, normal: Vector3, velocity: Vector3)
signal flew(from: Vector3, to: Vector3, bullet: Dictionary)  # every tick of flight, for near misses

const DRAG := 0.00108
const GRAVITY := 9.81
var mask := Yard.SHOTS | 4
var live: Array[Dictionary] = []
var last_shape := 0  # which shape of the collider was struck, valid while hit is being emitted
var last: Dictionary  # and which bullet did it

## Tilt of the bore, in radians, that puts the bullet on the sight line at the given range.
static func zero(sight_height: float, distance: float) -> float:
	var t := distance / Rifle.SPEED * (1.0 + DRAG * distance * 0.5)
	return (sight_height + 0.5 * GRAVITY * t * t) / distance

func fire(at: Vector3, dir: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var b := {pos = at, vel = dir * Rifle.SPEED, age = 0.0, ex = exclude, from = at}
	live.append(b)
	return b

func tick(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	var keep: Array[Dictionary] = []
	for b in live:
		var v: Vector3 = b.vel
		b.vel = v - v * v.length() * DRAG * dt + Vector3.DOWN * GRAVITY * dt
		var was: Vector3 = b.pos
		var to: Vector3 = was + (v + b.vel) * 0.5 * dt
		var q := PhysicsRayQueryParameters3D.create(was, to, mask, b.ex)
		var r := space.intersect_ray(q)
		b.age += dt
		flew.emit(was, r.position if r else to, b)
		if r: last_shape = r.shape; last = b; hit.emit(r.collider, r.position, r.normal, b.vel)
		else:
			b.pos = to
			if b.age < 1.5: keep.append(b)
	live = keep
