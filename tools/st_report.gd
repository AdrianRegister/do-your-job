extends SceneTree
## Plays whole seasons of the 32-team league (offseasons, draft and free agency between them) and reports on every special teams player:
## kickers, punters, returners, long snappers and the coverage units, with each team's special teams coordinator.
##   PRESET=full godot --headless --path . --script res://tools/st_report.gd -- <seasons> <seed>
## The ledger keeps counters only for the kickers, punters and returners (the AI's gunners and coverage players have no individual stats),
## so the long snappers and the units are judged by what happens on their snaps and by the team's results.

const KEYS: Array = ["games", "fga", "fgm", "fga_50", "fgm_50", "fga_60", "fgm_60", "fg_blocked", "xpa", "xpm", "ko", "ko_tb", "ko_yds", "ko_start", "onside", "onside_won",
		"fakes", "fakes_good", "punts", "punt_yds", "punt_net", "punt_in20", "punt_tb", "punt_blocked", "punt_rough", "kr", "kr_yds", "kr_td", "pr", "pr_yds", "pr_td", "pr_fc", "fumbles"]

var agg: Dictionary = {}          # player id -> {name, pos, seasons, teams, ages, ovr_first, ovr_last, counters...}
var team_rows: Array = []         # one per team per season
var starters_returning: int = 0
var returner_slots: int = 0


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 3
	var seed: int = int(a[1]) if a.size() > 1 else 5
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "B", "name": "Report Tester", "number": 50, "height_in": 74, "weight_lb": 240}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	var champs: Array = []
	for yr in seasons:
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
		CareerSeason.preseason_step(st)
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st)
		var po: Dictionary = CareerPlayoffs.auto(st)
		champs.append(String(po["champion"]))
		_harvest(st, int(st.season["year"]))
		CareerSeasonEnd.run(st)
		st.advance()
		var off: Dictionary = CareerOffseason.run(st, true)
		if bool(off["retired"]):
			break
		st.advance()
		st.advance()
		st.advance()
		print("season %d done (champion %s)" % [int(st.season["year"]) - 1, champs[champs.size() - 1]])
	_report(st, seasons, champs)
	quit(0)


func _harvest(st: CareerState, year: int) -> void:
	var by_team: Dictionary = {}
	for uid in st.ledger:
		var rec: PlayerRecord = st.players.get(uid)
		if rec == null:
			continue
		var line: Dictionary = st.ledger[uid]
		var has_st: bool = false
		for k in ["fga", "xpa", "ko", "punts", "kr", "pr", "pr_fc"]:
			if float(line.get(k, 0.0)) > 0.0:
				has_st = true
		if not has_st:
			continue
		var e: Dictionary = agg.get(uid, {"name": rec.name, "pos": DepthRules.detail_of(rec), "seasons": 0, "teams": [], "ages": [], "ovr": []})
		e["seasons"] = int(e["seasons"]) + 1
		var tid: String = String(line.get("team", rec.team_id)) if typeof(line.get("team", "")) == TYPE_STRING else rec.team_id
		if not (e["teams"] as Array).has(tid):
			(e["teams"] as Array).append(tid)
		(e["ages"] as Array).append(rec.age)
		(e["ovr"] as Array).append(roundi(CareerProgression.overall(rec)))
		e["pos"] = DepthRules.detail_of(rec)
		for k2 in KEYS:
			e[k2] = float(e.get(k2, 0.0)) + float(line.get(k2, 0.0))
		agg[uid] = e
		var tt: Dictionary = by_team.get(tid, {})
		for k3 in KEYS:
			tt[k3] = float(tt.get(k3, 0.0)) + float(line.get(k3, 0.0))
		by_team[tid] = tt
	for tid2 in st.rosters:
		var r: TeamRoster = st.rosters[tid2]
		var co: Dictionary = r.coordinators.get("st", {})
		var row: Dictionary = by_team.get(tid2, {})
		row["team"] = tid2
		row["year"] = year
		row["coord"] = String(co.get("name", "?"))
		row["coord_rating"] = (float(co.get("play_calling", 70)) + float(co.get("adaptability", 70))) / 2.0
		row["depth"] = r.st_depth_edge(st.players)
		for job in ["KR", "PR"]:
			returner_slots += 1
			if r.specials.has(job) and r.is_starter(st.players[String(r.specials[job])]):
				starters_returning += 1
		for job2 in ["K", "P", "LS"]:
			if r.specials.has(job2):
				var sr: PlayerRecord = st.players[String(r.specials[job2])]
				row[job2 + "_name"] = sr.name
				row[job2 + "_ovr"] = roundi(CareerProgression.overall(sr))
				row[job2 + "_age"] = sr.age
		team_rows.append(row)


func _pct(a: float, b: float) -> String:
	return "-" if b <= 0.0 else "%.1f%%" % (100.0 * a / b)


func _avg(a: float, b: float, d: int = 1) -> String:
	return "-" if b <= 0.0 else ("%." + str(d) + "f") % (a / b)


func _corr(xs: Array, ys: Array) -> float:
	var n: int = xs.size()
	if n < 3:
		return 0.0
	var mx: float = 0.0
	var my: float = 0.0
	for i in n:
		mx += float(xs[i])
		my += float(ys[i])
	mx /= float(n)
	my /= float(n)
	var sxy: float = 0.0
	var sxx: float = 0.0
	var syy: float = 0.0
	for j in n:
		sxy += (float(xs[j]) - mx) * (float(ys[j]) - my)
		sxx += pow(float(xs[j]) - mx, 2.0)
		syy += pow(float(ys[j]) - my, 2.0)
	return 0.0 if sxx <= 0.0 or syy <= 0.0 else sxy / sqrt(sxx * syy)


func _report(st: CareerState, seasons: int, champs: Array) -> void:
	print("\n================ SPECIAL TEAMS REPORT: %d seasons, champions %s ================" % [seasons, str(champs)])
	var ks: Array = []
	var ps: Array = []
	var rs: Array = []
	for uid in agg:
		var e: Dictionary = agg[uid]
		e["id"] = uid
		if float(e.get("fga", 0.0)) + float(e.get("xpa", 0.0)) + float(e.get("ko", 0.0)) > 0.0 and String(e["pos"]) == "K":
			ks.append(e)
		if float(e.get("punts", 0.0)) > 0.0 and String(e["pos"]) == "P":
			ps.append(e)
		if float(e.get("kr", 0.0)) + float(e.get("pr", 0.0)) + float(e.get("pr_fc", 0.0)) >= 5.0 and not ["K", "P"].has(String(e["pos"])):
			rs.append(e)
	# ---- kickers
	var t: Dictionary = {}
	for e in ks:
		for k in KEYS:
			t[k] = float(t.get(k, 0.0)) + float(e.get(k, 0.0))
	print("\n--- KICKERS (%d men kicked) ---" % ks.size())
	print("League: FG %d/%d (%s), 50+ %d/%d (%s), 60+ %d/%d, blocked %d, XP %d/%d (%s), kickoffs %d (touchbacks %s, average start the %s), onside %d (%d recovered), fakes %d (%d worked)" % [
			int(t["fgm"]), int(t["fga"]), _pct(t["fgm"], t["fga"]), int(t["fgm_50"]), int(t["fga_50"]), _pct(t["fgm_50"], t["fga_50"]), int(t.get("fgm_60", 0.0)), int(t.get("fga_60", 0.0)),
			int(t["fg_blocked"]), int(t["xpm"]), int(t["xpa"]), _pct(t["xpm"], t["xpa"]), int(t["ko"]), _pct(t["ko_tb"], t["ko"]), _avg(t["ko_start"], t["ko"] - t["onside"]),
			int(t["onside"]), int(t["onside_won"]), int(t["fakes"]), int(t["fakes_good"])])
	ks.sort_custom(func(a, b): return float(a["fga"]) > float(b["fga"]))
	print("%-20s %-4s %-4s %s %s | %-9s %-11s %-9s %-9s %-9s %-5s %-9s %-8s" % ["name", "team", "ovr", "age ", "yrs", "FG", "FG%", "50+", "60+", "XP", "blk", "KO (TB%)", "start"])
	for e in ks:
		if float(e["fga"]) < 20.0:
			continue
		print("%-20s %-4s %-4d %-4d %-3d | %-9s %-11s %-9s %-9s %-9s %-5d %-9s %-8s" % [String(e["name"]), String((e["teams"] as Array)[(e["teams"] as Array).size() - 1]), int((e["ovr"] as Array)[(e["ovr"] as Array).size() - 1]),
				int((e["ages"] as Array)[(e["ages"] as Array).size() - 1]), int(e["seasons"]), "%d/%d" % [int(e["fgm"]), int(e["fga"])], _pct(e["fgm"], e["fga"]),
				"%d/%d" % [int(e["fgm_50"]), int(e["fga_50"])], "%d/%d" % [int(e.get("fgm_60", 0.0)), int(e.get("fga_60", 0.0))], "%d/%d" % [int(e["xpm"]), int(e["xpa"])], int(e["fg_blocked"]),
				"%d (%s)" % [int(e["ko"]), "%.0f" % (100.0 * float(e["ko_tb"]) / maxf(float(e["ko"]), 1.0))], _avg(e["ko_start"], e["ko"] - e["onside"])])
	# ---- punters
	var tp: Dictionary = {}
	for e in ps:
		for k in KEYS:
			tp[k] = float(tp.get(k, 0.0)) + float(e.get(k, 0.0))
	var live: float = tp["punts"] - tp["punt_blocked"]
	print("\n--- PUNTERS (%d men punted) ---" % ps.size())
	print("League: %d punts, gross %s, net %s, inside the 20 %s, touchbacks %s, blocked %d, roughing flags %d" % [int(tp["punts"]), _avg(tp["punt_yds"], live), _avg(tp["punt_net"], live), _pct(tp["punt_in20"], live), _pct(tp["punt_tb"], live), int(tp["punt_blocked"]), int(tp["punt_rough"])])
	ps.sort_custom(func(a, b): return float(a["punt_net"]) / maxf(float(a["punts"]) - float(a["punt_blocked"]), 1.0) > float(b["punt_net"]) / maxf(float(b["punts"]) - float(b["punt_blocked"]), 1.0))
	print("%-20s %-4s %-4s %s %s | %-6s %-6s %-6s %-8s %-6s %-4s" % ["name", "team", "ovr", "age ", "yrs", "punts", "gross", "net", "in20", "TB", "blk"])
	for e in ps:
		if float(e["punts"]) < 30.0:
			continue
		var lv: float = float(e["punts"]) - float(e["punt_blocked"])
		print("%-20s %-4s %-4d %-4d %-3d | %-6d %-6s %-6s %-8s %-6d %-4d" % [String(e["name"]), String((e["teams"] as Array)[(e["teams"] as Array).size() - 1]), int((e["ovr"] as Array)[(e["ovr"] as Array).size() - 1]),
				int((e["ages"] as Array)[(e["ages"] as Array).size() - 1]), int(e["seasons"]), int(e["punts"]), _avg(e["punt_yds"], lv), _avg(e["punt_net"], lv), _pct(e["punt_in20"], lv), int(e["punt_tb"]), int(e["punt_blocked"])])
	# ---- returners
	var tr: Dictionary = {}
	for e in rs:
		for k in KEYS:
			tr[k] = float(tr.get(k, 0.0)) + float(e.get(k, 0.0))
	print("\n--- RETURNERS (%d men returned at least 5) ---" % rs.size())
	print("League: kickoff returns %d for %s a return (%d touchdowns); punt returns %d for %s (%d touchdowns), fair catches %d, fumbles and muffs lost %d" % [int(tr["kr"]), _avg(tr["kr_yds"], tr["kr"]), int(tr["kr_td"]), int(tr["pr"]), _avg(tr["pr_yds"], tr["pr"]), int(tr["pr_td"]), int(tr["pr_fc"]), int(tr["fumbles"])])
	print("Returners who are one of the team's 22 starters at season end: %d of %d return jobs" % [starters_returning, returner_slots])
	rs.sort_custom(func(a, b): return float(a["kr"]) + float(a["pr"]) > float(b["kr"]) + float(b["pr"]))
	print("%-20s %-4s %-4s %-4s %s | %-5s %-7s %-5s %-4s | %-5s %-7s %-5s %-4s %-4s | %-4s" % ["name", "pos", "team", "ovr", "yrs", "KR", "avg", "long?", "TD", "PR", "avg", "FC", "TD", "", "FUM"])
	var shown: int = 0
	for e in rs:
		if shown >= 25:
			break
		shown += 1
		print("%-20s %-4s %-4s %-4d %-3d | %-5d %-7s %-5s %-4d | %-5d %-7s %-5d %-4d %-4s | %-4d" % [String(e["name"]), String(e["pos"]), String((e["teams"] as Array)[(e["teams"] as Array).size() - 1]), int((e["ovr"] as Array)[(e["ovr"] as Array).size() - 1]),
				int(e["seasons"]), int(e["kr"]), _avg(e["kr_yds"], e["kr"]), "", int(e["kr_td"]), int(e["pr"]), _avg(e["pr_yds"], e["pr"]), int(e["pr_fc"]), int(e["pr_td"]), "", int(e["fumbles"])])
	# ---- long snappers and the units, from the team rows
	print("\n--- LONG SNAPPERS (no counting stats; judged by blocks on his team's kicks) ---")
	var ls_rows: Dictionary = {}
	for row in team_rows:
		var nm: String = String(row.get("LS_name", "?"))
		var e2: Dictionary = ls_rows.get(nm, {"team": row["team"], "seasons": 0, "ovr": 0, "age": 0, "att": 0.0, "blk": 0.0, "punts": 0.0, "pblk": 0.0})
		e2["seasons"] = int(e2["seasons"]) + 1
		e2["ovr"] = int(row.get("LS_ovr", 0))
		e2["age"] = int(row.get("LS_age", 0))
		e2["att"] = float(e2["att"]) + float(row.get("fga", 0.0)) + float(row.get("xpa", 0.0))
		e2["blk"] = float(e2["blk"]) + float(row.get("fg_blocked", 0.0))
		e2["punts"] = float(e2["punts"]) + float(row.get("punts", 0.0))
		e2["pblk"] = float(e2["pblk"]) + float(row.get("punt_blocked", 0.0))
		e2["team"] = row["team"]
		ls_rows[nm] = e2
	var ls_list: Array = ls_rows.keys()
	ls_list.sort_custom(func(a, b): return int(ls_rows[a]["ovr"]) > int(ls_rows[b]["ovr"]))
	var lsb: float = 0.0
	var lsatt: float = 0.0
	var lspb: float = 0.0
	var lsp: float = 0.0
	for nm2 in ls_list:
		var q: Dictionary = ls_rows[nm2]
		lsb += float(q["blk"])
		lsatt += float(q["att"])
		lspb += float(q["pblk"])
		lsp += float(q["punts"])
	print("%d snappers in %d team-seasons; field goals blocked %d of %d kicks (%s), punts blocked %d of %d (%s)" % [ls_list.size(), team_rows.size(), int(lsb), int(lsatt), _pct(lsb, lsatt), int(lspb), int(lsp), _pct(lspb, lsp)])
	print("Best five by overall: %s" % ", ".join(ls_list.slice(0, 5).map(func(n): return "%s (%s, ovr %d)" % [n, ls_rows[n]["team"], int(ls_rows[n]["ovr"])])))
	print("Worst five by overall: %s" % ", ".join(ls_list.slice(maxi(0, ls_list.size() - 5)).map(func(n): return "%s (%s, ovr %d)" % [n, ls_rows[n]["team"], int(ls_rows[n]["ovr"])])))
	# ---- the units and the coordinators
	print("\n--- THE UNITS: each special teams coordinator against his unit's results (all %d team-seasons) ---" % team_rows.size())
	var cx: Array = []
	var m_net: Array = []
	var m_fg: Array = []
	var m_kr: Array = []
	var m_pr: Array = []
	var m_tb: Array = []
	var m_blk: Array = []
	for row in team_rows:
		if float(row.get("punts", 0.0)) < 20.0:
			continue
		cx.append(float(row["coord_rating"]) + 25.0 * float(row["depth"]) * 0.35)
		m_net.append(float(row["punt_net"]) / maxf(float(row["punts"]) - float(row["punt_blocked"]), 1.0))
		m_fg.append(float(row["fgm"]) / maxf(float(row["fga"]), 1.0))
		m_kr.append(float(row["kr_yds"]) / maxf(float(row["kr"]), 1.0))
		m_pr.append(float(row["pr_yds"]) / maxf(float(row["pr"]), 1.0))
		m_tb.append(float(row["ko_tb"]) / maxf(float(row["ko"]), 1.0))
		m_blk.append(float(row["punt_blocked"]) + float(row["fg_blocked"]))
	print("Correlation of the unit's quality (coordinator plus depth) with: punt net %.2f, field goal %% %.2f, kickoff return avg %.2f, punt return avg %.2f, kickoff touchbacks %.2f, blocked kicks %.2f" % [
			_corr(cx, m_net), _corr(cx, m_fg), _corr(cx, m_kr), _corr(cx, m_pr), _corr(cx, m_tb), _corr(cx, m_blk)])
	var coords: Dictionary = {}
	for row in team_rows:
		var cn: String = String(row["coord"])
		var c: Dictionary = coords.get(cn, {"team": row["team"], "rating": row["coord_rating"], "seasons": 0, "depth": 0.0, "net": 0.0, "punts": 0.0, "fgm": 0.0, "fga": 0.0, "blk": 0.0, "krn": 0.0, "kry": 0.0, "prn": 0.0, "pry": 0.0, "prtd": 0.0, "krtd": 0.0, "fum": 0.0, "fakes": 0.0})
		c["seasons"] = int(c["seasons"]) + 1
		c["depth"] = float(c["depth"]) + float(row["depth"])
		c["net"] = float(c["net"]) + float(row.get("punt_net", 0.0))
		c["punts"] = float(c["punts"]) + float(row.get("punts", 0.0)) - float(row.get("punt_blocked", 0.0))
		c["fgm"] = float(c["fgm"]) + float(row.get("fgm", 0.0))
		c["fga"] = float(c["fga"]) + float(row.get("fga", 0.0))
		c["blk"] = float(c["blk"]) + float(row.get("fg_blocked", 0.0)) + float(row.get("punt_blocked", 0.0))
		c["krn"] = float(c["krn"]) + float(row.get("kr", 0.0))
		c["kry"] = float(c["kry"]) + float(row.get("kr_yds", 0.0))
		c["prn"] = float(c["prn"]) + float(row.get("pr", 0.0))
		c["pry"] = float(c["pry"]) + float(row.get("pr_yds", 0.0))
		c["prtd"] = float(c["prtd"]) + float(row.get("pr_td", 0.0))
		c["krtd"] = float(c["krtd"]) + float(row.get("kr_td", 0.0))
		c["fum"] = float(c["fum"]) + float(row.get("fumbles", 0.0))
		c["fakes"] = float(c["fakes"]) + float(row.get("fakes", 0.0))
		coords[cn] = c
	var cl: Array = coords.keys()
	cl.sort_custom(func(a, b): return float(coords[a]["rating"]) > float(coords[b]["rating"]))
	print("%-18s %-4s %-6s %-6s | %-6s %-6s %-7s %-7s %-7s %-4s %-5s %-4s" % ["coordinator", "team", "rating", "depth", "net", "FG%", "KR avg", "PR avg", "TDs k/p", "blk", "fum", "fake"])
	for cn2 in cl:
		var c2: Dictionary = coords[cn2]
		print("%-18s %-4s %-6.0f %-+6.2f | %-6s %-6s %-7s %-7s %-7s %-4d %-5d %-4d" % [cn2, String(c2["team"]), float(c2["rating"]), float(c2["depth"]) / float(c2["seasons"]), _avg(c2["net"], c2["punts"]), _pct(c2["fgm"], c2["fga"]),
				_avg(c2["kry"], c2["krn"]), _avg(c2["pry"], c2["prn"]), "%d/%d" % [int(c2["krtd"]), int(c2["prtd"])], int(c2["blk"]), int(c2["fum"]), int(c2["fakes"])])
	# ---- specialist turnover
	print("\n--- TURNOVER ---")
	var by_job: Dictionary = {"K": {}, "P": {}, "LS": {}}
	for row in team_rows:
		for job in ["K", "P", "LS"]:
			var key: String = "%s|%s" % [row["team"], row.get(job + "_name", "?")]
			by_job[job][key] = true
	var team_count: int = st.rosters.size()
	for job in ["K", "P", "LS"]:
		print("%s: %d different men held the %d jobs over %d seasons" % [job, (by_job[job] as Dictionary).size(), team_count, seasons])
	var oldest: Array = []
	for row in team_rows:
		oldest.append([int(row.get("K_age", 0)), "K " + String(row.get("K_name", "")) + " " + String(row["team"])])
		oldest.append([int(row.get("P_age", 0)), "P " + String(row.get("P_name", "")) + " " + String(row["team"])])
	oldest.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
	print("Oldest specialists on the job: %s" % ", ".join(oldest.slice(0, 6).map(func(o): return "%s (%d)" % [o[1], o[0]])))
