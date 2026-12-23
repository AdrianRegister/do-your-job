class_name CoachCarousel
extends RefCounted
## The coaching carousel (data/career/coaches.json "carousel"): who is fired, who is hired, on the PerformanceReview scores.
##
## At the season's end (offseason(), after the owners have judged their GMs):
##   1. the oldest coaches on a staff may retire;
##   2. an interim head coach is kept if he won enough, else he goes back to his old job;
##   3. each owner judges his head coach (a GM hired this offseason may want his own man);
##   4. the head coach jobs are filled: a coordinator with a season (or 14 games) and strong results, then a former head coach from
##      the pool, then a generated coach. Hiring away a coordinator opens his old job;
##   5. each head coach judges his coordinators, through his leadership (never himself; a new head coach brings in his own men);
##   6. a head coach who calls a side and does poorly on it hands the calls to a new coordinator (from the pool, or promoted from within);
##   7. the coordinator jobs are filled: the best pool coach of that side, or one promoted from within, whichever is better;
##   8. the pool loses the old and the long idle to retirement.
## During the season (mid_season(), after each week from week 7): an owner whose team is awful and far under what its roster should
## do may fire his head coach at once (rare). The best coordinator is the interim; his old job is filled from within.
##
## A coach's record carries the marks of these moves: fired {team, season, role}, moved (the season a move this offseason starts),
## interim {season, week, from}, acting {season, slot}, mid_hire {season, team, week}, handed_off {side: season}, pool_since, retired.

## A tool may set this to see every news line of the carousel as it is logged.
static var on_news: Callable = Callable()


static func cfg() -> Dictionary:
	return CoachingStaff.cfg()["carousel"]


static func _log(st: CareerState, lines: Array) -> void:
	for line in lines:
		st.log_event("coaching", String(line))
		if on_news.is_valid():
			on_news.call(String(line))


static func _rng(st: CareerState, tag: String, n: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("carousel|%s|%d|%d" % [tag, st.seed_value, n])
	return rng


static func _name(st: CareerState, tid: String) -> String:
	return (st.rosters[tid] as TeamRoster).display_name()


static func _title(slot: String) -> String:
	return {"hc": "head coach", "oc": "offensive coordinator", "dc": "defensive coordinator", "st": "special teams coordinator"}.get(slot, slot)


## A coach's standing in his most recent job (wherever he is now: on a staff or in the pool): {score, seasons, games, team, role, season}.
static func recent_standing(c: Dictionary) -> Dictionary:
	var rv: Array = c.get("reviews", [])
	if rv.is_empty():
		return {"score": 0.0, "seasons": 0, "games": 0, "team": "", "role": "", "season": 0}
	var last: Dictionary = rv[rv.size() - 1]
	var b: Dictionary = PerformanceReview.blended(rv, String(last.get("team", "")), 0, String(last.get("role", "")))
	b["team"] = String(last.get("team", ""))
	b["role"] = String(last.get("role", ""))
	b["season"] = int(last.get("season", 0))
	return b


## Has he ever been a head coach (a full job or an interim)?
static func was_head_coach(c: Dictionary) -> bool:
	for h in c.get("history", []):
		if String((h as Dictionary).get("role", "")) == "hc":
			return true
	for rv in c.get("reviews", []):
		if String((rv as Dictionary).get("role", "")) == "hc":
			return true
	return false


## The best of `within_candidates` generated coaches (the man the staff promotes from within); the others are forgotten.
static func from_within(st: CareerState, kind: String, side: String, rng: RandomNumberGenerator) -> Dictionary:
	var best: Dictionary = {}
	for i in int(cfg()["within_candidates"]):
		var c: Dictionary = CoachingStaff.generate(st, kind, side, rng)
		if best.is_empty() or CoachingStaff.rating(c) > CoachingStaff.rating(best):
			if not best.is_empty():
				st.coaches.erase(String(best["id"]))
			best = c
		else:
			st.coaches.erase(String(c["id"]))
	best["within"] = true
	return best


## Moves a coach (on a staff, in the pool or new) into a team's slot: he leaves his old team (whose slots he held are opened).
static func _move(st: CareerState, cid: String, tid: String, slot: String, season: int) -> void:
	var c: Dictionary = st.coaches[cid]
	var from_pool: bool = st.coach_pool.has(cid)
	if String(c.get("team", "")) != "":
		CoachingStaff.release(st, cid)      # (a coordinator under contract leaves only for a head coach job: no compensation)
	CoachingStaff.assign(st, cid, tid, slot, season)
	c["moved"] = season
	CoachContracts.sign(st, c, slot, season, from_pool)


## Fires a coach into the pool, with the mark that keeps the same team from hiring him straight back.
static func _fire(st: CareerState, cid: String, season: int) -> void:
	var c: Dictionary = st.coaches[cid]
	c["fired"] = {"team": String(c.get("team", "")), "season": season, "role": String(c.get("role", ""))}
	CoachContracts.owe(st, c)      # (the team still pays him what is left of his deal)
	c.erase("interim")
	c.erase("acting")
	CoachingStaff.to_pool(st, cid, season)


static func _just_fired_by(c: Dictionary, tid: String, season: int) -> bool:
	var f: Dictionary = c.get("fired", {})
	return String(f.get("team", "")) == tid and int(f.get("season", 0)) >= season - 1


## The teams, worst record first (they hire first).
static func _worst_first(st: CareerState, season: int, tids: Array) -> Array:
	var sd: Dictionary = st.standings.get(str(season), {})
	var out: Array = tids.duplicate()
	out.sort()
	if sd.is_empty():
		return out
	var s: Standings = Standings.from_dict(sd)
	out.sort_custom(func(a, b):
		var pa: float = s.win_pct(String(a)) if s.teams.has(a) else 0.5
		var pb: float = s.win_pct(String(b)) if s.teams.has(b) else 0.5
		return pa < pb if pa != pb else String(a) < String(b))
	return out


# ------------------------------------------------------------------------------------------------------------ the season's end

## The carousel after `season` (call in the offseason, after GeneralManager.review and before the coaches age). Returns the news lines.
static func offseason(st: CareerState, season: int) -> Array:
	var news: Array = []
	var nxt: int = season + 1
	var rng: RandomNumberGenerator = _rng(st, "offseason", season)
	var tids: Array = st.rosters.keys()
	tids.sort()
	CoachContracts.ensure(st)
	CoachContracts.new_year(st, season)      # every deal (and every amount owed) is a season shorter
	_retire_staff(st, season, rng, news)
	_settle_interims(st, season, news)
	_owners_review(st, season, rng, news)
	var open_hc: Array = []
	for tid in tids:
		if CoachingStaff.in_slot(st, String(tid), "hc").is_empty():
			open_hc.append(String(tid))
	for tid2 in _worst_first(st, season, open_hc):
		hire_head_coach(st, tid2, season, rng, news)
	for tid3 in tids:
		_staff_review(st, String(tid3), season, rng, news)
	for tid4 in tids:
		_handoffs(st, String(tid4), season, rng, news)
	fill_coordinators(st, season, rng, news)
	_retire_pool(st, season, rng, news)
	CoachingStaff.sync_all(st)
	_log(st, news)
	return news


## The oldest coaches on a staff may retire (their jobs open).
static func _retire_staff(st: CareerState, season: int, rng: RandomNumberGenerator, news: Array) -> void:
	var rt: Dictionary = cfg()["retire"]
	var ids: Array = st.coaches.keys()
	ids.sort()
	for cid in ids:
		var c: Dictionary = st.coaches[cid]
		var tid: String = String(c.get("team", ""))
		if tid == "" or c.has("retired"):
			continue
		var age: int = int(c["age"])
		if age < int(rt["staff_age"]):
			continue
		var p: float = float(rt["staff_chance"]) + float(rt["staff_step"]) * float(age - int(rt["staff_age"]))
		if age >= int(rt["staff_max_age"]) or rng.randf() < p:
			var role: String = String(c.get("role", ""))
			CoachingStaff.release(st, String(cid))
			c.erase("contract")
			c["retired"] = season
			news.append("%s %s %s retires at %d." % [_name(st, tid), _title(role), String(c["name"]), age])


## The season's interim head coaches: kept with a winning record in enough games, else back to the job they had (the man acting in it
## goes to the pool).
static func _settle_interims(st: CareerState, season: int, news: Array) -> void:
	var c0: Dictionary = cfg()
	var sd: Dictionary = st.standings.get(str(season), {})
	var games: Array = (Standings.from_dict(sd).games if not sd.is_empty() else [])
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var hc: Dictionary = CoachingStaff.in_slot(st, String(tid), "hc")
		var it: Dictionary = hc.get("interim", {})
		if hc.is_empty() or int(it.get("season", 0)) != season:
			continue
		var w: float = 0.0
		var n: int = 0
		for g in games:
			if int(g["week"]) < int(it["week"]):
				continue
			var home: bool = String(g["home"]) == String(tid)
			if not home and String(g["away"]) != String(tid):
				continue
			var pf: int = int(g["home_score"]) if home else int(g["away_score"])
			var pa: int = int(g["away_score"]) if home else int(g["home_score"])
			n += 1
			w += 1.0 if pf > pa else (0.5 if pf == pa else 0.0)
		var hid: String = String(hc["id"])
		hc.erase("interim")
		var actor: Dictionary = {}
		var from: String = String(it.get("from", ""))
		if from != "":
			actor = CoachingStaff.in_slot(st, String(tid), from)
		if n >= int(c0["interim_min_games"]) and w / float(n) >= float(c0["interim_keep_pct"]):
			hc["since"] = season + 1      # (the job is his now: a fresh start)
			CoachContracts.sign(st, hc, "hc", season + 1)
			if not actor.is_empty():
				actor.erase("acting")
			news.append("%s keep interim head coach %s (%s in his %d games): the job is his." % [_name(st, tid), String(hc["name"]), _wl(w, n), n])
			continue
		# not kept: he goes back to his old job (the acting man leaves), or into the pool
		if not actor.is_empty() and actor.has("acting"):
			_fire(st, String(actor["id"]), season)
		CoachingStaff.release(st, hid)
		if from != "" and CoachingStaff.in_slot(st, String(tid), from).is_empty():
			CoachingStaff.assign(st, hid, String(tid), from, season + 1)
			news.append("%s will not keep interim head coach %s (%s): he goes back to %s." % [_name(st, tid), String(hc["name"]), _wl(w, n), _title(from)])
		else:
			CoachingStaff.to_pool(st, hid, season)
			news.append("%s will not keep interim head coach %s (%s)." % [_name(st, tid), String(hc["name"]), _wl(w, n)])


static func _possessive(team: String) -> String:
	return team + ("'" if team.ends_with("s") else "'s")


static func _wl(w: float, n: int) -> String:
	return "%d-%d" % [int(w), n - int(w)]


## The owner's verdict on his head coach: {fired, why}.
static func hc_verdict(st: CareerState, tid: String, hc: Dictionary, season: int, rng: RandomNumberGenerator) -> Dictionary:
	var c: Dictionary = cfg()
	var since: int = int(hc.get("since", 0))
	var out: Dictionary = {"fired": false, "why": ""}
	if season - since + 1 <= int(c["hc_grace_seasons"]):
		return out
	var rv: Array = hc.get("reviews", [])
	var two: Dictionary = PerformanceReview.blended(rv, tid, since, "hc", 2)
	var three: Dictionary = PerformanceReview.blended(rv, tid, since, "hc", 3)
	if int(two["seasons"]) == 0:
		return out
	var last: float = float((rv[rv.size() - 1] as Dictionary).get("score", 0.0))
	if int((rv[rv.size() - 1] as Dictionary).get("season", 0)) != season:
		return out
	var pat: float = CoachContracts.patience(st, tid, hc)      # (an owner who would owe a lot is a little slower)
	if last <= float(c["hc_fire_one"]) - pat:
		out = {"fired": true, "why": "a season far under what his roster should do"}
	elif int(two["seasons"]) >= 2 and float(two["score"]) <= float(c["hc_fire_two"]) - pat:
		out = {"fired": true, "why": "two poor seasons"}
	elif int(three["seasons"]) >= 3 and float(three["score"]) <= float(c["hc_fire_three"]) - pat:
		out = {"fired": true, "why": "three seasons under expectations"}
	else:
		var g: Dictionary = st.gms.get(tid, {})
		var std: Dictionary = PerformanceReview.coach_standing(hc)
		if int(g.get("since", 0)) == season + 1 and float(std["score"]) < float(c["new_gm_fires_below"]) and rng.randf() < float(c["new_gm_fire_chance"]):
			out = {"fired": true, "why": "the new general manager wants his own coach"}
	return out


static func _owners_review(st: CareerState, season: int, rng: RandomNumberGenerator, news: Array) -> void:
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var hc: Dictionary = CoachingStaff.in_slot(st, String(tid), "hc")
		if hc.is_empty():
			continue
		var vd: Dictionary = hc_verdict(st, String(tid), hc, season, rng)
		if bool(vd["fired"]):
			_fire(st, String(hc["id"]), season)
			news.append("%s fire head coach %s (%s)." % [_name(st, tid), String(hc["name"]), String(vd["why"])])
		elif CoachContracts.years_left(hc) <= 0:
			_expiring(st, String(tid), hc, "hc", season, float(CoachContracts.cfg()["resign_min_hc"]), 0.0, news)


## A deal runs out: the team offers a new one when he has done well enough (a head coach judges his coordinators through his leadership's
## noise), and he takes it unless he is good and the team is losing. Otherwise he leaves for the pool (nothing is owed).
static func _expiring(st: CareerState, tid: String, c: Dictionary, slot: String, season: int, min_standing: float, noise: float, news: Array,
		rng: RandomNumberGenerator = null) -> void:
	var std: Dictionary = PerformanceReview.coach_standing(c)
	var seen: float = float(std["score"]) + (rng.randfn(0.0, noise) if rng != null else 0.0)
	var offered: bool = int(std["seasons"]) == 0 or seen >= min_standing
	if offered and not CoachContracts.refuses(st, c, tid, season):
		CoachContracts.sign(st, c, String(c.get("role", slot)), season + 1)
		if slot == "hc":
			news.append("%s re-sign head coach %s (%d years)." % [_name(st, tid), String(c["name"]), CoachContracts.years_left(c)])
		return
	CoachingStaff.to_pool(st, String(c["id"]), season)
	c.erase("contract")
	news.append("%s %s %s %s; he leaves." % [_name(st, tid), _title(slot), String(c["name"]),
			"turns down a new deal" if offered else "is not offered a new deal"])


## A head coach candidate's value to a team hiring: his results first, then his rating, his leadership, and not too old.
static func _hc_value(c: Dictionary, standing: float) -> float:
	return standing + (CoachingStaff.rating(c) - 75.0) / 12.0 + (float(c.get("leadership", 64)) - 64.0) / 40.0 - maxf(0.0, float(c["age"]) - 62.0) * 0.1


## Fills a team's head coach job (see the order at the top). The man hired away leaves his old job open.
static func hire_head_coach(st: CareerState, tid: String, season: int, rng: RandomNumberGenerator, news: Array) -> Dictionary:
	var c0: Dictionary = cfg()
	var nxt: int = season + 1
	var best: Dictionary = {}
	var best_v: float = -1e9
	var refused: Array = []      # (good candidates who turn down a losing team)
	# 1. coordinators with a season (or enough games) in the job and strong results over expected
	for cid in st.coaches:
		var c: Dictionary = st.coaches[cid]
		if c.has("retired") or int(c.get("moved", 0)) == nxt or _just_fired_by(c, tid, season):
			continue
		var stand: Dictionary = recent_standing(c)
		if not ["oc", "dc", "st"].has(String(stand["role"])) or int(stand["season"]) != season:
			continue
		if int(stand["games"]) < int(c0["hc_candidate_min_games"]) or float(stand["score"]) < float(c0["hc_candidate_min"]):
			continue
		var v: float = _hc_value(c, float(stand["score"])) - (float(c0["st_candidate_penalty"]) if String(stand["role"]) == "st" else 0.0)
		if String(stand["role"]) == "st" and float(stand["score"]) < float(c0["hc_candidate_min"]) + float(c0["st_candidate_penalty"]):
			continue      # (a special teams coordinator needs far better results: his unit is a small part of a team)
		if CoachContracts.refuses(st, c, tid, season):
			refused.append(String(c["name"]))
			continue
		if v > best_v:
			best_v = v
			best = c
	var how: String = ""
	if not best.is_empty():
		var from_t: String = String(best.get("team", ""))
		var from_role: String = String(recent_standing(best)["role"])
		if from_t == tid:
			how = "promoted from %s" % _title(from_role)
		elif from_t != "":
			how = "the %s %s" % [_possessive(_name(st, from_t)), _title(from_role)]
		else:
			how = "a %s last season" % _title(from_role)
	# 2. a former head coach from the pool
	if best.is_empty():
		for pid in st.coach_pool:
			var p: Dictionary = st.coaches.get(pid, {})
			if p.is_empty() or p.has("retired") or not was_head_coach(p) or _just_fired_by(p, tid, season) or String(p.get("side", "")) == "special":
				continue
			if CoachContracts.refuses(st, p, tid, season):
				continue
			var v2: float = _hc_value(p, clampf(float(recent_standing(p)["score"]), -1.0, 1.0) * 0.5)
			if v2 > best_v:
				best_v = v2
				best = p
		if not best.is_empty():
			how = "a former head coach, back from the pool"
	# 3. a generated coach
	if best.is_empty():
		best = from_within(st, "head_coach", "offense" if rng.randf() < 0.55 else "defense", rng)
		best.erase("within")
		how = "a first-time head coach"
	_move(st, String(best["id"]), tid, "hc", nxt)
	best.erase("fired")
	news.append("%s hire %s as head coach (%s; %d years)." % [_name(st, tid), String(best["name"]), how, CoachContracts.years_left(best)])
	if not refused.is_empty():
		news.append("%s turned down the %s head coach job." % [" and ".join(refused.slice(0, 2)) + (" (and %d more)" % (refused.size() - 2) if refused.size() > 2 else ""), _name(st, tid)])
	return best


## A head coach judges his coordinators: a new one brings in his own men for the ones who did not do well; an old one fires the ones who
## did poorly, as he sees it (his leadership: a weak leader sees the scores through more noise and is slower to act).
static func _staff_review(st: CareerState, tid: String, season: int, rng: RandomNumberGenerator, news: Array) -> void:
	var c0: Dictionary = cfg()
	var nxt: int = season + 1
	var hc: Dictionary = CoachingStaff.in_slot(st, tid, "hc")
	if hc.is_empty():
		return
	var new_hc: bool = int(hc.get("since", 0)) == nxt
	var lead: float = float(hc.get("leadership", 64))
	var noise: float = float(c0["lead_noise"]) * (100.0 - lead) / 100.0
	var shift: float = float(c0["lead_patience"]) * (70.0 - lead) / 100.0
	for slot in ["oc", "dc", "st"]:
		var c: Dictionary = CoachingStaff.in_slot(st, tid, slot)
		if c.is_empty() or String(c["id"]) == String(hc["id"]) or int(c.get("moved", 0)) == nxt:
			continue
		var rv: Array = c.get("reviews", [])
		var since: int = int(c.get("since", 0))
		var two: Dictionary = PerformanceReview.blended(rv, tid, since, slot, 2)
		var why: String = ""
		if new_hc:
			if (int(two["seasons"]) == 0 or float(two["score"]) < float(c0["new_hc_replace_below"])) and rng.randf() < float(c0["new_hc_replace_chance"]):
				why = "the new head coach brings in his own"
		elif season - since + 1 > int(c0["coord_grace_seasons"]) and int(two["seasons"]) > 0:
			var last: Dictionary = rv[rv.size() - 1]
			if int(last.get("season", 0)) != season:
				continue
			var seen_last: float = float(last["score"]) + rng.randfn(0.0, noise)
			var seen_two: float = float(two["score"]) + rng.randfn(0.0, noise * 0.7)
			var pat: float = CoachContracts.patience(st, tid, c)
			if seen_last <= float(c0["coord_fire_one"]) - shift - pat:
				why = "a poor season"
			elif int(two["seasons"]) >= 2 and seen_two <= float(c0["coord_fire_two"]) - shift - pat:
				why = "two poor seasons"
		if why != "":
			_fire(st, String(c["id"]), season)
			news.append("%s fire %s %s (%s)." % [_name(st, tid), _title(slot), String(c["name"]), why])
		elif CoachContracts.years_left(c) <= 0:
			_expiring(st, tid, c, slot, season, float(CoachContracts.cfg()["resign_min_coord"]), noise, news, rng)


## A head coach who calls a side cannot fire himself: when he did poorly on it, he hands the calls to a new coordinator (the best pool
## coach of that side, or a coach promoted from within, whichever is better), who replaces the man in the slot.
static func _handoffs(st: CareerState, tid: String, season: int, rng: RandomNumberGenerator, news: Array) -> void:
	var c0: Dictionary = cfg()
	var nxt: int = season + 1
	var hc: Dictionary = CoachingStaff.in_slot(st, tid, "hc")
	if hc.is_empty() or int(hc.get("since", 0)) == nxt:
		return
	var r: TeamRoster = st.rosters[tid]
	for side in ["offense", "defense"]:
		var pcl: Dictionary = CoachingStaff.play_caller(st, tid, side)
		if String(pcl["title"]) != "HC":
			continue
		var scores: Array = []      # his seasons calling this side in this job, newest first
		var rv: Array = hc.get("reviews", [])
		for i in range(rv.size() - 1, -1, -1):
			var line: Dictionary = rv[i]
			if String(line.get("team", "")) != tid or int(line.get("season", 0)) < int(hc.get("since", 0)) or not (line.get("calls", {}) as Dictionary).has(side):
				break
			scores.append(float(line["calls"][side]))
		if scores.is_empty() or int(rv[rv.size() - 1].get("season", 0)) != season:
			continue
		var two: float = (scores[0] * 0.6 + scores[1] * 0.4) if scores.size() >= 2 else 0.0
		if scores[0] > float(c0["handoff_one"]) and (scores.size() < 2 or two > float(c0["handoff_two"])):
			continue
		var slot: String = "oc" if side == "offense" else "dc"
		var old: Dictionary = CoachingStaff.in_slot(st, tid, slot)
		var pick: Dictionary = _best_coordinator(st, tid, slot, season, rng)
		var ho: Dictionary = hc.get("handed_off", {})
		if not old.is_empty() and String(old["id"]) != String(hc["id"]) and CoachingStaff.rating(old) >= CoachingStaff.rating(pick):
			# nobody better out there: the calls go to the coordinator he has
			if bool(pick.get("within", false)):
				st.coaches.erase(String(pick["id"]))
			r.calls[side] = String(old["id"])
			ho[side] = nxt
			hc["handed_off"] = ho
			CoachingStaff.sync(st, tid)
			news.append("%s head coach %s gives up the %s play calls to %s %s." % [_name(st, tid), String(hc["name"]), side, _title(slot), String(old["name"])])
			continue
		if not old.is_empty() and String(old["id"]) != String(hc["id"]):
			_fire(st, String(old["id"]), season)
		elif not old.is_empty():
			r.staff.erase(slot)      # (he held the slot himself: it goes to the new man)
		_move(st, String(pick["id"]), tid, slot, nxt)
		var how: String = "promoted from within" if bool(pick.get("within", false)) else "from the pool"
		pick.erase("within")
		pick.erase("fired")
		r.calls[side] = String(pick["id"])
		ho[side] = nxt
		hc["handed_off"] = ho
		CoachingStaff.sync(st, tid)
		news.append("%s head coach %s gives up the %s play calls to new %s %s (%s)." % [_name(st, tid), String(hc["name"]), side, _title(slot), String(pick["name"]), how])


## A coordinator candidate's value: his rating, lifted (or lowered) by how his last job went.
static func _coord_value(c: Dictionary) -> float:
	var s: Dictionary = recent_standing(c)
	return CoachingStaff.rating(c) + 3.0 * clampf(float(s["score"]), -1.0, 1.0) - maxf(0.0, float(c["age"]) - 64.0) * 0.5


## The best man for a coordinator slot: the best pool coach of the slot's side (not one this team just fired), or one promoted from within
## when he is better. A man promoted from within carries "within": true.
static func _best_coordinator(st: CareerState, tid: String, slot: String, season: int, rng: RandomNumberGenerator) -> Dictionary:
	var side: String = String(CoachingStaff.ROLE_SIDE[slot])
	var best: Dictionary = {}
	var best_v: float = -1e9
	for pid in st.coach_pool:
		var p: Dictionary = st.coaches.get(pid, {})
		if p.is_empty() or p.has("retired") or String(p.get("side", "")) != side or _just_fired_by(p, tid, season):
			continue
		if CoachContracts.refuses(st, p, tid, season) or not CoachContracts.affordable(st, tid, slot, CoachContracts.ask(st, p, slot, season + 1), season + 1):
			continue      # (he will not come to a losing team, or the owner cannot pay what he asks)
		var v: float = _coord_value(p)
		if v > best_v:
			best_v = v
			best = p
	var inside: Dictionary = from_within(st, "coordinator", side, rng)
	if best.is_empty() or CoachingStaff.rating(inside) > best_v:
		return inside
	st.coaches.erase(String(inside["id"]))
	return best


## Every empty coordinator job is filled (the worst teams first).
static func fill_coordinators(st: CareerState, season: int, rng: RandomNumberGenerator, news: Array) -> void:
	var nxt: int = season + 1
	for tid in _worst_first(st, season, st.rosters.keys()):
		for slot in ["oc", "dc", "st"]:
			if not CoachingStaff.in_slot(st, tid, slot).is_empty():
				continue
			var pick: Dictionary = _best_coordinator(st, tid, slot, season, rng)
			var within: bool = bool(pick.get("within", false))
			var past_hc: bool = was_head_coach(pick)
			pick.erase("within")
			pick.erase("fired")
			_move(st, String(pick["id"]), tid, slot, nxt)
			news.append("%s hire %s %s (%s)." % [_name(st, tid), _title(slot), String(pick["name"]), "promoted from within" if within else ("a former head coach" if past_hc else "from the pool")])


## The pool loses the old and the long idle.
static func _retire_pool(st: CareerState, season: int, rng: RandomNumberGenerator, news: Array) -> void:
	var rt: Dictionary = cfg()["retire"]
	var keep: Array = []
	var gone: int = 0
	for pid in st.coach_pool:
		var c: Dictionary = st.coaches.get(pid, {})
		if c.is_empty():
			continue
		var age: int = int(c["age"])
		var idle: int = season - int(c.get("pool_since", season))
		var p: float = 0.0
		if age >= int(rt["pool_old_age"]):
			p = float(rt["pool_old_chance"])
		elif age >= int(rt["pool_age"]):
			p = float(rt["pool_chance"])
		if idle >= int(rt["pool_idle_seasons"]):
			p = maxf(p, float(rt["pool_idle_chance"]))
		if rng.randf() < p:
			c["retired"] = season
			gone += 1
			if was_head_coach(c):
				news.append("Former head coach %s retires at %d." % [String(c["name"]), age])
		else:
			keep.append(pid)
	st.coach_pool = keep


## Every ten seasons (CareerPurge): coaches retired more than purge_after_seasons ago are forgotten. Returns how many.
static func purge(st: CareerState, year: int) -> int:
	var after: int = int(cfg()["purge_after_seasons"])
	var gone: Array = []
	for cid in st.coaches:
		var c: Dictionary = st.coaches[cid]
		if c.has("retired") and String(c.get("team", "")) == "" and year - int(c["retired"]) > after:
			gone.append(cid)
	for g in gone:
		st.coaches.erase(g)
		st.coach_pool.erase(g)
	return gone.size()


# ------------------------------------------------------------------------------------------------------------ during the season

## After a week's games (from week from_week): an owner whose team is awful and far under what its roster should do may fire his head
## coach now. Returns the news lines.
static func mid_season(st: CareerState, week: int) -> Array:
	var news: Array = []
	var ms: Dictionary = cfg()["mid_season"]
	if week < int(ms["from_week"]) or week >= st.league.regular_season_weeks():
		return news
	var year: int = int(st.season.get("year", st.calendar.year()))
	var done: int = int(st.season.get("mid_firings", 0))
	if done >= int(ms["max_per_season"]):
		return news
	var s: Standings = CareerSeason.standings(st)
	var cands: Array = []
	for tid in st.rosters:
		if not s.teams.has(tid) or s.games_played(String(tid)) < int(ms["from_week"]) - 1 or s.win_pct(String(tid)) > float(ms["max_win_pct"]):
			continue
		var hc: Dictionary = CoachingStaff.in_slot(st, String(tid), "hc")
		if hc.is_empty() or int(hc.get("since", year)) >= year or hc.has("interim"):
			continue      # (not in his first season)
		var std: Dictionary = PerformanceReview.coach_standing(hc)
		if int(std["seasons"]) > 0 and float(std["score"]) >= float(ms["protected_standing"]):
			continue      # (an owner trusts a coach with a good record here)
		cands.append(String(tid))
	if cands.is_empty():
		return news
	var rows: Dictionary = PerformanceReview.compute(st)
	cands.sort()
	var rng: RandomNumberGenerator = _rng(st, "mid", year * 100 + week)
	for tid2 in cands:
		var row: Dictionary = rows.get(tid2, {})
		if row.is_empty() or rng.randf() >= float(ms["chance"]):
			continue
		var hc2: Dictionary = CoachingStaff.in_slot(st, tid2, "hc")
		if float(row["scores"]["team"]) > float(ms["max_team_score"]) - CoachContracts.patience(st, tid2, hc2):
			continue
		news.append(fire_mid_season(st, tid2, year, week, rng, s.record_text(tid2)))
		st.season["mid_firings"] = done + 1
		break      # (one a week at most)
	_log(st, news)
	return news


## Fires a team's head coach during the season: the best coordinator is the interim head coach (his old job, and the fired man's own
## coordinator slot if he held one, are filled from within until the season's end). `week`: the last week played. Returns the news line.
static func fire_mid_season(st: CareerState, tid: String, year: int, week: int, rng: RandomNumberGenerator, record: String = "") -> String:
	var hc: Dictionary = CoachingStaff.in_slot(st, tid, "hc")
	var held: Array = CoachingStaff.slots_of(st, String(hc["id"]))
	_fire(st, String(hc["id"]), year)
	var best: Dictionary = {}
	var best_v: float = -1e9
	var from: String = ""
	for slot in ["oc", "dc", "st"]:
		var c: Dictionary = CoachingStaff.in_slot(st, tid, slot)
		if c.is_empty():
			continue
		var v: float = CoachingStaff.rating(c) + (float(c.get("leadership", 64)) - 64.0) / 4.0 - (6.0 if slot == "st" else 0.0)
		if v > best_v:
			best_v = v
			best = c
			from = slot
	var line: String = "%s fire head coach %s during the season%s." % [_name(st, tid), String(hc["name"]), (" at " + record) if record != "" else ""]
	if best.is_empty():
		var g: Dictionary = from_within(st, "head_coach", "offense", rng)
		g.erase("within")
		CoachingStaff.assign(st, String(g["id"]), tid, "hc", year)
		g["interim"] = {"season": year, "week": week + 1, "from": ""}
		CoachContracts.sign(st, g, "hc", year, false, int(CoachContracts.cfg()["interim_years"]))
		g["mid_hire"] = {"season": year, "team": tid, "week": week + 1}
		return line + " %s is the interim head coach." % String(g["name"])
	var r: TeamRoster = st.rosters[tid]
	r.staff.erase(from)
	CoachingStaff.assign(st, String(best["id"]), tid, "hc", year)
	best["interim"] = {"season": year, "week": week + 1, "from": from}
	best["mid_hire"] = {"season": year, "team": tid, "week": week + 1}
	var acting_slots: Array = [from]
	for hs in held:
		if hs != "hc" and not acting_slots.has(hs):
			acting_slots.append(hs)
	for slot2 in acting_slots:
		if not CoachingStaff.in_slot(st, tid, slot2).is_empty():
			continue
		var a: Dictionary = from_within(st, "coordinator", String(CoachingStaff.ROLE_SIDE[slot2]), rng)
		a.erase("within")
		CoachingStaff.assign(st, String(a["id"]), tid, slot2, year)
		a["acting"] = {"season": year, "slot": slot2}
		CoachContracts.sign(st, a, slot2, year, false, int(CoachContracts.cfg()["interim_years"]))
		a["mid_hire"] = {"season": year, "team": tid, "week": week + 1}
	CoachingStaff.sync(st, tid)
	return line + " %s %s is the interim head coach." % [_title(from).capitalize(), String(best["name"])]
