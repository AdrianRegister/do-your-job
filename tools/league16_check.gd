extends SceneTree
## 16-team league: structure, schedule, a full season and playoffs.  godot --headless --path . --script res://tools/league16_check.gd -- [seed]
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seed: int = int(a[0]) if a.size() > 0 else 5
	var lg: League = League.load_preset("league16")
	print("validate: ", lg.validate())
	for sd in 5:
		var sch: LeagueSchedule = LeagueSchedule.generate(lg, sd + 1)
		print("seed %d: weeks %d games %d problems %s streak cost %d" % [sd + 1, sch.week_count(), sch.total_games(), str(sch.validate(lg)), sch._streak_cost()])
	var t0: int = Time.get_ticks_msec()
	var st: CareerState = CareerState.new_career("league16", seed)
	print("created, teams ", st.league.team_count())
	quit(0)
