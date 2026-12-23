class_name DraftEngine
extends RefCounted
## The draft. A class of prospects (with combine results and a draft stock), an order of teams, seven rounds. Each AI team picks
## the best available prospect, blending his stock with what the team needs at his position, plus a little luck. The user's
## player is one of the prospects and is picked the same way. After the last round the rookies join their teams (RookieStatus).

const CLASS_SIZE_MINI: int = 120
const ROUNDS: int = 7

var year: int = 2026
var rounds: int = ROUNDS
var order: Array = []           # team ids, the order of every round
var class_ids: Array = []       # every prospect id in the class
var picks: Array = []           # [{round, pick, overall, team, id}] made so far
var done: bool = false
var rookies: Dictionary = {}    # team id -> {player id -> {mode, tier, eval, gap, round, pick}}
var undrafted: Array = []
var user_id: String = ""
var _book: Dictionary
var _rosters: Dictionary
var _taken: Dictionary = {}
var _bars: Dictionary = {}       # detail -> what a good starter is there (DraftNeed.bars), computed at the first pick
var modes: Dictionary = {}       # team id -> its GM's window (GeneralManager.modes): how it weighs need and readiness (TalentFlow.WINDOW_DRAFT)


func _init(book: Dictionary = {}, rosters: Dictionary = {}, draft_year: int = 2026) -> void:
	_book = book
	_rosters = rosters
	year = draft_year


# ------------------------------------------------------------------ the class

## Generates the prospects (with combine and stock) and adds them to `book`. Returns their ids.
## `new_id` is a Callable returning a fresh player id.
static func generate_class(book: Dictionary, year: int, size: int, rng: RandomNumberGenerator, new_id: Callable) -> Array:
	var names_used: Dictionary = {}
	for id in book:
		names_used[(book[id] as PlayerRecord).name] = true
	var ids: Array = []
	var total_target: float = 0.0
	for d in TalentFlow.TARGETS:
		total_target += float(TalentFlow.TARGETS[d])
	for d2 in TalentFlow.TARGETS:
		var n: int = roundi(float(TalentFlow.TARGETS[d2]) / total_target * float(size))
		for i in n:
			var rec: PlayerRecord = PlayerFactory.generate_prospect(String(new_id.call()), String(TalentFlow.POSITION_OF[d2]), String(d2), year, rng, names_used)
			Combine.run_ai(rec, rng)
			rec.combine["stock"] = Combine.stock(rec)
			book[rec.id] = rec
			ids.append(rec.id)
	return ids


## Gives a prospect (the user's player) a combine-ready body and scouting noise; returns nothing.
static func prepare_user(rec: PlayerRecord, rng: RandomNumberGenerator) -> void:
	rec.combine = {"scout_noise": CareerJson.q(rng.randfn(0.0, float(Combine.data()["stock"]["scout_noise"])), 1)}


## Weakest teams pick first: the order of one round, by overall rating with some noise.
static func order_by_strength(book: Dictionary, rosters: Dictionary, rng: RandomNumberGenerator) -> Array:
	var rows: Array = []
	for tid in rosters:
		var t: Team = (rosters[tid] as TeamRoster).build_engine_team(book)
		rows.append([float(t.ratings()["overall"]) + rng.randfn(0.0, 1.5), tid])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	return rows.map(func(r): return r[1])


# ------------------------------------------------------------------- the picks

func total_picks() -> int:
	return order.size() * rounds


func current_team() -> String:
	return String(order[picks.size() % order.size()])


func available() -> Array:
	var out: Array = []
	for id in class_ids:
		if not _taken.has(id):
			out.append(id)
	out.sort_custom(func(a, b): return float((_book[a] as PlayerRecord).combine["stock"]) > float((_book[b] as PlayerRecord).combine["stock"]))
	return out


## What a team would take now: stock plus positional value and need (DraftNeed) plus a little luck, among the best 40 on the board.
func ai_choice(team_id: String, rng: RandomNumberGenerator) -> String:
	var roster: TeamRoster = _rosters[team_id]
	var counts: Dictionary = TalentFlow._counts(_book, roster)
	if _bars.is_empty():
		_bars = DraftNeed.bars(_book, _rosters)
	var took: Dictionary = {}          # finer position -> picks this team has made at it in this draft
	var took_r1: Dictionary = {}
	for pk in picks:
		if String(pk["team"]) == team_id:
			var pd: String = DepthRules.detail_of(_book[pk["id"]])
			took[pd] = int(took.get(pd, 0)) + 1
			if int(pk["round"]) == 1:
				took_r1[TalentFlow.POSITION_OF[pd]] = true
	var cur_round: int = picks.size() / maxi(order.size(), 1) + 1
	var best_id: String = ""
	var best: float = -1e9
	var taste: Dictionary = TalentFlow.WINDOW_DRAFT.get(String(modes.get(team_id, "balanced")), TalentFlow.WINDOW_DRAFT["balanced"])
	var avail: Array = available()
	for i in mini(40, avail.size()):
		var rec: PlayerRecord = _book[avail[i]]
		var det: String = DepthRules.detail_of(rec)
		var nd: float = DraftNeed.need(roster, _book, det, float(_bars.get(det, 70.0)), int(counts.get(det, 0)) + int(took.get(det, 0)), int(took.get(det, 0)))
		if cur_round == 1 and took_r1.has(TalentFlow.POSITION_OF[det]) and nd < 0.8:
			continue
		var s: float = float(rec.combine["stock"]) + float(DraftNeed.PREMIUM.get(det, 0.0)) + float(DraftNeed.NEED_WEIGHT.get(det, 0.0)) * nd * float(taste["need"]) + rng.randfn(0.0, 1.5)
		s += (TalentFlow._value_for(rec, float(taste["now"])) - TalentFlow._value(rec))      # a team going for it likes the ready man, a rebuild the upside
		if s > best:
			best = s
			best_id = String(avail[i])
	if best_id == "" and not avail.is_empty():
		best_id = String(avail[0])
	return best_id


## Makes the next pick for the team on the clock. Returns the pick record.
func pick_next(rng: RandomNumberGenerator) -> Dictionary:
	var tid: String = current_team()
	var id: String = ai_choice(tid, rng)
	var n: int = picks.size()
	var pk: Dictionary = {"round": n / order.size() + 1, "pick": n % order.size() + 1, "overall": n + 1, "team": tid, "id": id}
	picks.append(pk)
	_taken[id] = true
	var rec: PlayerRecord = _book[id]
	rec.draft = {"season": year, "round": int(pk["round"]), "pick": int(pk["overall"]), "team": tid, "undrafted": false}
	return pk


## Runs the remaining picks (stops after `limit` picks if given; <0 = all). Finishes the draft when the last round is done.
func run(rng: RandomNumberGenerator, limit: int = -1) -> void:
	var n: int = 0
	while picks.size() < total_picks() and (limit < 0 or n < limit):
		pick_next(rng)
		n += 1
	if picks.size() >= total_picks() and not done:
		finish(rng)


## After the last pick: the rookies join their teams; the undrafted user player (if he is) signs with the team that needs him most.
func finish(rng: RandomNumberGenerator) -> void:
	done = true
	for pk in picks:
		var rec: PlayerRecord = _book[pk["id"]]
		var roster: TeamRoster = _rosters[pk["team"]]
		var ev: Dictionary = RookieStatus.evaluate(rec, roster, _book, int(pk["round"]), int(pk["pick"]))
		_sign(rec, roster, int(pk["round"]), ev, int(pk["overall"]))
	for id in class_ids:
		if not _taken.has(id):
			undrafted.append(id)
			var rec2: PlayerRecord = _book[id]
			rec2.draft = {"season": year, "round": 0, "pick": 0, "team": "", "undrafted": true}
			if id == user_id:
				var team_id: String = _best_fit_team(rec2, rng)
				var ev2: Dictionary = RookieStatus.evaluate(rec2, _rosters[team_id], _book, 0, 0)
				ev2["mode"] = "practice_squad"
				ev2["tier"] = "practice_squad" if float(ev2["eval"]) < float(RookieStatus.TIER_THRESHOLDS["backup"]) + 6.0 else "backup"
				rec2.draft["team"] = team_id
				_sign(rec2, _rosters[team_id], 0, ev2, 0)
			else:
				rec2.status = "free_agent"
	for tid in _rosters:
		var rk: Dictionary = rookies.get(tid, {})
		RookieStatus.finalize(_rosters[tid], _book, rk)


func _sign(rec: PlayerRecord, roster: TeamRoster, round_no: int, ev: Dictionary, overall_pick: int) -> void:
	var used: Dictionary = {}
	for pid in roster.active_ids + roster.practice_ids:
		used[(_book[pid] as PlayerRecord).number] = true
	if rec.number <= 0 or used.has(rec.number):
		rec.number = PlayerFactory.free_number(rec.position, used, RandomNumberGenerator.new())
	rec.team_id = roster.team_id
	rec.contract = RookieStatus.contract_for(round_no, roster.team_id, overall_pick, year)
	rec.status = "practice_squad" if String(ev["mode"]) == "practice_squad" else "active"
	roster.practice_ids.append(rec.id)    # finalize() moves it to the right list
	if not rookies.has(roster.team_id):
		rookies[roster.team_id] = {}
	rookies[roster.team_id][rec.id] = {"mode": String(ev["mode"]), "tier": String(ev["tier"]), "eval": float(ev["eval"]), "gap": float(ev["gap"]), "round": round_no, "pick": overall_pick}
	if rec.id == user_id and String(ev["tier"]) == "starter" and rec.slot != "":
		roster.pinned[rec.slot] = rec.id


func _best_fit_team(rec: PlayerRecord, rng: RandomNumberGenerator) -> String:
	var det: String = DepthRules.detail_of(rec)
	var best: String = ""
	var best_s: float = -1e9
	for tid in _rosters:
		var s: float = -RookieStatus.weakest_starter(_rosters[tid], _book, det) * 0.2 + rng.randf()
		var counts: Dictionary = TalentFlow._counts(_book, _rosters[tid])
		s += float(int(TalentFlow.TARGETS.get(det, 0)) - int(counts.get(det, 0)))
		if s > best_s:
			best_s = s
			best = String(tid)
	return best


func to_dict() -> Dictionary:
	return {"year": year, "rounds": rounds, "order": order.duplicate(), "class": class_ids.duplicate(), "picks": picks.duplicate(true), "done": done,
			"user_id": user_id, "undrafted": undrafted.duplicate()}


static func from_dict(d: Dictionary, book: Dictionary, rosters: Dictionary) -> DraftEngine:
	var e := DraftEngine.new(book, rosters, int(d.get("year", 2026)))
	e.rounds = int(d.get("rounds", ROUNDS))
	e.order = (d.get("order", []) as Array).duplicate()
	e.class_ids = (d.get("class", []) as Array).duplicate()
	e.picks = CareerJson.ints(d.get("picks", []))
	e.done = bool(d.get("done", false))
	e.user_id = String(d.get("user_id", ""))
	e.undrafted = (d.get("undrafted", []) as Array).duplicate()
	for pk in e.picks:
		e._taken[pk["id"]] = true
	return e


## Projected draft position text for a prospect: "Round 1", "Rounds 3-4", "Late round or undrafted".
func projection(id: String) -> Dictionary:
	var rank: int = 1
	var mine: float = float((_book[id] as PlayerRecord).combine["stock"])
	for other in class_ids:
		if other != id and float((_book[other] as PlayerRecord).combine["stock"]) > mine:
			rank += 1
	var per: int = maxi(order.size(), 1)
	var lo: int = clampi(int(ceil(float(maxi(rank - 4, 1)) / float(per))), 1, rounds + 1)
	var hi: int = clampi(int(ceil(float(rank + 4) / float(per))), 1, rounds + 1)
	var text: String
	if lo > rounds:
		text = "Undrafted"
	elif hi > rounds:
		text = "Late rounds or undrafted"
	elif lo == hi:
		text = "Round %d" % lo
	else:
		text = "Rounds %d-%d" % [lo, hi]
	return {"rank": rank, "text": text, "round_lo": lo, "round_hi": hi}
