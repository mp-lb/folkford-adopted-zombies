class_name NetLink
extends Node
## A WebRTC data channel between two browsers. Signalling goes through plain HTTP on the page's own server.
## Can also add latency, jitter and loss to test how the game copes.

signal opened
signal received(data: PackedByteArray)

var room := ""
var is_host := false
var fake_rtt_ms := 0.0
var fake_loss := 0.0
var bytes_in := 0
var bytes_out := 0
var packets_in := 0
var dropped := 0
var ready_state := false
var error := ""

var _pc: WebRTCPeerConnection
var _ch: WebRTCDataChannel
var _base := ""
var _poll := HTTPRequest.new()
var _busy := false
var _next := 0.0
var _held := []  # [release_ms, data], waiting out the fake delay

func start(base: String, room_id: String, host: bool) -> void:
	_base = base; room = room_id; is_host = host
	add_child(_poll)
	_poll.request_completed.connect(_on_poll)
	_pc = WebRTCPeerConnection.new()
	if _pc.initialize({}) != OK:
		error = "WebRTC unavailable"
		return
	_pc.session_description_created.connect(func(type: String, sdp: String):
		_pc.set_local_description(type, sdp)
		_signal({type = type, sdp = sdp}))
	_pc.ice_candidate_created.connect(func(mid: String, idx: int, cand: String): _signal({type = "ice", mid = mid, idx = idx, cand = cand}))
	_ch = _pc.create_data_channel("game", {negotiated = true, id = 1, ordered = false, maxRetransmits = 0})
	_ch.write_mode = WebRTCDataChannel.WRITE_MODE_BINARY
	if not host: _signal({type = "hello"})

func send(data: PackedByteArray) -> void:
	if ready_state: _hold(data)

func _signal(msg: Dictionary) -> void:
	var r := HTTPRequest.new()
	add_child(r)
	r.request_completed.connect(func(_a, _b, _c, _d): r.queue_free())
	r.request("%s/signal?room=%s&to=%s" % [_base, room, "client" if is_host else "host"], ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(msg))

func _on_poll(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	if code != 200: return
	var msgs = JSON.parse_string(body.get_string_from_utf8())
	for m in (msgs if msgs is Array else []):
		match m.type:
			"hello": if is_host: _pc.create_offer()
			"ice": _pc.add_ice_candidate(m.mid, int(m.idx), m.cand)
			_: _pc.set_remote_description(m.type, m.sdp)

## Applied to outgoing packets only. Each side delays its own by half the round trip, so set both sides alike.
func _hold(data: PackedByteArray) -> void:
	if fake_loss > 0.0 and randf() * 100.0 < fake_loss:
		dropped += 1
		return
	if fake_rtt_ms <= 0.0: _release(data)
	else: _held.append([Time.get_ticks_msec() + fake_rtt_ms * 0.5 + randf_range(-0.05, 0.05) * fake_rtt_ms, data])

func _release(data: PackedByteArray) -> void:
	if _ch.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
		_ch.put_packet(data); bytes_out += data.size()

func poll() -> void:
	if not _pc or error: return
	_pc.poll()
	var now := Time.get_ticks_msec()
	if not ready_state:
		if not _busy and now > _next:
			_next = now + 250; _busy = _poll.request("%s/signal?room=%s&me=%s" % [_base, room, "host" if is_host else "client"]) == OK
		if _ch.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
			ready_state = true; opened.emit()
	elif _ch.get_ready_state() != WebRTCDataChannel.STATE_OPEN:
		ready_state = false; error = "Other player left"
	while _ch.get_available_packet_count() > 0:
		var d := _ch.get_packet()
		bytes_in += d.size(); packets_in += 1; received.emit(d)
	var keep := []
	for h in _held:
		if h[0] <= now: _release(h[1])
		else: keep.append(h)
	_held = keep
