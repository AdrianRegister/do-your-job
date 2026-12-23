class_name RosterExpect
extends RefCounted
## Is a team over- or under-achieving for its roster? The roster's expected EPA and DVOA come from its ratings (Team.ratings(): offense and
## defense for the pass and the run, plus the coordinators). A team's expected value is the league's actual average plus slope x (its rating
## minus the league average rating), so the league as a whole is always "expected" to match itself. "Over" is the actual minus the expected:
## in the sim the roster is most of the story, so over / under is mostly luck over a season, plus injuries, trades and depth moves.
## The wins column compares the record with the Pythagorean one (the record the points scored and allowed deserve).
##
## The slopes are recalibrated from the career's own games before every game week (refresh): the season's results so far are regressed on
## the rosters' ratings, pulled toward the previous slopes (data/roster_model.json at first, then the last season's final ones) with a weight that
## falls as games are played. No extra games are simulated.

const PYTH_EXPONENT: float = 2.37
const PRIOR_GAMES: float = 17.0      # at this many games played the season's data weighs as much as the previous slopes
const TARGETS: Array = ["off_epa", "def_epa", "off_dvoa", "def_dvoa"]
static var _model: Dictionary = {}


static func model() -> Dictionary:
	if _model.is_empty():
		_model = DataLoader.load_json("res://data/roster_model.json")
	return _model


## Every team's ratings from its roster as it stands now: id -> {off_pass, off_run, def_pass, def_run, oc, dc}.
## (Building an engine team can refill a stale depth chart, as it does before every game.)
static func team_ratings(st: CareerState) -> Dictionary:
	var out: Dictionary = {}
	for tid in st.rosters:
		out[String(tid)] = (st.rosters[tid] as TeamRoster).build_engine_team(st.players).ratings()
	return out


## The slopes to start from: the last season's final ones, or the shipped model at the start of a career.
static func prior_slopes(st: CareerState) -> Dictionary:
	var saved: Dictionary = st.settings.get("roster_slopes", {})
	var out: Dictionary = {}
	for tgt in TARGETS:
		out[tgt] = (saved[tgt] as Array).duplicate() if saved.has(tgt) else (model()[tgt]["slope"] as Array).duplicate()
	return out


## The slopes in force this week (refresh sets them), else the prior.
static func current_slopes(st: CareerState) -> Dictionary:
	return st.season.get("roster_slopes", prior_slopes(st))


static func _actuals(epa: Dictionary, dvoa: Dictionary, tgt: String, t: String) -> float:
	match tgt:
		"off_epa":
			return float(epa[t]["off_all"])
		"def_epa":
			return float(epa[t]["def_all"])
		"off_dvoa":
			return float(dvoa[t]["off"])
	return float(dvoa[t]["def"])


## Solves A x = b (Gaussian elimination with pivoting; A is small and positive definite).
static func _solve(a: Array, b: Array) -> Array:
	var n: int = b.size()
	var m: Array = []
	for i in n:
		var row: Array = (a[i] as Array).duplicate()
		row.append(b[i])
		m.append(row)
	for c in n:
		var p: int = c
		for r in range(c + 1, n):
			if absf(float(m[r][c])) > absf(float(m[p][c])):
				p = r
		var tmp: Array = m[c]
		m[c] = m[p]
		m[p] = tmp
		var piv: float = float(m[c][c])
		if absf(piv) < 1e-12:
			continue
		for r2 in range(c + 1, n):
			var f: float = float(m[r2][c]) / piv
			for cc in range(c, n + 1):
				m[r2][cc] = float(m[r2][cc]) - f * float(m[c][cc])
	var x: Array = []
	x.resize(n)
	for c2 in range(n - 1, -1, -1):
		var s: float = float(m[c2][n])
		for cc2 in range(c2 + 1, n):
			s -= float(m[c2][cc2]) * float(x[cc2])
		x[c2] = s / float(m[c2][c2]) if absf(float(m[c2][c2])) > 1e-12 else 0.0
	return x


## Refits the slopes on the season so far, pulled toward the prior ones: (X'X + L) b = X'y + L b0, where L is the share of X'X that the prior is
## worth, PRIOR_GAMES / games played. Call before every game week; stores the slopes and the league norms in the season.
static func refresh(st: CareerState) -> void:
	var ratings: Dictionary = team_ratings(st)
	var epa: Dictionary = CareerSeason.epa_table(st)
	var dvoa: Dictionary = CareerSeason.dvoa_table(st)
	var ids: Array = []
	for tid in epa:
		if ratings.has(tid) and dvoa.has(tid):
			ids.append(tid)
	var prior: Dictionary = prior_slopes(st)
	if ids.size() < 8:
		st.season["roster_slopes"] = prior
		return
	var games: float = 0.0
	for t in ids:
		games += float(epa[t]["games"])
	games = maxf(games / float(ids.size()), 1.0)
	var lam_share: float = PRIOR_GAMES / games
	var out: Dictionary = {}
	for tgt in TARGETS:
		var feats: Array = model()[tgt]["features"]
		var k: int = feats.size()
		var mean_x: Array = []
		var mean_y: float = 0.0
		for j in k:
			mean_x.append(0.0)
		for t2 in ids:
			mean_y += _actuals(epa, dvoa, tgt, t2)
			for j2 in k:
				mean_x[j2] = float(mean_x[j2]) + float(ratings[t2][feats[j2]])
		mean_y /= float(ids.size())
		for j3 in k:
			mean_x[j3] = float(mean_x[j3]) / float(ids.size())
		var xtx: Array = []
		var xty: Array = []
		for a in k:
			var row: Array = []
			for b in k:
				row.append(0.0)
			xtx.append(row)
			xty.append(0.0)
		for t3 in ids:
			var y: float = _actuals(epa, dvoa, tgt, t3) - mean_y
			for a2 in k:
				var xa: float = float(ratings[t3][feats[a2]]) - float(mean_x[a2])
				xty[a2] = float(xty[a2]) + xa * y
				for b2 in k:
					xtx[a2][b2] = float(xtx[a2][b2]) + xa * (float(ratings[t3][feats[b2]]) - float(mean_x[b2]))
		var lhs: Array = []
		var rhs: Array = []
		for a3 in k:
			var lam: float = float(xtx[a3][a3]) * lam_share
			var lrow: Array = (xtx[a3] as Array).duplicate()
			lrow[a3] = float(lrow[a3]) + lam
			lhs.append(lrow)
			rhs.append(float(xty[a3]) + lam * float((prior[tgt] as Array)[a3]))
		var sol: Array = _solve(lhs, rhs)
		var rounded: Array = []
		for v in sol:
			rounded.append(snappedf(float(v), 0.000001))
		out[tgt] = rounded
	st.season["roster_slopes"] = out
	# the league's norms this week: average EPA per play by kind, and where the DVOA baseline sits
	var np: float = 0.0
	var ep: float = 0.0
	var nr: float = 0.0
	var er: float = 0.0
	for r in st.season.get("team_games", []):
		np += float(r["n_pass"])
		ep += float(r["epa_pass"])
		nr += float(r["n_rush"])
		er += float(r["epa_rush"])
	st.season["norm"] = {"games": snappedf(games, 0.1), "epa_pass": snappedf(ep / maxf(np, 1.0), 0.0001), "epa_rush": snappedf(er / maxf(nr, 1.0), 0.0001),
			"epa_all": snappedf((ep + er) / maxf(np + nr, 1.0), 0.0001)}


## ratings: id -> ratings; epa: CareerSeason.epa_table; dvoa: CareerSeason.dvoa_table; records: id -> {w, l, t, pf, pa}; slopes: target -> slope
## list (default: the shipped model). Returns id -> {games, exp_net, act_net, over, exp_dvoa, act_dvoa, over_dvoa, pyth_w, wins, luck}.
static func table(ratings: Dictionary, epa: Dictionary, dvoa: Dictionary, records: Dictionary, slopes: Dictionary = {}) -> Dictionary:
	var m: Dictionary = model()
	var ids: Array = []
	for tid in epa:
		if ratings.has(tid) and dvoa.has(tid):
			ids.append(tid)
	if ids.is_empty() or m.is_empty():
		return {}
	var pred: Dictionary = {}      # target -> id -> expected value
	for tgt in TARGETS:
		var feats: Array = m[tgt]["features"]
		var slope: Array = slopes[tgt] if slopes.has(tgt) else m[tgt]["slope"]
		var mean_act: float = 0.0
		var mean_x: Array = []
		for f in feats:
			mean_x.append(0.0)
		for t in ids:
			mean_act += _actuals(epa, dvoa, tgt, t)
			for j in feats.size():
				mean_x[j] = float(mean_x[j]) + float(ratings[t][feats[j]])
		mean_act /= float(ids.size())
		for j2 in feats.size():
			mean_x[j2] = float(mean_x[j2]) / float(ids.size())
		pred[tgt] = {}
		for t2 in ids:
			var e: float = mean_act
			for j3 in feats.size():
				e += float(slope[j3]) * (float(ratings[t2][feats[j3]]) - float(mean_x[j3]))
			pred[tgt][t2] = e
	var out: Dictionary = {}
	for t3 in ids:
		var exp_net: float = float(pred["off_epa"][t3]) - float(pred["def_epa"][t3])
		var act_net: float = float(epa[t3]["off_all"]) - float(epa[t3]["def_all"])
		var exp_dv: float = float(pred["off_dvoa"][t3]) - float(pred["def_dvoa"][t3])
		var act_dv: float = float(dvoa[t3]["total"])
		var row: Dictionary = {"games": int(epa[t3]["games"]), "exp_net": exp_net, "act_net": act_net, "over": act_net - exp_net,
				"exp_dvoa": exp_dv, "act_dvoa": act_dv, "over_dvoa": act_dv - exp_dv, "pyth_w": 0.0, "wins": 0.0, "luck": 0.0,
				# each unit over its own expectation, signed so that higher is better (a defense that allows less than expected is positive)
				"over_off_epa": float(epa[t3]["off_all"]) - float(pred["off_epa"][t3]), "over_def_epa": float(pred["def_epa"][t3]) - float(epa[t3]["def_all"]),
				"over_off_dvoa": float(dvoa[t3]["off"]) - float(pred["off_dvoa"][t3]), "over_def_dvoa": float(pred["def_dvoa"][t3]) - float(dvoa[t3]["def"])}
		var r: Dictionary = records.get(t3, {})
		if not r.is_empty():
			var pf: float = maxf(float(r["pf"]), 1.0)
			var pa: float = maxf(float(r["pa"]), 1.0)
			var games: float = float(int(r["w"]) + int(r["l"]) + int(r["t"]))
			row["pyth_w"] = games * pow(pf, PYTH_EXPONENT) / (pow(pf, PYTH_EXPONENT) + pow(pa, PYTH_EXPONENT))
			row["wins"] = float(r["w"]) + 0.5 * float(r["t"])
			row["luck"] = float(row["wins"]) - float(row["pyth_w"])
		out[t3] = row
	return out


static func season_table(st: CareerState) -> Dictionary:
	var s: Standings = CareerSeason.standings(st)
	return table(team_ratings(st), CareerSeason.epa_table(st), CareerSeason.dvoa_table(st), s.teams, current_slopes(st))
