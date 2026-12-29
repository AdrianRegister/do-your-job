class_name CoachReport
extends RefCounted
## What the screens show about the coaches and front offices (the hub's "Coaches and front offices" page, the team page's staff card):
## plain rows built from CoachingStaff, CoachContracts, PerformanceReview and GeneralManager, so the UI only lays them out.

static func _years_text(n: int) -> String:
	return "%d yr%s" % [n, "" if n == 1 else "s"]


## Who calls a side, as a short text: "HC Andy Reid", "OC Matt Nagy".
static func caller_text(st: CareerState, tid: String, side: String) -> String:
	var pcl: Dictionary = CoachingStaff.play_caller(st, tid, side)
	var c: Dictionary = pcl["coach"]
	return "%s %s" % [String(pcl["title"]), String(c.get("name", "?"))] if not c.is_empty() else "-"


## A team's staff, one row per slot: {slot, title, id, name, age, side, rating, letter, leadership, since, tenure, years, salary,
## standing (score or null), security, calls (the sides he calls), note (interim / acting / also the head coach)}.
static func staff_rows(st: CareerState, tid: String) -> Array:
	var out: Array = []
	var year: int = st.calendar.year()
	var hc_id: String = String(CoachingStaff.in_slot(st, tid, "hc").get("id", ""))
	for slot in CoachingStaff.ROLES:
		var c: Dictionary = CoachingStaff.in_slot(st, tid, slot)
		if c.is_empty():
			out.append({"slot": slot, "title": CoachingStaff.ROLE_LABEL[slot], "name": "(vacant)", "empty": true})
			continue
		var std: Dictionary = PerformanceReview.coach_standing(c) if (slot == "hc" or String(c["id"]) != hc_id) else {"seasons": 0}
		var calls: Array = []
		for side in ["offense", "defense"]:
			if String((CoachingStaff.play_caller(st, tid, side)["coach"] as Dictionary).get("id", "")) == String(c["id"]):
				calls.append(side)
		var note: String = ""
		if slot != "hc" and String(c["id"]) == hc_id:
			note = "the head coach himself"
		elif c.has("interim") and int((c["interim"] as Dictionary).get("season", 0)) == int(st.season.get("year", year)):
			note = "interim"
		elif c.has("acting"):
			note = "acting"
		elif bool(c.get("real", false)) == false and (c.get("history", []) as Array).is_empty() and int(c.get("since", 0)) >= year:
			note = "new"
		out.append({"slot": slot, "title": CoachingStaff.ROLE_LABEL[slot], "id": String(c["id"]), "name": String(c["name"]), "age": int(c["age"]),
				"side": String(c.get("side", "")), "rating": CoachingStaff.rating(c), "play_calling": float(c["play_calling"]), "adaptability": float(c["adaptability"]),
				"letter": CoachingStaff.letter(c), "leadership": float(c.get("leadership", 60)), "since": int(c.get("since", year)),
				"tenure": maxi(1, year - int(c.get("since", year)) + 1), "years": CoachContracts.years_left(c), "salary": CoachContracts.salary(c),
				"standing": float(std["score"]) if int(std.get("seasons", 0)) > 0 else null, "security": PerformanceReview.security(std),
				"calls": calls, "note": note, "same_as_hc": slot != "hc" and String(c["id"]) == hc_id,
				"lineup": CoachingStaff.lineup_text(c) if String(c.get("side", "")) == "defense" else ""})
	return out


## The staff money of a team: {payroll, budget, owed_per_year, owed_total, owed (the entries)}.
static func money(st: CareerState, tid: String) -> Dictionary:
	var o: Dictionary = CoachContracts.owed(st, tid)
	return {"payroll": CoachContracts.payroll(st, tid), "budget": CoachContracts.budget(st, tid, st.calendar.year()), "owed_per_year": int(o["per_year"]),
			"owed_total": int(o["total"]), "owed": (st.rosters[tid] as TeamRoster).coach_owed}


## Every team, one row: {id, name, gm, window, gm_security, hc, hc_rating, hc_letter, hc_tenure, hc_security, oc, dc, st, calls_off, calls_def,
## payroll, owed}.
static func league_rows(st: CareerState) -> Array:
	var out: Array = []
	var year: int = st.calendar.year()
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var g: Dictionary = GeneralManager.of(st, String(tid))
		var hc: Dictionary = CoachingStaff.in_slot(st, String(tid), "hc")
		var row: Dictionary = {"id": String(tid), "name": (st.rosters[tid] as TeamRoster).display_name(), "gm": String(g.get("name", "?")) + ((" (%d)" % int(g["age"])) if g.has("age") else ""),
				"window": String(GeneralManager.MODE_LABEL.get(GeneralManager.mode(g), "")), "gm_security": "owner" if GeneralManager.is_owner(g, String(tid)) else PerformanceReview.security(PerformanceReview.gm_standing(g)),
				"hc": String(hc.get("name", "(vacant)")) + (" (interim)" if int((hc.get("interim", {}) as Dictionary).get("season", 0)) == int(st.season.get("year", year)) and hc.has("interim") else ""), "hc_rating": CoachingStaff.rating(hc) if not hc.is_empty() else 0.0, "hc_letter": CoachingStaff.letter(hc) if not hc.is_empty() else "",
				"hc_tenure": maxi(1, year - int(hc.get("since", year)) + 1) if not hc.is_empty() else 0,
				"hc_security": PerformanceReview.security(PerformanceReview.coach_standing(hc)) if not hc.is_empty() else "",
				"calls_off": caller_text(st, String(tid), "offense"), "calls_def": caller_text(st, String(tid), "defense"),
				"payroll": CoachContracts.payroll(st, String(tid)), "owed": int(CoachContracts.owed(st, String(tid))["total"]),
				"def_lineup": CoachingStaff.lineup_text(CoachingStaff.play_caller(st, String(tid), "defense")["coach"])}
		for slot in ["oc", "dc", "st"]:
			var c: Dictionary = CoachingStaff.in_slot(st, String(tid), slot)
			row[slot] = ("%s (%.0f)" % [String(c["name"]), CoachingStaff.rating(c)]) if not c.is_empty() else "(vacant)"
			if not c.is_empty() and String(c["id"]) == String(hc.get("id", "")):
				row[slot] = "(the head coach)"
		out.append(row)
	return out


## The coaches without a job, best first: {id, name, age, side, rating, letter, last (his last job), standing, ask, idle (seasons), former_hc}.
static func pool_rows(st: CareerState) -> Array:
	var out: Array = []
	var year: int = st.calendar.year()
	for pid in st.coach_pool:
		var c: Dictionary = st.coaches.get(pid, {})
		if c.is_empty():
			continue
		var rs: Dictionary = CoachCarousel.recent_standing(c)
		var last: String = "-"
		var f: Dictionary = c.get("fired", {})
		if String(rs["team"]) != "":
			last = "%s %s %d" % [String(rs["team"]), String(rs["role"]).to_upper(), int(rs["season"])]
		elif not f.is_empty():
			last = "%s %s %d" % [String(f.get("team", "")), String(f.get("role", "")).to_upper(), int(f.get("season", 0))]
		var side: String = String(c.get("side", ""))
		var role: String = "st" if side == "special" else ("oc" if side == "offense" else "dc")
		out.append({"id": String(pid), "name": String(c["name"]), "age": int(c["age"]), "side": side, "rating": CoachingStaff.rating(c), "letter": CoachingStaff.letter(c),
				"last": last, "standing": float(rs["score"]) if int(rs["seasons"]) > 0 else null, "ask": CoachContracts.ask(st, c, role, year),
				"idle": maxi(0, year - 1 - int(c.get("pool_since", year - 1))), "former_hc": CoachCarousel.was_head_coach(c),
				"lineup": CoachingStaff.lineup_text(c) if side == "defense" else ""})
	out.sort_custom(func(a, b): return float(a["rating"]) > float(b["rating"]))
	return out


## The latest front office and coaching news, newest first: [{year, step, text, major}] (major: a head coach or a GM fired or hired).
static func news(st: CareerState, n: int = 40, major_only: bool = false) -> Array:
	var out: Array = []
	var cn: Array = st.settings.get("coach_news", [])
	for i in range(cn.size() - 1, -1, -1):
		var e: Dictionary = cn[i]
		var t: String = String(e.get("text", ""))
		var major: bool = t.contains("general manager") or t.contains("head coach")
		if major_only and not major:
			continue
		out.append({"year": int(e.get("year", 0)), "text": t, "major": major, "step": String(e.get("step", ""))})
		if out.size() >= n:
			break
	return out
