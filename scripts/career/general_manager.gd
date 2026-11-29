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
			g = (real[tid] as Dictionary).duplicate()
			g["real"] = true
		else:
			g = generate(st.rng())
		g["since"] = st.calendar.year()
		g["records"] = []
		st.gms[String(tid)] = g
		changed = true
	return changed


static func generate(rng: RandomNumberGenerator) -> Dictionary:
	var c: Dictionary = cfg()
	var nm: String = "%s %s" % [(c["first_names"] as Array)[rng.randi() % (c["first_names"] as Array).size()], (c["last_names"] as Array)[rng.randi() % (c["last_names"] as Array).size()]]
	var phil: Array = ["win_now", "balanced", "balanced", "builder"]
	return {"name": nm, "scouting": clampi(int(rng.randfn(68.0, 9.0)), 42, 92), "negotiation": clampi(int(rng.randfn(68.0, 9.0)), 42, 92),
			"cap": clampi(int(rng.randfn(68.0, 9.0)), 42, 92), "aggression": clampi(int(rng.randfn(58.0, 14.0)), 20, 92),
			"philosophy": phil[rng.randi() % phil.size()], "real": false}


static func of(st: CareerState, tid: String) -> Dictionary:
	return st.gms.get(tid, {"name": "?", "scouting": 65, "negotiation": 65, "cap": 65, "aggression": 50, "philosophy": "balanced"})


## How wrongly this GM sees other teams' players: the standard deviation of his error, in rating points (0 for a perfect scout).
static func scout_noise(gm: Dictionary) -> float:
	return (100.0 - float(gm.get("scouting", 65))) / 100.0 * 7.0


## Win-now GMs value veterans and picks lower; builders the reverse. Returns a multiplier for the value of a player aged `age` to him.
static func age_taste(gm: Dictionary, age: int) -> float:
	match String(gm.get("philosophy", "balanced")):
		"win_now":
			return 1.12 if age >= 28 else (0.92 if age <= 23 else 1.0)
		"builder":
			return 0.88 if age >= 29 else (1.1 if age <= 24 else 1.0)
	return 1.0


## The share of a deal's surplus this GM wins: -0.08..+0.08 of the value around fair (his negotiation against the other's).
static func edge(gm: Dictionary, other: Dictionary) -> float:
	return (float(gm.get("negotiation", 65)) - float(other.get("negotiation", 65))) / 100.0 * 0.16


## At the end of a season: record each team's result and fire the GMs whose teams kept losing. Returns the news lines.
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
		recs.append(snappedf(s.win_pct(String(tid)), 0.001))
		g["records"] = recs
		var bad_n: int = int(c["fire_after_bad"])
		var med_n: int = int(c["fire_after_mediocre"])
		var fired: bool = false
		if recs.size() >= bad_n:
			fired = true
			for i in range(recs.size() - bad_n, recs.size()):
				if float(recs[i]) >= float(c["bad_pct"]):
					fired = false
		if not fired and recs.size() >= med_n:
			fired = true
			for j in range(recs.size() - med_n, recs.size()):
				if float(recs[j]) >= float(c["mediocre_pct"]):
					fired = false
		if fired:
			var old: String = String(g["name"])
			var ng: Dictionary = generate(st.rng())
			ng["since"] = season + 1
			ng["records"] = []
			st.gms[tid] = ng
			news.append("%s fire general manager %s; %s takes over." % [(st.rosters[tid] as TeamRoster).display_name(), old, String(ng["name"])])
		else:
			st.gms[tid] = g
	return news
