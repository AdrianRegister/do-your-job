extends SceneTree
## Coaching carousel (Phase 5): plays full league seasons and reports, each season, the firings (season's end and mid-season), the hires
## by source (coordinators promoted to head coach, former head coaches, generated; pool coordinators against promotions from within), the
## play-call handoffs, the pool, retirements, the coaches rated A or better, and checks every staff is whole and consistent (and survives
## a save).
##   CAREER_SLOT=zz_car PRESET=full godot --headless --path . --script res://tools/coach_carousel_check.gd -- <seasons> <seed>

var fails: int = 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: " + what)


## Every team has its four slots filled by coaches who say they are on it; nobody holds jobs on two teams; the pool has no one employed.
func _integrity(st: CareerState, when: String) -> void:
	var seen: Dictionary = {}
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		for slot in CoachingStaff.ROLES:
			var cid: String = String(r.staff.get(slot, ""))
			_check(cid != "" and st.coaches.has(cid), "%s %s: %s slot filled" % [when, tid, slot])
			if cid == "" or not st.coaches.has(cid):
				continue
			var c: Dictionary = st.coaches[cid]
			_check(String(c.get("team", "")) == String(tid), "%s %s: %s %s says team %s" % [when, tid, slot, c["name"], c.get("team", "")])
			_check(not c.has("retired"), "%s %s: %s %s is retired" % [when, tid, slot, c["name"]])
			_check(not st.coach_pool.has(cid), "%s %s: %s %s is also in the pool" % [when, tid, slot, c["name"]])
			_check(CoachContracts.years_left(c) >= 1 and CoachContracts.salary(c) > 0, "%s %s: %s %s has a contract (%s)" % [when, tid, slot, c["name"], str(c.get("contract", {}))])
			if seen.has(cid) and String(seen[cid]) != String(tid):
				_check(false, "%s: %s on two teams (%s, %s)" % [when, c["name"], seen[cid], tid])
			seen[cid] = tid
		for side in ["offense", "defense"]:
			var pcl: Dictionary = CoachingStaff.play_caller(st, String(tid), side)
			_check(not (pcl["coach"] as Dictionary).is_empty(), "%s %s: a %s play-caller" % [when, tid, side])
			var blk: Dictionary = r.coordinators.get("oc" if side == "offense" else "dc", {})
			_check(String(blk.get("name", "")) == String((pcl["coach"] as Dictionary).get("name", "?")), "%s %s: %s block synced" % [when, tid, side])
	for pid in st.coach_pool:
		var p: Dictionary = st.coaches.get(pid, {})
		_check(not p.is_empty() and String(p.get("team", "")) == "" and not p.has("retired"), "%s: pool coach %s is free" % [when, pid])


## Salaries by role, the top head coach deals, staff payroll against the budget, what owners owe fired coaches.
func _money(st: CareerState, when: String) -> void:
	var by: Dictionary = {}
	var hcs: Array = []
	var over: int = 0
	var owed_t: int = 0
	var owed_max: int = 0
	var owed_team: String = ""
	var year: int = st.calendar.year()
	for tid in st.rosters:
		for slot in CoachingStaff.ROLES:
			var c: Dictionary = CoachingStaff.in_slot(st, String(tid), slot)
			if c.is_empty() or String(c.get("role", "")) != slot:
				continue
			var a: Array = by.get(slot, [])
			a.append(CoachContracts.salary(c))
			by[slot] = a
			if slot == "hc":
				hcs.append([CoachContracts.salary(c), "%s %s %d (%.0f)" % [tid, c["name"], CoachContracts.salary(c), CoachingStaff.rating(c)]])
		if CoachContracts.payroll(st, String(tid)) > CoachContracts.budget(st, String(tid), year):
			over += 1
		var o: Dictionary = CoachContracts.owed(st, String(tid))
		owed_t += int(o["total"])
		if int(o["total"]) > owed_max:
			owed_max = int(o["total"])
			owed_team = String(tid)
	var parts: Array = []
	for slot2 in CoachingStaff.ROLES:
		var a2: Array = by.get(slot2, [])
		var sum: float = 0.0
		for v in a2:
			sum += float(v)
		a2.sort()
		parts.append("%s mean %.0f (%s..%s)" % [slot2, sum / maxf(1.0, float(a2.size())), str(a2[0]) if not a2.is_empty() else "-", str(a2[a2.size() - 1]) if not a2.is_empty() else "-"])
	hcs.sort_custom(func(x, y): return int(x[0]) > int(y[0]))
	print("   $k %s: %s | over budget %d | owed to fired coaches %d (most %s %d)" % [when, ", ".join(parts), over, owed_t, owed_team, owed_max])
	if when == "start":
		print("   top HC deals: %s" % ", ".join(hcs.slice(0, 6).map(func(x): return String(x[1]))))


func _kind(line: String) -> String:
	if line.contains("during the season"):
		return "HC fired mid-season"
	if line.contains("fire head coach"):
		return "HC fired"
	if line.contains("hire") and line.contains("as head coach"):
		if line.contains("first-time"):
			return "HC hire: generated"
		if line.contains("former head coach"):
			return "HC hire: former HC"
		return "HC hire: coordinator"
	if line.contains("will not keep interim"):
		return "interim not kept"
	if line.contains("keep interim"):
		return "interim kept"
	if line.contains("gives up the"):
		return "play calls handed off"
	if line.contains(" fire "):
		return "coordinator fired"
	if line.contains("coordinator") and line.contains(" hire "):
		if line.contains("promoted from within"):
			return "coord hire: within"
		if line.contains("former head coach"):
			return "coord hire: former HC"
		return "coord hire: pool"
	if line.contains("retires"):
		return "retired"
	if line.contains("re-sign head coach"):
		return "HC re-signed"
	if line.contains("turned down the"):
		return "HC job turned down"
	if line.contains("is not offered a new deal"):
		return "deal not renewed"
	if line.contains("turns down a new deal"):
		return "deal turned down"
	return "other"


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 4
	var seed: int = int(a[1]) if a.size() > 1 else 11
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "B", "name": "Carousel Tester", "number": 50, "height_in": 74, "weight_lb": 240}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	_integrity(st, "start")
	_money(st, "start")
	var totals: Dictionary = {}
	var gm_fired: int = 0
	var shown: int = 0
	var summary: Array = []
	var lines: Array = []
	CoachCarousel.on_news = func(l: String): lines.append(l)
	for yr in seasons:
		lines.clear()
		var gm_before: Dictionary = {}
		for gt in st.gms:
			gm_before[gt] = String(st.gms[gt].get("name", ""))
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
		CareerSeason.preseason_step(st)
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st)
		var year: int = int(st.season["year"])
		_integrity(st, "%d mid" % year)
		CareerPlayoffs.auto(st)
		CareerSeasonEnd.run(st)
		st.advance()
		CareerOffseason.run(st, true)
		var counts: Dictionary = {}
		print("== %d" % year)
		var gm_year: int = 0
		for gt2 in st.gms:
			if String(st.gms[gt2].get("name", "")) != String(gm_before.get(gt2, "")):
				gm_fired += 1
				gm_year += 1
				print("   %s: new GM %s (was %s)" % [gt2, st.gms[gt2]["name"], gm_before.get(gt2, "")])
		for ln in lines:
			var k: String = _kind(ln)
			counts[k] = int(counts.get(k, 0)) + 1
			totals[k] = int(totals.get(k, 0)) + 1
			if k.begins_with("HC") or k.begins_with("interim") or k == "play calls handed off" or (shown < 12 and k != "retired"):
				print("   " + ln)
				shown += 1
		var keys: Array = counts.keys()
		keys.sort()
		var parts: Array = []
		for k2 in keys:
			parts.append("%s %d" % [k2, counts[k2]])
		var a_plus: int = 0
		var hc_tenure: float = 0.0
		var hc_calls: int = 0
		for tid in st.rosters:
			var hc: Dictionary = CoachingStaff.in_slot(st, String(tid), "hc")
			hc_tenure += float(year + 1 - int(hc.get("since", year + 1)))
			for side in ["offense", "defense"]:
				if String(CoachingStaff.play_caller(st, String(tid), side)["title"]) == "HC":
					hc_calls += 1
			for slot in CoachingStaff.ROLES:
				var c: Dictionary = CoachingStaff.in_slot(st, String(tid), slot)
				if CoachingStaff.rating(c) >= 88.0:
					a_plus += 1
		var retired: int = 0
		for cid in st.coaches:
			if (st.coaches[cid] as Dictionary).has("retired"):
				retired += 1
		print("   %s" % ", ".join(parts))
		print("   pool %d, coaches %d (retired %d), staff rated 88+ %d, HC mean tenure %.1f, HCs calling a side %d" % [st.coach_pool.size(), st.coaches.size(), retired, a_plus,
				hc_tenure / float(st.rosters.size()), hc_calls])
		_integrity(st, "%d offseason" % year)
		_money(st, "%d" % year)
		# the screens' data (CoachReport) must build for every team
		var lr: Array = CoachReport.league_rows(st)
		_check(lr.size() == st.rosters.size(), "%d: a league row per team" % year)
		for tid5 in st.rosters:
			_check(CoachReport.staff_rows(st, String(tid5)).size() == 4, "%d %s: four staff rows" % [year, tid5])
		CoachReport.pool_rows(st)
		_check(not CoachReport.news(st, 10).is_empty(), "%d: coaching news is kept" % year)
		var win_changes: int = 0
		var gm_ten: float = 0.0
		for gt3 in st.gms:
			var wl: Array = st.gms[gt3].get("windows", [])
			if wl.size() >= 2 and String(wl[wl.size() - 1]["mode"]) != String(wl[wl.size() - 2]["mode"]):
				win_changes += 1
			gm_ten += float(year + 1 - int(st.gms[gt3].get("since", year + 1)) + 1)
		var real_n: int = 0
		var a_letter: int = 0
		for tid6 in st.rosters:
			for slot6 in CoachingStaff.ROLES:
				var c6: Dictionary = CoachingStaff.in_slot(st, String(tid6), slot6)
				if bool(c6.get("real", false)):
					real_n += 1
				if ["A", "A+"].has(CoachingStaff.letter(c6)):
					a_letter += 1
		summary.append([year, int(counts.get("HC fired", 0)), int(counts.get("HC fired mid-season", 0)), int(counts.get("coordinator fired", 0)),
				int(counts.get("HC hire: coordinator", 0)), int(counts.get("HC hire: former HC", 0)), int(counts.get("HC hire: generated", 0)),
				int(counts.get("coord hire: pool", 0)) + int(counts.get("coord hire: former HC", 0)), int(counts.get("coord hire: within", 0)),
				gm_year, win_changes, hc_tenure / float(st.rosters.size()), gm_ten / float(st.gms.size()), a_plus, a_letter, real_n, st.coach_pool.size()])
		st.advance()
		st.advance()
		st.advance()
	print("YEAR | HC fired (mid) | coord fired | HC hires: coord / ex-HC / gen | coord hires: pool / within | GMs fired | windows changed | HC tenure | GM tenure | staff 88+ | staff A/A+ pot | real coaches left | pool")
	for r in summary:
		print("%d | %d (%d) | %d | %d / %d / %d | %d / %d | %d | %d | %.1f | %.1f | %d | %d | %d | %d" % r)
	var tk: Array = totals.keys()
	tk.sort()
	print("TOTALS over %d seasons:" % seasons)
	for k3 in tk:
		print("   %s: %d (%.1f a season)" % [k3, totals[k3], float(totals[k3]) / float(seasons)])
	print("   GMs fired: %d" % gm_fired)
	_check(String(st.gms.get("DAL", {}).get("name", "")) == "Jerry Jones", "the owner-GM in Dallas is never fired (%s)" % st.gms.get("DAL", {}).get("name", ""))
	var d: Dictionary = JSON.parse_string(JSON.stringify(st.to_dict()))
	var back: CareerState = CareerState.from_dict(d)
	_check(back.coach_pool.size() == st.coach_pool.size() and back.coaches.size() == st.coaches.size(), "the pool survives a save")
	_integrity(back, "after load")
	print("FAILS: %d" % fails)
	quit(0 if fails == 0 else 1)
