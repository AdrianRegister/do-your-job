extends SceneTree
## Plays a fixed set of AI games and prints a hash of everything they return (scores, team stats, every player's ledger line and rating),
## to prove an optimisation changes nothing. PRESET=full godot --headless --path . --script res://tools/week_hash.gd -- [games] [parallel 0|1]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 8
	var league: League = League.load_preset(DataLoader.preset_env())
	var pb: Playbook = Playbook.from_file()
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	var ids: Array = league.team_ids()
	var t0: int = Time.get_ticks_msec()
	var results: Array = []
	var parallel: bool = args.size() > 1 and int(args[1]) == 1
	if parallel:
		var jobs: Array = []
		for i in games:
			jobs.append({"book": book, "home": rosters[ids[(2 * i) % ids.size()]], "away": rosters[ids[(2 * i + 1) % ids.size()]], "pb": pb, "seed": 4242 + i * 17})
		results = GameRunner.play_many(jobs, 4)
	else:
		for i in games:
			results.append(GameRunner.play(book, rosters[ids[(2 * i) % ids.size()]], rosters[ids[(2 * i + 1) % ids.size()]], pb, 4242 + i * 17, false))
	var ms: int = Time.get_ticks_msec() - t0
	var h: int = 0
	for res in results:
		for tid in res["team_stats"]:      # (the EPA counters are new output, not part of what a game decides)
			for k in ["n_pass", "epa_pass", "succ_pass", "n_rush", "epa_rush", "succ_rush", "n_st", "epa_st", "epa_pen", "sp_pass", "e_pass", "sp_rush", "e_rush"]:
				(res["team_stats"][tid] as Dictionary).erase(k)
		h = hash([h, JSON.stringify(res, "", true)])
		print("%s %d - %s %d (plays %d)" % [res["home"], res["home_score"], res["away"], res["away_score"], res["plays"]])
	print("HASH %d  (%d games, %d ms)" % [h, games, ms])
	quit()
