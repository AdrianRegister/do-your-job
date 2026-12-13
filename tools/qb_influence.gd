extends SceneTree
## How much does the quarterback matter? Part A: one 32-team regular season; prints one CSV row per team (its QB, the supporting cast's
## ratings, and the offence's results). Part B: the same team (default HOU) plays many games with its quarterback's four stats set to
## each level in turn, against the same opponents, so the only difference is the quarterback.
## PRESET=full godot --headless --path . --script res://tools/qb_influence.gd -- <part A|B> [team] [games per level]

var book: Dictionary = {}
var rosters: Dictionary = {}
var league: League
var pb: Playbook


func _ovr(slot: String, r: TeamRoster) -> float:
	var rec: PlayerRecord = book[r.depth[slot]]
	return DepthRules.natural_overall(rec)


func _avg(slots: Array, r: TeamRoster) -> float:
	var t: float = 0.0
	for s in slots:
		t += _ovr(String(s), r)
	return t / float(slots.size())


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var part: String = args[0] if args.size() > 0 else "A"
	league = League.load_preset(DataLoader.preset_env())
	pb = Playbook.from_file()
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	if part == "A":
		_part_a()
	else:
		_part_b(args[1] if args.size() > 1 else "HOU", int(args[2]) if args.size() > 2 else 100, args[3] if args.size() > 3 else "55,70,80,90,99")
	quit()


func _part_a() -> void:
	var sched: LeagueSchedule = LeagueSchedule.generate(league, 7)
	var tot: Dictionary = {}
	for tid in league.team_ids():
		tot[tid] = {"g": 0, "pts": 0, "att": 0, "cmp": 0, "yds": 0, "sk": 0, "int": 0, "w": 0}
	for w in sched.weeks:
		for g in w["games"]:
			var res: Dictionary = GameRunner.play(book, rosters[g["home"]], rosters[g["away"]], pb, int(w["week"]) * 977 + String(g["home"]).hash() % 9973 + 1, false, 810, false, false)
			for side in [["home", "home_score", "away_score"], ["away", "away_score", "home_score"]]:
				var tid: String = String(res[side[0]])
				var ts: Dictionary = res["team_stats"][tid]
				var t: Dictionary = tot[tid]
				t["g"] += 1
				t["pts"] += int(res[side[1]])
				t["att"] += int(ts["pass_att"])
				t["cmp"] += int(ts["pass_comp"])
				t["yds"] += int(ts["pass_yds"])
				t["sk"] += int(ts["sacks_taken"])
				t["int"] += int(ts["ints"])
				t["w"] += 1 if int(res[side[1]]) > int(res[side[2]]) else 0
	print("CSV team,qb,qb_ovr,acc,proc,mob,pow,ol,rec,rb,def_run,def_pass_rush,def_cov,g,pts,att,cmp,yds,sacks,ints,wins")
	for tid in league.team_ids():
		var r: TeamRoster = rosters[tid]
		var q: PlayerRecord = book[r.depth["QB"]]
		var t: Dictionary = tot[tid]
		print("CSV %s,%s,%.1f,%d,%d,%d,%d,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%d,%d,%d,%d,%d,%d,%d,%d" % [tid, q.name, DepthRules.natural_overall(q), q.stats["accuracy"], q.stats["processing"], q.stats["mobility"], q.stats["power"],
				_avg(["LT", "LG", "C", "RG", "RT"], r), _avg(["WR1", "WR2", "WR3", "TE"], r), _ovr("RB", r),
				_avg(["DT_L", "DT_R"], r), _avg(["DE_L", "DE_R", "LB_L", "LB_M", "LB_R"], r), _avg(["CB_L", "CB_R", "S_F", "S_S"], r),
				t["g"], t["pts"], t["att"], t["cmp"], t["yds"], t["sk"], t["int"], t["w"]])


func _part_b(team: String, games: int, levels: String) -> void:
	var r: TeamRoster = rosters[team]
	var q: PlayerRecord = book[r.depth["QB"]]
	var orig: Dictionary = q.stats.duplicate()
	var opps: Array = []
	for t in league.team_ids():
		if t != team:
			opps.append(t)
	print("PART B team %s, original QB %s %s" % [team, q.name, str(orig)])
	for lvl_s in levels.split(","):
		var lvl: int = int(lvl_s)
		for k in ["accuracy", "power", "processing", "mobility"]:
			q.stats[k] = float(lvl)
		var s: Dictionary = {"g": 0, "pts": 0, "opp": 0, "att": 0, "cmp": 0, "yds": 0, "sk": 0, "int": 0, "w": 0}
		for i in games:
			var opp: String = String(opps[i % opps.size()])
			var res: Dictionary = GameRunner.play(book, r, rosters[opp], pb, 5000 + i * 13, false, 810, false, false) if i % 2 == 0 else GameRunner.play(book, rosters[opp], r, pb, 5000 + i * 13, false, 810, false, false)
			var mine_home: bool = i % 2 == 0
			var ts: Dictionary = res["team_stats"][team]
			s["g"] += 1
			s["pts"] += int(res["home_score"] if mine_home else res["away_score"])
			s["opp"] += int(res["away_score"] if mine_home else res["home_score"])
			s["w"] += 1 if (int(res["home_score"]) > int(res["away_score"])) == mine_home and int(res["home_score"]) != int(res["away_score"]) else 0
			s["att"] += int(ts["pass_att"])
			s["cmp"] += int(ts["pass_comp"])
			s["yds"] += int(ts["pass_yds"])
			s["sk"] += int(ts["sacks_taken"])
			s["int"] += int(ts["ints"])
		print("B level %d: pts %.1f opp %.1f win%% %.0f  comp%% %.1f  ypa %.2f  int%% %.2f  sack%% %.1f  att/g %.1f" % [lvl, float(s["pts"]) / games, float(s["opp"]) / games, 100.0 * float(s["w"]) / games,
				100.0 * float(s["cmp"]) / maxf(float(s["att"]), 1.0), float(s["yds"]) / maxf(float(s["att"]), 1.0), 100.0 * float(s["int"]) / maxf(float(s["att"]), 1.0),
				100.0 * float(s["sk"]) / maxf(float(s["att"] + s["sk"]), 1.0), float(s["att"]) / games])
	q.stats = orig
