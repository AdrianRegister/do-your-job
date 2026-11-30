class_name Stadiums
extends RefCounted
## Where a game is played and what it does to the kicking game (data/stadiums.json): wind (each game draws its own), cold (a cold ball
## does not travel) and altitude (Denver: the ball flies farther). Domes and the Super Bowl's neutral site have none of it.

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = DataLoader.load_json("res://data/stadiums.json")
	return _cfg


## The home stadium's profile, or {} when the team has none (a quick game, a neutral site).
static func profile(team_id: String) -> Dictionary:
	return ((cfg().get("teams", {}) as Dictionary).get(team_id, {}) as Dictionary).duplicate()


## What the stadium does to the kicking game: {dshift (yards on a field goal; negative = easier), gshift (punt), fshift (kickoff),
## wind (mph, the typical speed), name, text (a line for the kicker's card)}. Empty for no stadium.
static func effects(p: Dictionary, snow: bool = false) -> Dictionary:
	if p.is_empty():
		return {}
	var e: Dictionary = cfg().get("effects", {})
	var dome: bool = bool(p.get("dome", false))
	var cold: float = 0.0 if dome else clampf(float(p.get("cold", 0.0)) + (float(e.get("snow_cold", 0.6)) if snow else 0.0), 0.0, 1.3)
	var alt: float = 0.0 if dome else float(p.get("altitude", 0.0))
	var wind: float = 0.0 if dome else float(p.get("wind", 0.0)) * (float(e.get("snow_wind", 0.8)) if snow else 1.0)
	var bits: Array = []
	if dome:
		bits.append("indoors: no wind")
	else:
		if wind >= 10.0:
			bits.append("a windy day")
		if cold >= 0.5:
			bits.append("cold%s" % (" and snowing" if snow else ""))
		if alt >= 0.5:
			bits.append("the thin air of Denver: the ball carries")
	return {"dshift": alt * float(e.get("fg_per_altitude", 0.0)) + cold * float(e.get("fg_per_cold", 0.0)),
			"gshift": alt * float(e.get("punt_per_altitude", 0.0)) + cold * float(e.get("punt_per_cold", 0.0)),
			"fshift": alt * float(e.get("kickoff_per_altitude", 0.0)) + cold * float(e.get("kickoff_per_cold", 0.0)),
			"wind": wind, "dome": dome, "name": String(p.get("name", "")), "text": "%s%s" % [String(p.get("name", "")), (": " + ", ".join(bits)) if not bits.is_empty() else ""]}
