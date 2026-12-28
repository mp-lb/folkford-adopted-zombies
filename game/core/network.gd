class_name Network
extends RefCounted
## Watches how the player moves and fights, then picks a few counters they can read. Rules only, no learning model.

var lanes := [0.0, 0.0, 0.0]
var still := 0.0
var fighting := 0.0
var ranges: Array[float] = []
var drones := 0
var notes: Array[String] = []  # what it learned, for the final report
static var last_lane := -1  # the way in on the last attempt, remembered until the next

func watch(p: Dictionary, aware: bool, dt: float) -> void:
	if District.band(p.pos.z) >= 0 and p.speed > 0.8: lanes[District.lane(p.pos.x)] += dt
	if aware:
		fighting += dt
		if p.speed < 0.4: still += dt

func forget() -> void: lanes = [0.0, 0.0, 0.0]; still = 0.0; fighting = 0.0; ranges.clear(); drones = 0

func favourite() -> int: return lanes.find(lanes.max())
func habit() -> float:
	var sum: float = lanes[0] + lanes[1] + lanes[2]
	return lanes.max() / sum if sum > 2.0 else 0.0

## Up to [code]most[/code] counters, strongest reason first. Each has what, say, and sometimes a lane.
func answer(most: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fav := favourite()
	var name_: String = District.LANES[fav]
	if habit() > 0.45: out.append({what = "barrier", lane = fav, say = "You came by %s. We have closed it, for your safety." % name_})
	var mean := 0.0
	for r in ranges: mean += r / ranges.size()
	if ranges.size() >= 2 and mean > 26.0: out.append({what = "close", say = "You prefer to keep your distance. Our staff will come to you."})
	elif ranges.size() >= 2 and mean < 15.0: out.append({what = "far", say = "You like to be close. Our staff will give you more room."})
	if fighting > 12.0 and still / fighting > 0.55: out.append({what = "drone", say = "You tend to stay in one place. We are sending help to find you."})
	# Then the lane they would try next, and general vigilance
	var next := (fav + (1 if lanes[(fav + 1) % 3] >= lanes[(fav + 2) % 3] else 2)) % 3
	out.append({what = "sentry", lane = next, say = "%s is now supervised." % (District.LANES[next][0].to_upper() + District.LANES[next].substr(1))})
	if not out.any(func(c): return c.what == "drone"): out.append({what = "drone", say = "An extra observer has been assigned to you."})
	out.append({what = "more", say = "More staff are on their way to assist you."})
	out.resize(mini(most, out.size()))
	for c in out: notes.append(c.say)
	return out
