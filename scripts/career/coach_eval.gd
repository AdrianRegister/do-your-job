class_name CoachEval
extends RefCounted
## The coaches' weekly evaluation of the user's player (section 9.3). A score from 0 to 100:
##   0.45 x how he compares with the man ahead of him, 0.25 x recent grades, 0.15 x scheme mastery, 0.10 x coach trust,
##   0.05 x the draft capital spent on him.
## It moves him up or down the squad tiers (practice squad, backup, role player, starter) when it crosses a threshold, with
## hysteresis (the way up is higher than the way down) and a minimum number of weeks in a tier. A move is news, and it changes
## the depth chart and the roster (an active spot or the practice squad).

const TIERS: Array = ["practice_squad", "backup", "role", "starter"]
const UP: Dictionary = {"practice_squad": 40.0, "backup": 50.0, "role": 60.0}      # score needed to leave this tier upward
const DOWN: Dictionary = {"starter": 38.0, "role": 32.0, "backup": 22.0}          # score below which he drops out of this tier
const MIN_WEEKS: int = 3
## How far below the man ahead (overall points) a player may still be given the next tier.
const MAX_GAP: Dictionary = {"backup": -30.0, "role": -15.0, "starter": -7.0}
const CAPITAL_SCORE: Dictionary = {1: 100.0, 2: 80.0, 3: 65.0, 4: 50.0, 5: 40.0, 6: 30.0, 7: 25.0, 0: 15.0}


static func tier_index(t: String) -> int:
	return TIERS.find(t)


## The player ahead of him: who he would have to beat for the next tier up.
static func ahead(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> PlayerRecord:
	var det: String = DepthRules.detail_of(rec)
	var best: PlayerRecord = null
	var best_o: float = 1e9
	var my_o: float = CareerProgression.overall(rec)
	# the weakest player at his position who is rated above him, active, and not himself
	for id in roster.active_ids:
		if id == rec.id:
			continue
		var other: PlayerRecord = book[id]
		if DepthRules.detail_of(other) != det:
			continue      # his competition is the men at his own spot: a defensive end is not measured against the tackles
		var o: float = CareerProgression.overall(other)
		if o > my_o and o < best_o:
			best_o = o
			best = other
	return best


static func recent_perf(rec: PlayerRecord) -> float:
	var grades: Array = Practice.prep_of(rec)["grades"]
	if grades.is_empty():
		return 50.0
	var sum: float = 0.0
	var w: float = 0.0
	for e in grades.slice(maxi(0, grades.size() - 4)):
		sum += float(e["g"]) * float(e["w"])
		w += float(e["w"])
	var avg: float = sum / maxf(w, 0.01)
	return clampf(50.0 + (avg - 65.0) * 2.5, 0.0, 100.0)


## {score, gap, parts{...}, ahead_name}.
static func evaluate(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> Dictionary:
	var my_o: float = CareerProgression.overall(rec)
	var other: PlayerRecord = ahead(rec, book, roster)
	var gap: float
	var ahead_name: String = ""
	if other != null:
		gap = my_o - CareerProgression.overall(other)
		ahead_name = other.name
	else:
		gap = 0.0 if my_o >= RookieStatus.weakest_starter(roster, book, DepthRules.detail_of(rec)) else my_o - RookieStatus.weakest_starter(roster, book, DepthRules.detail_of(rec))
		gap = maxf(gap, 0.0) + 8.0     # he is the best at his position: the next tier is his to take
	var gap_score: float = clampf(50.0 + 3.5 * gap, 0.0, 100.0)
	var perf: float = recent_perf(rec)
	var capital: float = float(CAPITAL_SCORE.get(int(rec.draft.get("round", 0)), 15.0))
	var score: float = 0.45 * gap_score + 0.25 * perf + 0.15 * rec.scheme_mastery + 0.10 * rec.coach_trust + 0.05 * capital
	return {"score": score, "gap": gap, "ahead_name": ahead_name, "parts": {"gap_score": gap_score, "perf": perf, "mastery": rec.scheme_mastery, "trust": rec.coach_trust, "capital": capital}}


## Applies the weekly evaluation. Returns {changed, from, to, text, score}.
static func weekly(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> Dictionary:
	var p: Dictionary = Practice.prep_of(rec)
	p["tier_weeks"] = int(p["tier_weeks"]) + 1
	var ev: Dictionary = evaluate(rec, book, roster)
	var score: float = float(ev["score"])
	var tier: String = rec.squad_tier if TIERS.has(rec.squad_tier) else "practice_squad"
	var idx: int = tier_index(tier)
	var target: int = idx
	if int(p["tier_weeks"]) >= MIN_WEEKS:
		if idx < TIERS.size() - 1 and score >= float(UP[tier]) and float(ev["gap"]) >= float(MAX_GAP[TIERS[idx + 1]]):
			target = idx + 1
		elif idx > 0 and score < float(DOWN[tier]):
			target = idx - 1
	if target == idx:
		return {"changed": false, "from": tier, "to": tier, "text": "", "score": score}
	return move_to(rec, book, roster, TIERS[target], score)


## Puts him in a tier: roster spot, depth chart and a news line.
static func move_to(rec: PlayerRecord, book: Dictionary, roster: TeamRoster, new_tier: String, score: float = 0.0) -> Dictionary:
	var old: String = rec.squad_tier
	var team: String = roster.display_name()
	var text: String = ""
	var p: Dictionary = Practice.prep_of(rec)
	p["tier_weeks"] = 0
	if new_tier == "practice_squad":
		_to_practice(rec, book, roster)
		text = "%s move you back to the practice squad." % team
	else:
		if old == "practice_squad" or rec.status != "active":
			_to_active(rec, book, roster)
		match new_tier:
			"backup":
				text = ("%s sign you from the practice squad to the active roster." % team) if old == "practice_squad" else "%s move you down to a backup role." % team
			"role":
				text = ("%s give you a role in their packages." % team) if tier_index(old) < tier_index("role") else "%s cut your role back to depth." % team
			"starter":
				text = "%s name you the starter at %s." % [team, Slots.label(rec.slot) if rec.slot != "" else DepthRules.detail_of(rec)]
	rec.squad_tier = new_tier
	apply_depth(rec, book, roster)
	return {"changed": true, "from": old, "to": new_tier, "text": text, "score": score}


## The depth chart follows his tier: a starter is pinned in his slot, anyone else is kept out of the starting slots.
static func apply_depth(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> void:
	var tier: String = rec.squad_tier
	roster.benched.erase(rec.id)
	roster.rank_hint.erase(rec.id)
	for s in roster.pinned.keys():
		if roster.pinned[s] == rec.id:
			roster.pinned.erase(s)
	if rec.status == "active":
		if tier == "starter":
			var slot: String = _home_slot(rec)
			if slot != "":
				roster.pinned[slot] = rec.id
		elif tier == "role":
			var rs: String = _role_slot(rec)
			if rs != "":
				roster.pinned[rs] = rec.id          # a package slot (TE2, CB3, FB...)
			else:
				roster.benched.append(rec.id)       # first man off the bench
				roster.rank_hint[rec.id] = 0
		else:
			roster.benched.append(rec.id)
			roster.rank_hint[rec.id] = 2 if rec.position == "DL" else 1   # a backup is the second man off the bench (third on the line, which rotates a lot)
	roster.auto_depth(book)
	var held: String = ""
	for s2 in roster.depth:
		if roster.depth[s2] == rec.id:
			held = String(s2)
	rec.slot = held if held != "" else _home_slot(rec)
	rec.squad_tier = tier    # auto_depth labels everyone by slot; the coaches' decision on the user stands


static func _natural(rec: PlayerRecord, slot: String) -> bool:
	return DepthRules.SLOTS.has(slot) and int(DepthRules.SLOTS[slot]["prefer"].get(DepthRules.detail_of(rec), 1)) == 0


## The starting slot he plays: the one he chose at creation if it is a starting slot for his position, else the first natural one.
static func _home_slot(rec: PlayerRecord) -> String:
	if rec.home_slot != "" and _natural(rec, rec.home_slot) and DepthRules.BASE_SLOTS.has(rec.home_slot):
		return rec.home_slot
	for s in DepthRules.FILL_ORDER:
		if _natural(rec, String(s)) and DepthRules.BASE_SLOTS.has(s):
			return String(s)
	for s2 in DepthRules.FILL_ORDER:
		if _natural(rec, String(s2)):
			return String(s2)
	return ""


## A package slot (not one of the 22 base slots) a role player can fill: TE2, TE3, CB3, CB4, FB. "" when his position has none.
static func _role_slot(rec: PlayerRecord) -> String:
	for s in DepthRules.FILL_ORDER:
		if _natural(rec, String(s)) and not DepthRules.BASE_SLOTS.has(s):
			return String(s)
	return ""


static func _to_active(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> void:
	roster.practice_ids.erase(rec.id)
	roster.active_ids.erase(rec.id)
	roster.active_ids.append(rec.id)
	rec.status = "active"
	if roster.active_ids.size() > 53:
		# the weakest active player who is not him, not a starter and not pinned goes to the practice squad
		var worst: PlayerRecord = null
		var worst_v: float = 1e9
		for id in roster.active_ids:
			if id == rec.id or roster.depth.values().has(id):
				continue
			var o: PlayerRecord = book[id]
			var v: float = TeamRoster.keep_value(o)
			if v < worst_v:
				worst_v = v
				worst = o
		if worst != null:
			roster.active_ids.erase(worst.id)
			worst.status = "practice_squad"
			roster.practice_ids.append(worst.id)


static func _to_practice(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> void:
	roster.active_ids.erase(rec.id)
	roster.practice_ids.erase(rec.id)
	roster.practice_ids.append(rec.id)
	rec.status = "practice_squad"
	rec.slot = ""
	roster.benched.erase(rec.id)
	for s in roster.pinned.keys():
		if roster.pinned[s] == rec.id:
			roster.pinned.erase(s)
	if roster.practice_ids.size() > 16:
		# the best practice squad player who is not him joins the active roster; the worst leaves
		var worst: PlayerRecord = null
		var worst_v: float = 1e9
		for id in roster.practice_ids:
			if id == rec.id:
				continue
			var o: PlayerRecord = book[id]
			var v: float = TeamRoster.keep_value(o)
			if v < worst_v:
				worst_v = v
				worst = o
		if worst != null:
			roster.practice_ids.erase(worst.id)
			worst.status = "free_agent"
			worst.team_id = ""
	roster.auto_depth(book)


## The first tier assignment at the end of camp, from the same evaluation (no minimum weeks).
static func preseason(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> Dictionary:
	var ev: Dictionary = evaluate(rec, book, roster)
	var gap: float = float(ev["gap"])
	var score: float = float(ev["score"])
	var tier: String = "practice_squad"
	if score >= float(UP["role"]) - 4.0 and gap >= float(MAX_GAP["starter"]):
		tier = "starter"
	elif score >= float(UP["backup"]) - 4.0 and gap >= float(MAX_GAP["role"]):
		tier = "role"
	elif score >= float(UP["practice_squad"]) - 4.0 and gap >= float(MAX_GAP["backup"]):
		tier = "backup"
	var r: Dictionary = move_to(rec, book, roster, tier, score)
	r["changed"] = true
	return r
