class_name CareerRetire
extends RefCounted
## Ending a career, and what a finished career looks like. The user may end his player's career whenever he likes (and a player the
## game retires ends the same way): he leaves his team, his contract is void and he becomes a retired player of the league, who is on
## the Hall of Fame ballot five seasons later like anybody else. The world goes on: the user creates another player (CareerNext).


## The user's player retires now. Returns false when he already had. Call CareerRetire.summary() for the career summary.
static func end_career(st: CareerState) -> bool:
	var rec: PlayerRecord = st.user_player()
	if rec == null or rec.status == "retired":
		return false
	var r: TeamRoster = st.rosters.get(rec.team_id, null)
	if r != null:
		r.active_ids.erase(rec.id)
		r.practice_ids.erase(rec.id)
		r.ir_ids.erase(rec.id)
		r.benched.erase(rec.id)
		for s in r.pinned.keys():
			if r.pinned[s] == rec.id:
				r.pinned.erase(s)
	rec.status = "retired"
	rec.team_id = ""
	rec.slot = ""
	rec.squad_tier = "none"
	rec.contract = {"years": 0, "salary_k": 0, "level": "", "team": "", "signed": 0, "length": 0}
	rec.injury = {}
	rec.retired_season = st.calendar.year()
	for k in ["fa_offers", "user_cut", "trade_notice"]:
		st.settings.erase(k)
	rec.add_history(st.calendar.season, "retired", "%s ends his career at %d." % [rec.name, rec.age])
	st.log_event("career", "%s retires at %d." % [rec.name, rec.age])
	if r != null:
		r.auto_depth(st.players)
		InjuryCare.fill_roster(st, r)        # the team signs a man for his place
	return true


## The first season he played and the last (0 when he never played).
static func span(rec: PlayerRecord) -> Array:
	var first: int = 0
	var last: int = 0
	for y in rec.career_stats:
		var yr: int = int(y)
		if first == 0 or yr < first:
			first = yr
		last = maxi(last, yr)
	return [first, last]


## Everything about a finished (or running) career for the summary screen: the seasons with every stat he has, the totals, the honours
## in order, the teams, his peak, and the Hall of Fame verdict.
static func summary(st: CareerState, rec: PlayerRecord) -> Dictionary:
	var base: Dictionary = CareerSeasonEnd.summary(st, rec)
	var seasons: Array = base["seasons"]
	# the stat columns he has, in the order the player page shows them
	var keys: Array = []
	for kl in PlayerPageScreen.KEY_LABELS:
		for e in seasons:
			var row: Dictionary = e["row"]
			var v: float = float(row.get(kl[0], 0.0)) if kl[0] != "tackles" else float(row.get("solo", 0.0)) + float(row.get("ast", 0.0))
			if v != 0.0 and not keys.has(kl):
				keys.append(kl)
	var teams: Array = []
	var peak: int = 0
	var peak_year: int = 0
	var games: int = 0
	var rating_sum: float = 0.0
	var rating_games: float = 0.0
	for e2 in seasons:
		var row2: Dictionary = e2["row"]
		var t: String = String(row2.get("team", ""))
		if t != "" and not teams.has(t):
			teams.append(t)
		if int(row2.get("ovr", 0)) > peak:
			peak = int(row2.get("ovr", 0))
			peak_year = int(e2["year"])
		games += int(row2.get("games", 0))
		if row2.has("rating"):
			rating_sum += float(row2["rating"]) * float(row2.get("games", 0))
			rating_games += float(row2.get("games", 0))
	var honours: Array = []
	for a in rec.accolades:
		honours.append({"season": int(a["season"]), "award": String(a["award"]), "team": String(a.get("team", "")), "detail": String(a.get("detail", ""))})
	honours.sort_custom(func(x, y): return int(x["season"]) < int(y["season"]))
	var inducted: Dictionary = HallOfFame.inducted_ids(st)
	var status: String = ""
	if inducted.has(rec.id):
		status = "Inducted into the Hall of Fame in %d." % int(inducted[rec.id])
	elif rec.status == "retired" and rec.retired_season > 0:
		var eligible: int = rec.retired_season + int(HallOfFame.cfg()["ballot_after_seasons"])
		status = "On the Hall of Fame ballot from %d (if his score holds up)." % eligible
	var sp: Array = span(rec)
	return {"name": rec.name, "position": rec.position, "detail": DepthRules.detail_of(rec), "archetype": rec.archetype, "age": rec.age, "number": rec.number,
			"college": rec.college, "draft": rec.draft.duplicate(), "retired_season": rec.retired_season, "first_season": int(sp[0]), "last_season": int(sp[1]),
			"seasons": seasons, "keys": keys, "totals": base["totals"], "games": games, "teams": teams, "peak": peak, "peak_year": peak_year,
			"avg_rating": (rating_sum / rating_games) if rating_games > 0.0 else -1.0, "honours": honours, "counts": base["accolades"], "hof": base["hof"],
			"hof_status": status, "potential": String(rec.potential.get("letter", "")), "final_overall": roundi(CareerProgression.overall(rec))}
