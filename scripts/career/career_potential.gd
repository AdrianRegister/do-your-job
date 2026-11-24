class_name CareerPotential
extends RefCounted
## Potential letters (data/career/potential.json). A player's potential is a LETTER the player sees; behind it are a
## hidden ceiling (the highest overall he can reach, inside the letter's band) and a hidden growth profile (early,
## steady or late bloomer). The user chooses the maximum letter at creation; AI prospects get one from the generator
## and a scout may see a letter that is a little off.

const DATA_PATH: String = "res://data/career/potential.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader.load_json(DATA_PATH)
	return _data


## The letters from best to worst: ["A+", "A", "B+", ...].
static func letters() -> Array:
	return (data().get("letters", []) as Array).map(func(e): return String(e["letter"]))


## 0 for the best letter; -1 for an unknown letter.
static func index_of(letter: String) -> int:
	return letters().find(letter)


static func _entry(letter: String) -> Dictionary:
	for e in data().get("letters", []):
		if String(e["letter"]) == letter:
			return e
	return {}


## [lowest, highest] ceiling of a letter.
static func band(letter: String) -> Array:
	var e: Dictionary = _entry(letter)
	if e.is_empty():
		return [60, 68]
	return [int(e["ceiling"][0]), int(e["ceiling"][1])]


static func growth_rate(letter: String) -> float:
	return float(_entry(letter).get("growth_rate", 1.0))


static func pick_ceiling(letter: String, rng: RandomNumberGenerator) -> int:
	var b: Array = band(letter)
	return rng.randi_range(int(b[0]), int(b[1]))


## The letter whose band holds this ceiling (the worst letter below the lowest band, the best above the highest).
static func letter_for_ceiling(ceiling: int) -> String:
	var ls: Array = letters()
	for l in ls:
		var b: Array = band(String(l))
		if ceiling >= int(b[0]):
			return String(l)
	return String(ls[ls.size() - 1])


## A growth profile id, weighted by the profile weights in the data.
static func pick_growth(rng: RandomNumberGenerator) -> String:
	var profiles: Dictionary = data().get("growth_profiles", {})
	var total: float = 0.0
	for k in profiles:
		total += float(profiles[k].get("weight", 1.0))
	var r: float = rng.randf() * total
	for k2 in profiles:
		r -= float(profiles[k2].get("weight", 1.0))
		if r <= 0.0:
			return String(k2)
	return String(profiles.keys()[0])


static func profile(growth_id: String) -> Dictionary:
	return (data().get("growth_profiles", {}) as Dictionary).get(growth_id, {"growth_mult": 1.0, "peak_shift": 0.0, "decline_shift": 0.0})


## What a scout writes down for a prospect whose true letter is `true_letter`: usually the same, sometimes a letter or
## two off (a bust or a steal), by the letter's scouting noise.
static func scouted_letter(true_letter: String, rng: RandomNumberGenerator) -> String:
	var i: int = index_of(true_letter)
	if i < 0:
		return true_letter
	var noise: float = float(_entry(true_letter).get("scouting_noise", 1.0))
	var j: int = clampi(i + roundi(rng.randfn(0.0, noise)), 0, letters().size() - 1)
	return String(letters()[j])
