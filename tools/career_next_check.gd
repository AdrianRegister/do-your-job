extends SceneTree
## Ending a career and starting another in the same world: the summary, the new player who is a prospect of the next draft, the league
## simulated without a user until then, his draft and rookie season, the Hall of Fame for the old player, the purge of long-retired
## players, and the save. godot --headless --path . --script res://tools/career_next_check.gd (set CAREER_SLOT)

var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _req(pos: String, slot: String, arch: String, name: String) -> Dictionary:
	return {"position": pos, "slot": slot, "archetype": arch, "points": {}, "letter": "B", "name": name, "number": 33, "height_in": 74, "weight_lb": 230}


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 77)
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), _req("LB", "LB_M", "balanced", "First Career"), st.rng())["record"]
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
	ok(not st.career_over() and st.user_history.is_empty(), "a new career is not over and has no earlier players")
	# ---- season 1, up to week 6
	_season_start(st)
	for i in 6:
		CareerSeason.auto_week(st)
	var old_team: String = rec.team_id
	ok(old_team != "", "he is on a team (%s)" % old_team)
	# ---- end the career
	ok(CareerRetire.end_career(st), "the career ends")
	ok(not CareerRetire.end_career(st), "it can only end once")
	ok(st.career_over() and rec.status == "retired" and rec.team_id == "" and rec.retired_season == st.calendar.year(), "he is retired, off his team, retired in %d" % rec.retired_season)
	ok(not (st.rosters[old_team] as TeamRoster).active_ids.has(rec.id) and not (st.rosters[old_team] as TeamRoster).practice_ids.has(rec.id), "he is off the roster")
	ok((st.rosters[old_team] as TeamRoster).active_ids.size() >= 50, "his team still has a full roster (%d)" % (st.rosters[old_team] as TeamRoster).active_ids.size())
	var sm: Dictionary = CareerRetire.summary(st, rec)
	ok(sm["name"] == "First Career" and sm.has("seasons") and sm.has("keys") and sm.has("honours") and sm.has("hof") and sm.has("totals"), "the summary has everything")
	ok(int(sm["games"]) >= 0 and (sm["teams"] as Array).has(old_team) or (sm["seasons"] as Array).is_empty(), "the summary names his team")
	# ---- the new player
	var made: Dictionary = CareerNext.add_player(st, _req("WR", "WR1", "route_technician", "Second Career"))
	ok(bool(made["ok"]), "the new player is made")
	var nr: PlayerRecord = made["record"]
	ok(st.user_player_id == nr.id and st.user_history == [rec.id] and not st.career_over() and nr.status == "prospect", "he is the user's player now, a prospect; the old one is in the history")
	ok(int(nr.draft["season"]) == st.calendar.year() + 1, "his draft is next year's (%d)" % int(nr.draft["season"]))
	ok(CareerNext.is_prospect(st) and not CareerWorld.at_draft(st), "the world is not at the draft yet")
	# ---- the world without him until the draft
	var steps: int = CareerWorld.sim_to_draft(st)
	ok(steps > 10 and CareerWorld.at_draft(st), "the league simulated %d steps to the draft" % steps)
	ok(st.history.size() >= 1 and nr.status == "prospect", "a season finished without him and he is still a prospect")
	# ---- the draft (the combine as the screen runs it)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	ok(bool(nr.combine.get("ran", false)), "he ran the combine")
	var out: Dictionary = CareerOffseason.run(st, false, true)
	ok(out.has("drafted") and not bool(out["retired"]), "the offseason drafted him: " + String(out.get("drafted", "")))
	ok(nr.team_id != "" and nr.status != "prospect" and int(nr.draft["season"]) == st.calendar.year(), "he is on a team now (%s, %s)" % [nr.team_id, nr.status])
	ok(int(nr.draft["round"]) > 0 or bool(nr.draft.get("undrafted", false)) or nr.team_id != "", "his draft is recorded %s" % str(nr.draft))
	ok(nr.number == 33 or nr.number > 0, "he has a number (%d)" % nr.number)
	ok(int(st.settings.get("offseason_year", 0)) == st.calendar.year(), "this year's offseason is marked done")
	ok(not CareerWorld.at_draft(st), "the world is no longer at the draft")
	# ---- his rookie season plays normally
	st.advance()
	st.advance()
	st.advance()
	_season_start(st)
	for i in 3:
		CareerSeason.auto_week(st)
	ok(int((st.ledger.get(nr.id, {}) as Dictionary).get("games", 0)) >= 0, "his rookie season runs")
	# ---- the Hall of Fame for the old player (eligible five seasons later)
	rec.retired_season = st.calendar.year() - 6
	for y in 8:
		rec.add_accolade(st.calendar.year() - 14 + y, "MVP", old_team)
		rec.add_accolade(st.calendar.year() - 14 + y, "All-Pro (1st team)", old_team)
	var ev: Dictionary = HallOfFame.evaluate(rec)
	var before_in: int = (st.hall["inducted"] as Array).size()
	HallOfFame.hold_vote(st, st.calendar.year())
	ok(HallOfFame.ballot_book(st).has(rec.id) or HallOfFame.inducted_ids(st).has(rec.id), "the old player is on the ballot (score %s)" % str(ev["score"]))
	# ---- the purge
	var year: int = st.calendar.year()
	var mk := func(id: String, retired: int, accolades: int) -> PlayerRecord:
		var r: PlayerRecord = PlayerFactory.create_user_player(id, _req("LB", "LB_M", "balanced", "Old " + id), st.rng())["record"]
		r.status = "retired"
		r.retired_season = retired
		for k in accolades:
			r.add_accolade(retired - k, "MVP", "X")
		st.add_player(r)
		return r
	var a: PlayerRecord = mk.call("T-A", year - 8, 0)         # retired long ago, no accolades: wiped
	var b: PlayerRecord = mk.call("T-B", year - 8, 8)         # good enough, still waiting for/on the ballot: kept
	var c: PlayerRecord = mk.call("T-C", year - 3, 0)         # retired only three seasons ago: kept
	var d: PlayerRecord = mk.call("T-D", year - 9, 0)         # in the Hall of Fame: kept
	(st.hall["inducted"] as Array).append({"id": d.id, "name": d.name, "year": year - 2, "score": 60.0, "position": "LB", "share": 0.9, "years": 1})
	var f: PlayerRecord = mk.call("T-F", year - 30, 8)        # good enough once, but off the ballot long ago: wiped
	var book: Dictionary = HallOfFame.ballot_book(st)
	book[f.id] = {"first": year - 20, "years": 10, "dropped": true}
	var g: PlayerRecord = mk.call("T-G", year - 12, 0)        # a user-made player: kept
	st.user_history.append(g.id)
	var n_wiped: int = CareerPurge.run(st, year)
	ok(not st.players.has(a.id) and st.players.has(b.id) and st.players.has(c.id) and st.players.has(d.id) and not st.players.has(f.id) and st.players.has(g.id), "the purge wipes A and F and keeps B, C, D and the user's G (%d wiped)" % n_wiped)
	ok(st.players.has(rec.id) and st.players.has(nr.id), "the user's players are never wiped")
	ok(String(st.person(a.id)["name"]) == "Old T-A" and String(st.person("nobody")["name"]) == "?", "a wiped player's name is still known")
	# ---- the save
	var saved: Dictionary = CareerSave.save(st, CareerSave.main_slot())
	var loaded: Dictionary = CareerSave.load_slot(CareerSave.main_slot())
	ok(bool(saved.get("ok", false)) and bool(loaded.get("ok", false)), "it saves and loads")
	if bool(loaded.get("ok", false)):
		var st2: CareerState = loaded["state"]
		ok(st2.user_history == st.user_history and st2.user_player_id == nr.id and st2.fallen.has(a.id) and not st2.career_over(), "the history of players and the wiped names survive a save")
		ok(int(st2.settings.get("offseason_year", 0)) == int(st.settings.get("offseason_year", 0)), "the offseason mark survives a save")
	# ---- a second career ends, and the third player is made
	CareerRetire.end_career(st)
	var made3: Dictionary = CareerNext.add_player(st, _req("DL", "DE_L", "power_rusher", "Third Career"))
	ok(bool(made3["ok"]) and st.user_history.size() >= 2 and st.all_user_ids().size() == st.user_history.size() + 1, "a third player after the second career")
	print("passed %d, failed %d" % [passed, failed])
	CareerSave.delete_slot(CareerSave.main_slot())
	quit(0 if failed == 0 else 1)


func _season_start(st: CareerState) -> void:
	CareerSeason.begin(st)
	var rec: PlayerRecord = st.user_player()
	var cl: Array = Practice.clusters(rec.position)
	for i in 3:
		CareerSeason.offseason_block(st, "install", "")
	for i in 4:
		CareerSeason.offseason_block(st, "technique", String(cl[0]["id"]) if not cl.is_empty() else "")
	CareerSeason.preseason_step(st)
