class_name Baselines
extends RefCounted
## Fixed grading baselines (data/baselines.json). Grades compare players with THESE numbers,
## never with their own ratings or averages.

static var _shared: Baselines

var data: Dictionary = {}


static func shared() -> Baselines:
	if _shared == null:
		_shared = Baselines.new()
		_shared.data = DataLoader.load_json("res://data/baselines.json")
	return _shared


## e.g. value("OL", "pass_pressure_rate", "average"); `fallback` if the entry is missing.
func value(position: String, stat: String, field: String, fallback: float = 0.0) -> float:
	return float(data.get(position, {}).get(stat, {}).get(field, fallback))
