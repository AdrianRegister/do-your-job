class_name EpModel
extends RefCounted
## Expected points: what a down, distance and yard line is worth (in points, from the offense's side) before the snap, and the
## expected points added (EPA) by a play = the value of where it left the offense minus the value where it started.
##
## The table (data/ep_model.json) is calibrated on this game's own engine by tools/ep_calibrate.gd: the average next score of the half
## (+7 touchdown, +3 field goal, +2 safety, negative for the opponent's, 0 for none) from every snap, by yard line (piecewise linear
## between nodes) for each down, with a small distance adjustment per down. It does not look at who is playing, so a team's EPA shows how
## far above or below an average team it is. Rerun the calibration after a change to the engine's rules (see data/ep_model.json "version").

const TD_VALUE: float = 7.0         # a touchdown counts the average extra point (as in the usual public models)
const SAFETY_VALUE: float = 2.0

static var _model: Dictionary = {}
static var _lock: Mutex = Mutex.new()


static func model() -> Dictionary:
	if _model.is_empty():
		_lock.lock()
		if _model.is_empty():
			var raw: Dictionary = DataLoader.load_json("res://data/ep_model.json")
			_model = raw if not raw.is_empty() else {"version": 0, "nodes": [1, 99], "down": {}}
		_lock.unlock()
	return _model


static func version() -> int:
	return int(model().get("version", 0))


## Expected points for the team with the ball (down 1-4, yards to go, ball_on = yards from its own goal line, 1-99).
static func ep(down: int, to_go: int, ball_on: int) -> float:
	var m: Dictionary = model()
	var d: Dictionary = (m["down"] as Dictionary).get(str(clampi(down, 1, 4)), {})
	if d.is_empty():
		return 0.0
	var nodes: Array = m["nodes"]
	var vals: Array = d["v"]
	var y: float = clampf(float(ball_on), float(nodes[0]), float(nodes[nodes.size() - 1]))
	var i: int = 0
	while i < nodes.size() - 2 and y > float(nodes[i + 1]):
		i += 1
	var span: float = float(nodes[i + 1]) - float(nodes[i])
	var t: float = (y - float(nodes[i])) / span if span > 0.0 else 0.0
	var base: float = lerpf(float(vals[i]), float(vals[i + 1]), t)
	return base - float(d.get("k", 0.0)) * (float(mini(to_go, 20)) - float(d.get("ref", 10.0)))
