class_name Protocol
## Compact binary packets. Everything goes over one unreliable, unordered channel.

const REDUNDANCY := 10  # each input packet repeats recent ticks, so lost packets do no harm

static func pack_inputs(cmds: Array, echo: int) -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	s.put_u8(1); s.put_u32(echo)
	var n := mini(cmds.size(), REDUNDANCY)
	s.put_u32(cmds[-1].tick); s.put_u8(n)
	for i in n:
		var c: PlayerMotor.Cmd = cmds[cmds.size() - n + i]
		s.put_8(roundi(c.move.x * 100)); s.put_8(roundi(c.move.y * 100)); s.put_u8(c.buttons)
		s.put_float(c.yaw); s.put_float(c.pitch)
	return s.data_array

static func unpack_inputs(s: StreamPeerBuffer) -> Array:
	var newest := s.get_u32()
	var n := s.get_u8()
	var out := []
	for i in n:
		var c := PlayerMotor.Cmd.new()
		c.tick = newest - n + 1 + i
		c.move = Vector2(s.get_8(), s.get_8()) / 100.0
		c.buttons = s.get_u8(); c.yaw = s.get_float(); c.pitch = s.get_float()
		out.append(c)
	return out

## Rounds a command the way the wire does, so prediction matches the host exactly.
static func quantise(c: PlayerMotor.Cmd) -> void:
	c.move = Vector2(roundi(c.move.x * 100), roundi(c.move.y * 100)) / 100.0
	var f := PackedFloat32Array([c.yaw, c.pitch])
	c.yaw = f[0]; c.pitch = f[1]

static func pack_snapshot(seq: int, ms: int, ack: int, client: CharacterBody3D, host_pos: Vector3, host_yaw: float, men: Array) -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	s.put_u8(2); s.put_u32(seq); s.put_u32(ms); s.put_u32(ack)
	for v: Vector3 in [client.position, client.velocity, host_pos]:
		s.put_float(v.x); s.put_float(v.y); s.put_float(v.z)
	s.put_float(host_yaw)
	for m: Vector4 in men:
		s.put_16(roundi(m.x * 200)); s.put_16(roundi(m.y * 200)); s.put_16(roundi(m.z * 200)); s.put_16(roundi(wrapf(m.w, -PI, PI) * 10000))
	return s.data_array

static func unpack_snapshot(s: StreamPeerBuffer) -> Dictionary:
	var d := {seq = s.get_u32(), ms = s.get_u32(), ack = s.get_u32()}
	for k in ["pos", "vel", "host_pos"]: d[k] = Vector3(s.get_float(), s.get_float(), s.get_float())
	d.host_yaw = s.get_float()
	var men := []
	for i in Patrol.COUNT: men.append(Vector4(s.get_16() / 200.0, s.get_16() / 200.0, s.get_16() / 200.0, s.get_16() / 10000.0))
	d.men = men
	return d
