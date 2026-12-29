class_name Authority
extends Node
## The host's view of the other player. It trusts inputs only, never positions.

var link: NetLink
var body: CharacterBody3D
var local: CharacterBody3D
var local_yaw := 0.0
var yaw := 0.0
var ack := 0
var starved := 0
var shove := false  # test aid: knocks the client about, so prediction is forced to be wrong
var _queue := {}
var _newest := 0
var _echo := 0
var _seq := 0
var _tick := 0

func on_packet(s: StreamPeerBuffer) -> void:
	_echo = s.get_u32()
	for c: PlayerMotor.Cmd in Protocol.unpack_inputs(s):
		if c.tick > ack: _queue[c.tick] = c
		_newest = maxi(_newest, c.tick)

func tick() -> void:
	_tick += 1
	var steps := 1
	if _newest - ack > 2: steps = 2  # keep the queue short: every waiting input is added delay
	if _queue.is_empty(): steps = 0; starved += 1
	for i in steps:
		if _queue.is_empty(): break
		var t := ack + 1
		if not _queue.has(t):
			if _newest - ack < 12 and ack > 0: break  # a repeat may still arrive
			t = _queue.keys().min()
		var c: PlayerMotor.Cmd = _queue[t]
		_queue.erase(t)
		PlayerMotor.step(body, c)
		yaw = c.yaw; ack = t
	if shove and _tick % 240 == 0: body.velocity += Vector3(3, 0, 2)
	if _tick % 2 == 0:
		_seq += 1
		var men := []
		var ms := Time.get_ticks_msec()
		for i in Patrol.COUNT: men.append(Patrol.pose(i, ms / 1000.0))
		link.send(Protocol.pack_snapshot(_seq, ms, ack, body, local.position, local_yaw, men))
