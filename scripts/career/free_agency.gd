class_name FreeAgency
extends RefCounted
## Contracts running out, extensions, free agency, cuts and the cap rules (replaces AutoFreeAgency's single yes/no).
## AI players: a team re-signs the players it values (cap permitting), the rest reach the market where teams with a need and cap space
## sign them at their market price. The USER gets offers (teams, money, years, the role they promise) and picks one; a rookie who is not
## extended after his 3rd season reaches the market after his 4th.

const ROOKIE_EXTENSION_AFTER: int = 3        # seasons into the rookie deal when an extension is possible
const SHOWN_OFFERS: int = 5
const MAX_SIGN_WEEKS_OUT: float = 0.0       # a hurt free agent is not signed by the AI market until he is healthy


# ----------------------------------------------------------------------------------------------------------- the cap

## A team over the cap cuts its worst-value contracts (a cut voids the contract; no dead money) until it is under. Returns the cut ids.
static func comply(st: CareerState) -> Array:
	var cut: Array = []
	var cap: int = Contracts.cap_k(st.calendar.year())
	var market: Dictionary = Contracts.build_market(st)
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var r: TeamRoster = st.rosters[tid]
		var m: String = GeneralManager.mode_of(st, String(tid))
		var guard: int = 0
		while Contracts.payroll_k(st, String(tid)) > cap and guard < 40:
			guard += 1
			var worst: PlayerRecord = null
			var worst_s: float = 1e12
			for id in r.active_ids + r.practice_ids:
				var rec: PlayerRecord = st.players[id]
				if id == st.user_player_id or int(rec.contract.get("salary_k", 0)) <= Contracts.min_salary_k(st.calendar.year()) * 2:
					continue
				# the most money for the least play: low rating per dollar (a starter is protected by his rating)
				var s: float = TradeEngine.player_value(st, rec, market, {}) / float(maxi(Contracts.cap_hit_k(rec), 1))
				if _is_base_starter(r, id):
					s += 5.0
				if m == "rebuild" and rec.age >= 29:
					s *= 0.8          # a rebuild cuts the veterans' money first
				elif m == "win_now" and rec.age <= 24 and not _is_base_starter(r, id):
					s *= 0.8          # a team going for it would rather lose a young backup than a veteran
				if s < worst_s:
					worst_s = s
					worst = rec
			if worst == null:
				break
			release(st, worst, "cap")
			cut.append(worst.id)
	return cut


static func _is_base_starter(r: TeamRoster, id: String) -> bool:
	if r.specials.values().has(id) and DepthRules.SPECIALISTS.has(String(r.specials.find_key(id))):
		return true         # the kicker, punter and long snapper are starters too (they are not in the depth chart's 22)
	for slot in r.depth:
		if r.depth[slot] == id and DepthRules.BASE_SLOTS.has(slot):
			return true
	return false


## He is cut: his contract is void and he is a free agent.
static func release(st: CareerState, rec: PlayerRecord, why: String) -> void:
	var r: TeamRoster = st.rosters.get(rec.team_id, null)
	var from: String = rec.team_id
	if r != null:
		r.active_ids.erase(rec.id)
		r.practice_ids.erase(rec.id)
		r.ir_ids.erase(rec.id)
		r.benched.erase(rec.id)
		for s in r.pinned.keys():
			if r.pinned[s] == rec.id:
				r.pinned.erase(s)
		r.auto_depth(st.players)
	rec.status = "free_agent"
	rec.team_id = ""
	rec.slot = ""
	rec.squad_tier = "none"
	rec.contract = {"years": 0, "salary_k": 0, "level": "", "team": "", "signed": 0, "length": 0}
	_log(st, "cut", "%s cut %s (%s)." % [r.display_name() if r != null else from, rec.name, "cap space" if why == "cap" else ("poor play" if why == "play" else why)], from, "", rec.id)


static func _log(st: CareerState, kind: String, text: String, a: String, b: String, pid: String) -> void:
	st.transactions.append({"season": st.calendar.year(), "week": st.calendar.week(), "kind": kind, "a": a, "b": b, "player": pid, "text": text})
	var lim: int = int(TradeEngine.cfg()["log_limit"])
	if st.transactions.size() > lim:
		st.transactions = st.transactions.slice(st.transactions.size() - lim)
	if kind != "cut":
		st.log_event(kind, text)


# ------------------------------------------------------------------------------------------------------------ the market

## What a team would pay him, and what role they promise: {team, salary_k, years, tier, interest}.
static func offer_from(st: CareerState, rec: PlayerRecord, tid: String, market: Dictionary, rng: RandomNumberGenerator, ask_mult: float = 1.0) -> Dictionary:
	var r: TeamRoster = st.rosters[tid]
	var deal: Dictionary = Contracts.market_deal(st, market, rec, tid, rng)
	var gm: Dictionary = GeneralManager.of(st, tid)
	var gap: float = CareerProgression.overall(rec) - RookieStatus.weakest_starter(r, st.players, DepthRules.detail_of(rec))
	# a team that needs him pays a little over the market, a GM who negotiates well pays a little under
	var f: float = 1.0 + clampf(gap / 60.0, -0.1, 0.12) - (float(gm.get("negotiation", 65)) - 65.0) / 100.0 * 0.12 - (float(gm.get("cap", 65)) - 65.0) / 100.0 * 0.05
	match GeneralManager.mode(gm):
		"win_now":
			f *= 1.05 if gap > 0.0 else 1.0      # a team going for it pays to fill a hole
		"rebuild":
			f *= 0.97
	deal["salary_k"] = maxi(int(roundf(float(deal["salary_k"]) * f * ask_mult)), Contracts.min_salary_k(st.calendar.year()))      # ask_mult < 1: he has gone unsigned, so his price drops
	var ev: Dictionary = RookieStatus.evaluate(rec, r, st.players, 5, 0)
	return {"team": tid, "salary_k": int(deal["salary_k"]), "years": int(deal["years"]), "tier": String(ev["tier"]), "gap": gap}


## Teams with a need and the cap space bid for a free agent; the best (by what he would play and what they pay) come first.
static func offers_for(st: CareerState, rec: PlayerRecord, own_team: String = "") -> Array:
	var market: Dictionary = Contracts.build_market(st)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("offers|%d|%s|%d" % [st.seed_value, rec.id, st.calendar.year()])
	var cap: int = Contracts.cap_k(st.calendar.year())
	var out: Array = []
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var r: TeamRoster = st.rosters[tid]
		var gap: float = CareerProgression.overall(rec) - RookieStatus.weakest_starter(r, st.players, DepthRules.detail_of(rec))
		if gap < -10.0 and String(tid) != own_team:
			continue      # nobody needs him there
		var o: Dictionary = offer_from(st, rec, String(tid), market, rng)
		var payroll: int = Contracts.payroll_k(st, String(tid))
		if String(tid) == rec.team_id and rec.status != "free_agent":
			payroll -= Contracts.cap_hit_k(rec)
		if payroll + int(o["salary_k"]) > cap:
			continue
		o["interest"] = gap + float(rng.randfn(0.0, 3.0)) + (4.0 if String(tid) == own_team else 0.0) + GeneralManager.fa_interest(GeneralManager.mode_of(st, String(tid)), rec.age)
		out.append(o)
	out.sort_custom(func(a, b): return float(a["interest"]) > float(b["interest"]))
	return out.slice(0, SHOWN_OFFERS)


## Moves a player to a team on a contract (the cut-down trims the roster around him).
static func sign_with(st: CareerState, rec: PlayerRecord, tid: String, offer: Dictionary, kind: String = "signing") -> void:
	var year: int = st.calendar.year()
	var from: String = rec.team_id
	if from != "" and st.rosters.has(from):
		var fr: TeamRoster = st.rosters[from]
		fr.active_ids.erase(rec.id)
		fr.practice_ids.erase(rec.id)
		fr.ir_ids.erase(rec.id)
		fr.benched.erase(rec.id)
		for ps in fr.pinned.keys():
			if fr.pinned[ps] == rec.id:
				fr.pinned.erase(ps)
		if from != tid:
			fr.auto_depth(st.players)
	var to: TeamRoster = st.rosters[tid]
	var gap0: float = CareerProgression.overall(rec) - RookieStatus.weakest_starter(to, st.players, DepthRules.detail_of(rec))
	rec.team_id = tid
	if gap0 >= -12.0 or rec.id == st.user_player_id:
		rec.status = "active"
		to.active_ids.append(rec.id)
	else:
		rec.status = "practice_squad"
		to.practice_ids.append(rec.id)
	var used: Dictionary = {}
	for pid in to.active_ids + to.practice_ids:
		if pid != rec.id:
			used[(st.players[pid] as PlayerRecord).number] = true
	if rec.number <= 0 or used.has(rec.number):
		rec.number = PlayerFactory.free_number(rec.position, used, RandomNumberGenerator.new())
	rec.contract ={"years": int(offer["years"]), "salary_k": int(offer["salary_k"]), "level": "veteran", "team": tid, "signed": year, "length": int(offer["years"])}
	var r: TeamRoster = st.rosters[tid]
	var ev: Dictionary = RookieStatus.evaluate(rec, r, st.players, 5, 0)
	rec.squad_tier = String(ev["tier"])
	if rec.id == st.user_player_id:
		rec.scheme_mastery = rec.scheme_mastery * (1.0 if tid == from else 0.5)
		rec.coach_trust = rec.coach_trust if tid == from else 50.0
		CoachEval.apply_depth(rec, st.players, r)
	_log(st, kind, "%s sign %s %s: %s." % [r.display_name(), rec.position, rec.name, Contracts.describe(rec.contract)], tid, from, rec.id)


## Does the team keep a player whose deal runs out? Cap space and how much he matters decide.
static func _keeps(st: CareerState, rec: PlayerRecord, r: TeamRoster, market: Dictionary, rng: RandomNumberGenerator) -> bool:
	var p: float = Contracts.percentile(market, Contracts.market_pos(rec), Contracts.market_rating(rec))
	var starter: bool = _is_base_starter(r, rec.id)
	if DepthRules.SPECIALISTS.has(DepthRules.detail_of(rec)):
		# a kicker, punter or snapper is kept far more often than his market price says (the league changes about one in five a year),
		# and he does not age out at 32 like a back
		var want_s: float = 0.6 + 0.3 * p + (0.15 if starter else 0.0) - (0.2 if rec.age >= 38 else 0.0)
		return rng.randf() < clampf(want_s, 0.1, 0.96)
	var want: float = 0.25 + 0.7 * p + (0.2 if starter else 0.0) - (0.15 if rec.age >= 32 else 0.0)
	match GeneralManager.mode_of(st, r.team_id):
		"win_now":
			want += 0.1 if starter else 0.0          # a team going for it keeps its starters together
		"rebuild":
			want += -0.15 if rec.age >= 29 else (0.1 if rec.age <= 25 else 0.0)      # and a rebuild lets the veterans go
	return rng.randf() < clampf(want, 0.05, 0.97)


# --------------------------------------------------------------------------------------------------------- the offseason

## Contracts run down by a year. Returns {expiring: [ids of AI players whose deal is over], extend_user: bool, user_expiring: bool}.
static func age_contracts(st: CareerState) -> Dictionary:
	var expiring: Array = []
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var r: TeamRoster = st.rosters[tid]
		for id in r.active_ids + r.practice_ids + r.ir_ids:
			var rec: PlayerRecord = st.players[id]
			if not Contracts.has_deal(rec) or expiring.has(id):
				continue
			rec.contract["years"] = int(rec.contract.get("years", 1)) - 1
			if int(rec.contract["years"]) <= 0 and id != st.user_player_id:
				expiring.append(id)
	return {"expiring": expiring}


## The offseason's contract business for the whole league (the user's own expiry is handled by the caller). Returns news lines.
static func offseason(st: CareerState) -> Array:
	var news: Array = []
	var year: int = st.calendar.year()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("fa|%d|%d" % [st.seed_value, year])
	# the league's pay level follows how much of the cap teams actually spend (it drifts as rookies replace veterans)
	var spent: float = 0.0
	for t0 in st.rosters:
		spent += float(Contracts.payroll_k(st, String(t0))) / float(Contracts.cap_k(year))
	spent /= float(maxi(st.rosters.size(), 1))
	var sc: float = float(st.settings.get("salary_scale", 100))
	st.settings["salary_scale"] = int(roundf(sc * clampf(float(Contracts.cfg()["start_payroll_share"]) / maxf(spent, 0.3), 0.92, 1.1)))
	var ag: Dictionary = age_contracts(st)
	var market: Dictionary = Contracts.build_market(st)
	var cap: int = Contracts.cap_k(year)
	var resigned: int = 0
	var rookies_ext: int = 0
	var to_market: Array = []
	for id in ag["expiring"]:
		var rec: PlayerRecord = st.players[id]
		var tid: String = rec.team_id
		if not st.rosters.has(tid):
			continue          # (a record that says he is not on a team: nothing to re-sign)
		var r: TeamRoster = st.rosters[tid]
		var was_rookie: bool = String(rec.contract.get("level", "")) == "rookie"
		if _keeps(st, rec, r, market, rng):
			var deal: Dictionary = Contracts.market_deal(st, market, rec, tid, rng)
			if Contracts.payroll_k(st, tid) - Contracts.cap_hit_k(rec) + int(deal["salary_k"]) <= cap or DepthRules.SPECIALISTS.has(DepthRules.detail_of(rec)):
				rec.contract = deal          # (a kicker, punter or snapper costs so little that no team lets him walk over the cap; comply() trims elsewhere)
				resigned += 1
				continue
		to_market.append(id)
	# a rookie deal that still has a year (he finished season 3 of 4) may be extended early by a team that values him
	for tid2 in st.rosters:
		var r2: TeamRoster = st.rosters[tid2]
		for id2 in r2.active_ids + r2.practice_ids:
			var rc: PlayerRecord = st.players[id2]
			if id2 == st.user_player_id or String(rc.contract.get("level", "")) != "rookie" or int(rc.contract.get("years", 0)) != 1:
				continue
			if _keeps(st, rc, r2, market, rng):
				var d2: Dictionary = Contracts.market_deal(st, market, rc, String(tid2), rng)
				if Contracts.payroll_k(st, String(tid2)) - Contracts.cap_hit_k(rc) + int(d2["salary_k"]) <= cap:
					rc.contract = d2
					rookies_ext += 1
	# the market: players whose deal ran out (not kept) and players released earlier
	for id3 in to_market:
		var fr: PlayerRecord = st.players[id3]
		var from: String = fr.team_id
		if not st.rosters.has(from):
			continue          # (already on the market: a record that appears twice)
		var r3: TeamRoster = st.rosters[from]
		r3.active_ids.erase(id3)
		r3.practice_ids.erase(id3)
		r3.ir_ids.erase(id3)
		r3.benched.erase(id3)
		for s in r3.pinned.keys():
			if r3.pinned[s] == id3:
				r3.pinned.erase(s)
		fr.status = "free_agent"
		fr.team_id = ""
		fr.slot = ""
		fr.squad_tier = "none"
		fr.contract = {"years": 0, "salary_k": 0, "level": "", "team": "", "signed": 0, "length": 0}
	for t in st.rosters:
		(st.rosters[t] as TeamRoster).auto_depth(st.players)
	var signed: int = _market_round(st, market, rng, news)
	news.append("Contracts: %d players re-signed, %d rookies extended, %d reached free agency and %d teams signed free agents." % [resigned, rookies_ext, to_market.size(), signed])
	return news


## AI teams sign free agents, best first: a team with a need and the cap space, preferring where he would start.
static func _market_round(st: CareerState, market: Dictionary, rng: RandomNumberGenerator, news: Array, ask_mult: float = 1.0) -> int:
	var pool: Array = []
	for id in st.players:
		var rec: PlayerRecord = st.players[id]
		if rec.status != "free_agent" or id == st.user_player_id:
			continue
		if not InjuryCare.available(rec) and float(rec.injury.get("weeks_left", 0.0)) > MAX_SIGN_WEEKS_OUT:
			continue          # a team does not sign a hurt player (the roster trim would cut him at once: he was signed by a new team every week)
		var p: float = Contracts.percentile(market, Contracts.market_pos(rec), Contracts.market_rating(rec))
		if p >= 0.35:
			pool.append([Contracts.market_rating(rec), id])
	pool.sort_custom(func(a, b): return a[0] > b[0])
	var cap: int = Contracts.cap_k(st.calendar.year())
	var signed: int = 0
	var tids: Array = st.rosters.keys()
	tids.sort()
	for row in pool:
		var rec2: PlayerRecord = st.players[row[1]]
		var best: Dictionary = {}
		var best_i: float = 1.0
		for tid in tids:
			var r: TeamRoster = st.rosters[tid]
			var o: Dictionary = offer_from(st, rec2, String(tid), market, rng, ask_mult)
			if float(o["gap"]) < 3.0:
				continue
			var m: String = GeneralManager.mode_of(st, String(tid))
			if Contracts.payroll_k(st, String(tid)) + int(o["salary_k"]) > int(float(cap) * (1.0 - GeneralManager.cap_reserve(m))):
				continue
			var interest: float = float(o["gap"]) + float(rng.randfn(0.0, 2.0)) + GeneralManager.fa_interest(m, rec2.age)
			if interest > best_i:
				best_i = interest
				best = o
		if not best.is_empty():
			sign_with(st, rec2, String(best["team"]), best)
			signed += 1
	return signed


## The market after the cap cuts: a player nobody could afford (a star cut for the cap, or one asking more than any team's space)
## sees his price fall round by round until a team with room signs him. Without this he would sit in the pool and be handed to a
## roster-filling minimum deal.
static func second_market(st: CareerState) -> int:
	var market: Dictionary = Contracts.build_market(st)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("market2|%d|%d" % [st.seed_value, st.calendar.year()])
	var signed: int = 0
	for mult in [1.0, 0.85, 0.7, 0.55]:
		signed += _market_round(st, market, rng, [], float(mult))
	return signed


## In season: teams with cap room keep signing the best free agents still out there (at a cut price).
static func weekly_market(st: CareerState, week: int) -> int:
	var market: Dictionary = Contracts.build_market(st)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("market_w|%d|%d|%d" % [st.seed_value, st.calendar.year(), week])
	var n: int = _market_round(st, market, rng, [], 0.6)
	if n > 0:
		for tid in st.rosters:
			var r: TeamRoster = st.rosters[tid]
			if r.active_ids.size() > InjuryCare.ACTIVE_MAX or r.practice_ids.size() > InjuryCare.PRACTICE_MAX:
				InjuryCare.trim_roster(st, r)      # the team makes room for the new man
				r.auto_depth(st.players)
	return n


# ---------------------------------------------------------------------------------------------------- weekly: cuts

## AI teams cut a player who is playing badly when they have a better man at his position. (The user is judged the same way.)
## Returns the user's player when he was cut (the caller shows him his offers).
static func weekly_cuts(st: CareerState, week: int) -> PlayerRecord:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("cuts|%d|%d|%d" % [st.seed_value, st.calendar.year(), week])
	var user_cut: PlayerRecord = null
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var r: TeamRoster = st.rosters[tid]
		var m: String = GeneralManager.mode_of(st, String(tid))
		var cut_p: float = 0.3 if m == "win_now" else 0.2      # a team going for it has less patience with a man playing badly
		for id in r.active_ids.duplicate():
			var rec: PlayerRecord = st.players[id]
			if rec.recent_grades.size() < 6 or _is_base_starter(r, id) or not rec.injury.is_empty():
				continue
			if m == "rebuild" and rec.age <= 24:
				continue          # a rebuild lets its young players play through it
			var avg: float = 0.0
			for g in rec.recent_grades:
				avg += float(g)
			avg /= float(rec.recent_grades.size())
			if avg >= 50.0 or rng.randf() > cut_p:
				continue
			var better: int = 0
			for oid in r.active_ids:
				var o: PlayerRecord = st.players[oid]
				if oid != id and o.position == rec.position and CareerProgression.overall(o) > CareerProgression.overall(rec):
					better += 1
			if better < 2:
				continue
			release(st, rec, "play")
			if id == st.user_player_id:
				user_cut = rec
	return user_cut


# ------------------------------------------------------------------------------------------------------- the user

## The user's contract has run out (or he was cut): the offers on the table.
static func user_offers(st: CareerState) -> Dictionary:
	var user: PlayerRecord = st.user_player()
	var offers: Array = offers_for(st, user, String(user.contract.get("team", user.team_id)))
	if offers.is_empty():
		# the market is quiet: a minimum deal from whoever is closest to taking him
		var market: Dictionary = Contracts.build_market(st)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("offers0|%d|%d" % [st.seed_value, st.calendar.year()])
		var best_t: String = ""
		var best_g: float = -1e9
		for tid in st.rosters:
			var g: float = CareerProgression.overall(user) - RookieStatus.weakest_starter(st.rosters[tid], st.players, DepthRules.detail_of(user))
			if g > best_g:
				best_g = g
				best_t = String(tid)
		var o: Dictionary = offer_from(st, user, best_t, market, rng)
		o["salary_k"] = Contracts.min_salary_k(st.calendar.year())
		o["years"] = 1
		offers = [o]
	var data: Dictionary = {"year": st.calendar.year(), "offers": offers}
	st.settings["fa_offers"] = data
	return data


## He picks one (index into the stored offers). Returns the sign-up text.
static func user_accept(st: CareerState, index: int) -> String:
	var data: Dictionary = st.settings.get("fa_offers", {})
	var offers: Array = data.get("offers", [])
	if offers.is_empty():
		return ""
	var o: Dictionary = offers[clampi(index, 0, offers.size() - 1)]
	var user: PlayerRecord = st.user_player()
	sign_with(st, user, String(o["team"]), o)
	st.settings.erase("fa_offers")
	var text: String = "You sign with the %s: %s. They plan to use you as a %s." % [(st.rosters[String(o["team"])] as TeamRoster).display_name(), Contracts.describe(user.contract), String(user.squad_tier).replace("_", " ")]
	user.add_history(st.calendar.season, "signed", text)
	return text


static func user_best_index(st: CareerState) -> int:
	var offers: Array = (st.settings.get("fa_offers", {}) as Dictionary).get("offers", [])
	var best: int = 0
	var best_s: float = -1e9
	var tier_w: Dictionary = {"starter": 30.0, "role": 15.0, "backup": 5.0, "practice_squad": 0.0}
	for i in offers.size():
		var s: float = float(tier_w.get(String(offers[i]["tier"]), 0.0)) + float(offers[i]["salary_k"]) / 1000.0 * float(offers[i]["years"]) * 0.3
		if s > best_s:
			best_s = s
			best = i
	return best


## An extension on the table for a rookie who has finished season 3 (the team wants him): {salary_k, years} or {}.
static func extension_offer(st: CareerState) -> Dictionary:
	var user: PlayerRecord = st.user_player()
	if user == null or user.team_id == "" or String(user.contract.get("level", "")) != "rookie" or int(user.contract.get("years", 0)) != 1:
		return {}
	var market: Dictionary = Contracts.build_market(st)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("ext|%d|%d" % [st.seed_value, st.calendar.year()])
	var r: TeamRoster = st.rosters[user.team_id]
	if not _keeps(st, user, r, market, rng):
		return {}
	var d: Dictionary = Contracts.market_deal(st, market, user, user.team_id, rng)
	if Contracts.payroll_k(st, user.team_id) - Contracts.cap_hit_k(user) + int(d["salary_k"]) > Contracts.cap_k(st.calendar.year()):
		return {}
	var off: Dictionary = {"year": st.calendar.year(), "salary_k": int(d["salary_k"]), "years": int(d["years"]), "team": user.team_id}
	st.settings["ext_offer"] = off
	return off


static func user_extension(st: CareerState, accept: bool) -> String:
	var off: Dictionary = st.settings.get("ext_offer", {})
	st.settings.erase("ext_offer")
	var user: PlayerRecord = st.user_player()
	if off.is_empty():
		return ""
	if not accept:
		return "You turn down the extension: you will test free agency after this season."
	user.contract = {"years": int(off["years"]), "salary_k": int(off["salary_k"]), "level": "veteran", "team": user.team_id, "signed": st.calendar.year(), "length": int(off["years"])}
	var text: String = "You sign an extension with %s: %s." % [(st.rosters[user.team_id] as TeamRoster).display_name(), Contracts.describe(user.contract)]
	user.add_history(st.calendar.season, "extension", text)
	st.log_event("extension", text)
	return text
