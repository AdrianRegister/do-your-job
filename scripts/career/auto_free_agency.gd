class_name AutoFreeAgency
extends RefCounted
## The end of a rookie contract with no negotiation: the team re-signs the player or lets him walk, and the team that fits
## him best signs him. This is the one place real contracts and free agency plug in later.

const RESIGN_BASE: Dictionary = {"starter": 0.85, "role": 0.6, "backup": 0.4, "practice_squad": 0.2, "none": 0.3}


## Resolves one player's expiring contract. Returns {stayed, from_team, team, text}. Moves him between rosters when he leaves.
static func resolve(rec: PlayerRecord, book: Dictionary, rosters: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var from_team: String = rec.team_id
	var p: float = float(RESIGN_BASE.get(rec.squad_tier, 0.4))
	if from_team != "" and rosters.has(from_team):
		var gap: float = CareerProgression.overall(rec) - RookieStatus.weakest_starter(rosters[from_team], book, DepthRules.detail_of(rec))
		p = clampf(p + 0.02 * gap, 0.05, 0.97)
	if from_team != "" and rng.randf() < p:
		rec.contract = {"years": 3, "level": "veteran", "team": from_team}
		return {"stayed": true, "from_team": from_team, "team": from_team, "text": "%s re-sign %s." % [_name(rosters, from_team), rec.name]}
	# he reaches the market: the team that needs him most (and where he would play) signs him
	var det: String = DepthRules.detail_of(rec)
	var best: String = ""
	var best_s: float = -1e9
	for tid in rosters:
		if tid == from_team:
			continue
		var ws: float = RookieStatus.weakest_starter(rosters[tid], book, det)
		var s: float = (CareerProgression.overall(rec) - ws) + rng.randfn(0.0, 2.0)
		if s > best_s:
			best_s = s
			best = String(tid)
	if best == "":
		best = from_team
	_move(rec, book, rosters, from_team, best)
	rec.contract = {"years": 3, "level": "veteran", "team": best}
	var ev: Dictionary = RookieStatus.evaluate(rec, rosters[best], book, 5, 0)
	rec.squad_tier = String(ev["tier"])
	return {"stayed": false, "from_team": from_team, "team": best, "text": "%s sign %s as a free agent." % [_name(rosters, best), rec.name]}


static func _name(rosters: Dictionary, tid: String) -> String:
	return (rosters[tid] as TeamRoster).display_name() if rosters.has(tid) else tid


static func _move(rec: PlayerRecord, book: Dictionary, rosters: Dictionary, from_team: String, to_team: String) -> void:
	if from_team != "" and rosters.has(from_team):
		var fr: TeamRoster = rosters[from_team]
		fr.active_ids.erase(rec.id)
		fr.practice_ids.erase(rec.id)
		for s in fr.pinned.keys():
			if fr.pinned[s] == rec.id:
				fr.pinned.erase(s)
		fr.auto_depth(book)
	var to: TeamRoster = rosters[to_team]
	var gap: float = CareerProgression.overall(rec) - RookieStatus.weakest_starter(to, book, DepthRules.detail_of(rec))
	rec.team_id = to_team
	if gap >= -12.0:
		rec.status = "active"
		to.active_ids.append(rec.id)
	else:
		rec.status = "practice_squad"
		to.practice_ids.append(rec.id)
	var released: Array = []
	var cut: Dictionary = TeamRoster.cut_down(to.records(book, "active") + to.records(book, "practice"), 53, 16)
	to.active_ids = []
	to.practice_ids = []
	for rc in cut["active"]:
		rc.status = "active"
		to.active_ids.append(rc.id)
	for rc2 in cut["practice"]:
		rc2.status = "practice_squad"
		to.practice_ids.append(rc2.id)
	for rc3 in cut["released"]:
		rc3.status = "free_agent"
		rc3.team_id = ""
		rc3.slot = ""
	if rec.status == "free_agent":   # the cut-down never drops the player who just signed: he takes a practice squad spot
		rec.status = "practice_squad"
		rec.team_id = to_team
		if to.practice_ids.size() >= 16:
			var out_id: String = to.practice_ids.pop_back()
			(book[out_id] as PlayerRecord).status = "free_agent"
			(book[out_id] as PlayerRecord).team_id = ""
		to.practice_ids.append(rec.id)
	to.auto_depth(book)
