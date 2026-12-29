class_name Kit
extends RefCounted
## What supply points buy. Points are earned by reaching objectives and cutting junction boxes.

const HEALTH := 200.0  # the player's, unhurt. A body hit takes 42, a head hit 75
const ITEMS := [
	{id = "vest", name = "Plate vest", cost = 3, note = "Body hits hurt about a third less"},
	{id = "quiet", name = "Suppressor", cost = 3, note = "Shots carry 30 m, not 90 m"},
	{id = "scope", name = "Magnifier", cost = 2, note = "Aiming brings things closer"},
	{id = "jammer", name = "Signal jammer", cost = 2, note = "Drones need twice as long to mark you"},
	{id = "mags", name = "Magazine pouch", cost = 1, note = "Two more magazines"},
	{id = "dressing", name = "Field dressing  [H]", cost = 1, note = "Heals half your wounds, takes 2.5 seconds", most = 3},
]
var points := 6
var have := {}

func count(id: String) -> int: return have.get(id, 0)
func room(i: Dictionary) -> bool: return points >= i.cost and count(i.id) < i.get("most", 1)
func buy(id: String) -> bool:
	for i in ITEMS:
		if i.id == id and room(i): points -= i.cost; have[id] = count(id) + 1; return true
	return false
func sell(id: String) -> bool:
	for i in ITEMS:
		if i.id == id and count(id) > 0: points += i.cost; have[id] = count(id) - 1; return true
	return false

func noise() -> float: return 30.0 if count("quiet") else 90.0
func wound(by: float, head: bool) -> float: return by if head or not count("vest") else by * 0.69
func jam() -> float: return 2.0 if count("jammer") else 1.0
