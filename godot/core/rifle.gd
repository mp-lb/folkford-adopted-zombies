class_name Rifle
## Rules for the rifle: ammunition, timing and actions. No visuals, so a server can run it as is.

const MAG := 30
const INTERVAL := 0.08  # 750 rounds a minute
const SPEED := 880.0

var chamber := true
var mag := MAG  # -1 while no magazine is fitted
var spares: Array[int] = [MAG, MAG, MAG, MAG]
var pouches := 4  # how many spare magazines fit
var auto := true
var action := ""  # "", reload, check, refill
var t := 0.0
var fast := false  # speed reload: the old magazine is dropped, not kept
var empty_start := false
var dropped := 0
var _cool := 0.0
var _held := false
var _done := {}

## Seconds from the start of the action to each step.
func timing() -> Dictionary:
	match action:
		"reload":
			var k := {out = 0.30, inn = 1.02, end = 1.50} if fast else {out = 0.44, inn = 1.46, end = 2.05}
			if empty_start: k.bolt = k.inn + 0.40; k.end = k.bolt + 0.42
			return k
		"check": return {out = 0.40, look = 0.75, inn = 1.15, end = 1.55}
		"refill": return {end = 1.1}
	return {}

## Advances one tick. [code]c[/code] holds trigger (held) and reload, check, mode, refill (pressed this tick).
## [code]ready[/code] is false while sprinting or when the muzzle is blocked.
func tick(c: Dictionary, ready: bool, dt: float) -> Array[String]:
	var ev: Array[String] = []
	_cool = maxf(_cool - dt, -dt)
	var trig: bool = c.get("trigger", false)
	if action: _act(c, dt, ev)
	elif c.get("reload", false) and not spares.is_empty(): _begin("reload", ev)
	elif c.get("check", false) and mag >= 0: _begin("check", ev)
	elif c.get("refill", false) and (spares.size() < pouches or spares.min() < MAG): _begin("refill", ev)
	elif c.get("mode", false):
		auto = not auto
		ev.append("selector")
	elif trig and ready:
		if chamber:
			if _cool <= 0.0 and (auto or not _held):
				_cool += INTERVAL
				ev.append("shot")
				chamber = mag > 0
				if mag > 0: mag -= 1
		elif not _held: ev.append("dry")
	_held = trig
	return ev

func _begin(what: String, ev: Array[String]) -> void:
	action = what; t = 0.0; fast = false; _done = {}
	empty_start = what == "reload" and not chamber
	ev.append(what)

func _act(c: Dictionary, dt: float, ev: Array[String]) -> void:
	# A second press early on turns a careful reload into a speed reload.
	if action == "reload" and c.get("reload", false) and t < 0.3 and not fast:
		fast = true
		ev.append("fast")
	t += dt
	var k := timing()
	for step in ["out", "look", "inn", "bolt", "end"]:
		if k.has(step) and t >= k[step] and not _done.has(step):
			_done[step] = true
			_step(step, ev)

func _step(step: String, ev: Array[String]) -> void:
	if step == "end":
		if action == "refill":
			spares.clear()
			for i in pouches: spares.append(MAG)
		action = ""
		return
	ev.append(step)
	if action != "reload": return
	match step:
		"out":
			if fast: dropped = maxi(mag, 0)
			elif mag > 0: spares.append(mag)
			mag = -1
		"inn":
			var best := 0
			for i in spares.size(): if spares[i] > spares[best]: best = i
			mag = spares[best]
			spares.remove_at(best)
		"bolt":
			chamber = mag > 0
			mag = maxi(mag - 1, 0)

## What a soldier could tell from the weight of the magazine. There is no ammo counter.
func feel() -> String:
	var f := float(mag) / MAG
	var s := "Full" if f > 0.93 else "Mostly full" if f > 0.65 else "About half" if f > 0.38 else "Running low" if f > 0.14 else "Almost empty" if mag > 0 else "Empty"
	var full := spares.count(MAG)
	var part := spares.size() - full
	var words := ["No", "One", "Two", "Three", "Four", "Five", "Six"]
	s += "\n%s full spare%s" % [words[mini(full, 6)], "" if full == 1 else "s"]
	return s + (", %s part-used" % words[mini(part, 6)].to_lower() if part else "")
