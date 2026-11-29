extends SceneTree
## 32-team league: structure and schedule.  godot --headless --path . --script res://tools/league32_check.gd
func _initialize() -> void:
	var lg: League = League.load_preset("full")
	print("validate: ", lg.validate())
	for sd in [1, 2, 3, 4, 5, 6]:
		var sch: LeagueSchedule = LeagueSchedule.generate(lg, sd)
		var probs: Array = sch.validate(lg)
		print("seed %d: weeks %d games %d problems %d %s streak cost %d" % [sd, sch.week_count(), sch.total_games(), probs.size(), str(probs.slice(0, 3)), sch._streak_cost()])
	quit(0)
