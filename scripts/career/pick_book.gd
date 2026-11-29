class_name PickBook
extends RefCounted
## Who owns which draft pick. Every team has one pick in each of the 7 rounds of every draft (224 picks, as many as the draft has);
## picks can be traded for the draft of the coming season and the two after it. st.picks = [{season, round, orig, owner}].
## The draft of season S is run by CareerOffseason at the start of season S (its order is the reverse of the last season's standings).

const ROUNDS: int = 7
const HORIZON: int = 3       # drafts on the books at any time: the next one and the two after it


## The season of the last draft already held (or being run by the user's own DraftEngine).
static func last_draft_season(st: CareerState) -> int:
	if not st.settings.has("last_draft"):
		var y: int = st.calendar.year()
		if st.calendar.in_intro:
			st.settings["last_draft"] = y
		elif st.calendar.is_phase("season_review") or st.calendar.is_phase("ai_draft"):
			st.settings["last_draft"] = y - 1
		else:
			st.settings["last_draft"] = y
	return int(st.settings["last_draft"])


static func key_of(season: int, round_no: int, orig: String) -> String:
	return "%d|%d|%s" % [season, round_no, orig]


## Makes sure every team has its picks for the drafts of the next HORIZON seasons (and none of past ones).
static func ensure(st: CareerState) -> bool:
	var last: int = last_draft_season(st)
	var changed: bool = false
	var have: Dictionary = {}
	var keep: Array = []
	for p in st.picks:
		if int(p["season"]) > last:
			keep.append(p)
			have[key_of(int(p["season"]), int(p["round"]), String(p["orig"]))] = true
		else:
			changed = true
	st.picks = keep
	var tids: Array = st.rosters.keys()
	tids.sort()
	for s in range(last + 1, last + 1 + HORIZON):
		for r in range(1, ROUNDS + 1):
			for tid in tids:
				if not have.has(key_of(s, r, String(tid))):
					st.picks.append({"season": s, "round": r, "orig": String(tid), "owner": String(tid)})
					changed = true
	return changed


static func owned(st: CareerState, tid: String) -> Array:
	var out: Array = []
	for p in st.picks:
		if String(p["owner"]) == tid:
			out.append(p)
	out.sort_custom(func(a, b): return int(a["season"]) * 100 + int(a["round"]) < int(b["season"]) * 100 + int(b["round"]))
	return out


static func find(st: CareerState, season: int, round_no: int, orig: String) -> Dictionary:
	for p in st.picks:
		if int(p["season"]) == season and int(p["round"]) == round_no and String(p["orig"]) == orig:
			return p
	return {}


## "2028 round 2 (from NYG)" / "2028 round 2"
static func label(st: CareerState, p: Dictionary, owner_view: String = "") -> String:
	var t: String = "%d round %d" % [int(p["season"]), int(p["round"])]
	if String(p["orig"]) != String(p["owner"]) and (owner_view == "" or String(p["orig"]) != owner_view):
		t += " (from %s)" % String(p["orig"])
	return t


## The order of a season's draft: worst record first (the reverse of the last season's standings; by team rating when there are none).
static func draft_order(st: CareerState, season: int) -> Array:
	var tids: Array = st.rosters.keys()
	tids.sort()
	var rows: Array = []
	var sd: Dictionary = st.standings.get(str(season - 1), {})
	if not sd.is_empty():
		var s: Standings = Standings.from_dict(sd)
		for tid in tids:
			rows.append([s.win_pct(String(tid)), tid])
	else:
		for tid2 in tids:
			rows.append([float((st.rosters[tid2] as TeamRoster).build_engine_team(st.players).ratings()["overall"]) / 100.0, tid2])
	rows.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else String(a[1]) < String(b[1]))
	return rows.map(func(r): return String(r[1]))


## Every pick of a season's draft in order: [{round, pick (in the round), overall, orig, owner}].
static func draft_slots(st: CareerState, season: int) -> Array:
	var order: Array = draft_order(st, season)
	var out: Array = []
	for r in range(1, ROUNDS + 1):
		for i in order.size():
			var p: Dictionary = find(st, season, r, String(order[i]))
			var owner: String = String(p["owner"]) if not p.is_empty() else String(order[i])
			out.append({"round": r, "pick": i + 1, "overall": (r - 1) * order.size() + i + 1, "orig": String(order[i]), "owner": owner})
	return out


## The draft of `season` has been held: its picks are gone and the next season's picks are created.
static func draft_held(st: CareerState, season: int) -> void:
	st.settings["last_draft"] = season
	ensure(st)
