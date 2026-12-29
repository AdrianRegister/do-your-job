class_name TradeEngine
extends RefCounted
## Trades between the front offices (data/career/trades.json). The user has no say in any of it: if HIS player is traded he is told.
## Each week of the trade window (weeks 1 to the deadline, and a few rounds in the offseason) the GMs look for a player who would
## improve a weak spot; the buying GM builds an offer of picks and surplus players, the selling GM accepts when by HIS own
## valuation (his scouting, his taste, his negotiating) it is enough, and both teams stay under the cap.
## Value is in "trade points" (the draft-pick-chart scale): see player_value() and pick_value().

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = DataLoader.load_json("res://data/career/trades.json")
	return _cfg


static func deadline_week() -> int:
	return int(cfg()["deadline_week"])


# ----------------------------------------------------------------------------------------------------------------- value

static func age_mult(age: int) -> float:
	var am: Dictionary = cfg()["age_mult"]
	if age <= 27:
		return 1.0
	if age >= 36:
		return 0.1
	if age >= 34:
		return 0.18
	return float(am.get(str(mini(age, 33)), 0.28))


## What a player is worth to `gm` (an empty gm = the plain value), in trade points.
static func player_value(st: CareerState, rec: PlayerRecord, market: Dictionary, gm: Dictionary) -> float:
	var c: Dictionary = cfg()
	var m: float = Contracts.market_rating(rec)
	if not gm.is_empty():
		var sd: float = GeneralManager.scout_noise(gm)
		if sd > 0.0:
			var r := RandomNumberGenerator.new()
			r.seed = hash("%s|%s" % [String(gm.get("name", "")), rec.id])      # his misjudgement of this player is stable
			m += r.randfn(0.0, sd)
	# value follows his RATING, steeply: a 93 is worth several times an 81 (a rank among the position's players is flat at the top: an 81 and a 93 both rank in the top 7%)
	var q: float = clampf((m - float(c["rating_floor"])) / (float(c["rating_top"]) - float(c["rating_floor"])), 0.0, 1.0)
	var v: float = float(c["v0"]) * pow(q, float(c["curve"])) * float((c["pos_mult"] as Dictionary).get(Contracts.market_pos(rec), 0.7))
	v *= age_mult(rec.age)
	if not gm.is_empty():
		v *= GeneralManager.age_taste(gm, rec.age)
	if rec.age <= 24:
		v *= 1.0 + 0.04 * float(25 - rec.age)
	var year: int = st.calendar.year()
	var fair: float = Contracts.raw_salary_k(market, rec, year) * float(st.settings.get("salary_scale", 100)) / 100.0
	var sal: float = float(rec.contract.get("salary_k", 0))
	v *= 1.0 + 0.3 * clampf((fair - sal) / maxf(fair, 1.0), -0.5, 0.5)       # a bargain is worth more, an overpaid player less
	if int(rec.contract.get("years", 1)) <= 1:
		v *= 0.85      # a rental
	return v


## Team strength ranks, 0 = the weakest (to project where a pick will fall).
static func strength_ranks(st: CareerState) -> Dictionary:
	var rows: Array = []
	for tid in st.rosters:
		rows.append([float((st.rosters[tid] as TeamRoster).build_engine_team(st.players).ratings()["overall"]), String(tid)])
	rows.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else String(a[1]) < String(b[1]))
	var out: Dictionary = {}
	for i in rows.size():
		out[rows[i][1]] = i
	return out


## What a draft pick is worth. Its slot is projected from its original team's strength (more and more average the further away).
static func pick_value(st: CareerState, p: Dictionary, ranks: Dictionary) -> float:
	var c: Dictionary = cfg()
	var ch: Dictionary = c["pick_chart"]
	var n: int = maxi(st.rosters.size(), 1)
	var next_s: int = PickBook.last_draft_season(st) + 1
	var ahead: int = maxi(int(p["season"]) - next_s, 0)
	var rank: float = float(ranks.get(String(p["orig"]), n / 2))
	var reg: float = clampf(float(c["future_regress"]) * float(ahead + 1), 0.0, 1.0)
	rank = lerpf(rank, float(n - 1) / 2.0, reg)
	var o: float = float((int(p["round"]) - 1) * n) + rank + 1.0
	var v: float = float(ch["top"]) * pow(1.0 + (o - 1.0) / float(ch["a"]), -float(ch["b"]))
	if o > float(ch["tail_from"]):
		v *= pow(float(ch["tail_from"]) / o, float(ch["tail_pow"]))
	return v * pow(1.0 - float(c["future_discount"]), float(ahead))


# ------------------------------------------------------------------------------------------------------------ the window

## One week of the in-season window (weeks 1 to the deadline). Returns the trades made.
static func weekly(st: CareerState, week: int) -> Array:
	if week > deadline_week():
		return []
	return _run(st, 1, 1.0, week)


## The offseason window (after the draft, before the season): several rounds, the front offices are busier.
static func offseason_window(st: CareerState) -> Array:
	return _run(st, int(cfg()["window_rounds"]), float(cfg()["window_attempt_mult"]), 0)


static func _run(st: CareerState, rounds: int, attempt_mult: float, week: int) -> Array:
	var c: Dictionary = cfg()
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("trades|%d|%d|%d" % [st.seed_value, st.calendar.year(), week])
	var ranks: Dictionary = strength_ranks(st)
	for rd in rounds:
		var market: Dictionary = Contracts.build_market(st)
		var tids: Array = st.rosters.keys()
		tids.sort()
		_shuffle(tids, rng)
		for tid in tids:
			var gm: Dictionary = GeneralManager.of(st, String(tid))
			var p: float = (float(c["attempt_base"]) + float(c["attempt_aggression"]) * float(gm.get("aggression", 50)) / 100.0) * attempt_mult
			p *= float((c["window_buy_mult"] as Dictionary).get(GeneralManager.mode(gm), 1.0))      # a team going for it shops more, a rebuild less
			if rng.randf() >= p:
				continue
			if _count_this_season(st, String(tid)) >= int(c["max_trades_per_team_season"]):
				continue
			var tr: Dictionary = _attempt(st, String(tid), market, ranks, rng, week)
			if not tr.is_empty():
				out.append(tr)
	if not out.is_empty():
		InjuryCare.maintain_rosters(st)      # fill and trim the rosters the trades unbalanced
		for t2 in st.rosters:
			(st.rosters[t2] as TeamRoster).auto_depth(st.players)
	return out


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _count_this_season(st: CareerState, tid: String) -> int:
	var n: int = 0
	var y: int = st.calendar.year()
	for t in st.transactions:
		if String(t.get("kind", "")) == "trade" and int(t.get("season", 0)) == y and (String(t["a"]) == tid or String(t["b"]) == tid):
			n += 1
	return n


static func _recently_moved(st: CareerState, id: String, week: int) -> bool:
	var mv: Dictionary = st.settings.get("moved", {})
	if not mv.has(id):
		return false
	var key: int = int(mv[id])
	return key / 100 == st.calendar.year() and absi(week - key % 100) < int(cfg()["cooldown_weeks"])


static func _is_starter(roster: TeamRoster, id: String) -> bool:
	if roster.specials.values().has(id):
		return true          # a team does not pay with its kicker, punter or snapper (and does not trade for them either: see _attempt)
	for slot in roster.depth:
		if roster.depth[slot] == id and DepthRules.BASE_SLOTS.has(slot):
			return true
	return false


## The buyer (`bt`) looks for the player who would help most and tries to pay for him.
static func _attempt(st: CareerState, bt: String, market: Dictionary, ranks: Dictionary, rng: RandomNumberGenerator, week: int) -> Dictionary:
	var c: Dictionary = cfg()
	var year: int = st.calendar.year()
	var cap: int = Contracts.cap_k(year)
	var buyer: TeamRoster = st.rosters[bt]
	var gmb: Dictionary = GeneralManager.of(st, bt)
	var weak: Dictionary = {}
	var cands: Array = []
	var tids: Array = st.rosters.keys()
	tids.sort()
	for stid in tids:
		if stid == bt:
			continue
		var sr: TeamRoster = st.rosters[stid]
		for id in sr.active_ids:
			var x: PlayerRecord = st.players[id]
			if not x.injury.is_empty() or _recently_moved(st, id, week):
				continue
			var det: String = DepthRules.detail_of(x)
			if det == "FB" or DepthRules.SPECIALISTS.has(det):
				continue      # nobody builds a trade around a fullback, a kicker, a punter or a long snapper
			if not _star_for_sale(st, x, String(stid), ranks):
				continue      # a star the front office will not move this year
			if GeneralManager.mode(gmb) == "rebuild" and x.age >= int(c["rebuild_max_buy_age"]):
				continue      # a rebuilding team does not trade for veterans
			if not weak.has(det):
				weak[det] = RookieStatus.weakest_starter(buyer, st.players, det)
			var gain: float = CareerProgression.overall(x) - float(weak[det])
			if gain >= float(c["min_gain"]):
				cands.append([gain * (0.6 + 0.4 * rng.randf()), gain, id, String(stid)])
	if cands.is_empty():
		return {}
	cands.sort_custom(func(a, b): return a[0] > b[0])
	for k in mini(5, cands.size()):
		var tr: Dictionary = _try_deal(st, bt, String(cands[k][3]), String(cands[k][2]), float(cands[k][1]), market, ranks, week, cap)
		if not tr.is_empty():
			return tr
	return {}


## A star (86+) is almost never for sale: each season a small share of them is made available (an aging star, a deal in its last year,
## a rebuilding or builder front office make it likelier), decided once for the whole season so every buyer sees the same answer.
static func _star_for_sale(st: CareerState, x: PlayerRecord, stid: String, ranks: Dictionary) -> bool:
	var c: Dictionary = cfg()
	var o: float = CareerProgression.overall(x)
	if o < float(c["star_floor"]):
		return true
	var p: float = float(c["star_avail"])
	if o >= float(c["star_top_floor"]):
		p *= float(c["star_top_mult"])
	if x.age >= int(c["star_old_age"]):
		p *= float(c["star_old_mult"])
	if int(x.contract.get("years", 2)) <= 1:
		p *= float(c["star_expiring_mult"])
	var sm: String = GeneralManager.mode_of(st, stid)
	if sm == "rebuild":
		p *= float(c["star_builder_mult"])
	elif sm == "win_now":
		p *= float(c["star_win_now_mult"])      # a team going for it keeps its stars
	if int(ranks.get(stid, 16)) < 8:
		p *= float(c["star_rebuild_mult"])
	var r := RandomNumberGenerator.new()
	r.seed = hash("star|%d|%d|%s" % [st.seed_value, st.calendar.year(), x.id])
	return r.randf() < p


static func _try_deal(st: CareerState, bt: String, stid: String, xid: String, gain: float, market: Dictionary, ranks: Dictionary, week: int, cap: int) -> Dictionary:
	var c: Dictionary = cfg()
	var buyer: TeamRoster = st.rosters[bt]
	var seller: TeamRoster = st.rosters[stid]
	var gmb: Dictionary = GeneralManager.of(st, bt)
	var gms: Dictionary = GeneralManager.of(st, stid)
	var x: PlayerRecord = st.players[xid]
	var need_f: float = clampf(0.6 + gain / 12.0, 0.6, 1.6)
	var buyer_val: float = player_value(st, x, market, gmb) * need_f
	var seller_val: float = player_value(st, x, market, gms)
	var margin: float = float(c["seller_margin"])
	if CareerProgression.overall(x) >= float(c["star_floor"]):
		margin += float(c["star_premium"])      # a star who is for sale still costs a premium
	if _is_starter(seller, xid):
		margin += float(c["seller_starter_margin"])
		var same: int = 0
		for oid in seller.active_ids:
			var o: PlayerRecord = st.players[oid]
			if oid != xid and o.position == x.position and o.injury.is_empty():
				same += 1
		if same == 0:
			margin += float(c["seller_only_player_margin"])
		if GeneralManager.mode(gms) == "rebuild" and x.age >= 29:
			margin -= 0.1
		elif GeneralManager.mode(gms) == "win_now":
			margin += 0.1      # a team going for it does not sell the men it needs
	var required: float = seller_val * (1.0 + margin) * (1.0 - GeneralManager.edge(gms, gmb))
	# what the buyer can pay with: picks, and players who are not starters
	var assets: Array = []      # [{kind, ref, sv (seller view), bv (buyer view), sal}]
	for pk in PickBook.owned(st, bt):
		var pv: float = pick_value(st, pk, ranks)
		assets.append({"kind": "pick", "ref": pk, "sv": pv * GeneralManager.pick_taste(gms), "bv": pv * GeneralManager.pick_taste(gmb), "sal": 0})
	for aid in buyer.active_ids:
		var ap: PlayerRecord = st.players[aid]
		if _is_starter(buyer, aid) or not ap.injury.is_empty() or _recently_moved(st, aid, week):
			continue
		var asv: float = player_value(st, ap, market, gms)
		if asv < 25.0:
			continue
		assets.append({"kind": "player", "ref": aid, "sv": asv, "bv": player_value(st, ap, market, gmb), "sal": Contracts.cap_hit_k(ap)})
	if assets.is_empty():
		return {}
	assets.sort_custom(func(a, b): return float(a["sv"]) > float(b["sv"]))
	var chosen: Array = []
	var sum_sv: float = 0.0
	var pool: Array = assets.duplicate()
	while sum_sv < required and chosen.size() < int(c["max_assets"]) and not pool.is_empty():
		var left: float = required - sum_sv
		var pick_i: int = -1
		for i in range(pool.size() - 1, -1, -1):      # the smallest asset that covers what is left
			if float(pool[i]["sv"]) >= left:
				pick_i = i
				break
		if pick_i < 0:
			pick_i = 0      # nothing covers it: the largest, then more
		chosen.append(pool[pick_i])
		sum_sv += float(pool[pick_i]["sv"])
		pool.remove_at(pick_i)
	if sum_sv < required:
		return {}
	var cost_bv: float = 0.0
	for a in chosen:
		cost_bv += float(a["bv"])
	if cost_bv * (1.0 + float(c["buyer_cost_margin"])) > buyer_val * (1.0 + GeneralManager.edge(gmb, gms)):
		return {}      # not worth it to the buyer
	# the cap: both teams must end under it
	var in_b: int = Contracts.cap_hit_k(x)
	var out_b: int = 0
	for a2 in chosen:
		if String(a2["kind"]) == "player":
			out_b += int(a2["sal"])
	if Contracts.payroll_k(st, bt) + in_b - out_b > cap or Contracts.payroll_k(st, stid) - in_b + out_b > cap:
		return {}
	return _execute(st, bt, stid, xid, chosen, week)


static func _execute(st: CareerState, bt: String, stid: String, xid: String, chosen: Array, week: int) -> Dictionary:
	var buyer: TeamRoster = st.rosters[bt]
	var seller: TeamRoster = st.rosters[stid]
	var x: PlayerRecord = st.players[xid]
	var year: int = st.calendar.year()
	var labels: Array = []
	var moved_to_seller: Array = []
	_move_player(st, x, seller, buyer, week)
	for a in chosen:
		if String(a["kind"]) == "pick":
			var pk: Dictionary = a["ref"]
			pk["owner"] = stid
			labels.append(PickBook.label(st, pk, bt))
		else:
			var ap: PlayerRecord = st.players[String(a["ref"])]
			_move_player(st, ap, buyer, seller, week)
			moved_to_seller.append(ap.id)
			labels.append("%s (%s, %d ovr)" % [ap.name, ap.position, roundi(CareerProgression.overall(ap))])
	var gm_b: Dictionary = GeneralManager.of(st, bt)
	var text: String = "%s trade for %s %s (%d ovr, age %d, %s from %s) and send %s." % [buyer.display_name(), x.position, x.name, roundi(CareerProgression.overall(x)), x.age,
			Contracts.describe(x.contract), seller.display_name(), ", ".join(labels)]
	var rec: Dictionary = {"season": year, "week": week, "kind": "trade", "a": bt, "b": stid, "player": xid, "paid": labels, "players_back": moved_to_seller, "text": text}
	st.transactions.append(rec)
	var lim: int = int(cfg()["log_limit"])
	if st.transactions.size() > lim:
		st.transactions = st.transactions.slice(st.transactions.size() - lim)
	st.log_event("trade", text)
	# the user's player was moved: he is told (the UI shows it once)
	var user: PlayerRecord = st.user_player()
	if user != null and (xid == user.id or moved_to_seller.has(user.id)):
		_notify_user(st, user, bt, stid, xid, labels, text)
	return rec


static func _move_player(st: CareerState, rec: PlayerRecord, from: TeamRoster, to: TeamRoster, week: int) -> void:
	from.active_ids.erase(rec.id)
	from.practice_ids.erase(rec.id)
	from.benched.erase(rec.id)
	for s in from.pinned.keys():
		if from.pinned[s] == rec.id:
			from.pinned.erase(s)
	to.active_ids.append(rec.id)
	rec.team_id = to.team_id
	rec.contract["team"] = to.team_id
	rec.status = "active"
	var used: Dictionary = {}
	for pid in to.active_ids + to.practice_ids:
		if pid != rec.id:
			used[(st.players[pid] as PlayerRecord).number] = true
	if rec.number <= 0 or used.has(rec.number):
		rec.number = PlayerFactory.free_number(rec.position, used, RandomNumberGenerator.new())
	var mv: Dictionary = st.settings.get("moved", {})
	mv[rec.id] = st.calendar.year() * 100 + week
	st.settings["moved"] = mv
	if rec.id == st.user_player_id:
		# a new team, new coaches, a new playbook: he has to earn his place again
		rec.scheme_mastery *= 0.5
		rec.coach_trust = 50.0
		to.auto_depth(st.players)
		var ev: Dictionary = RookieStatus.evaluate(rec, to, st.players, 5, 0)
		rec.squad_tier = String(ev["tier"])
		CoachEval.apply_depth(rec, st.players, to)
		var pr: Dictionary = Practice.prep_of(rec)
		pr["tier_weeks"] = 0


static func _notify_user(st: CareerState, user: PlayerRecord, bt: String, stid: String, xid: String, labels: Array, text: String) -> void:
	var new_team: String = user.team_id
	var old_team: String = stid if new_team == bt else bt
	var nt: TeamRoster = st.rosters[new_team]
	var ot: TeamRoster = st.rosters[old_team]
	var price: String
	if xid == user.id:
		price = "%s gave up %s for you." % [nt.display_name(), ", ".join(labels)]
	else:
		var x: PlayerRecord = st.players[xid]
		price = "You went to %s as part of a package (%s) for %s %s." % [nt.display_name(), ", ".join(labels), x.position, x.name]
	var notice: Dictionary = {"season": st.calendar.year(), "from": old_team, "to": new_team, "text": "You have been traded from the %s to the %s." % [ot.display_name(), nt.display_name()],
			"price": price, "contract": Contracts.describe(user.contract), "tier": user.squad_tier}
	st.settings["trade_notice"] = notice
	var line: String = "%s %s Your contract: %s." % [notice["text"], price, notice["contract"]]
	user.add_history(st.calendar.season, "trade", line)
	st.log_event("trade_user", line)
