class_name RookieStatus
extends RefCounted
## Where a drafted (or undrafted) rookie starts: the coaches weigh how he compares with the weakest starter at his position
## and the draft capital spent on him (section 9.2 of CAREER_MODE.md). The result is a squad tier and whether he is on the
## active roster or the practice squad. Phase 4 takes this over with the weekly coach evaluation.

## Draft capital in rating points: what a team is willing to overlook to get its pick on the field.
const CAPITAL: Dictionary = {1: 10.0, 2: 7.0, 3: 5.0, 4: 3.0, 5: 1.0, 6: -1.0, 7: -2.0, 0: -4.0}
const TOP_PICK_BONUS: float = 4.0       # the first few picks of the first round
const STARTER_GAP: float = 2.0
const TIER_THRESHOLDS: Dictionary = {"starter": 3.0, "role": -4.0, "backup": -14.0}


static func capital(round_no: int, pick_in_round: int) -> float:
	var c: float = float(CAPITAL.get(round_no, -4.0))
	if round_no == 1 and pick_in_round <= 3:
		c += TOP_PICK_BONUS
	return c


## The weakest starter at a finer position on a team's depth chart (60 when the team has none).
static func weakest_starter(roster: TeamRoster, book: Dictionary, detail: String) -> float:
	if DepthRules.SPECIALISTS.has(detail):        # a kicker, punter or long snapper: the man the team has now
		var sid: String = String(roster.specials.get(detail, ""))
		return CareerProgression.overall(book[sid]) if sid != "" and book.has(sid) else 60.0
	var lowest: float = 999.0
	# the slots he would start in (a nickel: the slot corner, CB3), then any slot he plays naturally
	for slot0 in DepthRules.need_slots(detail):
		if roster.depth.has(slot0):
			lowest = minf(lowest, DepthRules.fit(book[roster.depth[slot0]], String(slot0)))
	if lowest < 999.0:
		return lowest
	for slot in roster.depth:
		var prefer: Dictionary = DepthRules.SLOTS[slot]["prefer"]
		if int(prefer.get(detail, 1)) != 0:
			continue
		var rec: PlayerRecord = book[roster.depth[slot]]
		lowest = minf(lowest, DepthRules.fit(rec, String(slot)))
	if lowest < 999.0:
		return lowest
	return 60.0


## {tier, mode ("active" | "practice_squad"), eval, gap} for a rookie joining a team (round 0 = undrafted).
static func evaluate(rec: PlayerRecord, roster: TeamRoster, book: Dictionary, round_no: int, pick_in_round: int) -> Dictionary:
	var gap: float = CareerProgression.overall(rec) - weakest_starter(roster, book, DepthRules.detail_of(rec))
	var ev: float = gap + capital(round_no, pick_in_round)
	var tier: String = "practice_squad"
	if gap >= -STARTER_GAP:      # draft capital no longer starts a rookie: he has to be within 2 points of the weakest starter (as in CoachEval)
		tier = "starter"
	elif ev >= float(TIER_THRESHOLDS["role"]) and round_no <= 6:
		tier = "role"
	elif ev >= float(TIER_THRESHOLDS["backup"]):
		tier = "backup"
	var mode: String = "active" if tier != "practice_squad" else "practice_squad"
	if round_no >= 1 and round_no <= 4:
		mode = "active"            # a team keeps its early picks on the roster
		if tier == "practice_squad":
			tier = "backup"
	return {"tier": tier, "mode": mode, "eval": ev, "gap": gap}


## The rookie contract placeholder (years by round; the contracts feature will read it).
static func contract_for(round_no: int, team_id: String, overall_pick: int = 0, year: int = 2026) -> Dictionary:
	if round_no > 0 and overall_pick <= 0:
		overall_pick = (round_no - 1) * 32 + 16
	return Contracts.rookie_deal(overall_pick if round_no > 0 else 0, year, team_id)


## Puts rookies (id -> {mode, tier}) on a team, trims the veterans to 53 + 16 around them and rebuilds the depth chart.
## Returns the released veterans' records.
static func finalize(roster: TeamRoster, book: Dictionary, rookies: Dictionary) -> Array:
	var vets: Array = []
	var n_active: int = 53
	var n_ps: int = 16
	for id in roster.active_ids + roster.practice_ids:
		if rookies.has(id):
			if String(rookies[id]["mode"]) == "active":
				n_active -= 1
			else:
				n_ps -= 1
		else:
			vets.append(book[id])
	var cut: Dictionary = TeamRoster.cut_down(vets, maxi(n_active, 0), maxi(n_ps, 0))
	roster.active_ids = []
	roster.practice_ids = []
	for rc in cut["active"]:
		rc.status = "active"
		roster.active_ids.append(rc.id)
	for rc2 in cut["practice"]:
		rc2.status = "practice_squad"
		roster.practice_ids.append(rc2.id)
	for rc3 in cut["released"]:
		rc3.status = "free_agent"
		rc3.team_id = ""
		rc3.slot = ""
	for id2 in rookies:
		var rk: PlayerRecord = book[id2]
		if String(rookies[id2]["mode"]) == "active":
			rk.status = "active"
			roster.active_ids.append(id2)
		else:
			rk.status = "practice_squad"
			roster.practice_ids.append(id2)
	roster.auto_depth(book)
	for id3 in rookies:
		var r: PlayerRecord = book[id3]
		r.squad_tier = String(rookies[id3]["tier"])
	return cut["released"]
