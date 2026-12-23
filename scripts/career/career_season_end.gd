class_name CareerSeasonEnd
extends RefCounted
## The "awards" step of a season: the awards from the season ledger, the champions' accolades, every player's season line, and
## the season's record in the league history. The caller moves the calendar on afterwards.

## Returns the awards record (see CareerAwards.run) plus {champion}.
static func run(st: CareerState) -> Dictionary:
	var year: int = int(st.season["year"])
	var aw: Dictionary = CareerAwards.run(st)
	var champion: String = String((st.season.get("playoffs", {}) as Dictionary).get("champion", ""))
	if champion != "":
		var roster: TeamRoster = st.rosters[champion]
		for id in roster.active_ids:
			var rec: PlayerRecord = st.players[id]
			if float((st.ledger.get(id, {}) as Dictionary).get("games", 0.0)) > 0.0:
				rec.add_accolade(year, "Super Bowl champion", champion, "")
				if id == st.user_player_id:
					st.log_event("award", "%s win the Super Bowl: %s is a champion." % [roster.display_name(), rec.name])
	CareerAwards.summarize_season(st, year)
	PerformanceReview.run_season(st)      # the owners' and head coaches' reviews of the season (results over expected)
	var s: Standings = CareerSeason.standings(st)
	var rec_row: Dictionary = {"year": year, "champion": champion, "standings": s.order(st.league.team_ids()), "awards": {"winners": aw["winners"], "all_pro_1": aw["all_pro_1"], "all_pro_2": aw["all_pro_2"], "pro_bowl": aw["pro_bowl"], "candidates": aw["candidates"]},
			"playoffs": _playoff_record(st)}
	st.history.append(rec_row)
	aw["champion"] = champion
	return aw


## The playoff bracket of the season as kept in the league history: seeds and every round's games with scores.
static func _playoff_record(st: CareerState) -> Dictionary:
	var po: Dictionary = st.season.get("playoffs", {})
	if po.is_empty():
		return {}
	return {"seeds": (po.get("seeds", {}) as Dictionary).duplicate(true), "rounds": (po.get("rounds", []) as Array).duplicate(true), "champion": String(po.get("champion", ""))}


## Makes the history row of the season in progress as complete as a new one (the MVP, the vote lists, the playoff bracket) when
## it was written by an older version of the game. Safe to call any time; does nothing once the row is complete.
static func complete_row(st: CareerState) -> void:
	if st.history.is_empty() or not st.season.has("awards"):
		return
	var row: Dictionary = st.history[st.history.size() - 1]
	if int(row.get("year", 0)) != int(st.season.get("year", -1)):
		return
	CareerAwards.ensure_mvp(st)
	var aw: Dictionary = st.season["awards"]
	row["awards"]["winners"] = (aw["winners"] as Dictionary).duplicate(true)
	row["awards"]["candidates"] = (aw["candidates"] as Dictionary).duplicate(true)
	if not row.has("playoffs") or (row["playoffs"] as Dictionary).is_empty():
		row["playoffs"] = _playoff_record(st)
	st.history[st.history.size() - 1] = row


## Everything about a player's career so far (the career summary screen and the report tool).
static func summary(st: CareerState, rec: PlayerRecord) -> Dictionary:
	var seasons: Array = []
	var totals: Dictionary = {}
	var years: Array = rec.career_stats.keys()
	years.sort()
	for y in years:
		var row: Dictionary = rec.career_stats[y]
		seasons.append({"year": int(y), "row": row})
		for k in row:
			if typeof(row[k]) == TYPE_INT or typeof(row[k]) == TYPE_FLOAT:
				if not ["age", "ovr", "snaps", "games"].has(k):
					totals[k] = float(totals.get(k, 0.0)) + float(row[k])
		totals["games"] = float(totals.get("games", 0.0)) + float(row.get("games", 0))
		totals["snaps"] = float(totals.get("snaps", 0.0)) + float(row.get("snaps", 0))
	return {"seasons": seasons, "totals": totals, "accolades": rec.accolade_counts(), "hof": HallOfFame.evaluate(rec), "retired": rec.status == "retired", "age": rec.age}
