extends SceneTree
## Sanity checks for the DVOA-style rating. PRESET=full godot --headless --path . --script res://tools/dvoa_validate.gd -- [rounds]
## A round is one game for every team. Checks: the league average is about 0, it tracks EPA and points, and (split-half) the opponent-adjusted
## ratings of the odd rounds predict the even rounds at least as well as the raw ones.
func _initialize() -> void:
	var rounds: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 40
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
	var rows_all: Array = []
	var rows_odd: Array = []
	var rows_even: Array = []
	var ppg: Dictionary = {}
	var epa: Dictionary = {}
	var plays: Dictionary = {}
	for rn in rounds:
		var order: Array = ids.duplicate()
		var rng := RandomNumberGenerator.new()
		rng.seed = 700 + rn
		for i in range(order.size() - 1, 0, -1):
			var j: int = rng.randi() % (i + 1)
			var tmp: Variant = order[i]
			order[i] = order[j]
			order[j] = tmp
		var jobs: Array = []
		for k in per:
			jobs.append({"book": book, "home": rosters[order[2 * k]], "away": rosters[order[2 * k + 1]], "pb": pb, "seed": 52000 + rn * 100 + k})
		for res in GameRunner.play_many(jobs, 4):
			for tid2 in res["team_stats"]:
				var ts: Dictionary = res["team_stats"][tid2]
				var opp: String = String(res["away"]) if tid2 == res["home"] else String(res["home"])
				var row: Dictionary = {"team": tid2, "opp": opp}
				for k2 in ["sp_pass", "e_pass", "sp_rush", "e_rush"]:
					row[k2] = ts[k2]
				rows_all.append(row)
				(rows_odd if rn % 2 == 1 else rows_even).append(row)
				ppg[tid2] = float(ppg.get(tid2, 0.0)) + float(res["home_score"] if tid2 == res["home"] else res["away_score"])
				epa[tid2] = float(epa.get(tid2, 0.0)) + float(ts["epa_pass"]) + float(ts["epa_rush"])
				plays[tid2] = float(plays.get(tid2, 0.0)) + float(ts["n_pass"]) + float(ts["n_rush"])
	var t_all: Dictionary = DvoaModel.table(rows_all)
	var raw: Array = []
	var adj: Array = []
	var dv_tot: Array = []
	var epa_pp: Array = []
	var pts: Array = []
	var s_off: float = 0.0
	for tid3 in t_all:
		var d: Dictionary = t_all[tid3]
		raw.append(d["off_raw"])
		adj.append(d["off"])
		dv_tot.append(d["total"])
		epa_pp.append(float(epa[tid3]) / float(plays[tid3]))
		pts.append(float(ppg[tid3]) / float(rounds))
		s_off += float(d["off_raw"])
	print("%d rounds (%d games per team). mean raw offense DVOA %+.2f%%" % [rounds, rounds, s_off / t_all.size()])
	var mn: float = 1e9
	var mx: float = -1e9
	for v in dv_tot:
		mn = minf(mn, v)
		mx = maxf(mx, v)
	print("team DVOA (offense minus defense) ranges from %+.1f%% to %+.1f%%" % [mn, mx])
	print("correlation: offense DVOA vs offense EPA/play %.3f; offense DVOA vs points per game %.3f" % [_corr(adj, epa_pp), _corr(adj, pts)])
	var t_odd: Dictionary = DvoaModel.table(rows_odd)
	var t_even: Dictionary = DvoaModel.table(rows_even)
	var ro: Array = []
	var re: Array = []
	var ao: Array = []
	var ae: Array = []
	var to: Array = []
	var te: Array = []
	for tid4 in t_all:
		ro.append(t_odd[tid4]["off_raw"])
		re.append(t_even[tid4]["off_raw"])
		ao.append(t_odd[tid4]["off"])
		ae.append(t_even[tid4]["off"])
		to.append(t_odd[tid4]["total"])
		te.append(t_even[tid4]["total"])
	print("split-half (odd rounds vs even rounds) correlation of offense: raw %.3f, adjusted %.3f; of team total (off - def) %.3f" % [_corr(ro, re), _corr(ao, ae), _corr(to, te)])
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
