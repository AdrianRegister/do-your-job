class_name GeneralManager
extends RefCounted
## The front office of a team (data/career/gms.json). Real GMs at the start; a GM whose team keeps losing is fired and replaced by a
## generated one. st.gms[team] = {name, scouting, negotiation, cap, aggression, philosophy, since, real, records [win pct by season]}.

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = DataLoader.load_json("res://data/career/gms.json")
	return _cfg


## Every team gets its GM (a no-op when it already has one).
static func ensure(st: CareerState) -> bool:
	var changed: bool = false
	var real: Dictionary = cfg()["gms"]
	for tid in st.rosters:
		if st.gms.has(tid):
			continue
		var g: Dictionary
		if real.has(tid):
			g = (real[tid] as Dictionary).duplicate(true)
			g["real"] = true
		else:
			g = generate(st.rng())
		g["since"] = st.calendar.year()
		g["records"] = []
		st.gms[String(tid)] = g
		changed = true
	for tid2 in st.gms:      # (a save from before the GMs' ages: the shipped age, moved on by the seasons since 2026, or a generated one)
		var g2: Dictionary = st.gms[tid2]
		if g2.has("age"):
			continue
		var rd: Dictionary = real.get(tid2, {})
		if String(rd.get("name", "")) == String(g2.get("name", "")) and rd.has("age"):
			g2["age"] = int(rd["age"]) + maxi(0, st.calendar.year() - 2026)
			if rd.has("successor") and not g2.has("successor"):
				g2["successor"] = (rd["successor"] as Dictionary).duplicate(true)
		else:
			g2["age"] = _gen_age(st.rng())
		changed = true
	return changed


static func _gen_age(rng: RandomNumberGenerator) -> int:
	var ga: Array = cfg()["gen_age"]
	return clampi(roundi(rng.randfn(float(ga[0]), float(ga[1]))), int(ga[2]), int(ga[3]))


static func generate(rng: RandomNumberGenerator) -> Dictionary:
	var c: Dictionary = cfg()
	var nm: String = "%s %s" % [(c["first_names"] as Array)[rng.randi() % (c["first_names"] as Array).size()], (c["last_names"] as Array)[rng.randi() % (c["last_names"] as Array).size()]]
	var phil: Array = ["win_now", "balanced", "balanced", "builder"]
	return {"name": nm, "scouting": clampi(int(rng.randfn(68.0, 9.0)), 42, 92), "negotiation": clampi(int(rng.randfn(68.0, 9.0)), 42, 92),
			"cap": clampi(int(rng.randfn(68.0, 9.0)), 42, 92), "aggression": clampi(int(rng.randfn(58.0, 14.0)), 20, 92),
			"philosophy": phil[rng.randi() % phil.size()], "real": false, "age": _gen_age(rng)}


static func of(st: CareerState, tid: String) -> Dictionary:
	return st.gms.get(tid, {"name": "?", "scouting": 65, "negotiation": 65, "cap": 65, "aggression": 50, "philosophy": "balanced"})


## How wrongly this GM sees other teams' players: the standard deviation of his error, in rating points (0 for a perfect scout).
static func scout_noise(gm: Dictionary) -> float:
	return (100.0 - float(gm.get("scouting", 65))) / 100.0 * 7.0


## The team's window this season, as the GM declared it: "win_now", "balanced" or "rebuild". Before he has declared one (an old save,
## the first days of a career) it follows his philosophy, his lean (a builder rebuilds).
static func mode(gm: Dictionary) -> String:
	if gm.has("window"):
		return String(gm["window"])
	var lean: String = String(gm.get("philosophy", "balanced"))
	return "rebuild" if lean == "builder" else lean


static func mode_of(st: CareerState, tid: String) -> String:
	return mode(of(st, tid))


## Every team's window: team id -> mode.
static func modes(st: CareerState) -> Dictionary:
	var out: Dictionary = {}
	for tid in st.rosters:
		out[String(tid)] = mode_of(st, String(tid))
	return out


## Win-now GMs value veterans and picks lower; a rebuild the reverse. Returns a multiplier for the value of a player aged `age` to him.
static func age_taste(gm: Dictionary, age: int) -> float:
	match mode(gm):
		"win_now":
			return 1.12 if age >= 28 else (0.92 if age <= 23 else 1.0)
		"rebuild":
			return 0.88 if age >= 29 else (1.1 if age <= 24 else 1.0)
	return 1.0


## How much a window changes the price a front office puts on a draft pick: a win-now team would rather have players, a rebuild picks.
static func pick_taste(gm: Dictionary) -> float:
	match mode(gm):
		"win_now":
			return 0.9
		"rebuild":
			return 1.12
	return 1.0


## How much more a team in this window wants a free agent of this age (added to its interest, in rating points): a team going for it
## wants proven veterans, a rebuild young players and not men past 29.
static func fa_interest(m: String, age: int) -> float:
	match m:
		"win_now":
			return 3.0 if age >= 27 else 0.0
		"rebuild":
			return -4.0 if age >= 29 else (2.0 if age <= 25 else 0.0)
	return 0.0


## The share of the cap a team in this window keeps free in free agency (a rebuild saves room for its young players' next deals).
static func cap_reserve(m: String) -> float:
	return 0.06 if m == "rebuild" else 0.0


## The window score of a team (see gms.json "window"): above zero it should push, below zero rebuild. Returns {score, parts}.
static func window_score(st: CareerState, tid: String, ranks: Dictionary) -> Dictionary:
	var w: Dictionary = cfg()["window"]
	var g: Dictionary = of(st, tid)
	var r: TeamRoster = st.rosters[tid]
	var n: int = maxi(st.rosters.size() - 1, 1)
	var strength: float = float(ranks.get(tid, n / 2)) / float(n) * 2.0 - 1.0
	var recs: Array = g.get("records", [])
	var last: float = (float(recs[recs.size() - 1]) - 0.5) * 2.0 if not recs.is_empty() else 0.0
	var qb: float = 0.0
	if r.depth.has("QB") and st.players.has(r.depth["QB"]):
		var q: PlayerRecord = st.players[r.depth["QB"]]
		var qo: float = CareerProgression.overall(q)
		if qo >= float(w["qb_good_overall"]) and q.age <= int(w["qb_prime_age"]):
			qb = float(w["qb_good"])
		elif qo < float(w["qb_poor_overall"]):
			qb = float(w["qb_poor"])
	var age_sum: float = 0.0
	var age_n: int = 0
	for slot in DepthRules.BASE_SLOTS:
		if r.depth.has(slot) and st.players.has(r.depth[slot]):
			age_sum += float((st.players[r.depth[slot]] as PlayerRecord).age)
			age_n += 1
	var avg_age: float = age_sum / float(maxi(age_n, 1))
	var old: float = float(w["old"]) if avg_age >= float(w["old_age"]) and strength < 0.0 else 0.0
	var cap_k: int = Contracts.cap_k(st.calendar.year())
	var cap: float = float(w["cap"]) if float(Contracts.cap_space_k(st, tid)) >= float(w["cap_room_share"]) * float(cap_k) else 0.0
	var lean: float = float((w["lean"] as Dictionary).get(String(g.get("philosophy", "balanced")), 0.0))
	var parts: Dictionary = {"strength": float(w["strength"]) * strength, "last": float(w["last"]) * last, "qb": qb, "old": old, "cap": cap, "lean": lean}
	var score: float = 0.0
	for k in parts:
		score += float(parts[k])
	return {"score": score, "parts": parts, "avg_age": avg_age}


## The mode a score points to, given the window he is in now (once in a window he needs a clear change to leave it) and how many seasons
## in a row he has been in it (`run`: before min_seasons he leaves it only for the other end).
static func mode_for(score: float, current: String, run: int = 99) -> String:
	var w: Dictionary = cfg()["window"]
	if run < int(w["min_seasons"]):
		if current == "win_now" and score <= float(w["rebuild_at"]):
			return "rebuild"
		if current == "rebuild" and score >= float(w["win_now_at"]):
			return "win_now"
		return current
	if current == "win_now" and score >= float(w["stay_win_now"]):
		return "win_now"
	if current == "rebuild" and score <= float(w["stay_rebuild"]):
		return "rebuild"
	if score >= float(w["win_now_at"]):
		return "win_now"
	if score <= float(w["rebuild_at"]):
		return "rebuild"
	return "balanced"


const MODE_LABEL: Dictionary = {"win_now": "win-now", "balanced": "balanced", "rebuild": "rebuilding"}


## Every GM declares his team's window for `season` (before the draft and free agency, which follow it). The window is kept by season in
## gm.windows ([{season, mode, score}]), so he is later judged against what he said. Returns the news lines (a change of window).
static func declare_windows(st: CareerState, season: int) -> Array:
	var news: Array = []
	var ranks: Dictionary = TradeEngine.strength_ranks(st)
	var tids: Array = st.gms.keys()
	tids.sort()
	for tid in tids:
		if not st.rosters.has(tid):
			continue
		var g: Dictionary = st.gms[tid]
		var wins: Array = g.get("windows", [])
		if not wins.is_empty() and int((wins[wins.size() - 1] as Dictionary).get("season", 0)) == season:
			continue      # already declared this season
		var had: bool = g.has("window")
		var before: String = mode(g)
		var ws: Dictionary = window_score(st, String(tid), ranks)
		var m: String = mode_for(float(ws["score"]), before, window_run(g)) if had else mode_for(float(ws["score"]), "balanced")
		g["window"] = m
		wins.append({"season": season, "mode": m, "score": CareerJson.q(float(ws["score"]), 2)})
		g["windows"] = wins
		st.gms[tid] = g
		if had and m != before:
			news.append("%s: GM %s declares a %s window (was %s)." % [(st.rosters[tid] as TeamRoster).display_name(), String(g.get("name", "?")), MODE_LABEL[m], MODE_LABEL.get(before, before)])
	return news


## How many seasons in a row (to the last one declared) the GM has been in his current window.
static func window_run(gm: Dictionary) -> int:
	var wins: Array = gm.get("windows", [])
	var m: String = mode(gm)
	var n: int = 0
	for i in range(wins.size() - 1, -1, -1):
		if String((wins[i] as Dictionary).get("mode", "")) != m:
			break
		n += 1
	return n


## The seasons the GM has spent in each window since he was hired: {win_now, balanced, rebuild}.
static func window_seasons(gm: Dictionary) -> Dictionary:
	var out: Dictionary = {"win_now": 0, "balanced": 0, "rebuild": 0}
	for wv in gm.get("windows", []):
		var m: String = String((wv as Dictionary).get("mode", "balanced"))
		out[m] = int(out.get(m, 0)) + 1
	return out


## The share of a deal's surplus this GM wins: -0.08..+0.08 of the value around fair (his negotiation against the other's).
static func edge(gm: Dictionary, other: Dictionary) -> float:
	return (float(gm.get("negotiation", 65)) - float(other.get("negotiation", 65))) / 100.0 * 0.16


## The owner's verdict on his GM after `season` (his PerformanceReview gm scores in this job): {fired, why, standing}.
static func _owner_verdict(st: CareerState, tid: String, g: Dictionary, season: int) -> Dictionary:
	var rc: Dictionary = cfg()["review"]
	var since: int = int(g.get("since", 0))
	var rv: Array = g.get("reviews", [])
	var two: Dictionary = PerformanceReview.blended(rv, "", since, "", 2)
	var three: Dictionary = PerformanceReview.blended(rv, "", since, "", 3)
	var out: Dictionary = {"fired": false, "why": "", "standing": PerformanceReview.gm_standing(g)}
	if season - since + 1 <= int(rc["grace_seasons"]):
		return out
	var last: float = float((rv[rv.size() - 1] as Dictionary).get("score", 0.0)) if not rv.is_empty() else 0.0
	if last <= float(rc["fire_one"]):
		out["fired"] = true
		out["why"] = "a disastrous season"
	elif int(two["seasons"]) >= 2 and float(two["score"]) <= float(rc["fire_two"]):
		out["fired"] = true
		out["why"] = "two poor seasons for the roster he built"
	elif int(three["seasons"]) >= 3 and float(three["score"]) <= float(rc["fire_three"]):
		out["fired"] = true
		out["why"] = "three seasons under expectations"
	elif int(two["seasons"]) >= 2 and float(two["score"]) < float(rc["win_now_fail"]):
		var failed: int = 0
		for y in [season, season - 1]:
			var row: Dictionary = (st.reviews.get(str(y), {}) as Dictionary).get(tid, {})
			if String(row.get("mode", "")) == "win_now" and not bool((row.get("playoffs", {}) as Dictionary).get("made", false)):
				failed += 1
		if failed == 2:
			out["fired"] = true
			out["why"] = "a win-now window that missed the playoffs twice"
	return out


## Is this GM the team's owner (gms.json "owner": true, by his name, so a save from before the flag knows him too)?
static func is_owner(g: Dictionary, tid: String) -> bool:
	var real: Dictionary = (cfg()["gms"] as Dictionary).get(tid, {})
	return bool(g.get("owner", false)) or (bool(real.get("owner", false)) and String(real.get("name", "")) == String(g.get("name", "")))


## At the end of a season: record each team's result and fire the GMs whose results over what was expected (PerformanceReview) are poor
## for too long. Returns the news lines.
static func review(st: CareerState, season: int) -> Array:
	var c: Dictionary = cfg()
	var news: Array = []
	var sd: Dictionary = st.standings.get(str(season), {})
	if sd.is_empty():
		return news
	var s: Standings = Standings.from_dict(sd)
	var tids: Array = st.gms.keys()
	tids.sort()
	for tid in tids:
		var g: Dictionary = st.gms[tid]
		var recs: Array = g.get("records", [])
		recs.append(CareerJson.q(s.win_pct(String(tid)), 3))
		g["records"] = recs
		var bad_n: int = int(c["fire_after_bad"])
		var med_n: int = int(c["fire_after_mediocre"])
		var fired: bool = false
		var why: String = ""
		var rv: Array = g.get("reviews", [])
		var owner: bool = is_owner(g, String(tid))      # (the owner is his own GM: nobody fires him)
		if owner:
			pass
		elif not rv.is_empty() and int((rv[rv.size() - 1] as Dictionary).get("season", 0)) == season:
			var vd: Dictionary = _owner_verdict(st, String(tid), g, season)
			fired = bool(vd["fired"])
			why = String(vd["why"])
		elif recs.size() >= bad_n:
			fired = true
			for i in range(recs.size() - bad_n, recs.size()):
				if float(recs[i]) >= float(c["bad_pct"]):
					fired = false
		if not owner and not fired and recs.size() >= med_n:
			fired = true
			for j in range(recs.size() - med_n, recs.size()):
				if float(recs[j]) >= float(c["mediocre_pct"]):
					fired = false
		if fired:
			var old: String = String(g["name"])
			var ng: Dictionary = generate(st.rng())
			ng["since"] = season + 1
			ng["records"] = []
			ng["windows"] = []      # the new GM declares his own window
			st.gms[tid] = ng
			news.append("%s fire general manager %s%s; %s takes over." % [(st.rosters[tid] as TeamRoster).display_name(), old, (" (%s)" % why) if why != "" else "", String(ng["name"])])
			continue
		# a year older; the old retire (an owner steps down, and his family's successor takes over)
		g["age"] = int(g.get("age", 50)) + 1
		st.gms[tid] = g
		if _retires(g, owner, String(tid), season, st.seed_value):
			var nm: String = String(g["name"])
			var age: int = int(g["age"])
			var ng2: Dictionary
			var succ: Dictionary = g.get("successor", {})
			if owner and not succ.is_empty():
				ng2 = succ.duplicate(true)
				ng2["real"] = true
			else:
				ng2 = generate(st.rng())
			ng2["since"] = season + 1
			ng2["records"] = []
			ng2["windows"] = []
			st.gms[tid] = ng2
			var team: String = (st.rosters[tid] as TeamRoster).display_name()
			if owner:
				news.append("%s: owner and general manager %s steps down at %d; %s takes over%s." % [team, nm, age, String(ng2["name"]), " the football operation" if bool(ng2.get("owner", false)) else " as general manager"])
			else:
				news.append("%s general manager %s retires at %d; %s takes over." % [team, nm, age, String(ng2["name"])])
	return news


## Does this GM leave the job this offseason by age (an owner-GM steps down later and more slowly)? Fixed for a GM and a season.
static func _retires(g: Dictionary, owner: bool, tid: String, season: int, seed_value: int) -> bool:
	var rc: Dictionary = cfg()["retire"]
	var age: int = int(g.get("age", 50))
	var from: int = int(rc["owner_from"] if owner else rc["from_age"])
	if age < from:
		return false
	if age >= int(rc["owner_max"] if owner else rc["max_age"]):
		return true
	var p: float = float(rc["owner_base"] if owner else rc["base"]) + float(rc["owner_step"] if owner else rc["step"]) * float(age - from)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("gm_retire|%d|%s|%s|%d" % [seed_value, tid, String(g.get("name", "")), season])
	return rng.randf() < p
