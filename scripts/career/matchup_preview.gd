class_name MatchupPreview
extends RefCounted
## The pre-game matchup card: each team's record, rating, star players with their season stats, and the odds (spread, moneyline, win chance,
## total). The odds are a model of the engine itself (data/career/odds.json, fitted with tools/odds_fit.gd): expected margin = margin_per_point x the
## teams' overall-rating difference, a normal spread of margins around it. The engine has no home-field edge, so there is none in the odds.

static var _cfg: Dictionary = {}
static var _cache: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = DataLoader.load_json("res://data/career/odds.json")
	return _cfg


## Every team's engine ratings and rank (1 = best by overall), cached until the league changes.
static func league_ratings(st: CareerState) -> Dictionary:
	var key: String = "%d|%d|%d|%d" % [st.calendar.year(), st.calendar.advances, st.transactions.size(), st.rosters.size()]
	if String(_cache.get("key", "")) == key:
		return _cache["data"]
	var rows: Array = []
	var by: Dictionary = {}
	for tid in st.rosters:
		var r: Dictionary = (st.rosters[tid] as TeamRoster).build_engine_team(st.players).ratings()
		by[tid] = r
		rows.append([float(r["overall"]), String(tid)])
	rows.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else String(a[1]) < String(b[1]))
	for i in rows.size():
		(by[rows[i][1]] as Dictionary)["rank"] = i + 1
	_cache = {"key": key, "data": by}
	return by


static func win_prob(margin: float) -> float:
	var sd: float = float(cfg()["margin_sd"])
	return 0.5 * (1.0 + _erf(margin / (sd * sqrt(2.0))))


static func _erf(x: float) -> float:
	var t: float = 1.0 / (1.0 + 0.3275911 * absf(x))
	var y: float = 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-x * x)
	return y if x >= 0.0 else -y


## American moneyline for a win probability, with the book's margin built in.
static func moneyline(p: float) -> int:
	var v: float = float(cfg()["vig"])
	var q: float = clampf(p + v / 2.0, 0.03, 0.97)
	if q >= 0.5:
		return -int(roundf(100.0 * q / (1.0 - q) / 5.0)) * 5
	return int(roundf(100.0 * (1.0 - q) / q / 5.0)) * 5


static func ml_text(ml: int) -> String:
	return "%+d" % ml


static func _stat_line(rec: PlayerRecord, line: Dictionary) -> String:
	var g: int = int(line.get("games", 0))
	if g == 0:
		return "no games yet"
	var tk: int = int(line.get("solo", 0)) + int(line.get("ast", 0))
	var rt: String = ""
	if float(line.get("rating_n", 0.0)) > 0.0:
		rt = "  (rating %d)" % roundi(float(line.get("rating_t", 0.0)) / 10.0 / float(line["rating_n"]))
	match rec.position:
		"QB":
			return "%d/%d, %d yds, %d TD, %d INT%s" % [int(line.get("pass_cmp", 0)), int(line.get("pass_att", 0)), int(line.get("pass_yds", 0)), int(line.get("pass_td", 0)), int(line.get("ints", 0)), rt]
		"RB", "FB":
			return "%d car, %d yds, %d TD; %d rec, %d yds%s" % [int(line.get("rush_att", 0)), int(line.get("rush_yds", 0)), int(line.get("rush_td", 0)), int(line.get("rec", 0)), int(line.get("rec_yds", 0)), rt]
		"WR", "TE":
			return "%d rec, %d yds, %d TD%s" % [int(line.get("rec", 0)), int(line.get("rec_yds", 0)), int(line.get("rec_td", 0)), rt]
		"DL":
			return "%.1f sacks, %.1f TFL, %d tkl%s" % [float(line.get("sacks", 0.0)), float(line.get("tfl", 0.0)), tk, rt]
		"LB":
			return "%d tkl, %.1f TFL, %.1f sacks%s" % [tk, float(line.get("tfl", 0.0)), float(line.get("sacks", 0.0)), rt]
		"CB", "S":
			return "%d tkl, %d INT, %d PD, %.1f TFL, %.1f sacks, %d press%s" % [tk, int(line.get("def_ints", 0)), int(line.get("pd", 0)), float(line.get("tfl", 0.0)),
					float(line.get("sacks", 0.0)), int(line.get("pressures", 0)), rt]
	return "%d games%s" % [g, rt]


## The team's stars: its quarterback, its two best skill players and its three best defenders (by overall), with this season's stats.
static func stars(st: CareerState, tid: String) -> Array:
	var r: TeamRoster = st.rosters[tid]
	var best: Dictionary = {"qb": null, "skill": [], "def": []}
	var skill: Array = []
	var defs: Array = []
	for id in r.active_ids:
		var p: PlayerRecord = st.players[id]
		var ov: float = CareerProgression.overall(p)
		if p.position == "QB":
			if best["qb"] == null or ov > CareerProgression.overall(best["qb"]):
				best["qb"] = p
		elif ["RB", "WR", "TE"].has(p.position):
			skill.append([ov, p])
		elif ["DL", "LB", "CB", "S"].has(p.position):
			defs.append([ov, p])
	skill.sort_custom(func(a, b): return a[0] > b[0])
	defs.sort_custom(func(a, b): return a[0] > b[0])
	var picks: Array = []
	if best["qb"] != null:
		picks.append(best["qb"])
	for i in mini(2, skill.size()):
		picks.append(skill[i][1])
	for j in mini(3, defs.size()):
		picks.append(defs[j][1])
	var out: Array = []
	for p2 in picks:
		var rec: PlayerRecord = p2
		var out_txt: String = ""
		if not rec.injury.is_empty():
			out_txt = "OUT: %s" % String(rec.injury.get("name", "injured"))
		out.append({"name": rec.name, "pos": DepthRules.detail_of(rec), "ovr": roundi(CareerProgression.overall(rec)), "stats": _stat_line(rec, st.ledger.get(rec.id, {})), "out": out_txt})
	return out


## Everyone on the team who is hurt (active, practice squad or injured reserve), best players first: [{name, pos, ovr, text}].
static func injured(st: CareerState, tid: String) -> Array:
	var r: TeamRoster = st.rosters[tid]
	var rows: Array = []
	for id in r.active_ids + r.practice_ids + r.ir_ids:
		var p: PlayerRecord = st.players[id]
		if p.injury.is_empty():
			continue
		var wl: float = float(p.injury.get("weeks_left", 0.0))
		var wk: String = "%d wk%s" % [ceili(wl), "" if ceili(wl) == 1 else "s"] if wl > 0.0 else "day to day"
		rows.append([CareerProgression.overall(p), {"name": p.name, "pos": DepthRules.detail_of(p), "ovr": roundi(CareerProgression.overall(p)), "text": "%s, %s%s" % [String(p.injury.get("name", "injured")), wk, " (IR)" if r.ir_ids.has(id) else ""]}])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	return rows.map(func(x): return x[1])


static func team_block(st: CareerState, tid: String) -> Dictionary:
	var rt: Dictionary = league_ratings(st)[tid]
	var s: Standings = CareerSeason.standings(st)
	var g: int = maxi(s.games_played(tid), 0)
	var t: Dictionary = s.teams[tid]
	return {"id": tid, "name": (st.rosters[tid] as TeamRoster).display_name(), "record": s.record_text(tid), "games": g,
			"pf": float(t["pf"]) / float(maxi(g, 1)), "pa": float(t["pa"]) / float(maxi(g, 1)),
			"overall": float(rt["overall"]), "rank": int(rt["rank"]), "off": (float(rt["off_run"]) + float(rt["off_pass"])) / 2.0, "def": (float(rt["def_run"]) + float(rt["def_pass"])) / 2.0,
			"stars": stars(st, tid), "injured": injured(st, tid)}


## Everything the card shows. `me` is the user's team, `opp` the opponent, `home` who hosts (shown only; the engine has no home edge).
static func build(st: CareerState, me: String, opp: String, home: String) -> Dictionary:
	var a: Dictionary = team_block(st, me)
	var b: Dictionary = team_block(st, opp)
	var margin: float = float(cfg()["margin_per_point"]) * (float(a["overall"]) - float(b["overall"]))      # + = the user's team is ahead
	var p: float = win_prob(margin)
	var spread: float = roundf(margin * 2.0) / 2.0      # the favourite lays points: "-3.5"
	var tot_base: float = float(cfg()["total_base"])
	var total: float = tot_base
	if int(a["games"]) >= 2 and int(b["games"]) >= 2:
		total = (float(a["pf"]) + float(b["pa"]) + float(b["pf"]) + float(a["pa"])) / 2.0 * 0.7 + tot_base * 0.3
	total = roundf(total * 2.0) / 2.0
	return {"me": a, "opp": b, "home": home, "p_me": p, "margin": margin, "spread": spread, "ml_me": moneyline(p), "ml_opp": moneyline(1.0 - p), "total": total}
