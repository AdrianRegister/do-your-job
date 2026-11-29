extends SceneTree
## Game ratings (GameRating): plays league games with the ledger and reports the mean, spread and range of the game ratings by
## position: an average player should rate about 65 with a spread of about 9, and good games should be clearly higher.
## godot --headless --path . --script res://tools/rating_check.gd -- [games, default 120]
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 120
	var book: Dictionary = {}
	var league: League = League.load_preset(DataLoader.preset_env())
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	var ids: Array = rosters.keys()
	ids.sort()
	var pb: Playbook = Playbook.from_file()
	var vals: Dictionary = {}
	var per_game: Dictionary = {}
	for g in games:
		var h: String = ids[g % ids.size()]
		var aw: String = ids[(g + 1 + (g / ids.size()) % (ids.size() - 1)) % ids.size()]
		if h == aw:
			aw = ids[(g + 2) % ids.size()]
		var res: Dictionary = GameRunner.play(book, rosters[h], rosters[aw], pb, 700 + g, false, 810, true, false)
		for uid in res["lines"]:
			var line: Dictionary = res["lines"][uid]
			if float(line.get("rating_n", 0.0)) <= 0.0:
				continue
			var rec: PlayerRecord = book.get(uid)
			if rec == null:
				continue
			var grp: String = rec.engine_group()
			if not vals.has(grp):
				vals[grp] = []
			(vals[grp] as Array).append(float(line["rating_t"]) / 10.0 / float(line["rating_n"]))
	for grp2 in ["QB", "RB", "WR", "TE", "OL", "DL", "LB", "DB"]:
		var arr: Array = vals.get(grp2, [])
		if arr.is_empty():
			continue
		arr.sort()
		var mean: float = 0.0
		for v in arr:
			mean += float(v)
		mean /= float(arr.size())
		var sd: float = 0.0
		for v2 in arr:
			sd += pow(float(v2) - mean, 2.0)
		sd = sqrt(sd / float(arr.size()))
		print("%-3s n %4d  mean %.1f  sd %.1f  p10 %.0f  p50 %.0f  p90 %.0f  max %.0f" % [grp2, arr.size(), mean, sd, arr[int(arr.size() * 0.1)], arr[int(arr.size() * 0.5)], arr[int(arr.size() * 0.9)], arr[arr.size() - 1]])
	quit(0)
