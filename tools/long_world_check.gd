extends SceneTree
## Decades of one world: the user's players retire and new ones arrive (every ~6 seasons), the league runs itself, the Hall of Fame
## fills, and every ten seasons the long-retired are wiped from memory. Prints, every ten seasons, how many player records are in memory,
## how big the save is, and how the Hall of Fame stands.
##   PRESET=mini godot --headless --path . --script res://tools/long_world_check.gd -- <seasons> <seed>  (set CAREER_SLOT)

var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _req(i: int) -> Dictionary:
	var pos: Array = [["LB", "LB_M", "balanced"], ["WR", "WR1", "route_technician"], ["DL", "DE_L", "power_rusher"], ["CB", "CB_L", "man_shutdown"], ["OL", "LT", "pass_protector"], ["RB", "RB", "all_purpose"]]
	var p: Array = pos[i % pos.size()]
	return {"position": p[0], "slot": p[1], "archetype": p[2], "points": {}, "letter": ["A", "B", "C"][i % 3], "name": "User Player %d" % i, "number": 40 + i, "height_in": 74, "weight_lb": 225}


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 22
	var seed: int = int(a[1]) if a.size() > 1 else 4
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), _req(0), st.rng())["record"]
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
	var made: int = 1
	var t0: int = Time.get_ticks_msec()
	var last_report: int = 0
	var start_year: int = st.calendar.year()
	var played_until: int = st.calendar.season + 6
	var safety: int = 0
	while st.calendar.season <= seasons and safety < 40000:
		safety += 1
		var u: PlayerRecord = st.user_player()
		# the user's player retires after about six seasons; the next one is made at once and joins the next draft
		if st.calendar.season >= played_until and u.status != "retired" and u.status != "prospect":
			CareerRetire.end_career(st)
			var mk: Dictionary = CareerNext.add_player(st, _req(made))
			ok(bool(mk["ok"]), "player %d is made" % (made + 1))
			made += 1
			played_until = st.calendar.season + 6
		var step_title: String = CareerWorld.step(st)
		_audit(st, step_title)
		var season: int = st.calendar.season
		if season % 10 == 0 and season != last_report and st.calendar.is_phase("ai_draft"):
			last_report = season
			_report(st, season, Time.get_ticks_msec() - t0)
	_report(st, st.calendar.season, Time.get_ticks_msec() - t0)
	var inducted: int = (st.hall["inducted"] as Array).size()
	ok(inducted >= 1, "the Hall of Fame has members (%d)" % inducted)
	ok(st.players.size() < 3000, "the player records stay bounded (%d)" % st.players.size())
	ok(st.user_history.size() >= 2, "the user made several players (%d)" % made)
	for uid in st.all_user_ids():
		ok(st.players.has(uid), "every player the user made is still in memory")
	print("passed %d, failed %d" % [passed, failed])
	CareerSave.delete_slot(CareerSave.main_slot())
	quit(0 if failed == 0 else 1)


var _audit_n: int = 0


## Every player on a roster says he is on it, and is on one roster once.
func _audit(st: CareerState, where: String) -> void:
	var seen: Dictionary = {}
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		for id in r.active_ids + r.practice_ids + r.ir_ids:
			var rec: PlayerRecord = st.players.get(id)
			if rec == null:
				if _audit_n < 12:
					_audit_n += 1
					print("AUDIT after '%s' (season %d): %s lists %s but no such player exists" % [where, st.calendar.season, tid, id])
				continue
			if (rec.team_id != tid or seen.has(id)) and _audit_n < 12:
				_audit_n += 1
				print("AUDIT after '%s' (season %d): %s (%s, status %s, team_id '%s') is listed on %s%s" % [where, st.calendar.season, rec.name, DepthRules.detail_of(rec), rec.status, rec.team_id, tid, (" and also on " + String(seen[id])) if seen.has(id) else ""])
			seen[id] = tid


func _report(st: CareerState, season: int, ms: int) -> void:
	var retired: int = 0
	var user_made: int = st.all_user_ids().size()
	for id in st.players:
		if (st.players[id] as PlayerRecord).status == "retired":
			retired += 1
	var size: int = JSON.stringify(CareerJson.tidy(st.to_dict())).length()
	print("season %3d (%d): %d players in memory (%d retired), %d wiped, save %.1f MB, Hall of Fame %d, user players %d, history %d seasons, %.0f s" % [season, st.calendar.year(), st.players.size(), retired, st.fallen.size(),
			float(size) / 1048576.0, (st.hall["inducted"] as Array).size(), user_made, st.history.size(), float(ms) / 1000.0])
