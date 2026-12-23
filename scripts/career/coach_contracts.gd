class_name CoachContracts
extends RefCounted
## Coach contracts and salaries (data/career/coaches.json "contracts"). Coaches are paid by the owner, outside the player cap, in $ thousands
## (scaled with the cap's growth). A contract: coach.contract = {years (seasons left, the coming one included), salary, signed, role}.
##   salary: by role (head coach > OC / DC > special teams) and rating, lifted by how his last job went; a coach hired from the pool asks
##           more when he is good.
##   budget: each owner has a staff budget (the four coaches); a coordinator he cannot afford is not hired (a man promoted from within is).
##   firing: the team still owes him what is left (TeamRoster.coach_owed), less what his next team pays him (an offset); an owner who owes
##           a lot, or would owe a lot, is a little slower to fire.
##   leaving: a coordinator under contract leaves only for a head coach job (no compensation to his team); an expiring coach re-signs or
##           enters the pool. A good coach turns down a losing team.

static func cfg() -> Dictionary:
	return CoachingStaff.cfg()["contracts"]


static func _role_key(role: String) -> String:
	return role if ["hc", "oc", "dc", "st"].has(role) else "oc"


## What a coach is worth in a role this year ($k).
static func salary_for(st: CareerState, c: Dictionary, role: String, year: int) -> int:
	var sc: Dictionary = (cfg()["salary"] as Dictionary)[_role_key(role)]
	var v: float = float(sc["base"]) + (CoachingStaff.rating(c) - float(sc["pivot"])) * float(sc["per_point"])
	var stand: float = clampf(float(CoachCarousel.recent_standing(c)["score"]), -1.0, 1.0)
	v *= 1.0 + float(cfg()["results_premium"]) * stand
	v = clampf(v, float(sc["min"]), float(sc["max"])) * Contracts.cap_factor(year)
	return int(roundf(v / 10.0)) * 10


## What a coach in the pool asks: his worth, plus a premium when he is good (he knows teams want him).
static func ask(st: CareerState, c: Dictionary, role: String, year: int) -> int:
	var w: Dictionary = cfg()
	var prem: float = float(w["pool_premium"]) * clampf((CoachingStaff.rating(c) - float(w["premium_from"])) / 8.0, 0.0, 1.5)
	return int(roundf(float(salary_for(st, c, role, year)) * (1.0 + prem) / 10.0)) * 10


static func years_left(c: Dictionary) -> int:
	return int((c.get("contract", {}) as Dictionary).get("years", 0))


static func salary(c: Dictionary) -> int:
	return int((c.get("contract", {}) as Dictionary).get("salary", 0))


## Signs a coach to a team for a role from `season` on. years < 0: the usual length for the role; salary_k < 0: his worth (his ask when he
## comes from the pool). What his old teams still owe him is offset by the new salary.
static func sign(st: CareerState, c: Dictionary, role: String, season: int, from_pool: bool = false, years: int = -1, salary_k: int = -1) -> void:
	var w: Dictionary = cfg()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("coach_deal|%d|%s|%d" % [st.seed_value, String(c["id"]), season])
	if years < 0:
		var yr: Array = (w["years"] as Dictionary)[_role_key(role)]
		years = rng.randi_range(int(yr[0]), int(yr[1]))
	if salary_k < 0:
		salary_k = ask(st, c, role, season) if from_pool else salary_for(st, c, role, season)
	c["contract"] = {"years": years, "salary": salary_k, "signed": season, "role": role}
	for tid in st.rosters:
		for e in (st.rosters[tid] as TeamRoster).coach_owed:
			if String(e["id"]) == String(c["id"]):
				e["salary"] = maxi(0, int(e["salary"]) - salary_k)      # (the offset: his new team pays part of what was owed)


## Every coach on a staff without a contract gets one (a new career, or a save from before the contracts): a deal already running, with
## one to start_years seasons left.
static func ensure(st: CareerState) -> void:
	var w: Dictionary = cfg()
	var year: int = st.calendar.year()
	var ids: Array = st.coaches.keys()
	ids.sort()
	for cid in ids:
		var c: Dictionary = st.coaches[cid]
		if String(c.get("team", "")) == "" or c.has("contract"):
			continue
		var role: String = String(c.get("role", "oc"))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("coach_start_deal|%d|%s" % [st.seed_value, String(cid)])
		var yr: Array = (w["start_years"] as Dictionary)[_role_key(role)]
		c["contract"] = {"years": rng.randi_range(int(yr[0]), int(yr[1])), "salary": salary_for(st, c, role, year), "signed": year - 1, "role": role}


## A season has gone by: every contract and every amount owed is a year shorter. (Call once per offseason, before the carousel.)
static func new_year(st: CareerState, season: int) -> void:
	if int(st.settings.get("coach_contract_year", 0)) >= season:
		return
	st.settings["coach_contract_year"] = season
	for cid in st.coaches:
		var c: Dictionary = st.coaches[cid]
		if c.has("contract"):
			c["contract"]["years"] = maxi(0, years_left(c) - 1)
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		var keep: Array = []
		for e in r.coach_owed:
			e["years"] = int(e["years"]) - 1
			if int(e["years"]) > 0 and int(e["salary"]) > 0:
				keep.append(e)
		r.coach_owed = keep


## A coach leaves his team before his deal is over (fired): the team owes him the rest. His contract is gone.
static func owe(st: CareerState, c: Dictionary) -> void:
	var tid: String = String(c.get("team", ""))
	if st.rosters.has(tid) and years_left(c) > 0 and salary(c) > 0:
		(st.rosters[tid] as TeamRoster).coach_owed.append({"id": String(c["id"]), "name": String(c["name"]), "role": String(c.get("role", "")),
				"salary": salary(c), "years": years_left(c)})
	c.erase("contract")


## What a team still owes coaches it fired: {per_year (this season), total}.
static func owed(st: CareerState, tid: String) -> Dictionary:
	var py: int = 0
	var tot: int = 0
	if st.rosters.has(tid):
		for e in (st.rosters[tid] as TeamRoster).coach_owed:
			py += int(e["salary"])
			tot += int(e["salary"]) * int(e["years"])
	return {"per_year": py, "total": tot}


## The salaries of a team's staff this season (a coach in two slots counted once), without the slot `skip`.
static func payroll(st: CareerState, tid: String, skip: String = "") -> int:
	var seen: Dictionary = {}
	var s: int = 0
	var r: TeamRoster = st.rosters[tid]
	for slot in CoachingStaff.ROLES:
		var cid: String = String(r.staff.get(slot, ""))
		if slot == skip or cid == "" or seen.has(cid) or not st.coaches.has(cid):
			continue
		seen[cid] = true
		s += salary(st.coaches[cid])
	return s


## The owner's staff budget this season ($k): the league's, by a fixed per-owner factor (some owners spend more).
static func budget(st: CareerState, tid: String, year: int) -> int:
	var w: Dictionary = cfg()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("coach_budget|%s" % tid)
	var f: float = 1.0 + rng.randf_range(-float(w["budget_spread"]), float(w["budget_spread"]))
	return int(float(w["budget_k"]) * f * Contracts.cap_factor(year))


## Can the owner pay this salary for this slot (with the rest of the staff, and part of what he still owes)?
static func affordable(st: CareerState, tid: String, slot: String, salary_k: int, year: int) -> bool:
	var room: int = budget(st, tid, year) - payroll(st, tid, slot) - int(float(owed(st, tid)["per_year"]) * float(cfg()["owed_in_budget"]))
	return salary_k <= room


## How much slower the owner (or head coach) is to fire this coach: a shift of the firing thresholds, by what firing him would add to what
## the team already owes.
static func patience(st: CareerState, tid: String, c: Dictionary) -> float:
	var cost: float = float(salary(c)) * float(years_left(c)) + 0.5 * float(owed(st, tid)["total"])
	return float(cfg()["owed_patience"]) * cost / (10000.0 * Contracts.cap_factor(st.calendar.year()))


## Does a coach turn down this team (a good coach, a losing team)? Fixed for a coach, a team and a season.
static func refuses(st: CareerState, c: Dictionary, tid: String, season: int) -> bool:
	var w: Dictionary = cfg()
	var good: float = clampf((CoachingStaff.rating(c) - float(w["picky_rating"])) / float(w["picky_span"]), 0.0, 1.0)
	if good <= 0.0:
		return false
	var sd: Dictionary = st.standings.get(str(season), {})
	var pct: float = 0.5
	if not sd.is_empty():
		var s: Standings = Standings.from_dict(sd)
		if s.teams.has(tid):
			pct = s.win_pct(tid)
	var bad: float = clampf((float(w["picky_win_pct"]) - pct) / float(w["picky_win_span"]), 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("coach_refuses|%d|%s|%s|%d" % [st.seed_value, String(c["id"]), tid, season])
	return rng.randf() < good * bad
