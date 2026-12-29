class_name PerformanceReview
extends RefCounted
## The owners' and head coaches' end-of-season reviews (data/career/reviews.json). Everyone is judged on results OVER WHAT HIS ROSTER WAS
## EXPECTED TO DO (RosterExpect): EPA per play, DVOA and wins over the roster-expected (a win model fitted on the season: win pct from
## DVOA). Each measure is a z-score against the league that season, so a score of 0 is an average job, +1 a clearly good one.
##   head coach: the team score (wins, DVOA and EPA over expected)
##   OC / DC: his unit's EPA and DVOA over expected (a head coach who calls a side is judged on it too)
##   ST coordinator: the kicking game's EPA per game against the league
##   GM: by the window he declared: a win-now GM is judged on results and the playoffs, and harder; a rebuild on building (the young
##       core, his drafts becoming starters, cap room), with patience; balanced in between. He built the roster, so his results count
##       absolutely as well as over expected.
## The season's rows are kept in st.reviews[season] (team id -> row), each GM's in gm.reviews and each coach's in coach.reviews.

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = DataLoader.load_json("res://data/career/reviews.json")
	return _cfg


static func _z(values: Dictionary) -> Dictionary:
	var n: float = float(maxi(values.size(), 1))
	var m: float = 0.0
	for k in values:
		m += float(values[k])
	m /= n
	var v: float = 0.0
	for k2 in values:
		v += pow(float(values[k2]) - m, 2.0)
	var sd: float = sqrt(v / n)
	var out: Dictionary = {}
	for k3 in values:
		out[k3] = (float(values[k3]) - m) / sd if sd > 1e-9 else 0.0
	return out


## How far a team went in this season's playoffs: {made, wins, champion}.
static func _playoff_runs(st: CareerState) -> Dictionary:
	var out: Dictionary = {}
	var po: Dictionary = st.season.get("playoffs", {})
	for conf in po.get("seeds", {}):
		for t in po["seeds"][conf]:
			out[String(t)] = {"made": true, "wins": 0, "champion": false}
	for rd in po.get("rounds", []):
		for g in (rd as Dictionary).get("games", []):
			var w: String = String(g.get("winner", ""))
			if out.has(w):
				out[w]["wins"] = int(out[w]["wins"]) + 1
	var ch: String = String(po.get("champion", ""))
	if out.has(ch):
		out[ch]["champion"] = true
	return out


## The roster-building measures: young core (the talent of the players 25 and under: overall points above 62), draft hits (players the team
## drafted in its last four drafts who start for it now) and cap room (share of the cap free). Raw values, team id -> {young, hits, cap}.
static func _building(st: CareerState, year: int) -> Dictionary:
	var out: Dictionary = {}
	var cap: float = float(Contracts.cap_k(year))
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		var young: float = 0.0
		for id in r.active_ids + r.practice_ids + r.ir_ids:
			var p: PlayerRecord = st.players[id]
			if p.age <= 25:
				young += maxf(0.0, CareerProgression.overall(p) - 62.0)
		var hits: int = 0
		for slot in DepthRules.BASE_SLOTS:
			if not r.depth.has(slot) or not st.players.has(r.depth[slot]):
				continue
			var q: PlayerRecord = st.players[r.depth[slot]]
			if String(q.draft.get("team", "")) == String(tid) and not bool(q.draft.get("undrafted", true)) and int(q.draft.get("season", 0)) >= year - 3:
				hits += 1
		out[String(tid)] = {"young": young, "hits": float(hits), "cap": float(Contracts.cap_space_k(st, String(tid))) / maxf(cap, 1.0)}
	return out


## The season's review of every team (call at the end of the season, before the season data is cleared): team id -> row with the raw
## measures, their z-scores and the scores {team, off, def, st, gm}. Kept in st.reviews[year], and given to each GM and coach.
static func run_season(st: CareerState) -> Dictionary:
	var rows: Dictionary = compute(st)
	if rows.is_empty():
		return rows
	var year: int = int(st.season.get("year", st.calendar.year()))
	st.reviews[str(year)] = rows
	var keep: int = int(cfg()["keep_seasons"])
	for ys in st.reviews.keys():
		if int(ys) <= year - keep:
			st.reviews.erase(ys)
	_attach(st, year, rows)
	return rows


## The review rows of the season so far (nothing is stored: the mid-season owners' look uses it too).
static func compute(st: CareerState) -> Dictionary:
	var c: Dictionary = cfg()
	var year: int = int(st.season.get("year", st.calendar.year()))
	var tab: Dictionary = RosterExpect.season_table(st)
	if tab.is_empty():
		return {}
	var epa: Dictionary = CareerSeason.epa_table(st)
	var s: Standings = CareerSeason.standings(st)
	# the win model of the season: win pct = 0.5 + b x DVOA (least squares through the league's mean)
	var cov: float = 0.0
	var var_d: float = 0.0
	for tid in tab:
		var games: float = maxf(float(tab[tid]["games"]), 1.0)
		var wp: float = float(tab[tid]["wins"]) / games
		cov += (wp - 0.5) * float(tab[tid]["act_dvoa"])
		var_d += pow(float(tab[tid]["act_dvoa"]), 2.0)
	var b: float = cov / maxf(var_d, 1e-6)
	var runs: Dictionary = _playoff_runs(st)
	var build: Dictionary = _building(st, year)
	var prev: Dictionary = st.reviews.get(str(year - 1), {})
	var raw: Dictionary = {}
	for k in ["wins_over", "over_dvoa", "over_epa", "off_epa", "off_dvoa", "def_epa", "def_dvoa", "st", "abs_win", "abs_dvoa", "playoffs", "young", "young_growth", "hits", "cap"]:
		raw[k] = {}
	var st_mean: float = 0.0
	for tid1 in tab:
		st_mean += float(epa.get(tid1, {}).get("st_epa_game", 0.0))
	st_mean /= float(maxi(tab.size(), 1))
	var rows: Dictionary = {}
	for tid2 in tab:
		var t: Dictionary = tab[tid2]
		var games2: float = maxf(float(t["games"]), 1.0)
		var exp_w: float = games2 * clampf(0.5 + b * float(t["exp_dvoa"]), 0.05, 0.95)
		var run: Dictionary = runs.get(tid2, {"made": false, "wins": 0, "champion": false})
		var bd: Dictionary = build.get(tid2, {"young": 0.0, "hits": 0.0, "cap": 0.0})
		var row: Dictionary = {"games": int(t["games"]), "wins": float(t["wins"]), "exp_wins": CareerJson.q(exp_w, 1), "wins_over": CareerJson.q(float(t["wins"]) - exp_w, 1),
				"over_epa": CareerJson.q(float(t["over"]), 3), "over_dvoa": CareerJson.q(float(t["over_dvoa"]), 1),
				"over_off_epa": CareerJson.q(float(t["over_off_epa"]), 3), "over_def_epa": CareerJson.q(float(t["over_def_epa"]), 3),
				"over_off_dvoa": CareerJson.q(float(t["over_off_dvoa"]), 1), "over_def_dvoa": CareerJson.q(float(t["over_def_dvoa"]), 1),
				"st_epa": CareerJson.q(float(epa.get(tid2, {}).get("st_epa_game", 0.0)) - st_mean, 2), "win_pct": CareerJson.q(s.win_pct(String(tid2)), 3), "act_dvoa": CareerJson.q(float(t["act_dvoa"]), 1),
				"playoffs": run, "young": CareerJson.q(float(bd["young"]), 1), "hits": int(bd["hits"]), "cap": CareerJson.q(float(bd["cap"]), 3),
				"mode": GeneralManager.mode_of(st, String(tid2))}
		rows[tid2] = row
		raw["wins_over"][tid2] = float(row["wins_over"])
		raw["over_dvoa"][tid2] = float(row["over_dvoa"])
		raw["over_epa"][tid2] = float(row["over_epa"])
		raw["off_epa"][tid2] = float(row["over_off_epa"])
		raw["off_dvoa"][tid2] = float(row["over_off_dvoa"])
		raw["def_epa"][tid2] = float(row["over_def_epa"])
		raw["def_dvoa"][tid2] = float(row["over_def_dvoa"])
		raw["st"][tid2] = float(row["st_epa"])
		raw["abs_win"][tid2] = float(row["win_pct"])
		raw["abs_dvoa"][tid2] = float(row["act_dvoa"])
		raw["playoffs"][tid2] = (1.0 if bool(run["made"]) else 0.0) + 0.5 * float(run["wins"]) + (1.0 if bool(run["champion"]) else 0.0)
		raw["young"][tid2] = float(row["young"])
		raw["young_growth"][tid2] = float(row["young"]) - float((prev.get(tid2, {}) as Dictionary).get("young", row["young"]))
		raw["hits"][tid2] = float(row["hits"])
		raw["cap"][tid2] = float(row["cap"])
	var z: Dictionary = {}
	for k2 in raw:
		z[k2] = _z(raw[k2])
	var w: Dictionary = c["weights"]
	for tid3 in rows:
		var row2: Dictionary = rows[tid3]
		var team: float = _mix(z, w["team"], tid3)
		var off: float = _mix(z, w["offense"], tid3)
		var de: float = _mix(z, w["defense"], tid3)
		var stc: float = float(z["st"][tid3])
		var absr: float = _mix(z, w["absolute"], tid3)
		var bld: float = _mix(z, w["building"] if not prev.is_empty() else w["building_first"], tid3)
		var gm_w: Dictionary = (c["gm"] as Dictionary).get(String(row2["mode"]), c["gm"]["balanced"])
		var gm: float = float(gm_w["absolute"]) * absr + float(gm_w["playoffs"]) * float(z["playoffs"][tid3]) + float(gm_w["team"]) * team + float(gm_w["building"]) * bld
		if gm < 0.0:
			gm *= float(gm_w["negative_mult"])      # a win-now GM is judged harder on a bad year, a rebuilding one with patience
		row2["scores"] = {"team": CareerJson.q(team, 2), "off": CareerJson.q(off, 2), "def": CareerJson.q(de, 2), "st": CareerJson.q(stc, 2),
				"absolute": CareerJson.q(absr, 2), "building": CareerJson.q(bld, 2), "gm": CareerJson.q(gm, 2)}
	return rows


static func _mix(z: Dictionary, weights: Dictionary, tid: String) -> float:
	var v: float = 0.0
	for k in weights:
		v += float(weights[k]) * float(z[k][tid])
	return v


## Each GM and coach gets his line of the season: {season, team, role, score, games, mode (GM)}. A head coach who calls a side also gets
## that unit's score ("calls": {side: score}).
static func _attach(st: CareerState, year: int, rows: Dictionary) -> void:
	var games_list: Array = CareerSeason.standings(st).games
	for tid in rows:
		var row: Dictionary = rows[tid]
		var sc: Dictionary = row["scores"]
		if st.gms.has(tid):
			var g: Dictionary = st.gms[tid]
			var gr: Array = g.get("reviews", [])
			gr.append({"season": year, "score": float(sc["gm"]), "mode": String(row["mode"]), "games": int(row["games"])})
			g["reviews"] = gr
		if not st.rosters.has(tid):
			continue
		var r: TeamRoster = st.rosters[tid]
		var done: Dictionary = {}
		for slot in ["hc", "oc", "dc", "st"]:
			var cid: String = String(r.staff.get(slot, ""))
			if cid == "" or not st.coaches.has(cid):
				continue
			var key: String = {"hc": "team", "oc": "off", "dc": "def", "st": "st"}[slot]
			var c: Dictionary = st.coaches[cid]
			var cr: Array = c.get("reviews", [])
			if done.has(cid):
				continue
			done[cid] = true
			var games: int = int(row["games"])
			var mh: Dictionary = c.get("mid_hire", {})
			if int(mh.get("season", 0)) == year and String(mh.get("team", "")) == String(tid):
				games = 0      # (hired during the season: only the games since count toward his time in the job)
				for g in games_list:
					if int(g["week"]) >= int(mh.get("week", 0)) and (String(g["home"]) == String(tid) or String(g["away"]) == String(tid)):
						games += 1
			var line: Dictionary = {"season": year, "team": String(tid), "role": slot, "score": float(sc[key]), "games": games}
			if slot == "hc":
				var calls: Dictionary = {}
				for side in ["offense", "defense"]:
					var pcl: Dictionary = CoachingStaff.play_caller(st, String(tid), side)
					if String(pcl["title"]) == "HC":
						calls[side] = float(sc["off" if side == "offense" else "def"])
				if not calls.is_empty():
					line["calls"] = calls
			cr.append(line)
			c["reviews"] = cr


## A blended score over the last seasons in the CURRENT job (the reviews since `since` at `team`, newest weighted most: reviews.json
## blend). Returns {score, seasons, games}; seasons 0 = no review yet.
static func blended(reviews: Array, team: String = "", since: int = 0, role: String = "", max_n: int = 0) -> Dictionary:
	var wts: Array = cfg()["blend"]
	if max_n > 0:
		wts = wts.slice(0, max_n)
	var picked: Array = []
	for i in range(reviews.size() - 1, -1, -1):
		var rv: Dictionary = reviews[i]
		if int(rv.get("season", 0)) < since:
			break
		if team != "" and String(rv.get("team", team)) != team:
			break
		if role != "" and String(rv.get("role", role)) != role:
			break
		picked.append(rv)
		if picked.size() >= wts.size():
			break
	if picked.is_empty():
		return {"score": 0.0, "seasons": 0, "games": 0}
	var s: float = 0.0
	var wsum: float = 0.0
	var games: int = 0
	for j in picked.size():
		s += float(wts[j]) * float(picked[j]["score"])
		wsum += float(wts[j])
		games += int(picked[j].get("games", 0))
	return {"score": s / wsum, "seasons": picked.size(), "games": games}


## A GM's standing with the owner: blended over his reviews in this job.
static func gm_standing(gm: Dictionary) -> Dictionary:
	return blended(gm.get("reviews", []), "", int(gm.get("since", 0)))


## A coach's standing in his current job (with his current team, in his current role).
static func coach_standing(c: Dictionary) -> Dictionary:
	return blended(c.get("reviews", []), String(c.get("team", "")), int(c.get("since", 0)), String(c.get("role", "")))


## How safe the job is, as the news would put it: "secure", "stable", "warm seat", "hot seat" (or "new" without a review).
static func security(standing: Dictionary) -> String:
	if int(standing.get("seasons", 0)) == 0:
		return "new"
	var t: Dictionary = cfg()["security"]
	var s: float = float(standing["score"])
	if s >= float(t["secure"]):
		return "secure"
	if s >= float(t["stable"]):
		return "stable"
	if s >= float(t["warm"]):
		return "warm seat"
	return "hot seat"
