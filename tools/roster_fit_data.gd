extends SceneTree
## Plays many rounds (one game for every team per round) and writes each team's results and roster ratings to a JSON file, for fitting
## data/roster_model.json. PRESET=full godot --headless --path . --script res://tools/roster_fit_data.gd -- OUT.json [rounds]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_path: String = args[0]
	var rounds: int = int(args[1]) if args.size() > 1 else 100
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
	var per: int = ids.size() / 2
	var acc: Dictionary = {}
	for tid2 in ids:
		acc[tid2] = {"n": 0.0, "epa": 0.0, "dn": 0.0, "depa": 0.0, "sp": 0.0, "e": 0.0, "dsp": 0.0, "de": 0.0, "pts": 0.0, "pa": 0.0, "games": 0.0}
	for rn in rounds:
		var order: Array = ids.duplicate()
		var rng := RandomNumberGenerator.new()
		rng.seed = 900 + rn
		for i in range(order.size() - 1, 0, -1):
			var j: int = rng.randi() % (i + 1)
			var tmp: Variant = order[i]
			order[i] = order[j]
			order[j] = tmp
		var jobs: Array = []
		for k in per:
			jobs.append({"book": book, "home": rosters[order[2 * k]], "away": rosters[order[2 * k + 1]], "pb": pb, "seed": 64000 + rn * 100 + k})
		for res in GameRunner.play_many(jobs, 4):
			for tid3 in res["team_stats"]:
				var opp: String = String(res["away"]) if tid3 == res["home"] else String(res["home"])
				var ts: Dictionary = res["team_stats"][tid3]
				var os_: Dictionary = res["team_stats"][opp]
				var a: Dictionary = acc[tid3]
				a["n"] += float(ts["n_pass"]) + float(ts["n_rush"])
				a["epa"] += float(ts["epa_pass"]) + float(ts["epa_rush"])
				a["dn"] += float(os_["n_pass"]) + float(os_["n_rush"])
				a["depa"] += float(os_["epa_pass"]) + float(os_["epa_rush"])
				a["sp"] += float(ts["sp_pass"]) + float(ts["sp_rush"])
				a["e"] += float(ts["e_pass"]) + float(ts["e_rush"])
				a["dsp"] += float(os_["sp_pass"]) + float(os_["sp_rush"])
				a["de"] += float(os_["e_pass"]) + float(os_["e_rush"])
				a["pts"] += float(res["home_score"] if tid3 == res["home"] else res["away_score"])
				a["pa"] += float(res["away_score"] if tid3 == res["home"] else res["home_score"])
				a["games"] += 1.0
	var rows: Array = []
	for tid4 in ids:
		var t: Team = (rosters[tid4] as TeamRoster).build_engine_team(book)
		var rt: Dictionary = t.ratings()
		var a2: Dictionary = acc[tid4]
		rows.append({"team": tid4, "off_pass": rt["off_pass"], "off_run": rt["off_run"], "def_pass": rt["def_pass"], "def_run": rt["def_run"], "oc": rt["oc"], "dc": rt["dc"],
				"off_epa": a2["epa"] / a2["n"], "def_epa": a2["depa"] / a2["dn"], "off_dvoa": 100.0 * (a2["sp"] - a2["e"]) / a2["e"], "def_dvoa": 100.0 * (a2["dsp"] - a2["de"]) / a2["de"],
				"ppg": a2["pts"] / a2["games"], "papg": a2["pa"] / a2["games"]})
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(rows))
	f.close()
	print("wrote %d teams, %d games each" % [rows.size(), rounds])
	quit()
