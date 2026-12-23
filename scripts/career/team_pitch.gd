class_name TeamPitch
extends RefCounted
## What a free agent needs to know about a team that wants him: how good it is and how it did, what its GM is building (win now or a rebuild),
## its stars and how long they are signed, its coaches, its cap room, and the competition at his own position.

const PHILOSOPHY: Dictionary = {
	"win_now": {"label": "WIN NOW", "text": "pays picks for veterans and wants to win this year"},
	"balanced": {"label": "BALANCED", "text": "builds through both the draft and veterans"},
	"rebuild": {"label": "REBUILDING", "text": "sells veterans, collects picks and builds around young players"},
}


static func _years_text(rec: PlayerRecord) -> String:
	var y: int = int(rec.contract.get("years", 0))
	return "%d yr%s left, %s a year" % [y, "" if y == 1 else "s", Contracts.money(int(rec.contract.get("salary_k", 0)))]


## Everything about `tid` for the free-agent card. `user` is the free agent, `offer` the team's offer ({salary_k, years, tier}).
static func build(st: CareerState, tid: String, user: PlayerRecord, offer: Dictionary) -> Dictionary:
	var r: TeamRoster = st.rosters[tid]
	var rt: Dictionary = MatchupPreview.league_ratings(st)[tid]
	var gm: Dictionary = GeneralManager.of(st, tid)
	var phil: Dictionary = PHILOSOPHY.get(GeneralManager.mode(gm), PHILOSOPHY["balanced"])      # the window he declared this season
	var year: int = st.calendar.year()
	# last season
	var last_rec: String = "no record"
	var last_pct: float = -1.0
	var sd: Dictionary = st.standings.get(str(year - 1), {})
	var champion: bool = false
	if not sd.is_empty():
		var s: Standings = Standings.from_dict(sd)
		last_rec = s.record_text(tid)
		last_pct = s.win_pct(tid)
	if not st.history.is_empty() and String((st.history[st.history.size() - 1] as Dictionary).get("champion", "")) == tid:
		champion = true
	var recs: Array = gm.get("records", [])
	var trend: String = ""
	if recs.size() >= 2:
		var d: float = float(recs[recs.size() - 1]) - float(recs[recs.size() - 2])
		trend = "improving" if d > 0.08 else ("declining" if d < -0.08 else "steady")
	# stars: the five best players, with their contracts
	var rows: Array = []
	var age_sum: float = 0.0
	var age_n: int = 0
	for id in r.active_ids:
		var p: PlayerRecord = st.players[id]
		rows.append([CareerProgression.overall(p), p])
		if r.depth.values().has(id):
			age_sum += float(p.age)
			age_n += 1
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var stars: Array = []
	for i in mini(5, rows.size()):
		var p2: PlayerRecord = rows[i][1]
		stars.append({"name": p2.name, "pos": DepthRules.detail_of(p2), "ovr": roundi(float(rows[i][0])), "age": p2.age, "contract": _years_text(p2)})
	# the competition at his position
	var det: String = DepthRules.detail_of(user)
	var peers: Array = []
	for id2 in r.active_ids:
		var q: PlayerRecord = st.players[id2]
		if id2 != user.id and DepthRules.detail_of(q) == det:
			peers.append([CareerProgression.overall(q), q])
	peers.sort_custom(func(a, b): return a[0] > b[0])
	var mine: float = CareerProgression.overall(user)
	var rank: int = 1
	for pr in peers:
		if float(pr[0]) > mine:
			rank += 1
	var ahead: Array = []
	for k in mini(3, peers.size()):
		var q2: PlayerRecord = peers[k][1]
		ahead.append({"name": q2.name, "ovr": roundi(float(peers[k][0])), "age": q2.age, "contract": _years_text(q2), "starter": r.depth.values().has(q2.id)})
	var co: Dictionary = r.coordinators
	var payroll_after: int = Contracts.payroll_k(st, tid) + int(offer.get("salary_k", 0))
	return {
		"id": tid, "rating": roundf(float(rt["overall"])), "rank": int(rt["rank"]), "off": roundf((float(rt["off_run"]) + float(rt["off_pass"])) / 2.0), "def": roundf((float(rt["def_run"]) + float(rt["def_pass"])) / 2.0),
		"last_record": last_rec, "last_pct": last_pct, "champion": champion,
		"gm": String(gm.get("name", "?")), "gm_since": int(gm.get("since", 0)), "mode": String(phil["label"]), "mode_text": String(phil["text"]), "trend": trend,
		"hc": String(co.get("head_coach", "?")), "oc": String((co.get("oc", {}) as Dictionary).get("name", "?")), "oc_rating": int((co.get("oc", {}) as Dictionary).get("play_calling", 0)),
		"oc_title": String((co.get("oc", {}) as Dictionary).get("title", "OC")), "dc_title": String((co.get("dc", {}) as Dictionary).get("title", "DC")),
		"dc": String((co.get("dc", {}) as Dictionary).get("name", "?")), "dc_rating": int((co.get("dc", {}) as Dictionary).get("play_calling", 0)),
		"st": String((co.get("st", {}) as Dictionary).get("name", "?")), "st_rating": int((co.get("st", {}) as Dictionary).get("play_calling", 0)),
		"style": String(r.style), "cap_space": Contracts.cap_k(year) - payroll_after, "avg_age": (age_sum / float(maxi(age_n, 1))),
		"stars": stars, "position": det, "my_rank": rank, "peers_n": peers.size() + 1, "ahead": ahead,
	}
