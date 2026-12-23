class_name StatsBoard
extends RefCounted
## The data behind the player stats table: every player's season stats by category (defense, passing, rushing, receiving,
## blocking), with the columns, filters (position, team, conference, name search, minimum games), sorting and ranking. It reads the
## live season ledger for the current season and the compact season lines on the players' records for earlier seasons.

const CATEGORIES: Array = ["defense", "passing", "rushing", "receiving", "blocking", "kicking", "punting", "returns"]
## The "my team" page adds an overview first: everyone on the squad with his age, overall and snaps, stats or not.
const ROSTER_CATEGORIES: Array = ["overview", "defense", "passing", "rushing", "receiving", "blocking", "kicking", "punting", "returns"]

## Column specs per category: [label, group, formula id, decimals]. The formula ids are evaluated by value().
const COLUMNS: Dictionary = {
	"overview": [["AGE", "", "age", 0], ["OVR", "", "ovr", 0], ["GP", "", "games", 0], ["RTG", "", "rating", 1], ["OFF SNAPS", "SNAPS", "snaps_off", 0], ["DEF SNAPS", "SNAPS", "snaps_def", 0]],
	"defense": [["GP", "", "games", 0], ["RTG", "", "rating", 1], ["SOLO", "TACKLES", "solo", 0], ["AST", "TACKLES", "ast", 0], ["TOT", "TACKLES", "tackles", 0],
		["SACK", "SACKS", "sacks", 1], ["YDS", "SACKS", "sack_yds", 0], ["TFL", "SACKS", "tfl", 1], ["PD", "INTERCEPTIONS", "pd", 0], ["INT", "INTERCEPTIONS", "def_ints", 0],
		["FF", "FUMBLES", "ff", 0], ["FR", "FUMBLES", "fr", 0], ["TGT", "COVERAGE", "cov_tgt", 0], ["REC", "COVERAGE", "cov_rec", 0], ["YDS", "COVERAGE", "cov_yds", 0], ["PRESS", "PRESSURE", "pressures", 0], ["DPI", "PENALTIES", "dpi", 0], ["PEN", "PENALTIES", "pen", 0]],
	"passing": [["GP", "", "games", 0], ["RTG", "", "rating", 1], ["ATT", "PASSING", "pass_att", 0], ["CMP", "PASSING", "pass_cmp", 0], ["PCT", "PASSING", "cmp_pct", 1], ["YDS", "PASSING", "pass_yds", 0],
		["Y/A", "PASSING", "ypa", 1], ["TD", "PASSING", "pass_td", 0], ["INT", "PASSING", "ints", 0], ["SACKED", "PASSING", "sacked", 0], ["INACC", "MISSES", "inacc", 0], ["CAR", "RUSHING", "rush_att", 0], ["RUSH YDS", "RUSHING", "rush_yds", 0], ["TD", "RUSHING", "rush_td", 0]],
	"rushing": [["GP", "", "games", 0], ["RTG", "", "rating", 1], ["ATT", "RUSHING", "rush_att", 0], ["YDS", "RUSHING", "rush_yds", 0], ["AVG", "RUSHING", "ypc", 1], ["TD", "RUSHING", "rush_td", 0], ["SCR", "RUSHING", "scrambles", 0],
		["REPS", "CARRIES", "o_carry", 0], ["WIN%", "CARRIES", "carry_win", 0], ["REC", "RECEIVING", "rec", 0], ["REC YDS", "RECEIVING", "rec_yds", 0], ["FUM", "FUMBLES", "fum", 0], ["LOST", "FUMBLES", "fum_lost", 0]],
	"receiving": [["GP", "", "games", 0], ["RTG", "", "rating", 1], ["TGT", "RECEIVING", "tgt", 0], ["REC", "RECEIVING", "rec", 0], ["PCT", "RECEIVING", "catch_pct", 0], ["YDS", "RECEIVING", "rec_yds", 0],
		["AVG", "RECEIVING", "ypr", 1], ["TD", "RECEIVING", "rec_td", 0], ["DROP", "RECEIVING", "drops", 0], ["ROUTES", "ROUTES", "o_route", 0], ["WIN%", "ROUTES", "route_win", 0], ["YAC WIN%", "AFTER CATCH", "yac_win", 0], ["FUM", "AFTER CATCH", "fum", 0], ["LOST", "AFTER CATCH", "fum_lost", 0], ["OPI", "PENALTIES", "opi", 0], ["PEN", "PENALTIES", "pen", 0]],
	"blocking": [["GP", "", "games", 0], ["RTG", "", "rating", 1], ["SNAPS", "SNAPS", "snaps_off", 0], ["REPS", "PASS PROTECTION", "o_rush", 0], ["WIN%", "PASS PROTECTION", "passpro_win", 0], ["PRESS ALLOWED", "PASS PROTECTION", "pressures_allowed", 0],
		["REPS/PRESS", "PASS PROTECTION", "pp_per", 1], ["PRESS%", "PASS PROTECTION", "pp_pct", 1], ["REPS", "RUN BLOCKING", "o_block", 0], ["WIN%", "RUN BLOCKING", "block_win", 0], ["PEN", "PENALTIES", "pen", 0]],
	"kicking": [["GP", "", "games", 0], ["RTG", "", "rating", 1], ["FGM", "FIELD GOALS", "fgm", 0], ["FGA", "FIELD GOALS", "fga", 0], ["PCT", "FIELD GOALS", "fg_pct", 1],
		["50+ M", "FIELD GOALS", "fgm_50", 0], ["50+ A", "FIELD GOALS", "fga_50", 0], ["XPM", "EXTRA POINTS", "xpm", 0], ["XPA", "EXTRA POINTS", "xpa", 0], ["PCT", "EXTRA POINTS", "xp_pct", 1],
		["KO", "KICKOFFS", "ko", 0], ["TB%", "KICKOFFS", "tb_pct", 0], ["AVG START", "KICKOFFS", "ko_start_avg", 1]],
	"punting": [["GP", "", "games", 0], ["RTG", "", "rating", 1], ["PUNTS", "PUNTING", "punts", 0], ["GROSS", "PUNTING", "punt_avg", 1], ["NET", "PUNTING", "punt_net_avg", 1],
		["IN 20", "PUNTING", "punt_in20", 0], ["TB", "PUNTING", "punt_tb", 0], ["BLK", "PUNTING", "punt_blocked", 0]],
	"returns": [["GP", "", "games", 0], ["RTG", "", "rating", 1], ["KR", "KICKOFFS", "kr", 0], ["YDS", "KICKOFFS", "kr_yds", 0], ["AVG", "KICKOFFS", "kr_avg", 1], ["TD", "KICKOFFS", "kr_td", 0],
		["PR", "PUNTS", "pr", 0], ["YDS", "PUNTS", "pr_yds", 0], ["AVG", "PUNTS", "pr_avg", 1], ["TD", "PUNTS", "pr_td", 0], ["FC", "PUNTS", "pr_fc", 0], ["FUM", "", "fumbles", 0],
		["REPS", "GUNNER", "gun_reps", 0], ["WINS", "GUNNER", "gun_wins", 0], ["DOWNED", "GUNNER", "downs", 0], ["TKL", "COVERAGE", "st_tackles", 0]],
}

## Positions that show in a category by default (the "All" filter still limits itself to players who have a stat in it).
const POSITIONS: Dictionary = {
	"overview": ["QB", "RB", "FB", "WR", "TE", "OL", "DL", "LB", "CB", "S", "K", "P", "LS"],
	"defense": ["DL", "LB", "CB", "S"], "passing": ["QB"], "rushing": ["RB", "FB", "QB", "WR", "TE"], "receiving": ["WR", "TE", "RB", "FB"], "blocking": ["OL", "TE", "RB", "FB"],
	"kicking": ["K"], "punting": ["P"], "returns": ["RB", "WR", "CB", "S", "TE", "LB", "FB"],
}

const DEFAULT_SORT: Dictionary = {"overview": "ovr", "defense": "sacks", "passing": "pass_yds", "rushing": "rush_yds", "receiving": "rec_yds", "blocking": "passpro_win", "kicking": "fgm", "punting": "punt_net_avg", "returns": "kr_yds"}

## A player needs at least one of these to appear in the category at all.
const PRESENCE: Dictionary = {
	"overview": [],
	"defense": ["solo", "ast", "sacks", "pd", "def_ints", "cov_tgt", "pressures"], "passing": ["pass_att"], "rushing": ["rush_att"], "receiving": ["tgt"], "blocking": ["o_rush", "o_block"],
		"kicking": ["fga", "xpa", "ko"], "punting": ["punts"], "returns": ["kr", "pr", "pr_fc", "gun_reps"],
}


static func columns(category: String) -> Array:
	return COLUMNS[category]


static func _v(line: Dictionary, k: String) -> float:
	return float(line.get(k, 0.0))


static func _div(a: float, b: float, pct: bool = false) -> float:
	return -1.0 if b <= 0.0 else (a / b * (100.0 if pct else 1.0))


## One column's value for a stat line, or -1.0 when it is undefined (shown as a dash and sorted last).
static func value(line: Dictionary, formula: String) -> float:
	match formula:
		"tackles":
			return _v(line, "solo") + _v(line, "ast")
		"cmp_pct":
			return _div(_v(line, "pass_cmp"), _v(line, "pass_att"), true)
		"ypa":
			return _div(_v(line, "pass_yds"), _v(line, "pass_att"))
		"ypc":
			return _div(_v(line, "rush_yds"), _v(line, "rush_att"))
		"ypr":
			return _div(_v(line, "rec_yds"), _v(line, "rec"))
		"catch_pct":
			return _div(_v(line, "rec"), _v(line, "tgt"), true)
		"rating":
			if line.has("rating_n"):
				return _div(_v(line, "rating_t") / 10.0, _v(line, "rating_n"))      # the live season: sum / games rated
			return _v(line, "rating") if line.has("rating") else -1.0          # an earlier season: the average is on the record
		"carry_win":
			return _div(_v(line, "o_carry_w"), _v(line, "o_carry"), true)
		"route_win":
			return _div(_v(line, "o_route_w"), _v(line, "o_route"), true)
		"yac_win":
			return _div(_v(line, "o_yac_w"), _v(line, "o_yac"), true)
		"passpro_win":
			return _div(_v(line, "o_rush_w"), _v(line, "o_rush"), true)
		"block_win":
			return _div(_v(line, "o_block_w"), _v(line, "o_block"), true)
		"fg_pct":
			return _div(_v(line, "fgm"), _v(line, "fga"), true)
		"xp_pct":
			return _div(_v(line, "xpm"), _v(line, "xpa"), true)
		"tb_pct":
			return _div(_v(line, "ko_tb"), _v(line, "ko"), true)
		"ko_start_avg":
			return _div(_v(line, "ko_start"), _v(line, "ko") - _v(line, "onside"))
		"kr_avg":
			return _div(_v(line, "kr_yds"), _v(line, "kr"))
		"pr_avg":
			return _div(_v(line, "pr_yds"), _v(line, "pr"))
		"punt_avg":
			return _div(_v(line, "punt_yds"), _v(line, "punts") - _v(line, "punt_blocked"))
		"punt_net_avg":
			return _div(_v(line, "punt_net"), _v(line, "punts") - _v(line, "punt_blocked"))
	return _v(line, formula)


## The stat lines to read: id -> line. `season` is the year as text; the current season comes from the ledger, earlier ones
## from the compact lines on the records (fewer counters, so some columns show dashes).
static func lines(st: CareerState, season: String) -> Dictionary:
	if season == "" or season == str(int(st.season.get("year", 0))):
		return st.ledger
	var out: Dictionary = {}
	for id in st.players:
		var rec: PlayerRecord = st.players[id]
		if rec.career_stats.has(season):
			out[id] = rec.career_stats[season]
	return out


## The seasons that can be shown, newest first: the current one (when it has games) and every season on record.
static func seasons(st: CareerState) -> Array:
	var out: Array = []
	var cur: String = str(int(st.season.get("year", 0)))
	if int(st.season.get("year", 0)) > 0:
		out.append(cur)
	var seen: Dictionary = {cur: true}
	for id in st.players:
		for y in (st.players[id] as PlayerRecord).career_stats:
			if not seen.has(y):
				seen[y] = true
				out.append(String(y))
	out.sort()
	out.reverse()
	return out


## Rows for the table. filters: {season, positions: [] (empty = the category's own), team ("" = all), conference ("" = all),
## search, min_games}. sort_col is a column index (-1 = the category's default); descending by default.
## Each row: {id, name, team, pos, vals[], rank, is_user}.
static func rows(st: CareerState, category: String, filters: Dictionary = {}, sort_col: int = -1, descending: bool = true) -> Array:
	var cols: Array = columns(category)
	var src: Dictionary = lines(st, String(filters.get("season", "")))
	var allowed: Array = filters.get("positions", [])
	if allowed.is_empty():
		allowed = POSITIONS[category]
	var search: String = String(filters.get("search", "")).strip_edges().to_lower()
	var team: String = String(filters.get("team", ""))
	var conf: String = String(filters.get("conference", ""))
	var min_games: int = int(filters.get("min_games", 0))
	var only_ids: Array = filters.get("ids", [])   # a squad: everyone on it is listed, with or without a stat line
	var out: Array = []
	for id in (only_ids if not only_ids.is_empty() else src.keys()):
		var rec: PlayerRecord = st.players.get(id)
		if rec == null:
			continue
		var line: Dictionary = src.get(id, {})
		var tid: String = String(line.get("team", rec.team_id)) if typeof(line.get("team", "")) == TYPE_STRING else rec.team_id
		if tid == "":
			tid = "FA"        # released during the season: the stat line stays, the team is gone
		if not allowed.has(rec.position):
			continue
		if team != "" and tid != team:
			continue
		if conf != "" and st.league.conference_of(tid) != conf:
			continue
		if search != "" and not rec.name.to_lower().contains(search):
			continue
		if int(_v(line, "games")) < min_games:
			continue
		var present: bool = false
		for k in PRESENCE[category]:
			if _v(line, String(k)) > 0.0:
				present = true
		if not present and only_ids.is_empty():
			continue
		var vals: Array = []
		for c in cols:
			match String(c[2]):
				"age":
					vals.append(float(rec.age))
				"ovr":
					vals.append(CareerProgression.overall(rec))
				"pp_per", "pp_pct":
					vals.append(pp_value(line, String(c[2])) if rec.position == "OL" else -1.0)
				_:
					vals.append(-1.0 if (not only_ids.is_empty() and line.is_empty()) else value(line, String(c[2])))
		out.append({"id": String(id), "name": rec.name, "team": tid, "tag": String(rec.squad_tier), "pos": DepthRules.detail_of(rec) if rec.position == "DL" else rec.position, "vals": vals, "rank": 0, "is_user": id == st.user_player_id})
	var idx: int = sort_col
	if idx < 0:
		for i in cols.size():
			if String(cols[i][2]) == String(DEFAULT_SORT[category]):
				idx = i
	var sign: float = 1.0 if descending else -1.0
	out.sort_custom(func(a, b):
		var va: float = float(a["vals"][idx])
		var vb: float = float(b["vals"][idx])
		if va < 0.0 and vb >= 0.0:
			return false         # undefined values go last either way
		if vb < 0.0 and va >= 0.0:
			return true
		if va != vb:
			return va * sign > vb * sign
		return String(a["name"]) < String(b["name"]))
	var rank: int = 0
	var last_val: float = NAN
	for i2 in out.size():
		var v: float = float(out[i2]["vals"][idx])
		if i2 == 0 or v != last_val:
			rank = i2 + 1
			last_val = v
		out[i2]["rank"] = rank
	return out


## Fewer pass-protection snaps than this and the season's pressure columns show a dash (a backup's handful of snaps would top the list).
const PP_MIN_SNAPS: float = 40.0


## The NFL's pressure rate allowed for a lineman's season: "pp_per" = pass-pro snaps per pressure (with none allowed, his snaps: a lower
## bound), "pp_pct" = pressures / snaps in percent. -1 below PP_MIN_SNAPS or on a line saved before the counters existed.
static func pp_value(line: Dictionary, formula: String) -> float:
	var reps: float = _v(line, "pp_snaps")
	if reps < PP_MIN_SNAPS:
		return -1.0
	var pr: float = _v(line, "pp_press")
	return reps / maxf(pr, 1.0) if formula == "pp_per" else 100.0 * pr / reps


static func format_value(v: float, decimals: int) -> String:
	if v < 0.0:
		return "-"
	return ("%." + str(decimals) + "f") % v if decimals > 0 else str(roundi(v))
