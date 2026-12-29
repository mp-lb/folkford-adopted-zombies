class_name Sfx
extends Node3D
## A small pool of players. World sounds arrive late by the speed of sound.

const DIR := "res://content/audio/"
const VARIANTS := {shot = 4, step = 4, steel = 3, impact = 3, casing = 3, crack = 3, flesh = 3, radio = 6, hush = 2, tile = 4, grit = 4, crow = 2, coo = 2, wings = 2, dog = 2, faraway = 2, speaker = 2, creak = 3, flap = 3, drip = 3, paper = 2, wood = 3}
const LOOPS := ["bed_wind", "bed_city", "bed_room", "hum_net", "hum_box", "hum_lamp", "clock", "radio_song"]
static var _cache := {}
var underfoot := func(_at: Vector3) -> String: return "step"  # a map can say what the ground is made of
var _flat: Array[AudioStreamPlayer] = []
var _world: Array[AudioStreamPlayer3D] = []
var _late := []
var _last := {}
var _i := 0
var _j := 0

const SINGLE := ["dry", "selector", "mag_out", "mag_in", "bolt", "cloth", "pouch", "raise", "popup", "beep", "breath", "hurt", "fall", "lock", "marked", "bandage", "chime", "boom", "sparks", "done", "servo", "barrier", "crash"]

func _ready() -> void:
	# Load and decode everything now. The first use of a sound would otherwise cost a frame.
	var all := SINGLE.duplicate()
	for n in VARIANTS: for i in VARIANTS[n]: all.append(n + str(i))
	for n in all:
		if _cache.has(n): continue
		_cache[n] = load(DIR + n + ".wav")
		if OS.has_feature("web"): AudioServer.register_stream_as_sample(_cache[n])
	for i in 14:
		_flat.append(AudioStreamPlayer.new()); add_child(_flat[i])
	for i in 24:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 9.0; p.max_distance = 220.0; p.attenuation_filter_cutoff_hz = 20500
		_world.append(p); add_child(p)

## A sound that goes on for ever. Its length is given in samples, and the browser needs it before the first use.
func loop(n: String) -> AudioStream:
	if not _cache.has(n):
		var s: AudioStreamWAV = load(DIR + n + ".wav")
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = roundi(s.get_length() * s.mix_rate)
		_cache[n] = s
		if OS.has_feature("web"): AudioServer.register_stream_as_sample(s)
	return _cache[n]

func _stream(n: String) -> AudioStream:
	if VARIANTS.has(n):
		var k: int = randi() % VARIANTS[n]
		if _last.get(n) == k: k = (k + 1) % int(VARIANTS[n])  # never the same one twice running
		_last[n] = k
		n += str(k)
	if not _cache.has(n): _cache[n] = load(DIR + n + ".wav")
	return _cache[n]

func play(n: String, db := 0.0, spread := 0.03) -> void:
	if DisplayServer.get_name() == "headless": return
	var p := _flat[_i]
	_i = (_i + 1) % _flat.size()
	p.stream = _stream(n); p.volume_db = db; p.pitch_scale = randf_range(1.0 - spread, 1.0 + spread); p.play()

func play_at(n: String, at: Vector3, db := 0.0, spread := 0.04, pitch := 1.0) -> void:
	if DisplayServer.get_name() == "headless": return
	var ear := get_viewport().get_camera_3d().global_position
	_late.append([Time.get_ticks_msec() + at.distance_to(ear) / 0.343, n, at, db, spread, pitch])

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	var keep := []
	for l in _late:
		if l[0] > now: keep.append(l); continue
		var p := _world[_j]
		_j = (_j + 1) % _world.size()
		p.stream = _stream(l[1]); p.position = l[2]; p.volume_db = l[3]; p.pitch_scale = l[5] * randf_range(1.0 - l[4], 1.0 + l[4]); p.play()
	_late = keep
