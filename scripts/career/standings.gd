class_name Standings
extends RefCounted
## One season's results table and the rules that order it. Ties in the standings are broken by (in order): head-to-head
## among the tied teams, record in the conference, point differential, points scored, then a seeded coin flip (so a replay
## gives the same order). Playoff seeds: division winners first, then the best remaining records (wild cards).

const TIEBREAKERS: Array = ["head_to_head", "conference", "point_diff", "points_for", "coin"]

var season: int = 0
var coin_seed: int = 0
var teams: Dictionary = {}      # team id -> {w, l, t, pf, pa, cw, cl, ct, dw, dl, dt, home_w, home_l, away_w, away_l, streak}
var h2h: Dictionary = {}        # "A>B" -> [w, l, t] of A against B
var games: Array = []           # [{week, home, away, home_score, away_score, ot}] every game, in order


func _init(team_ids: Array = [], season_year: int = 0, seed: int = 0) -> void:
	season = season_year
	coin_seed = seed
	for t in team_ids:
		teams[String(t)] = {"w": 0, "l": 0, "t": 0, "pf": 0, "pa": 0, "cw": 0, "cl": 0, "ct": 0, "dw": 0, "dl": 0, "dt": 0,
				"home_w": 0, "home_l": 0, "away_w": 0, "away_l": 0, "streak": 0}


## Records a finished regular-season game.
func add_game(league: League, week: int, home: String, away: String, home_score: int, away_score: int, ot: bool = false) -> void:
	games.append({"week": week, "home": home, "away": away, "home_score": home_score, "away_score": away_score, "ot": ot})
	var same_conf: bool = league.conference_of(home) == league.conference_of(away)
	var same_div: bool = league.division_of(home) == league.division_of(away)
	_apply(home, away, home_score, away_score, same_conf, same_div, true)
	_apply(away, home, away_score, home_score, same_conf, same_div, false)


func _apply(t: String, opp: String, pf: int, pa: int, same_conf: bool, same_div: bool, at_home: bool) -> void:
	var r: Dictionary = teams[t]
	r["pf"] = int(r["pf"]) + pf
	r["pa"] = int(r["pa"]) + pa
	var key: String = "w" if pf > pa else ("l" if pf < pa else "t")
	r[key] = int(r[key]) + 1
	if same_conf:
		r["c" + key] = int(r["c" + key]) + 1
	if same_div:
		r["d" + key] = int(r["d" + key]) + 1
	if key != "t":
		var loc: String = ("home_" if at_home else "away_") + key
		r[loc] = int(r[loc]) + 1
	var s: int = int(r["streak"])
	if key == "w":
		r["streak"] = s + 1 if s > 0 else 1
	elif key == "l":
		r["streak"] = s - 1 if s < 0 else -1
	else:
		r["streak"] = 0
	var hk: String = "%s>%s" % [t, opp]
	var rec: Array = h2h.get(hk, [0, 0, 0])
	rec[0 if key == "w" else (1 if key == "l" else 2)] += 1
	h2h[hk] = rec


# ------------------------------------------------------------------ ordering

static func pct(w: int, l: int, t: int) -> float:
	var n: int = w + l + t
	return 0.0 if n == 0 else (float(w) + 0.5 * float(t)) / float(n)


func win_pct(t: String) -> float:
	var r: Dictionary = teams[t]
	return pct(int(r["w"]), int(r["l"]), int(r["t"]))


func games_played(t: String) -> int:
	var r: Dictionary = teams[t]
	return int(r["w"]) + int(r["l"]) + int(r["t"])


func record_text(t: String) -> String:
	var r: Dictionary = teams[t]
	return "%d-%d" % [int(r["w"]), int(r["l"])] if int(r["t"]) == 0 else "%d-%d-%d" % [int(r["w"]), int(r["l"]), int(r["t"])]


## `group` ordered best to worst.
func order(group: Array) -> Array:
	return _break(group, 0)


func _break(group: Array, from_rule: int) -> Array:
	# first split by win percentage, then break each tied sub-group with the tiebreaker rules in order
	var by_pct: Dictionary = {}
	for t in group:
		var k: float = snappedf(win_pct(String(t)), 0.00001)
		if not by_pct.has(k):
			by_pct[k] = []
		by_pct[k].append(t)
	var keys: Array = by_pct.keys()
	keys.sort()
	keys.reverse()
	var out: Array = []
	for k2 in keys:
		var tied: Array = by_pct[k2]
		out.append_array(tied if tied.size() == 1 else _tiebreak(tied, 0))
	return out


func _tiebreak(tied: Array, rule_index: int) -> Array:
	if tied.size() <= 1:
		return tied
	if rule_index >= TIEBREAKERS.size():
		return tied
	var rule: String = String(TIEBREAKERS[rule_index])
	var score: Dictionary = {}
	for t in tied:
		score[t] = _rule_value(String(t), tied, rule)
	var buckets: Dictionary = {}
	for t2 in tied:
		var v: float = snappedf(float(score[t2]), 0.00001)
		if not buckets.has(v):
			buckets[v] = []
		buckets[v].append(t2)
	var keys: Array = buckets.keys()
	keys.sort()
	keys.reverse()
	var out: Array = []
	for k in keys:
		var sub: Array = buckets[k]
		if sub.size() == tied.size():
			out.append_array(_tiebreak(sub, rule_index + 1))   # this rule did not separate them: next rule
		else:
			out.append_array(_tiebreak(sub, 0) if sub.size() > 1 else sub)   # a smaller tie starts over from the top
	return out


func _rule_value(t: String, group: Array, rule: String) -> float:
	var r: Dictionary = teams[t]
	match rule:
		"head_to_head":
			var w: int = 0
			var l: int = 0
			var ti: int = 0
			for o in group:
				if o == t:
					continue
				var rec: Array = h2h.get("%s>%s" % [t, o], [0, 0, 0])
				w += int(rec[0])
				l += int(rec[1])
				ti += int(rec[2])
			return pct(w, l, ti) if (w + l + ti) > 0 else 0.5
		"conference":
			return pct(int(r["cw"]), int(r["cl"]), int(r["ct"]))
		"point_diff":
			return float(int(r["pf"]) - int(r["pa"]))
		"points_for":
			return float(int(r["pf"]))
		"coin":
			return float(hash("%d:%s:%d" % [coin_seed, t, season]) % 100000)
	return 0.0


## Teams of a division, conference or the whole league, ordered.
func ranked(team_ids: Array) -> Array:
	return order(team_ids)


## Playoff seeds of one conference: division winners (best record first), then the best of the rest. Returns team ids,
## seed 1 first, `count` long.
func seeds(league: League, conference: String, count: int) -> Array:
	var winners: Array = []
	var rest: Array = []
	for conf in league.conferences:
		if String(conf["id"]) != conference:
			continue
		for div in conf["divisions"]:
			var ranked_div: Array = order(div["teams"])
			winners.append(ranked_div[0])
			for i in range(1, ranked_div.size()):
				rest.append(ranked_div[i])
	var out: Array = order(winners)
	out.append_array(order(rest))
	return out.slice(0, count)


# ------------------------------------------------------------------ save

func to_dict() -> Dictionary:
	return {"season": season, "coin_seed": coin_seed, "teams": teams.duplicate(true), "h2h": h2h.duplicate(true), "games": games.duplicate(true)}


static func from_dict(d: Dictionary) -> Standings:
	var s := Standings.new([], int(d.get("season", 0)), int(d.get("coin_seed", 0)))
	s.teams = CareerJson.ints(d.get("teams", {}))
	s.h2h = CareerJson.ints(d.get("h2h", {}))
	s.games = CareerJson.ints(d.get("games", []))
	return s
