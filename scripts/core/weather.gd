class_name Weather
extends RefCounted
## Is this game played in snow? (data/weather.json) Pure and deterministic: the same season seed, home team and week always give the
## same answer, so the user's game, a replay and the league sim agree.

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = DataLoader.load_json("res://data/weather.json")
	return _cfg


## `week` is the regular-season week (1-based) or 0 for a playoff game; `round_id` is the playoff round id ("" in the regular season).
static func snow_game(home: String, week: int, weeks_in_season: int, round_id: String, season_seed: int) -> bool:
	var c: Dictionary = cfg()
	var chance: float = float((c.get("snow_chance", {}) as Dictionary).get(home, 0.0))
	if chance <= 0.0:
		return false
	if round_id != "":
		if (c.get("dome_rounds", []) as Array).has(round_id):
			return false
		chance = minf(chance * float(c.get("playoff_multiplier", 1.0)), 0.95)
	else:
		if week < int(ceil(float(c.get("late_season_from", 0.6)) * float(weeks_in_season))):
			return false
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s|%d|%s" % [season_seed, home, week, round_id])      # (a seeded generator mixes the bits well)
	return rng.randf() < chance
