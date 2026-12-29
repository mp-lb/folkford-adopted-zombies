class_name Patrol
## Twelve soldiers on fixed loops. A pure function of time, so it costs almost nothing.

const COUNT := 12
const SPEED := 1.35
const LOOPS := [
	[Vector2(-1.2, 9), Vector2(-1.6, -7), Vector2(-0.4, -9), Vector2(1.4, -7), Vector2(1.6, 8), Vector2(0.4, 11)],
	[Vector2(-8.6, 1.4), Vector2(9, 1.2), Vector2(18, 0.6), Vector2(18.6, -1.2), Vector2(9, -1.5), Vector2(-7.8, -1.0)],
	[Vector2(6.0, -9), Vector2(6.0, -6.1), Vector2(11, -6.0), Vector2(23, -6.1), Vector2(23, -6.7), Vector2(11, -6.8), Vector2(6.8, -6.9), Vector2(6.7, -9)],
	[Vector2(-6.0, 21), Vector2(-6.1, 12.6), Vector2(-4.0, 11.6), Vector2(-3.6, 21)],
]
# loop, start distance, side offset
const MEN := [[0, 0.0, 0.0], [0, 2.4, 0.55], [0, 17.0, 0.0], [0, 19.2, -0.5], [1, 0.0, 0.0], [1, 2.2, 0.6], [1, 4.6, 0.0], [1, 27.0, 0.0], [2, 0.0, 0.0], [2, 20.0, 0.0], [3, 0.0, 0.0], [3, 13.0, 0.0]]

static func ground(p: Vector2) -> float:
	return lerpf(-0.055, 0.14, smoothstep(4.35, 4.65, minf(absf(p.x), absf(p.y))))

static func _along(loop: Array, d: float) -> Vector2:
	var total := 0.0
	for i in loop.size(): total += loop[i].distance_to(loop[(i + 1) % loop.size()])
	d = fposmod(d, total)
	for i in loop.size():
		var a: Vector2 = loop[i]
		var b: Vector2 = loop[(i + 1) % loop.size()]
		var l := a.distance_to(b)
		if d <= l: return a.lerp(b, d / l)
		d -= l
	return loop[0]

## Returns x, y, z and yaw.
static func pose(i: int, t: float) -> Vector4:
	var m: Array = MEN[i]
	var d: float = m[1] + t * SPEED
	var p := (_along(LOOPS[m[0]], d - 0.35) + _along(LOOPS[m[0]], d) + _along(LOOPS[m[0]], d + 0.35)) / 3.0
	var dir := (_along(LOOPS[m[0]], d + 0.7) - _along(LOOPS[m[0]], d - 0.7)).normalized()
	p += Vector2(-dir.y, dir.x) * m[2]
	return Vector4(p.x, ground(p), p.y, atan2(-dir.x, -dir.y))
