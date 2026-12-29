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
## How far below the man he has to beat (overall points) a player may still be given the tier. Starting needs to be at least as good as the
## weakest man who would start at his spot; a role (a package slot or the first off the bench) may be a little behind.
const MAX_GAP: Dictionary = {"backup": -30.0, "role": -2.0, "starter": 0.0}
## Below this gap he loses the tier he holds (immediately, no minimum weeks): a starter clearly behind the man who should start, a role
## player clearly behind the men who fill the packages.
const LOSE_GAP: Dictionary = {"starter": -2.5, "role": -6.0}
const CAPITAL_SCORE: Dictionary = {1: 100.0, 2: 80.0, 3: 65.0, 4: 50.0, 5: 40.0, 6: 30.0, 7: 25.0, 0: 15.0}


static func tier_index(t: String) -> int:
	return TIERS.find(t)


## The finer-position mates he competes with: the other active players at his spot, best first. A nickel competes for the slot with
## every corner who is not starting outside, all rated as nickels.
static func rivals(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> Array:
	var det: String = DepthRules.detail_of(rec)
	var outside: Array = [roster.depth.get("CB_L", ""), roster.depth.get("CB_R", "")] if det == "NB" else []
	var out: Array = []
	for id in roster.active_ids:
		if id == rec.id:
			continue
		var other: PlayerRecord = book[id]
		var od: String = DepthRules.detail_of(other)
		if det == "NB":
			if (od != "NB" and od != "CB") or outside.has(id):
				continue
		elif od != det:
			continue      # his competition is the men at his own spot: a defensive end is not measured against the tackles
		out.append(other)
	out.sort_custom(func(x, y): return rating_vs(rec, x) > rating_vs(rec, y))
	return out


## A rival's rating as the coaches compare him with `rec`: his overall at rec's spot (a corner competing for the nickel spot is rated
## as a nickel), else his own overall.
static func rating_vs(rec: PlayerRecord, other: PlayerRecord) -> float:
	if DepthRules.detail_of(rec) == "NB" and other.id != rec.id:
		return DepthRules.overall_at(other.stats, "NB")
	return CareerProgression.overall(other)


## How many starting slots (k) and package slots (m: TE2, TE3, CB3, CB4, FB) a finer position has.
static func slot_counts(det: String) -> Vector2i:
	if det == "NB":
		return Vector2i(1, 1)      # a nickel starts in the slot (CB3) and backs up the dime (CB4); he may also start outside, on his stats
	var k: int = 0
	var m: int = 0
	for s in DepthRules.SLOTS:
		if int(DepthRules.SLOTS[s]["prefer"].get(det, 1)) != 0:
			continue
		if DepthRules.BASE_SLOTS.has(s):
			k += 1
		else:
			m += 1
	return Vector2i(maxi(k, 1), m)


## The man he has to beat to hold `tier` at his spot, or null when he would hold it anyway (not enough rivals). A starter has to
## beat the weakest man who would start (the k-th best of the others), a role player the weakest man of the packages, a backup the
## men who dress.
static func rival_for(rec: PlayerRecord, book: Dictionary, roster: TeamRoster, tier: String) -> PlayerRecord:
	var rv: Array = rivals(rec, book, roster)
	var kn: Vector2i = slot_counts(DepthRules.detail_of(rec))
	var idx: int = kn.x - 1
	if tier == "role":
		idx = kn.x + maxi(kn.y, 1) - 1
	elif tier == "backup":
		idx = kn.x + maxi(kn.y, 1) + 1
	return rv[idx] if idx < rv.size() else null


## The man ahead of him for his next tier up (a starter: the man he would have to hold off).
static func ahead(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> PlayerRecord:
	var idx: int = tier_index(rec.squad_tier if TIERS.has(rec.squad_tier) else "practice_squad")
	var target: String = TIERS[mini(idx + 1, TIERS.size() - 1)]
	return rival_for(rec, book, roster, target)


## His overall minus the overall of the man he has to beat for `tier` (+8 when nobody stands in the way).
static func gap_for(rec: PlayerRecord, book: Dictionary, roster: TeamRoster, tier: String) -> float:
	var r: PlayerRecord = rival_for(rec, book, roster, tier)
	return 8.0 if r == null else CareerProgression.overall(rec) - rating_vs(rec, r)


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


## {score, gap, parts{...}, ahead_name}. `tier` is the tier the gap is measured for (default: the next one up).
static func evaluate(rec: PlayerRecord, book: Dictionary, roster: TeamRoster, tier: String = "") -> Dictionary:
	var other: PlayerRecord
	if tier == "":
		other = ahead(rec, book, roster)
		var idx0: int = tier_index(rec.squad_tier if TIERS.has(rec.squad_tier) else "practice_squad")
		tier = TIERS[mini(idx0 + 1, TIERS.size() - 1)]
	else:
		other = rival_for(rec, book, roster, tier)
	var my_o: float = CareerProgression.overall(rec)
	var gap: float = 8.0 if other == null else my_o - rating_vs(rec, other)
	var ahead_name: String = other.name if (other != null and gap < 0.0) else ""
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
	if LOSE_GAP.has(tier) and gap_for(rec, book, roster, tier) < float(LOSE_GAP[tier]):
		target = idx - 1          # clearly behind the man who should hold the tier: no waiting
	elif int(p["tier_weeks"]) >= MIN_WEEKS:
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
	rec.squad_tier = new_tier
	apply_depth(rec, book, roster)
	if new_tier == "starter":
		# after the depth chart moves him: rec.slot is then his new starting slot, not the package slot he held (CB4, TE2...)
		text = "%s name you the starter at %s." % [team, Slots.label(rec.slot) if rec.slot != "" else DepthRules.detail_of(rec)]
	return {"changed": true, "from": old, "to": new_tier, "text": text, "score": score}


## A tier he does not earn is never kept: a starter clearly behind the man who should start (a better player signed, a trade) is a role
## player, a role player clearly behind the packages' men a backup. (Only the active roster: the practice squad has no depth chart.)
static func settle_tier(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> void:
	if rec.status != "active":
		return
	for _i in 2:
		var t: String = rec.squad_tier
		if LOSE_GAP.has(t) and gap_for(rec, book, roster, t) < float(LOSE_GAP[t]):
			rec.squad_tier = TIERS[tier_index(t) - 1]


## The depth chart follows his tier: a starter is pinned in his slot, anyone else is kept out of the starting slots.
static func apply_depth(rec: PlayerRecord, book: Dictionary, roster: TeamRoster) -> void:
	settle_tier(rec, book, roster)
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
			var rs: String = _role_slot(rec, book, roster)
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
## A nickel's starting slot is the nickel spot (CB3).
static func _home_slot(rec: PlayerRecord) -> String:
	if DepthRules.detail_of(rec) == "NB":
		return "CB3"
	if rec.home_slot != "" and _natural(rec, rec.home_slot) and DepthRules.BASE_SLOTS.has(rec.home_slot):
		return rec.home_slot
	for s in DepthRules.FILL_ORDER:
		if _natural(rec, String(s)) and DepthRules.BASE_SLOTS.has(s):
			return String(s)
	for s2 in DepthRules.FILL_ORDER:
		if _natural(rec, String(s2)):
			return String(s2)
	return ""


## The package slot (not one of the 22 base slots: TE2, TE3, CB3, CB4, FB) a role player earns: the n-th one when n men at his spot beat the
## starters and the packages ahead of him. "" when his position has none or he is behind all of them.
static func _role_slot(rec: PlayerRecord, book: Dictionary = {}, roster: TeamRoster = null) -> String:
	var slots: Array = []
	for s in DepthRules.FILL_ORDER:
		if _natural(rec, String(s)) and not DepthRules.BASE_SLOTS.has(s) and not (DepthRules.detail_of(rec) == "NB" and String(s) == "CB3"):
			slots.append(String(s))
	if slots.is_empty():
		return ""
	if roster == null:
		return String(slots[0])
	var better: int = 0
	var my_o: float = CareerProgression.overall(rec)
	for o in rivals(rec, book, roster):
		if rating_vs(rec, o) > my_o:
			better += 1
	var idx: int = better - slot_counts(DepthRules.detail_of(rec)).x
	if idx < 0:
		idx = 0
	return String(slots[idx]) if idx < slots.size() else ""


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
	var tier: String = "practice_squad"
	var score: float = 0.0
	for t in ["starter", "role", "backup"]:
		var ev: Dictionary = evaluate(rec, book, roster, String(t))
		var up_key: String = {"starter": "role", "role": "backup", "backup": "practice_squad"}[t]
		if float(ev["score"]) >= float(UP[up_key]) - 4.0 and float(ev["gap"]) >= float(MAX_GAP[t]):
			tier = String(t)
			score = float(ev["score"])
			break
	var r: Dictionary = move_to(rec, book, roster, tier, score)
	r["changed"] = true
	return r
