class_name CareerAwards
extends RefCounted
## End-of-season awards, all computed from the season ledger (data/career/awards.json): All-Pro first and second team, Pro Bowl
## (per conference), Offensive and Defensive Player of the Year, Offensive and Defensive Rookie of the Year. Every award lists
## its top candidates with a vote share, so it is visible how close it was. Winners get an accolade on their record.

const NAN_MARK: float = -1.0e18

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader.load_json("res://data/career/awards.json")
	return _data


static func _v(line: Dictionary, k: String) -> float:
	return float(line.get(k, 0.0))


static func _rate(num: float, den: float, min_den: float) -> float:
	return NAN_MARK if den < min_den else num / den


## The metric values of one player for his position group. Undefined metrics (too few attempts) are NAN_MARK.
static func metrics(group: String, line: Dictionary) -> Dictionary:
	var mn: Dictionary = data()["min_attempts"]
	var att: float = _v(line, "pass_att")
	var m: Dictionary = {}
	m["pass_yds"] = _v(line, "pass_yds")
	m["pass_td"] = _v(line, "pass_td")
	m["comp_pct"] = _rate(_v(line, "pass_cmp"), att, float(mn["comp_pct"]))
	m["ypa"] = _rate(_v(line, "pass_yds"), att, float(mn["ypa"]))
	m["int_rate"] = _rate(_v(line, "ints"), att, float(mn["ypa"]))
	m["sack_rate"] = _rate(_v(line, "sacked"), att + _v(line, "sacked"), float(mn["ypa"]))
	m["rush_yds"] = _v(line, "rush_yds")
	m["rush_td"] = _v(line, "rush_td")
	m["ypc"] = _rate(_v(line, "rush_yds"), _v(line, "rush_att"), float(mn["ypc"]))
	m["carry_win"] = _rate(_v(line, "o_carry_w"), _v(line, "o_carry"), 40.0)
	m["rec"] = _v(line, "rec")
	m["rec_yds"] = _v(line, "rec_yds")
	m["rec_td"] = _v(line, "rec_td")
	m["catch_pct"] = _rate(_v(line, "rec"), _v(line, "tgt"), float(mn["catch_pct"]))
	m["drop_rate"] = _rate(_v(line, "drops"), _v(line, "tgt"), float(mn["catch_pct"]))
	m["route_win"] = _rate(_v(line, "o_route_w"), _v(line, "o_route"), 40.0)
	m["yac_win"] = _rate(_v(line, "o_yac_w"), _v(line, "o_yac"), 15.0)
	m["block_win"] = _rate(_v(line, "o_block_w") + _v(line, "o_screen_w"), _v(line, "o_block") + _v(line, "o_screen"), 60.0)
	m["passpro_win"] = _rate(_v(line, "o_rush_w"), _v(line, "o_rush"), 60.0)
	m["pressure_allowed_rate"] = _rate(_v(line, "pressures_allowed"), _v(line, "o_rush"), 60.0)
	m["sacks"] = _v(line, "sacks")
	m["pressures"] = _v(line, "pressures")
	m["tfl"] = _v(line, "tfl")
	m["stuffs"] = _v(line, "stf")
	m["tackles"] = _v(line, "solo") + _v(line, "ast")
	m["pd"] = _v(line, "pd")
	m["def_ints"] = _v(line, "def_ints")
	m["rush_win"] = _rate(_v(line, "d_rush_w"), _v(line, "d_rush"), 60.0)
	m["runstop_win"] = _rate(_v(line, "d_block_w"), _v(line, "d_block"), 60.0)
	m["rating"] = _rate(_v(line, "rating_t") / 10.0, _v(line, "rating_n"), 6.0)      # his average game rating (the grade the user's role gets): it counts for every position
	m["cover_win"] = _rate(_v(line, "d_route_w"), _v(line, "d_route"), 40.0)
	m["help_win"] = _rate(_v(line, "d_help_w"), _v(line, "d_help"), 10.0)
	m["cov_ypt"] = _rate(_v(line, "cov_yds"), _v(line, "cov_tgt"), float(mn["cov_ypt"]))
	m["cov_comp_pct"] = _rate(_v(line, "cov_rec"), _v(line, "cov_tgt"), float(mn["cov_comp_pct"]))
	return m


## How many of his team's snaps on his side of the ball a player took, per team and side: {team: {off, def}}.
static func team_plays(st: CareerState) -> Dictionary:
	var out: Dictionary = {}
	for uid in st.ledger:
		var rec: PlayerRecord = st.players.get(uid)
		if rec == null or rec.team_id == "":
			continue
		var line: Dictionary = st.ledger[uid]
		var t: Dictionary = out.get(rec.team_id, {"off": 0.0, "def": 0.0})
		t["off"] = maxf(float(t["off"]), _v(line, "snaps_off"))
		t["def"] = maxf(float(t["def"]), _v(line, "snaps_def"))
		out[rec.team_id] = t
	return out


static func side_of(group: String) -> String:
	return "defense" if ["DL", "LB", "CB", "NB", "S"].has(group) else "offense"


## His award group: his position, except a corner who played most of his snaps as the nickel or dime corner (CB3 / CB4), who is
## an "NB" (the All-Pro and Pro Bowl nickel spot). A season line from before the counters goes by his depth-chart spot.
static func award_group(rec: PlayerRecord, line: Dictionary) -> String:
	if rec.position != "CB":
		return rec.position
	var nb: float = _v(line, "rsnaps_NB")
	var cb: float = _v(line, "rsnaps_CB")
	if nb + cb > 0.0:
		return "NB" if nb > cb else "CB"
	return "NB" if rec.slot == "CB3" or rec.slot == "CB4" else "CB"


## Every eligible player's score, by position group: {group: [{id, score, team, z{}}]} sorted best first.
## `rookies_only` limits it to rookies (with a lower snap requirement).
static func scores(st: CareerState, year: int, rookies_only: bool = false) -> Dictionary:
	var d: Dictionary = data()
	var plays: Dictionary = team_plays(st)
	var s: Standings = CareerSeason.standings(st)
	var by_group: Dictionary = {}
	for uid in st.ledger:
		var rec: PlayerRecord = st.players.get(uid)
		if rec == null or rec.team_id == "":
			continue
		var group: String = rec.position if ["QB", "RB", "FB", "WR", "TE", "OL", "DL", "LB", "CB", "S"].has(rec.position) else ""
		if group == "CB":
			group = award_group(rec, st.ledger[uid])
		if group == "" or not (d["metrics"] as Dictionary).has(group):
			continue
		var is_rookie: bool = int(rec.draft.get("season", 0)) == year
		if rookies_only and not is_rookie:
			continue
		var line: Dictionary = st.ledger[uid]
		var side: String = side_of(group)
		var tp: float = float((plays.get(rec.team_id, {"off": 1.0, "def": 1.0}) as Dictionary)["off" if side == "offense" else "def"])
		var snaps: float = _v(line, "snaps_off" if side == "offense" else "snaps_def")
		var need: float = float(d["eligibility"][group]) * (float(d["eligibility"]["rookie_factor"]) if rookies_only else 1.0)
		if snaps < need * maxf(tp, 1.0):
			continue
		if not by_group.has(group):
			by_group[group] = []
		by_group[group].append({"id": String(uid), "team": rec.team_id, "m": metrics(group, line)})
	var out: Dictionary = {}
	for group2 in by_group:
		var arr: Array = by_group[group2]
		var weights: Array = (d["metrics"][group2] as Array).duplicate()
		weights.append(["rating", float(d.get("rating_weight", 0.0))])
		# mean and standard deviation of each metric among the eligible players of the group
		var stats: Dictionary = {}
		for w in weights:
			var k: String = String(w[0])
			var n: int = 0
			var sum: float = 0.0
			var sq: float = 0.0
			for e in arr:
				var x: float = float(e["m"][k])
				if x > NAN_MARK:
					n += 1
					sum += x
					sq += x * x
			var mean: float = sum / float(maxi(n, 1))
			stats[k] = {"mean": mean, "sd": sqrt(maxf(sq / float(maxi(n, 1)) - mean * mean, 0.0))}
		for e2 in arr:
			var total: float = 0.0
			var zs: Dictionary = {}
			for w2 in weights:
				var k2: String = String(w2[0])
				var x2: float = float(e2["m"][k2])
				var z: float = 0.0
				if x2 > NAN_MARK and float(stats[k2]["sd"]) > 1e-9:
					z = (x2 - float(stats[k2]["mean"])) / float(stats[k2]["sd"])
				z = clampf(z, -float(d["z_cap"]), float(d["z_cap"]))
				zs[k2] = z
				total += float(w2[1]) * z
			total += float(d["success_weight"]) * (s.win_pct(String(e2["team"])) - 0.5) * 2.0
			e2["score"] = total
			e2["z"] = zs
			e2.erase("m")
		arr.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
		out[group2] = arr
	return out


## The top `n` of a list with their vote shares (softmax of the scores).
static func top_with_shares(cands: Array, n: int = 5) -> Array:
	var top: Array = cands.slice(0, n)
	var sum: float = 0.0
	for c in top:
		sum += exp(1.6 * float(c["score"]))
	var out: Array = []
	for c2 in top:
		out.append({"id": c2["id"], "score": CareerJson.q(float(c2["score"]), 2), "share": CareerJson.q(exp(1.6 * float(c2["score"])) / maxf(sum, 1e-9), 3), "group": c2.get("group", "")})
	return out


static func _best_across(sc: Dictionary, weights: Dictionary, n: int = 5) -> Array:
	var all: Array = []
	for g in weights:
		var arr: Array = sc.get(g, [])
		if arr.is_empty():
			continue
		# standardize the group's composite (mean 0, sd 1), then divide by the size of the best-of-n the group is (so a bigger
		# position does not win just because its best player is the best of more), then apply the position weight
		var mean: float = 0.0
		for e0 in arr:
			mean += float(e0["score"])
		mean /= float(arr.size())
		var sq: float = 0.0
		for e1 in arr:
			sq += (float(e1["score"]) - mean) * (float(e1["score"]) - mean)
		var sd: float = maxf(sqrt(sq / float(arr.size())), 1e-6)
		var emax: float = sqrt(2.0 * log(float(maxi(arr.size(), 3))))
		for e in arr:
			var c: Dictionary = (e as Dictionary).duplicate()
			c["group"] = g
			c["score"] = (float(e["score"]) - mean) / sd / emax * float(weights[g]) * 2.0
			all.append(c)
	all.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]))
	return top_with_shares(all, n)


## A deterministic vote swing for one player in one season (a triangle distribution, +-`width`).
static func _vote_swing(st: CareerState, year: int, id: String, width: float) -> float:
	var h: int = hash("%s|%d|%s" % [str(st.seed_value), year, id])
	var u1: float = float(absi(h) % 10007) / 10007.0
	var u2: float = float((absi(h) / 10007) % 10007) / 10007.0
	return (u1 + u2 - 1.0) * width


## The scores of every group without one player (the MVP does not compete for the other awards).
static func _without(sc: Dictionary, id: String) -> Dictionary:
	var out: Dictionary = {}
	for g in sc:
		var arr: Array = []
		for e in sc[g]:
			if String(e["id"]) != id:
				arr.append(e)
		out[g] = arr
	return out


## Computes every award of the season and gives the accolades. Returns the awards record (also stored in st.season["awards"]).
## "FS" (free safety) or "SS" (strong safety): the slot he plays (S_F is the free safety).
static func safety_kind(st: CareerState, id: String) -> String:
	var rec: PlayerRecord = st.players.get(id)
	if rec == null:
		return "SS"
	var slot: String = rec.slot if ["S_F", "S_S"].has(rec.slot) else rec.home_slot
	return "FS" if slot == "S_F" else "SS"


## The kind of player inside a position group: T / G / C, DE / DT, OLB / MLB, FS / SS (other groups: the position).
static func kind_of(st: CareerState, group: String, id: String) -> String:
	if group == "S":
		return safety_kind(st, id)
	var rec: PlayerRecord = st.players.get(id)
	return DepthRules.detail_of(rec) if rec != null else group


static func _of_kind(st: CareerState, group: String, ranked: Array, kind: String) -> Array:
	return ranked.filter(func(e): return kind_of(st, group, String(e["id"])) == kind)


## `picked` topped up to `n` from the group's ranking (when a kind has too few players), never repeating a man (or one in `avoid`).
static func _fill(ranked: Array, picked: Array, n: int, avoid: Array = []) -> Array:
	var out: Array = picked.duplicate()
	var used: Dictionary = {}
	for e in out + avoid:
		used[String(e["id"])] = true
	for e2 in ranked:
		if out.size() >= n:
			break
		if not used.has(String(e2["id"])):
			out.append(e2)
			used[String(e2["id"])] = true
	return out.slice(0, n)


## Splits `n` places among kinds in proportion to their weights (largest remainder; the heavier kind gets the odd one).
static func _split_count(n: int, kinds: Dictionary) -> Dictionary:
	var total: float = 0.0
	for k in kinds:
		total += float(kinds[k])
	var out: Dictionary = {}
	var left: int = n
	var rema: Array = []
	for k2 in kinds:
		var exact: float = float(n) * float(kinds[k2]) / total
		out[k2] = int(floor(exact))
		left -= int(out[k2])
		rema.append([exact - floor(exact), float(kinds[k2]), k2])
	rema.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] > b[1])
	var i: int = 0
	while left > 0 and not rema.is_empty():
		out[rema[i % rema.size()][2]] = int(out[rema[i % rema.size()][2]]) + 1
		left -= 1
		i += 1
	return out


static func run(st: CareerState) -> Dictionary:
	var d: Dictionary = data()
	var year: int = int(st.season["year"])
	var sc: Dictionary = scores(st, year, false)
	var out: Dictionary = {"year": year, "all_pro_1": {}, "all_pro_2": {}, "pro_bowl": {}, "winners": {}, "candidates": {}}
	var slots: Dictionary = d["all_pro_slots"]
	for g in slots:
		var arr: Array = sc.get(g, [])
		var n: int = int(slots[g])
		var kinds: Dictionary = (d.get("kinds", {}) as Dictionary).get(g, {})
		if not kinds.is_empty():
			# each position is picked by KIND (two tackles, two guards, a center; two ends and two tackles; ...): the best of each, then the next best of each
			var first: Array = []
			var second: Array = []
			for kd in kinds:
				var ranked: Array = _of_kind(st, g, arr, String(kd))
				var w: int = int(kinds[kd])
				first.append_array(ranked.slice(0, w))
				second.append_array(ranked.slice(w, 2 * w))
			out["all_pro_1"][g] = _fill(arr, first, n).map(func(e): return e["id"])
			out["all_pro_2"][g] = _fill(arr, second, n, first).map(func(e): return e["id"])
			continue
		out["all_pro_1"][g] = arr.slice(0, n).map(func(e): return e["id"])
		out["all_pro_2"][g] = arr.slice(n, 2 * n).map(func(e): return e["id"])
	for conf in st.league.conference_ids():
		var scale: float = float(st.league.teams_in_conference(String(conf)).size()) / 4.0
		var pb: Dictionary = {}
		for g2 in d["pro_bowl_per_conference"]:
			var cnt: int = maxi(1, roundi(float(d["pro_bowl_per_conference"][g2]) * scale))
			var in_conf: Array = []
			for e2 in sc.get(g2, []):
				if st.league.conference_of(String(e2["team"])) == conf:
					in_conf.append(e2)
			# the Pro Bowl is voted separately from the All-Pro team (fans, players and coaches, not the AP panel): the same
			# performance ranking with a vote swing, so an All-Pro is very likely but not certain to be a Pro Bowler
			var ballot: Array = []
			for e4 in in_conf:
				var c4: Dictionary = (e4 as Dictionary).duplicate()
				c4["vote"] = float(e4["score"]) + _vote_swing(st, year, String(e4["id"]), float(d.get("pro_bowl_swing", 0.5)))
				ballot.append(c4)
			ballot.sort_custom(func(a, b): return float(a["vote"]) > float(b["vote"]))
			var pk: Dictionary = (d.get("kinds", {}) as Dictionary).get(g2, {})
			if not pk.is_empty():
				var share: Dictionary = _split_count(cnt, pk)
				var picked: Array = []
				for kd2 in pk:
					picked.append_array(_of_kind(st, g2, ballot, String(kd2)).slice(0, int(share[kd2])))
				pb[g2] = _fill(ballot, picked, cnt).map(func(e5): return e5["id"])
				continue
			pb[g2] = ballot.slice(0, cnt).map(func(e3): return e3["id"])
		out["pro_bowl"][conf] = pb
	var sc_rk: Dictionary = scores(st, year, true)
	var mvp: Array = _best_across(sc, d["pos_weight_mvp"], 5)
	out["candidates"]["MVP"] = mvp
	if not mvp.is_empty():
		out["winners"]["MVP"] = mvp[0]["id"]
	# the MVP is exclusive: the league's MVP cannot also be the offensive / defensive player of the year or a rookie of the year
	var mvp_id: String = String(out["winners"].get("MVP", ""))
	var sc_x: Dictionary = _without(sc, mvp_id)
	var sc_rk_x: Dictionary = _without(sc_rk, mvp_id)
	var pairs: Array = [["OPOY", sc_x, d["pos_weight_offense"]], ["DPOY", sc_x, d["pos_weight_defense"]], ["OROY", sc_rk_x, d["pos_weight_offense"]], ["DROY", sc_rk_x, d["pos_weight_defense"]]]
	for p in pairs:
		var cands: Array = _best_across(p[1], p[2], 5)
		var eligible: int = 0
		for g4 in p[2]:
			eligible += (p[1].get(g4, []) as Array).size()
		out["candidates"][p[0]] = cands
		# a rookie award needs a real field: with fewer than three eligible rookies on his side of the ball nobody wins it
		var min_field: int = 2 if String(p[0]).ends_with("ROY") else 1
		if not cands.is_empty() and eligible >= min_field:
			out["winners"][p[0]] = cands[0]["id"]
	_give_accolades(st, out, year)
	st.season["awards"] = out
	return out


## For a season whose awards were run before the MVP existed: works it out from the season's ledger (once) and gives the
## accolade. Returns the MVP's id ("" when the ledger is gone or nobody qualifies).
static func ensure_mvp(st: CareerState) -> String:
	var aw: Dictionary = st.season.get("awards", {})
	if aw.is_empty():
		return ""
	if (aw["winners"] as Dictionary).has("MVP"):
		return String(aw["winners"]["MVP"])
	var year: int = int(st.season["year"])
	var mvp: Array = _best_across(scores(st, year, false), data()["pos_weight_mvp"], 5)
	if mvp.is_empty():
		return ""
	(aw["candidates"] as Dictionary)["MVP"] = mvp
	(aw["winners"] as Dictionary)["MVP"] = mvp[0]["id"]
	st.season["awards"] = aw
	var rec: PlayerRecord = st.players.get(String(mvp[0]["id"]))
	_add(st, String(mvp[0]["id"]), year, "MVP", rec.position if rec != null else "")
	return String(mvp[0]["id"])


static func _give_accolades(st: CareerState, aw: Dictionary, year: int) -> void:
	for g in aw["all_pro_1"]:
		for id in aw["all_pro_1"][g]:
			_add(st, String(id), year, "All-Pro (1st team)", String(g))
	for g2 in aw["all_pro_2"]:
		for id2 in aw["all_pro_2"][g2]:
			_add(st, String(id2), year, "All-Pro (2nd team)", String(g2))
	for conf in aw["pro_bowl"]:
		for g3 in aw["pro_bowl"][conf]:
			for id3 in aw["pro_bowl"][conf][g3]:
				_add(st, String(id3), year, "Pro Bowl", String(g3))
	for award in aw["winners"]:
		var rec: PlayerRecord = st.players.get(String(aw["winners"][award]))
		_add(st, String(aw["winners"][award]), year, String(award), rec.position if rec != null else "")


static func _add(st: CareerState, id: String, year: int, award: String, detail: String) -> void:
	var rec: PlayerRecord = st.players.get(id)
	if rec == null:
		return
	rec.add_accolade(year, award, rec.team_id, detail)
	if id == st.user_player_id:
		st.log_event("award", "%s: %s %s." % [rec.name, award, ("(" + detail + ")") if detail != "" else ""])


## Leaders of the season in a ledger counter: [{id, value}] best first (min value excluded).
static func leaders(st: CareerState, key: String, n: int = 5) -> Array:
	var rows: Array = []
	for uid in st.ledger:
		var l: Dictionary = st.ledger[uid]
		var v: float = (_v(l, "solo") + _v(l, "ast")) if key == "tackles" else ((_v(l, "rush_yds") + _v(l, "rec_yds")) if key == "scrim" else _v(l, key))
		if v > 0.0:
			rows.append({"id": String(uid), "value": v})
	rows.sort_custom(func(a, b): return float(a["value"]) > float(b["value"]))
	return rows.slice(0, n)


## Per-season line kept on every player's record (compact: only the counters that mean something for him).
static func summarize_season(st: CareerState, year: int) -> void:
	var keep: Dictionary = {
		"QB": ["pass_att", "pass_cmp", "pass_yds", "pass_td", "ints", "rush_att", "rush_yds", "rush_td", "scrambles", "fum", "fum_lost"], "RB": ["rush_att", "rush_yds", "rush_td", "rec", "rec_yds", "rec_td", "fum", "fum_lost"],
		"FB": ["rush_att", "rush_yds", "rec", "rec_yds", "fum", "fum_lost"], "WR": ["tgt", "rec", "rec_yds", "rec_td", "drops", "fum", "fum_lost"], "TE": ["tgt", "rec", "rec_yds", "rec_td", "drops", "fum", "fum_lost"],
		"OL": ["pressures_allowed", "pp_snaps", "pp_press"], "DL": ["solo", "ast", "tfl", "sacks", "pressures", "pd", "ff", "fr"], "LB": ["solo", "ast", "tfl", "sacks", "pressures", "pd", "def_ints", "ff", "fr"],
		"CB": ["solo", "ast", "tfl", "sacks", "pressures", "pd", "def_ints", "ff", "fr", "cov_tgt", "cov_rec", "cov_yds"], "S": ["solo", "ast", "tfl", "sacks", "pressures", "pd", "def_ints", "ff", "fr", "cov_tgt", "cov_rec", "cov_yds"],
		"K": ["fga", "fgm", "fga_50", "fgm_50", "xpa", "xpm", "ko", "ko_tb", "ko_start", "onside"], "P": ["punts", "punt_yds", "punt_net", "punt_in20", "punt_tb", "punt_blocked"]}
	for uid in st.ledger:
		var rec: PlayerRecord = st.players.get(uid)
		if rec == null:
			continue
		var line: Dictionary = st.ledger[uid]
		var row: Dictionary = {"team": rec.team_id, "age": rec.age, "games": roundi(_v(line, "games")), "snaps": roundi(_v(line, "snaps")), "ovr": roundi(CareerProgression.overall(rec))}
		if _v(line, "rating_n") > 0.0:
			row["rating"] = CareerJson.q(_v(line, "rating_t") / _v(line, "rating_n") / 10.0, 1)       # his average game rating
		for k in keep.get(rec.position, []) + ["kr", "kr_yds", "kr_td", "pr", "pr_yds", "pr_fc", "pr_td", "fumbles", "gun_reps", "gun_wins", "downs", "st_tackles", "pen", "pen_yds", "dpi", "opi"]:
			if _v(line, String(k)) != 0.0:
				row[String(k)] = CareerJson.q(_v(line, String(k)), 1)
		rec.career_stats[str(year)] = row
