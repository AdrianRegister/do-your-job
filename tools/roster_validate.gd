extends SceneTree
## Checks the roster-expected model on fresh 17-game seasons: does the expected net EPA track the actual, and is over / under mostly luck?
## PRESET=full godot --headless --path . --script res://tools/roster_validate.gd -- [seasons]
func _initialize() -> void:
	var seasons: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 6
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
	var ratings: Dictionary = {}
	for tid2 in ids:
		ratings[tid2] = (rosters[tid2] as TeamRoster).build_engine_team(book).ratings()
	var prev_over: Dictionary = {}
	var corr_exp: Array = []
	var corr_persist: Array = []
	var corr_luck: Array = []
	var sd_over: Array = []
	var mean_over: Array = []
	var win_corr: Array = []
	for sn in seasons:
		var rows: Array = []
		var rec: Dictionary = {}
		for tid3 in ids:
			rec[tid3] = {"w": 0, "l": 0, "t": 0, "pf": 0, "pa": 0}
		for rn in 17:
			var order: Array = ids.duplicate()
			var rng := RandomNumberGenerator.new()
			rng.seed = 3000 + sn * 100 + rn
			for i in range(order.size() - 1, 0, -1):
				var j: int = rng.randi() % (i + 1)
				var tmp: Variant = order[i]
				order[i] = order[j]
				order[j] = tmp
			var jobs: Array = []
			for k in ids.size() / 2:
				jobs.append({"book": book, "home": rosters[order[2 * k]], "away": rosters[order[2 * k + 1]], "pb": pb, "seed": 81000 + sn * 10000 + rn * 100 + k})
			for res in GameRunner.play_many(jobs, 4):
				var h: String = String(res["home"])
				var a: String = String(res["away"])
				rec[h]["pf"] += int(res["home_score"])
				rec[h]["pa"] += int(res["away_score"])
				rec[a]["pf"] += int(res["away_score"])
				rec[a]["pa"] += int(res["home_score"])
				var hw: String = "w" if res["home_score"] > res["away_score"] else ("l" if res["home_score"] < res["away_score"] else "t")
				var aw: String = "l" if hw == "w" else ("w" if hw == "l" else "t")
				rec[h][hw] += 1
				rec[a][aw] += 1
				for tid4 in res["team_stats"]:
					var opp: String = a if tid4 == h else h
					var ts: Dictionary = res["team_stats"][tid4]
					var row: Dictionary = {"week": rn + 1, "team": tid4, "opp": opp}
					for key in CareerSeason.EPA_KEYS:
						row[key] = ts[key]
					rows.append(row)
		var epa: Dictionary = _epa_table(rows)
		var dv: Dictionary = DvoaModel.table(rows)
		var tab: Dictionary = RosterExpect.table(ratings, epa, dv, rec)
		var ex: Array = []
		var ac: Array = []
		var ov: Array = []
		var lk: Array = []
		var po: Array = []
		var wn: Array = []
		var ids2: Array = tab.keys()
		for tid5 in ids2:
			ex.append(tab[tid5]["exp_net"])
			ac.append(tab[tid5]["act_net"])
			ov.append(tab[tid5]["over"])
			lk.append(tab[tid5]["luck"])
			wn.append(tab[tid5]["wins"])
			if prev_over.has(tid5):
				po.append(prev_over[tid5])
		corr_exp.append(_corr(ex, ac))
		win_corr.append(_corr(ex, wn))
		var m: float = 0.0
		for v in ov:
			m += v
		m /= ov.size()
		var s2: float = 0.0
		for v2 in ov:
			s2 += (v2 - m) * (v2 - m)
		sd_over.append(sqrt(s2 / ov.size()))
		mean_over.append(m)
		if not po.is_empty():
			corr_persist.append(_corr(ov, po))
		corr_luck.append(_corr(ov, lk))
		prev_over.clear()
		for tid6 in ids2:
			prev_over[tid6] = tab[tid6]["over"]
		print("season %d: expected vs actual net EPA r=%.3f, expected net vs wins r=%.3f, over/under sd %.3f (mean %+.4f), over/under vs wins-over-Pythagorean r=%.3f" % [sn + 1, corr_exp[-1], win_corr[-1], sd_over[-1], m, corr_luck[-1]])
	if not corr_persist.is_empty():
		var p: float = 0.0
		for c in corr_persist:
			p += c
		print("over/under persistence season to season (same roster): mean r = %.3f" % (p / corr_persist.size()))
	quit()


func _epa_table(rows: Array) -> Dictionary:
	var by: Dictionary = {}
	for r in rows:
		var t: Dictionary = by.get(String(r["team"]), {"games": 0, "np": 0, "ep": 0.0, "nr": 0, "er": 0.0, "dn": 0, "de": 0.0})
		t["games"] += 1
		t["np"] += int(r["n_pass"])
		t["ep"] += float(r["epa_pass"])
		t["nr"] += int(r["n_rush"])
		t["er"] += float(r["epa_rush"])
		by[String(r["team"])] = t
	for r2 in rows:
		var o: Dictionary = by.get(String(r2["opp"]), {})
		if not o.is_empty():
			o["dn"] += int(r2["n_pass"]) + int(r2["n_rush"])
			o["de"] += float(r2["epa_pass"]) + float(r2["epa_rush"])
	var out: Dictionary = {}
	for tid in by:
		var t2: Dictionary = by[tid]
		out[tid] = {"games": t2["games"], "off_all": (float(t2["ep"]) + float(t2["er"])) / maxf(float(int(t2["np"]) + int(t2["nr"])), 1.0), "def_all": float(t2["de"]) / maxf(float(t2["dn"]), 1.0)}
	return out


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
