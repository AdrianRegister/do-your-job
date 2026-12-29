class_name CoachingStaff
extends RefCounted
## The coaches as people (data/career/coaches.json). st.coaches: coach id -> record; st.coach_pool: the ids of coaches without a job;
## TeamRoster.staff: {hc, oc, dc, st} -> coach id. A head coach who calls his own offense (or defense) holds that slot too (the same id).
## The roster's `coordinators` block (what the engine reads) is a copy kept in step by sync().
##
## A record: {id, name, age, side (offense / defense / special), role (hc / oc / dc / st, "" in the pool), team, play_calling, adaptability,
## leadership, potential {letter, ceiling, growth}, real, since (the season he took this job), history [{season, team, role}]}.
## The ceiling bounds the coach's rating (the mean of play_calling and adaptability); a coach grows toward it until about 52, holds, then
## declines after about 62 (shifted by his growth profile), like a player on a longer clock.

const ROLES: Array = ["hc", "oc", "dc", "st"]
const ROLE_SIDE: Dictionary = {"oc": "offense", "dc": "defense", "st": "special"}
const ROLE_LABEL: Dictionary = {"hc": "Head coach", "oc": "Offensive coordinator", "dc": "Defensive coordinator", "st": "Special teams coordinator"}

static var _cfg: Dictionary = {}
static var _names: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = DataLoader.load_json("res://data/career/coaches.json")
	return _cfg


static func _name_lists() -> Dictionary:
	if _names.is_empty():
		_names = DataLoader.load_json("res://data/career/names.json")
	return _names


# ------------------------------------------------------------------------------------------------------------ reading

static func coach(st: CareerState, cid: String) -> Dictionary:
	return st.coaches.get(cid, {})


## The coach in a team's slot ("hc", "oc", "dc", "st"), or {} when the slot is empty.
static func in_slot(st: CareerState, tid: String, slot: String) -> Dictionary:
	if not st.rosters.has(tid):
		return {}
	return coach(st, String((st.rosters[tid] as TeamRoster).staff.get(slot, "")))


## A coach's rating: the mean of his play calling and adaptability.
static func rating(c: Dictionary) -> float:
	return (float(c.get("play_calling", 60)) + float(c.get("adaptability", 60))) / 2.0


## His defensive style: + plays more nickel and dime, - more base (PackageRules; a record from before the field gets it from his name).
static func nickel_lean(c: Dictionary) -> float:
	return float(c.get("nickel_lean", PackageRules.default_lean(String(c.get("name", "")))))


## His favoured defensive lineup in words, from his nickel lean (shown for defensive coaches): "Heavy nickel" (nickel and dime), "Leans nickel", "Balanced", "Leans base", "Heavy base".
static func lineup_text(c: Dictionary) -> String:
	if c.is_empty():
		return "-"
	var l: float = nickel_lean(c)
	if l >= 0.6:
		return "Heavy nickel"
	if l >= 0.2:
		return "Leans nickel"
	if l > -0.2:
		return "Balanced"
	if l > -0.6:
		return "Leans base"
	return "Base heavy"


static func letter(c: Dictionary) -> String:
	return String((c.get("potential", {}) as Dictionary).get("letter", "C"))


## The slots a coach holds on his team (a head coach who is also his own coordinator holds two).
static func slots_of(st: CareerState, cid: String) -> Array:
	var c: Dictionary = coach(st, cid)
	var out: Array = []
	if c.is_empty() or not st.rosters.has(String(c.get("team", ""))):
		return out
	var sf: Dictionary = (st.rosters[String(c["team"])] as TeamRoster).staff
	for s in ROLES:
		if String(sf.get(s, "")) == cid:
			out.append(s)
	return out


# ------------------------------------------------------------------------------------------------------------ letters

## [lowest, highest] ceiling of a coach's letter (the coaches' own bands).
static func band(lt: String) -> Array:
	return (cfg()["letter_bands"] as Dictionary).get(lt, [64, 67])


## The coach letter whose band holds this ceiling.
static func letter_for_ceiling(ceiling: int) -> String:
	var bands: Dictionary = cfg()["letter_bands"]
	for lt in bands:
		if ceiling >= int(bands[lt][0]):
			return String(lt)
	return "F"


static func pick_ceiling(lt: String, rng: RandomNumberGenerator) -> int:
	var b: Array = band(lt)
	return rng.randi_range(int(b[0]), int(b[1]))


# ------------------------------------------------------------------------------------------------------------ making coaches

static func _new_id(st: CareerState) -> String:
	var n: int = int(st.settings.get("coach_seq", 0)) + 1
	st.settings["coach_seq"] = n
	return "C%05d" % n


## Clamps and rounds the two ratings to one decimal.
static func _set_ratings(c: Dictionary, pc: float, ad: float) -> void:
	var w: Dictionary = cfg()
	c["play_calling"] = CareerJson.q(clampf(pc, float(w["rating_min"]), float(w["rating_max"])), 1)
	c["adaptability"] = CareerJson.q(clampf(ad, float(w["rating_min"]), float(w["rating_max"])), 1)


## A real coach's hidden potential: room above his rating that shrinks to nothing by his peak age (the same idea as the real players').
static func _real_potential(c: Dictionary, rng: RandomNumberGenerator) -> void:
	var w: Dictionary = cfg()
	var o: float = rating(c)
	var years: float = maxf(0.0, float(w["peak_age"]) - float(c["age"]))
	var room: float = years * 0.35 * rng.randf_range(0.4, 1.4) + rng.randf_range(0.0, 1.5)
	var ceiling: int = clampi(roundi(o + room), int(w["rating_min"]), int(w["rating_max"]))
	ceiling = maxi(ceiling, ceili(o))
	c["potential"] = {"letter": letter_for_ceiling(ceiling), "ceiling": ceiling, "growth": CareerPotential.pick_growth(rng)}


static func _record(st: CareerState, name: String, age: int, side: String, pc: float, ad: float, lead: float, real: bool) -> Dictionary:
	var c: Dictionary = {"id": _new_id(st), "name": name, "age": age, "side": side, "role": "", "team": "", "leadership": CareerJson.q(clampf(lead, 30.0, 99.0), 1),
			"real": real, "since": 0, "history": [], "nickel_lean": PackageRules.default_lean(name)}
	_set_ratings(c, pc, ad)
	return c


static func _pick_letter(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total: float = 0.0
	for k in weights:
		total += float(weights[k])
	var r: float = rng.randf() * total
	for k2 in weights:
		r -= float(weights[k2])
		if r <= 0.0:
			return String(k2)
	return String(weights.keys()[weights.size() - 1])


static func _random_name(st: CareerState, rng: RandomNumberGenerator) -> String:
	var nl: Dictionary = _name_lists()
	var first: Array = nl["first"]
	var last: Array = nl["last"]
	var taken: Dictionary = {}
	for cid in st.coaches:
		taken[String((st.coaches[cid] as Dictionary).get("name", ""))] = true
	for i in 40:
		var nm: String = "%s %s" % [first[rng.randi() % first.size()], last[rng.randi() % last.size()]]
		if not taken.has(nm):
			return nm
	return "%s %s" % [first[rng.randi() % first.size()], last[rng.randi() % last.size()]]


## A generated coach (a promotion from within, or the pool's answer when it is empty), by the player-generation rules: a letter from the
## coaches' weights (A and A+ are very rare), a ceiling inside its band, and a start below the ceiling by how far he is from his peak.
## `kind` is "coordinator" or "head_coach"; `side` offense / defense / special. He is added to st.coaches without a job.
static func generate(st: CareerState, kind: String, side: String, rng: RandomNumberGenerator) -> Dictionary:
	var w: Dictionary = cfg()
	var lt: String = _pick_letter(w["generated_letter_weights"], rng)
	var ceiling: int = pick_ceiling(lt, rng)
	var ga: Array = (w["gen_age"] as Dictionary).get(kind, w["gen_age"]["coordinator"])
	var age: int = clampi(roundi(rng.randfn(float(ga[0]), float(ga[1]))), int(ga[2]), int(ga[3]))
	var gap: float = minf(maxf(0.0, float(w["peak_age"]) - float(age)) * float(w["gap_per_year"]), float(w["gap_max"])) + rng.randf_range(0.5, 2.5)
	var now: float = float(ceiling) - gap
	var pc: float = now - float(w["adapt_offset"]) / 2.0 + rng.randfn(0.0, float(w["split_sd"]))
	var ad: float = now + float(w["adapt_offset"]) / 2.0 + rng.randfn(0.0, float(w["split_sd"]))
	var lead: float = rng.randfn(float(w["leadership_mean"]), float(w["leadership_sd"])) + (4.0 if kind == "head_coach" else 0.0)
	var over: float = (pc + ad) / 2.0 - (float(ceiling) - 0.5)
	if over > 0.0:
		pc -= over      # (the split between the two ratings must not lift him over his ceiling)
		ad -= over
	var c: Dictionary = _record(st, _random_name(st, rng), age, side, pc, ad, lead, false)
	c["potential"] = {"letter": lt, "ceiling": ceiling, "growth": CareerPotential.pick_growth(rng)}
	st.coaches[String(c["id"])] = c
	return c


# ------------------------------------------------------------------------------------------------------------ jobs

## Puts a coach in a team's slot (he leaves the pool; whoever held the slot is NOT moved: the caller decides where he goes).
static func assign(st: CareerState, cid: String, tid: String, slot: String, season: int) -> void:
	var c: Dictionary = st.coaches[cid]
	var r: TeamRoster = st.rosters[tid]
	r.staff[slot] = cid
	st.coach_pool.erase(cid)
	var new_role: String = "hc" if String(r.staff.get("hc", "")) == cid else slot      # his job title: a head coach who also calls a side is the head coach
	if String(c.get("team", "")) != tid or String(c.get("role", "")) != new_role:
		c["since"] = season
		if new_role == "hc":
			c.erase("handed_off")      # (a head coach in a new job calls his side again until he hands it off there)
	c.erase("pool_since")
	c["team"] = tid
	c["role"] = new_role
	sync(st, tid)


## Takes a coach off his team (every slot he held there is emptied) and puts him in the pool (`season`: when he entered it).
static func to_pool(st: CareerState, cid: String, season: int = 0) -> void:
	release(st, cid)
	var c: Dictionary = st.coaches[cid]
	c["pool_since"] = season if season > 0 else st.calendar.year()
	if not st.coach_pool.has(cid):
		st.coach_pool.append(cid)


## Takes a coach off his team (every slot he held there is emptied, and any calls given to him), without putting him anywhere.
static func release(st: CareerState, cid: String) -> void:
	var c: Dictionary = st.coaches[cid]
	var tid: String = String(c.get("team", ""))
	if st.rosters.has(tid):
		var r: TeamRoster = st.rosters[tid]
		for s in ROLES:
			if String(r.staff.get(s, "")) == cid:
				r.staff.erase(s)
		for side in r.calls.keys():
			if String(r.calls[side]) == cid:
				r.calls.erase(side)
		sync(st, tid)
	c["team"] = ""
	c["role"] = ""


## Who calls a side's plays ("offense" or "defense"): {coach, title ("HC", "OC" or "DC"), coordinator (the man in the slot, or {})}.
## The head coach calls his own side when his play calling beats his coordinator's (or the slot is empty). A team may have decided
## otherwise (TeamRoster.calls: side -> coach id, set when a head coach hands the calls to a coordinator he hired): that stands
## while the man is still on the staff. Special teams are always the coordinator's.
static func play_caller(st: CareerState, tid: String, side: String) -> Dictionary:
	var r: TeamRoster = st.rosters[tid]
	var slot: String = "oc" if side == "offense" else "dc"
	var hc: Dictionary = coach(st, String(r.staff.get("hc", "")))
	var co: Dictionary = coach(st, String(r.staff.get(slot, "")))
	var title: String = slot.to_upper()
	var chosen: String = String(r.calls.get(side, ""))
	if chosen != "" and (chosen == String(r.staff.get("hc", "")) or chosen == String(r.staff.get(slot, ""))):
		var cc: Dictionary = coach(st, chosen)
		return {"coach": cc, "title": "HC" if chosen == String(r.staff.get("hc", "")) else title, "coordinator": co}
	var handed: bool = (hc.get("handed_off", {}) as Dictionary).has(side)      # (he gave the calls away: they stay with the coordinator)
	if not hc.is_empty() and String(hc.get("side", "")) == side and (co.is_empty() or String(co["id"]) == String(hc["id"]) or (not handed and float(hc["play_calling"]) > float(co["play_calling"]))):
		return {"coach": hc, "title": "HC", "coordinator": co if co.is_empty() or String(co["id"]) != String(hc["id"]) else {}}
	return {"coach": co, "title": title, "coordinator": co}


## Copies the staff into the roster's `coordinators` block, the names and ratings the engine reads: oc and dc hold the side's PLAY-CALLER
## (the head coach when he calls it, title "HC"), with the coordinator's own name kept beside him; st the special teams coordinator.
static func sync(st: CareerState, tid: String) -> void:
	var r: TeamRoster = st.rosters[tid]
	var co: Dictionary = r.coordinators
	var hc: Dictionary = coach(st, String(r.staff.get("hc", "")))
	if not hc.is_empty():
		co["head_coach"] = String(hc["name"])
	for s in ["oc", "dc", "st"]:
		var c: Dictionary
		var title: String = s.to_upper()
		var coord: Dictionary = coach(st, String(r.staff.get(s, "")))
		if s == "st":
			c = coord
		else:
			var pcl: Dictionary = play_caller(st, tid, "offense" if s == "oc" else "defense")
			c = pcl["coach"]
			title = String(pcl["title"])
		if c.is_empty():
			continue
		var d: Dictionary = co.get(s, {})
		d["name"] = String(c["name"])
		d["play_calling"] = float(c["play_calling"])
		d["adaptability"] = float(c["adaptability"])
		if s == "dc":
			d["nickel_lean"] = nickel_lean(c)
		d["title"] = title
		d["coordinator"] = String(coord.get("name", ""))
		co[s] = d
	r.coordinators = co


static func sync_all(st: CareerState) -> void:
	for tid in st.rosters:
		sync(st, String(tid))


## Every team gets its staff as people (a new career, or a save from before the coaches): the real head coaches from coaches.json, the
## coordinators from the roster's `coordinators` block (their ratings as they stand). A no-op for a team that already has its staff.
static func ensure(st: CareerState) -> bool:
	var w: Dictionary = cfg()
	var changed: bool = false
	var tids: Array = st.rosters.keys()
	tids.sort()
	var year: int = st.calendar.year()
	for tid in tids:
		var r: TeamRoster = st.rosters[tid]
		if r.staff.has("hc") and st.coaches.has(String(r.staff["hc"])):
			continue
		changed = true
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("coaches|%d|%s" % [st.seed_value, tid])
		var co: Dictionary = r.coordinators.duplicate(true)      # (as it was: assigning the head coach re-syncs the roster's block)
		for sk in ["oc", "dc", "st"]:
			var blk: Dictionary = co.get(sk, {})
			if String(blk.get("coordinator", "")) != "":
				blk["name"] = String(blk["coordinator"])      # (a block written by sync names the play-caller: the coordinator is beside him)
		var hname: String = String(co.get("head_coach", ""))
		var hd: Dictionary = (w["head_coaches"] as Dictionary).get(tid, {})
		if String(hd.get("name", "")) != hname:
			hd = {}      # (a save whose head coach is not the shipped one: estimated from nothing)
		var hc: Dictionary
		if hname == "":
			hc = generate(st, "head_coach", "offense", rng)
		else:
			hc = _record(st, hname, int(hd.get("age", 50)), String(hd.get("side", "offense")), float(hd.get("play_calling", 70)), float(hd.get("adaptability", 68)),
					float(hd.get("leadership", 70)), true)
			st.coaches[String(hc["id"])] = hc
		for s in ["oc", "dc", "st"]:
			var cd: Dictionary = co.get(s, {})
			if String(cd.get("name", "")) == hname and hname != "":
				_set_ratings(hc, float(cd.get("play_calling", hc["play_calling"])), float(cd.get("adaptability", hc["adaptability"])))      # he calls it himself
				hc["side"] = ROLE_SIDE[s]
		if not hc.has("potential"):
			_real_potential(hc, rng)
		assign(st, String(hc["id"]), String(tid), "hc", year)
		for s2 in ["oc", "dc", "st"]:
			var cd2: Dictionary = co.get(s2, {})
			var nm: String = String(cd2.get("name", ""))
			if nm != "" and nm == hname:
				r.staff[s2] = String(hc["id"])
				continue
			var c: Dictionary
			if nm == "":
				c = generate(st, "coordinator", ROLE_SIDE[s2], rng)
			else:
				var ages: Dictionary = w["coordinator_ages"]
				var age: int = int(ages[nm]) if ages.has(nm) else clampi(roundi(rng.randfn(float(w["coordinator_age_mean"]), float(w["coordinator_age_sd"]))), 32, 66)
				c = _record(st, nm, age, ROLE_SIDE[s2], float(cd2.get("play_calling", 66)), float(cd2.get("adaptability", 64)),
						rng.randfn(float(w["leadership_mean"]), float(w["leadership_sd"])), true)
				_real_potential(c, rng)
				st.coaches[String(c["id"])] = c
			assign(st, String(c["id"]), String(tid), s2, year)
	return changed


# ------------------------------------------------------------------------------------------------------------ the offseason

## One offseason for every coach (on a staff or in the pool): the season goes into his history, he grows toward his ceiling until his
## peak, holds, then declines; he is a year older. Then the rosters' coordinator blocks are synced.
static func offseason(st: CareerState, season: int) -> void:
	var w: Dictionary = cfg()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("coach_growth|%d|%d" % [st.seed_value, season])
	var ids: Array = st.coaches.keys()
	ids.sort()
	for cid in ids:
		var c: Dictionary = st.coaches[cid]
		var hist: Array = c.get("history", [])
		if String(c.get("team", "")) != "" and (hist.is_empty() or int((hist[hist.size() - 1] as Dictionary).get("season", 0)) != season):
			hist.append({"season": season, "team": String(c["team"]), "role": String(c.get("role", ""))})
			c["history"] = hist
		grow(c, rng)
		c["age"] = int(c["age"]) + 1
	sync_all(st)


## One year of growth or decline for a coach (both ratings move together; their difference stays). Returns the change in his rating.
static func grow(c: Dictionary, rng: RandomNumberGenerator) -> float:
	var w: Dictionary = cfg()
	var pot: Dictionary = c.get("potential", {})
	var prof: Dictionary = CareerPotential.profile(String(pot.get("growth", "steady")))
	var py: float = float(w["profile_years"])
	var peak: float = float(w["peak_age"]) + float(prof.get("peak_shift", 0.0)) * py
	var decline: float = float(w["decline_age"]) + float(prof.get("decline_shift", 0.0)) * py
	var age: float = float(c["age"])
	var o: float = rating(c)
	var ceiling: float = float(pot.get("ceiling", o))
	var d: float = 0.0
	if age >= decline:
		d = -float(w["decline_per_year"]) * (1.0 + float(w["decline_accel"]) * (age - decline)) + rng.randfn(0.0, float(w["growth_noise"]) * 0.6)
		d = minf(d, 0.3)
	elif age < peak:
		var room: float = maxf(0.0, ceiling - o)
		d = float(w["growth_per_year"]) * CareerPotential.growth_rate(String(pot.get("letter", "C"))) * float(prof.get("growth_mult", 1.0)) * clampf(room / 6.0, 0.0, 1.0)
		d += rng.randfn(0.0, float(w["growth_noise"]))
		d = minf(d, room)
	else:
		d = rng.randfn(0.0, float(w["growth_noise"]) * 0.5)
		d = minf(d, maxf(0.0, ceiling - o))
	_set_ratings(c, float(c["play_calling"]) + d, float(c["adaptability"]) + d)
	if age < float(w["leadership_peak_age"]):
		c["leadership"] = CareerJson.q(clampf(float(c.get("leadership", 60)) + float(w["leadership_growth"]) + rng.randfn(0.0, 0.4), 30.0, 99.0), 1)
	return d
