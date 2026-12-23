extends SceneTree
## Coaching carousel Phase 2: coaches as people. Checks the league's real staffs, the letters of generated coaches (A and A+ very rare),
## growth and decline over many offseasons, the save round trip, the migration of an old save, and that the engine reads the coaches.
##   godot --headless --path . --script res://tools/coach_check.gd

var fails: int = 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: " + what)


func _new_state() -> CareerState:
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 5)
	st.advance()
	CareerSetup.start_league(st)
	return st


func _initialize() -> void:
	var st: CareerState = _new_state()
	# 1. the real staffs
	print("team | head coach (age, side, rating, letter, leadership) | OC | DC | ST")
	var letters: Dictionary = {}
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var r: TeamRoster = st.rosters[tid]
		_check(r.staff.has("hc") and r.staff.has("oc") and r.staff.has("dc") and r.staff.has("st"), "%s has a full staff" % tid)
		var parts: Array = []
		for s in CoachingStaff.ROLES:
			var c: Dictionary = CoachingStaff.in_slot(st, String(tid), s)
			letters[CoachingStaff.letter(c)] = int(letters.get(CoachingStaff.letter(c), 0)) + (0 if s != "hc" and String(r.staff[s]) == String(r.staff["hc"]) else 1)
			if s == "hc":
				parts.append("%s (%d, %s, %.0f %s, L%.0f)" % [c["name"], int(c["age"]), c["side"], CoachingStaff.rating(c), CoachingStaff.letter(c), float(c["leadership"])])
			elif String(r.staff[s]) == String(r.staff["hc"]):
				parts.append("(HC calls it)")
			else:
				parts.append("%s %d %.0f %s" % [c["name"], int(c["age"]), CoachingStaff.rating(c), CoachingStaff.letter(c)])
			if s != "hc":
				var caller: Dictionary = c if s == "st" else CoachingStaff.play_caller(st, String(tid), "offense" if s == "oc" else "defense")["coach"]
				_check(absf(float((r.coordinators[s] as Dictionary)["play_calling"]) - float(caller["play_calling"])) < 0.01, "%s %s synced to the play-caller" % [tid, s])
		print("%s | %s" % [tid, " | ".join(parts)])
	print("real coaches by letter: %s, %d coaches" % [str(letters), st.coaches.size()])
	_check(st.coaches.size() >= 32 * 4 - 4, "about 128 coaches (%d)" % st.coaches.size())
	# the engine reads the coaches
	var kc: Team = (st.rosters["KC"] as TeamRoster).build_engine_team(st.players)
	var kc_oc: Dictionary = CoachingStaff.in_slot(st, "KC", "oc")
	_check(kc.oc_name == String(kc_oc["name"]) and absf(kc.oc_calling - float(kc_oc["play_calling"])) < 0.01, "engine OC = staff OC (KC: %s %.1f)" % [kc.oc_name, kc.oc_calling])
	_check(String(st.rosters["KC"].staff["oc"]) == String(st.rosters["KC"].staff["hc"]), "Andy Reid is KC's head coach and OC (one person)")
	# 2. generated coaches
	var gen: CareerState = _new_state()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var n: int = 30000
	var gl: Dictionary = {}
	var by_age: Dictionary = {}
	var top: int = 0
	for i in n:
		var g: Dictionary = CoachingStaff.generate(gen, "coordinator", "offense", rng)
		var lt: String = CoachingStaff.letter(g)
		gl[lt] = int(gl.get(lt, 0)) + 1
		if lt == "A" or lt == "A+":
			top += 1
		var band: int = int(g["age"]) / 5 * 5
		if not by_age.has(band):
			by_age[band] = []
		(by_age[band] as Array).append(CoachingStaff.rating(g))
		_check(CoachingStaff.rating(g) <= float(g["potential"]["ceiling"]) + 0.01, "generated rating under ceiling")
		gen.coaches.erase(String(g["id"]))      # (keeps the name check light)
	print("generated coordinators by letter (of %d): %s; A or A+: %.2f%% (1 in %.0f)" % [n, str(gl), 100.0 * top / n, float(n) / maxf(top, 1)])
	_check(float(top) / n < 0.012 and top > 0, "A/A+ very rare but possible")
	var ages: Array = by_age.keys()
	ages.sort()
	var line: Array = []
	for a in ages:
		var arr: Array = by_age[a]
		var m: float = 0.0
		for v in arr:
			m += float(v)
		line.append("%d-%d: %.1f (%d)" % [a, a + 4, m / arr.size(), arr.size()])
	print("generated rating by age: " + ", ".join(line))
	# 3. growth and decline over 25 offseasons (no games)
	var traj: Dictionary = {}
	var watch: Array = ["Andy Reid", "Vic Fangio", "Ben Johnson", "Mike Macdonald"]
	var ids_by_name: Dictionary = {}
	for cid in st.coaches:
		if watch.has(String(st.coaches[cid]["name"])):
			ids_by_name[String(st.coaches[cid]["name"])] = cid
	var league_mean: Array = []
	for y in 25:
		var s0: float = 0.0
		for cid2 in st.coaches:
			s0 += CoachingStaff.rating(st.coaches[cid2])
		league_mean.append(snappedf(s0 / st.coaches.size(), 0.1))
		for nm in ids_by_name:
			if not traj.has(nm):
				traj[nm] = []
			(traj[nm] as Array).append(roundi(CoachingStaff.rating(st.coaches[ids_by_name[nm]])))
		CoachingStaff.offseason(st, 2026 + y)
	for nm2 in traj:
		var c2: Dictionary = st.coaches[ids_by_name[nm2]]
		print("%s (ceiling %d %s, %s): %s" % [nm2, int(c2["potential"]["ceiling"]), CoachingStaff.letter(c2), String(c2["potential"]["growth"]), str(traj[nm2])])
	print("league mean coach rating by year (the same coaches ageing, no hires): %s" % str(league_mean))
	_check(String(st.rosters["KC"].coordinators["oc"]["name"]) == "Andy Reid" and absf(float(st.rosters["KC"].coordinators["oc"]["play_calling"]) - float(st.coaches[ids_by_name["Andy Reid"]]["play_calling"])) < 0.01, "sync after the offseason")
	var hist: Array = st.coaches[ids_by_name["Ben Johnson"]]["history"]
	_check(hist.size() == 25 and String(hist[0]["team"]) == "CHI" and String(hist[0]["role"]) == "hc", "history kept a line a season (%d)" % hist.size())
	# 4. the save round trip
	var st2: CareerState = _new_state()
	var d: Dictionary = JSON.parse_string(JSON.stringify(st2.to_dict()))
	var back: CareerState = CareerState.from_dict(d)
	_check(back.coaches.size() == st2.coaches.size(), "round trip keeps the coaches")
	for tid2 in st2.rosters:
		_check((back.rosters[tid2] as TeamRoster).staff == (st2.rosters[tid2] as TeamRoster).staff, "round trip keeps %s's staff: %s vs %s" % [tid2, str((back.rosters[tid2] as TeamRoster).staff), str((st2.rosters[tid2] as TeamRoster).staff)])
	var bid: String = String(back.rosters["SF"].staff["hc"])
	_check(String(back.coaches[bid]["name"]) == "Kyle Shanahan" and absf(float(back.coaches[bid]["play_calling"]) - float(st2.coaches[bid]["play_calling"])) < 0.01, "round trip keeps the ratings")
	# 5. an old save (no coaches, no staff): migrated from the coordinators
	var old: Dictionary = JSON.parse_string(JSON.stringify(st2.to_dict()))
	old.erase("coaches")
	old.erase("coach_pool")
	for tid3 in old["rosters"]:
		(old["rosters"][tid3] as Dictionary).erase("staff")
	var mig: CareerState = CareerState.from_dict(old)
	_check(mig.coaches.size() == st2.coaches.size(), "migration makes every coach (%d vs %d)" % [mig.coaches.size(), st2.coaches.size()])
	_check(String(CoachingStaff.in_slot(mig, "PHI", "dc")["name"]) == "Vic Fangio", "migration: Fangio is PHI's DC")
	# 6. the play-callers (Phase 3)
	var pc_st: CareerState = _new_state()
	var hc_calls: Dictionary = {"offense": [], "defense": []}
	var lift: Dictionary = {"offense": 0.0, "defense": 0.0}
	for tid4 in pc_st.rosters:
		for side in ["offense", "defense"]:
			var pcl: Dictionary = CoachingStaff.play_caller(pc_st, String(tid4), side)
			if String(pcl["title"]) == "HC":
				var cd: Dictionary = pcl["coordinator"]
				hc_calls[side].append("%s %s %.0f over %s" % [tid4, pcl["coach"]["name"], float(pcl["coach"]["play_calling"]), ("%s %.0f" % [cd["name"], float(cd["play_calling"])]) if not cd.is_empty() else "(no coordinator)"])
				if not cd.is_empty():
					lift[side] = float(lift[side]) + float(pcl["coach"]["play_calling"]) - float(cd["play_calling"])
	for side2 in hc_calls:
		print("HC calls the %s at %d teams (mean lift %+.1f play calling): %s" % [side2, (hc_calls[side2] as Array).size(), float(lift[side2]) / maxf(1.0, (hc_calls[side2] as Array).size()), ", ".join(hc_calls[side2])])
	var kct: Team = (pc_st.rosters["KC"] as TeamRoster).build_engine_team(pc_st.players)
	_check(kct.oc_title == "HC" and kct.oc_name == "Andy Reid", "KC: HC Andy Reid calls the offense (%s %s)" % [kct.oc_title, kct.oc_name])
	var phit: Team = (pc_st.rosters["PHI"] as TeamRoster).build_engine_team(pc_st.players)
	_check(phit.dc_title == "DC" and phit.dc_name == "Vic Fangio", "PHI: DC Fangio calls the defense (Sirianni is an offensive coach)")
	# a head coach who hands the calls to his coordinator: the override stands while the man is on the staff
	var chi: TeamRoster = pc_st.rosters["CHI"]
	var before_t: Team = chi.build_engine_team(pc_st.players)
	chi.calls["offense"] = String(chi.staff["oc"])
	CoachingStaff.sync(pc_st, "CHI")
	var after_t: Team = chi.build_engine_team(pc_st.players)
	_check(before_t.oc_title == "HC" and after_t.oc_title == "OC" and after_t.oc_calling < before_t.oc_calling, "CHI: Johnson hands the calls to his OC (%s %.0f -> %s %.0f)" % [before_t.oc_name, before_t.oc_calling, after_t.oc_name, after_t.oc_calling])
	CoachingStaff.to_pool(pc_st, String(chi.staff["oc"]))
	_check(CoachingStaff.play_caller(pc_st, "CHI", "offense")["title"] == "HC", "the override lapses when the OC leaves")
	var rt_d: Dictionary = JSON.parse_string(JSON.stringify(pc_st.to_dict()))
	var rt_b: CareerState = CareerState.from_dict(rt_d)
	_check((rt_b.rosters["CHI"] as TeamRoster).calls == chi.calls, "the calls survive a save")
	print("FAILS: %d" % fails)
	quit(0 if fails == 0 else 1)
