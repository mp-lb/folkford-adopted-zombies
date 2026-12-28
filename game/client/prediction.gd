class_name Prediction
extends Node
## Client side of the link: moves you at once, checks against the host, and replays if they disagree.
## Everyone else is shown slightly in the past, blended between snapshots.

const DELAY_MS := 100.0

var link: NetLink
var body: CharacterBody3D
var view_offset := Vector3.ZERO  # hides corrections by easing them out
var corrections := 0
var corrections_settled := 0  # leaves out the first two seconds, while the two sides line up
var worst_error := 0.0
var rtt_ms := 0.0
var snapshots := 0
var gaps := 0
var late_frames := 0
var frames := 0
var _cmds := []
var _hist := {}
var _sent := {}
var _snaps := []
var _last_seq := 0
var _clock := NAN  # host time minus local time

func tick(c: PlayerMotor.Cmd) -> void:
	Protocol.quantise(c)
	_cmds.append(c)
	if _cmds.size() > 180: _cmds.pop_front()
	PlayerMotor.step(body, c)
	_hist[c.tick] = body.position
	_hist.erase(c.tick - 180)
	_sent[c.tick] = Time.get_ticks_msec(); _sent.erase(c.tick - 180)
	link.send(Protocol.pack_inputs(_cmds, _last_seq))

func on_packet(s: StreamPeerBuffer) -> void:
	var d := Protocol.unpack_snapshot(s)
	var now := Time.get_ticks_msec()
	snapshots += 1
	var off: float = d.ms - now
	_clock = off if is_nan(_clock) else maxf(off, lerpf(_clock, off, 0.01))
	_snaps.append(d)
	_snaps.sort_custom(func(a, b): return a.seq < b.seq)
	if _snaps.size() > 30: _snaps.pop_front()
	if d.seq <= _last_seq: return
	gaps += d.seq - _last_seq - 1 if _last_seq else 0
	_last_seq = d.seq
	if _sent.has(d.ack): rtt_ms = lerpf(rtt_ms if rtt_ms else float(now - _sent[d.ack]), now - _sent[d.ack], 0.1)
	if not _hist.has(d.ack): return
	var err: float = _hist[d.ack].distance_to(d.pos)
	if err < 0.01: return
	corrections += 1
	if d.ack > 120: corrections_settled += 1
	worst_error = maxf(worst_error, err)
	var before := body.position
	body.position = d.pos; body.velocity = d.vel
	_hist[d.ack] = d.pos
	for c: PlayerMotor.Cmd in _cmds:
		if c.tick > d.ack: PlayerMotor.step(body, c); _hist[c.tick] = body.position
	view_offset += before - body.position
	if view_offset.length() > 3.0: view_offset = Vector3.ZERO

## World state for this frame: soldiers, and the host's position and yaw.
func sample() -> Dictionary:
	if _snaps.is_empty(): return {}
	frames += 1
	var t := Time.get_ticks_msec() + _clock - DELAY_MS
	var a: Dictionary = _snaps[0]
	var b: Dictionary = _snaps[-1]
	if b.ms < t: late_frames += 1
	for i in range(_snaps.size() - 1, -1, -1):
		if _snaps[i].ms <= t:
			a = _snaps[i]; b = _snaps[mini(i + 1, _snaps.size() - 1)]
			break
	var k := clampf((t - a.ms) / maxf(b.ms - a.ms, 1.0), 0.0, 1.0)
	var men := []
	for i in Patrol.COUNT:
		var p: Vector4 = a.men[i].lerp(b.men[i], k)
		p.w = lerp_angle(a.men[i].w, b.men[i].w, k)
		men.append(p)
	return {men = men, host_pos = a.host_pos.lerp(b.host_pos, k), host_yaw = lerp_angle(a.host_yaw, b.host_yaw, k)}
