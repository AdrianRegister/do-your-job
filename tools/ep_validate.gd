extends SceneTree
## Sanity checks for EPA: league averages, correlation with points, spread between teams. PRESET=full godot --headless --path . --script res://tools/ep_validate.gd -- [games]
func _initialize() -> void:
	var games: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 320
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
	var all_res: Array = []
	# a week at a time (a team plays once per batch of games)
	var per: int = ids.size() / 2
	var g: int = 0
	var round_no: int = 0
	while g < games:
		var order: Array = ids.duplicate()
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + round_no
		for i in range(order.size() - 1, 0, -1):
			var j: int = rng.randi() % (i + 1)
			var tmp: Variant = order[i]
			order[i] = order[j]
			order[j] = tmp
		var jobs: Array = []
		for k in per:
			jobs.append({"book": book, "home": rosters[order[2 * k]], "away": rosters[order[2 * k + 1]], "pb": pb, "seed": 31000 + round_no * 100 + k})
		all_res.append_array(GameRunner.play_many(jobs, 4))
		g += per
		round_no += 1
	var n_p: float = 0.0
	var e_p: float = 0.0
	var n_r: float = 0.0
	var e_r: float = 0.0
	var e_pen: float = 0.0
	var n_st: float = 0.0
	var s_p: float = 0.0
	var s_r: float = 0.0
	var e_st: float = 0.0
	var xs: Array = []
	var ys: Array = []
	var team: Dictionary = {}
	for res in all_res:
		for tid in res["team_stats"]:
			var ts: Dictionary = res["team_stats"][tid]
			n_p += ts["n_pass"]
			e_p += ts["epa_pass"]
			n_r += ts["n_rush"]
			e_r += ts["epa_rush"]
			e_pen += ts["epa_pen"]
			n_st += ts["n_st"]
			s_p += ts["succ_pass"]
			s_r += ts["succ_rush"]
			e_st += ts["epa_st"]
			var pts: float = float(res["home_score"] if tid == res["home"] else res["away_score"])
			xs.append(float(ts["epa_pass"]) + float(ts["epa_rush"]))
			ys.append(pts)
			var t: Dictionary = team.get(tid, {"n": 0.0, "e": 0.0, "pts": 0.0, "g": 0.0, "ne": 0.0, "ee": 0.0})
			t["n"] += ts["n_pass"] + ts["n_rush"]
			t["e"] += float(ts["epa_pass"]) + float(ts["epa_rush"])
			t["pts"] += pts
			t["g"] += 1.0
			team[tid] = t
	print("games %d" % all_res.size())
	print("EPA per play: pass %+.3f (%d)  rush %+.3f (%d)  all %+.3f   penalties per game per team %+.2f" % [e_p / n_p, n_p, e_r / n_r, n_r, (e_p + e_r) / (n_p + n_r), e_pen / float(xs.size())])
	print("success rate (EPA > 0): pass %.3f, rush %.3f; pass share %.3f" % [s_p / n_p, s_r / n_r, n_p / (n_p + n_r)])
	print("punts and field goals: %d plays, %+.3f per play; ALL plays together (pass, rush, kicks, penalties): %+.4f per play" % [n_st, e_st / n_st, (e_p + e_r + e_st + e_pen) / (n_p + n_r + n_st)])
	print("correlation of a team-game's EPA total with its points: %.3f" % _corr(xs, ys))
	var per_team: Array = []
	for tid in team:
		var t2: Dictionary = team[tid]
		per_team.append({"id": tid, "epa": t2["e"] / t2["n"], "ppg": t2["pts"] / t2["g"]})
	per_team.sort_custom(func(a, b): return a["epa"] > b["epa"])
	var ex: Array = []
	var ey: Array = []
	for t3 in per_team:
		ex.append(t3["epa"])
		ey.append(t3["ppg"])
	print("team EPA/play vs points per game across teams: correlation %.3f; best %s %+.3f, worst %s %+.3f" % [_corr(ex, ey), per_team[0]["id"], per_team[0]["epa"], per_team[-1]["id"], per_team[-1]["epa"]])
	quit()


func _corr(a: Array, b: Array) -> float:
	var n: float = float(a.size())
	var ma: float = 0.0
	var mb: float = 0.0
	for i in a.size():
		ma += float(a[i])
		mb += float(b[i])
	ma /= n
	mb /= n
	var c: float = 0.0
	var va: float = 0.0
	var vb: float = 0.0
	for i in a.size():
		c += (float(a[i]) - ma) * (float(b[i]) - mb)
		va += pow(float(a[i]) - ma, 2.0)
		vb += pow(float(b[i]) - mb, 2.0)
	return c / sqrt(va * vb)
