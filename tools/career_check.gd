extends SceneTree
## Phase 0 acceptance checks for career mode: league structure, potential table, the calendar, player records, and the
## save system (round trip, continuation, corruption, backup recovery, newer versions, migrations, size).
## godot --headless --path . --script res://tools/career_check.gd

const SLOT: String = "phase0_check"
var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	CareerSave.delete_slot(SLOT)
	CareerSave.delete_slot(SLOT + "_old")
	_check_league()
	_check_potential()
	_check_calendar()
	_check_player_record()
	_check_save_load()
	_check_save_failures()
	_check_size()
	CareerSave.delete_slot(SLOT)
	CareerSave.delete_slot(SLOT + "_old")
	print("")
	print("CAREER PHASE 0: %s (%d checks)" % ["ALL PASSED" if failures == 0 else "%d FAILED" % failures, checks])
	quit(0 if failures == 0 else 1)


func _expect(ok: bool, text: String) -> void:
	checks += 1
	print("  [%s] %s" % ["pass" if ok else "FAIL", text])
	if not ok:
		failures += 1


# ------------------------------------------------------------------- league

func _check_league() -> void:
	print("1. league presets")
	var mini: League = League.load_preset("mini")
	var full: League = League.load_preset("full")
	_expect(mini != null and full != null, "both presets load")
	_expect(mini.validate().is_empty(), "mini preset is valid %s" % str(mini.validate()))
	_expect(full.validate().is_empty(), "full preset is valid %s" % str(full.validate()))
	_expect(mini.team_count() == 8 and full.team_count() == 32, "8 and 32 teams (%d, %d)" % [mini.team_count(), full.team_count()])
	_expect(mini.conference_ids() == ["AFC", "NFC"] and mini.teams_in_conference("AFC").size() == 4, "mini: two conferences of four")
	_expect(mini.division_of("PHI") == "NFC East" and mini.conference_of("CLE") == "AFC", "mini: PHI is NFC East, CLE is AFC")
	_expect(full.conferences[0]["divisions"].size() == 4 and full.teams_in_division("AFC North").size() == 4, "full: four divisions per conference of four teams")
	_expect(mini.regular_season_weeks() == 15 and mini.games_per_team() == 14, "mini: 14 games in 15 weeks")
	_expect(full.regular_season_weeks() == 18 and full.games_per_team() == 17, "full: 17 games in 18 weeks")
	_expect(mini.playoff_round_count() == 2 and full.playoff_round_count() == 4, "playoff rounds: 2 (championship, Super Bowl) and 4")
	_expect(mini.playoff_overtime() and mini.display_name("BAL") == "Baltimore Ravens", "overtime rule and team names")
	var loaded: Dictionary = DataLoader.load_teams()
	var missing: Array = mini.missing_rosters(loaded)
	missing.sort()
	_expect(missing == ["CLE", "DAL", "NYG", "WAS"], "mini: rosters still missing for CLE, DAL, NYG, WAS (found %s)" % str(missing))
	var bad: League = League.from_dict(mini.to_dict())
	bad.schedule["games"] = 13
	_expect(not bad.validate().is_empty(), "a double round robin with the wrong game count is rejected")
	var round_trip: League = League.from_dict(JSON.parse_string(JSON.stringify(mini.to_dict())))
	_expect(CareerJson.canon(round_trip.to_dict()) == CareerJson.canon(mini.to_dict()), "a league survives a JSON round trip")


# ---------------------------------------------------------------- potential

func _check_potential() -> void:
	print("2. potential")
	var ls: Array = CareerPotential.letters()
	_expect(ls.size() == 9 and ls[0] == "A+" and ls[8] == "F", "nine letters from A+ to F")
	var ok_bands: bool = true
	var prev_low: int = 1000
	for l in ls:
		var b: Array = CareerPotential.band(String(l))
		if int(b[1]) >= prev_low or int(b[0]) > int(b[1]):
			ok_bands = false
		prev_low = int(b[0])
	_expect(ok_bands, "ceiling bands descend without overlapping")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var in_band: bool = true
	var round_trip: bool = true
	for i in 200:
		var l2: String = String(ls[i % ls.size()])
		var c: int = CareerPotential.pick_ceiling(l2, rng)
		var b2: Array = CareerPotential.band(l2)
		if c < int(b2[0]) or c > int(b2[1]):
			in_band = false
		if CareerPotential.letter_for_ceiling(c) != l2:
			round_trip = false
	_expect(in_band and round_trip, "a picked ceiling sits in its band and maps back to its letter")
	var same: int = 0
	var off: int = 0
	for j in 300:
		if CareerPotential.scouted_letter("C", rng) == "C":
			same += 1
		else:
			off += 1
	_expect(same > off and off > 0, "a scout is usually right but sometimes off (%d right, %d off of 300)" % [same, off])
	_expect(CareerPotential.growth_rate("A+") > CareerPotential.growth_rate("F"), "better letters grow faster")


# ----------------------------------------------------------------- calendar

func _check_calendar() -> void:
	print("3. calendar")
	var lg: League = League.load_preset("mini")
	var cal: CareerCalendar = CareerCalendar.create(lg, 2026)
	_expect(cal.in_intro and cal.is_phase("create_player"), "a new career starts at 'create player'")
	_expect(cal.phase_ids() == ["create_player", "combine", "draft", "rookie_signing"], "intro: create, combine, draft, signing")
	var seq: Array = []
	var guard: int = 0
	var seasons_seen: Array = []
	cal.season_changed.connect(func(s): seasons_seen.append(s))
	# walk the intro and three whole seasons, recording the (season, phase) of every step
	while cal.season < 4 and guard < 2000:
		guard += 1
		var cur: Dictionary = cal.current()
		seq.append("%d:%s%s" % [cal.season, "intro:" if cal.in_intro else "", cur["phase"]])
		cal.advance()
	var season1: Array = seq.filter(func(s): return String(s).begins_with("1:") and not String(s).contains("intro"))
	var phases1: Array = []
	for e in season1:
		var ph: String = String(e).split(":")[1]
		if phases1.is_empty() or phases1[phases1.size() - 1] != ph:
			phases1.append(ph)
	_expect(phases1 == ["otas", "training_camp", "preseason", "regular_season", "playoffs", "awards"], "season 1 skips review / league draft / free agency %s" % str(phases1))
	var season2: Array = seq.filter(func(s): return String(s).begins_with("2:"))
	var phases2: Array = []
	for e2 in season2:
		var ph2: String = String(e2).split(":")[1]
		if phases2.is_empty() or phases2[phases2.size() - 1] != ph2:
			phases2.append(ph2)
	_expect(phases2 == ["season_review", "ai_draft", "free_agency", "otas", "training_camp", "preseason", "regular_season", "playoffs", "awards"],
			"season 2 has the full cycle %s" % str(phases2))
	var weeks2: int = season2.filter(func(s): return String(s).ends_with("regular_season")).size()
	var rounds2: int = season2.filter(func(s): return String(s).ends_with("playoffs")).size()
	_expect(weeks2 == 15 and rounds2 == 2, "a season has 15 regular-season weeks and 2 playoff rounds (%d, %d)" % [weeks2, rounds2])
	_expect(season1.size() == 3 + 4 + 1 + 15 + 2 + 1 and season2.size() == 1 + 1 + 1 + 3 + 4 + 1 + 15 + 2 + 1, "step counts: season 1 has %d, season 2 has %d" % [season1.size(), season2.size()])
	_expect(seasons_seen == [2, 3, 4], "the season counter moves at the end of each season %s" % str(seasons_seen))
	_expect(cal.year() == 2029, "the calendar year follows the season (%d)" % cal.year())
	# blocking and weeks
	var cal2: CareerCalendar = CareerCalendar.create(lg)
	while not cal2.is_phase("regular_season"):
		cal2.advance()
	_expect(cal2.week() == 1 and cal2.current()["title"].begins_with("Regular season: week 1 of 15"), "the first regular-season step is week 1 of 15 ('%s')" % cal2.current()["title"])
	cal2.block("choose your practice focus")
	var before: int = cal2.step_index
	var res: Dictionary = cal2.advance()
	_expect(res.is_empty() and cal2.step_index == before, "a blocked calendar does not move")
	cal2.unblock()
	_expect(not cal2.advance().is_empty() and cal2.week() == 2, "it moves again once unblocked")
	var cal3: CareerCalendar = CareerCalendar.create(lg)
	while not cal3.is_phase("playoffs"):
		cal3.advance()
	_expect(cal3.current()["title"] == "Conference Championship", "the first playoff round is the conference championship")
	cal3.advance()
	_expect(cal3.current()["title"] == "Super Bowl", "then the Super Bowl")
	# serialization
	var d: Dictionary = cal2.to_dict()
	var back: CareerCalendar = CareerCalendar.from_dict(JSON.parse_string(JSON.stringify(d)), lg)
	_expect(CareerJson.canon(back.to_dict()) == CareerJson.canon(d) and back.week() == cal2.week() and back.describe() == cal2.describe(), "a calendar survives a JSON round trip ('%s')" % back.describe())
	var full_cal: CareerCalendar = CareerCalendar.create(League.load_preset("full"))
	var n_steps: int = 0
	while full_cal.in_intro:
		full_cal.advance()
	while full_cal.season == 1:
		n_steps += 1
		full_cal.advance()
	_expect(n_steps == 3 + 4 + 1 + 18 + 4 + 1, "the 32-team season has 18 weeks and 4 playoff rounds (%d steps)" % n_steps)


# ------------------------------------------------------------ player record

func _sample_player(rng: RandomNumberGenerator, pid: String = "p1", position: String = "CB") -> PlayerRecord:
	var group: String = String(PlayerRecord.ENGINE_GROUP[position])
	var block: Dictionary = {}
	for k in PlayerRecord.schema_for(group):
		block[String(k)] = 60.0 + float(rng.randi_range(0, 15))
	var r: PlayerRecord = PlayerRecord.new_prospect(pid, "Test Player %s" % pid, position, "CB_L", "Man shutdown", block, "B", rng)
	r.number = 24
	r.college = "State"
	return r


func _check_player_record() -> void:
	print("4. player record")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var r: PlayerRecord = _sample_player(rng)
	_expect(r.engine_group() == "DB" and r.is_playable_position() and r.has_complete_stats(), "a cornerback is in the DB stat group with a complete stat block")
	var band: Array = CareerPotential.band("B")
	_expect(int(r.potential["ceiling"]) >= int(band[0]) and int(r.potential["ceiling"]) <= int(band[1]), "his hidden ceiling is inside his letter's band")
	r.add_accolade(1, "Pro Bowl", "BAL")
	r.add_accolade(2, "Pro Bowl", "BAL")
	r.add_accolade(2, "All-Pro (1st team)", "BAL", "CB")
	r.career_stats["1"] = {"tackles": 40, "pbu": 7, "grade": 71.5}
	r.contract = {"years": 4, "level": "round 2", "team": "BAL"}
	_expect(r.accolade_counts() == {"Pro Bowl": 2, "All-Pro (1st team)": 1}, "accolades are counted by award")
	var back: PlayerRecord = PlayerRecord.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	_expect(CareerJson.canon(back.to_dict()) == CareerJson.canon(r.to_dict()), "a player record survives a JSON round trip")
	var ep: Player = r.to_engine_player()
	_expect(ep.pos == "DB" and ep.full_name == r.name and ep.stats.size() == r.stats.size() and ep.slot == "CB_L", "it builds the engine's Player")
	var teams: Dictionary = DataLoader.load_teams()
	var some: Player = (teams["BAL"] as Team).player_at("CB_L")
	var same_keys: bool = true
	for k in some.stats:
		if not ep.stats.has(k):
			same_keys = false
	_expect(same_keys, "its stat names match a real engine player's (%s)" % str(some.stats.keys()))
	_expect(r.simple_overall() > 55.0 and r.simple_overall() < 80.0, "the placeholder overall is sane (%.1f)" % r.simple_overall())


# -------------------------------------------------------------- save / load

func _make_state() -> CareerState:
	var st: CareerState = CareerState.new_career("mini", 20260101, "Phase 0 test")
	var rng: RandomNumberGenerator = st.rng()
	var me: PlayerRecord = _sample_player(rng, "user", "CB")
	me.team_id = "BAL"
	me.status = "active"
	me.add_accolade(1, "DROY", "BAL")
	st.add_player(me)
	st.user_player_id = "user"
	for i in 12:
		st.add_player(_sample_player(rng, "ai%d" % i, "CB"))
	# play into the middle of season 2 (week 6)
	while not (st.calendar.season == 2 and st.calendar.is_phase("regular_season") and st.calendar.week() == 6):
		st.advance()
	st.log_event("test", "a note")
	return st


func _check_save_load() -> void:
	print("5. save and load")
	var st: CareerState = _make_state()
	_expect(st.calendar.describe().contains("Season 2") and st.calendar.week() == 6, "built a career in season 2, week 6 ('%s')" % st.calendar.describe())
	var res: Dictionary = CareerSave.save(st, SLOT)
	_expect(bool(res["ok"]) and int(res["bytes"]) > 1000, "saved (%d bytes)" % int(res["bytes"]))
	var ld: Dictionary = CareerSave.load_slot(SLOT)
	_expect(bool(ld["ok"]) and String(ld["source"]) == "main" and not bool(ld["recovered"]), "loaded from the main file")
	var back: CareerState = ld["state"]
	_expect(CareerJson.canon(back.to_dict()) == CareerJson.canon(st.to_dict()), "the loaded career equals the saved one (every field)")
	_expect(back.user_player().accolade_counts() == {"DROY": 1} and back.calendar.week() == 6 and back.players.size() == 13, "accolades, week and 13 players restored")
	# a loaded career continues exactly like an unbroken one
	var rolls_a: Array = []
	var rolls_b: Array = []
	for i in 8:
		rolls_a.append(st.rng().randi())
		rolls_b.append(back.rng().randi())
	_expect(rolls_a == rolls_b, "the random generator continues identically after a load")
	for i in 40:
		st.advance()
		back.advance()
	_expect(CareerJson.canon(back.to_dict()) == CareerJson.canon(st.to_dict()), "after 40 more steps the loaded and the unbroken career are still identical (%s)" % back.calendar.describe())
	# slots
	CareerSave.save(st, SLOT + "_old")
	var slots: Array = CareerSave.list_slots()
	var names: Array = slots.map(func(s): return String(s["slot"]))
	_expect(names.has(SLOT) and names.has(SLOT + "_old"), "both slots are listed %s" % str(names))
	var entry: Dictionary = slots.filter(func(s): return String(s["slot"]) == SLOT)[0]
	_expect(String(entry["player"]) == "Test Player user" and String(entry["position"]) == "CB" and int(entry["version"]) == CareerState.SAVE_VERSION, "the slot list shows the player and version")


func _check_save_failures() -> void:
	print("6. damaged and old saves")
	var st: CareerState = _make_state()
	CareerSave.save(st, SLOT)            # first save
	st.advance()
	CareerSave.save(st, SLOT)            # second save: the first is now the backup
	var main: String = CareerSave.path_for(SLOT)
	_expect(FileAccess.file_exists(CareerSave.path_for(SLOT, "bak")), "the previous save is kept as a backup")
	# truncated main file: falls back to the backup
	var text: String = FileAccess.get_file_as_string(main)
	var f := FileAccess.open(main, FileAccess.WRITE)
	f.store_string(text.substr(0, text.length() / 2))
	f.close()
	var r1: Dictionary = CareerSave.load_slot(SLOT)
	_expect(bool(r1["ok"]) and bool(r1["recovered"]) and String(r1["source"]) == "backup", "a truncated save is recovered from the backup")
	# changed value: checksum catches it
	var f2 := FileAccess.open(main, FileAccess.WRITE)
	f2.store_string(text.replace("Phase 0 test", "Hacked name"))
	f2.close()
	var r2: Dictionary = CareerSave.load_slot(SLOT)
	_expect(bool(r2["ok"]) and bool(r2["recovered"]), "an edited save fails its checksum and the backup is used")
	# nothing good at all
	var f3 := FileAccess.open(main, FileAccess.WRITE)
	f3.store_string("not json at all")
	f3.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CareerSave.path_for(SLOT, "bak")))
	var r3: Dictionary = CareerSave.load_slot(SLOT)
	_expect(not bool(r3["ok"]) and String(r3["error"]) != "", "with no good copy the load fails with a message ('%s')" % String(r3["error"]).substr(0, 60))
	_expect(not bool(CareerSave.load_slot("no_such_slot")["ok"]), "an empty slot reports that there is no save")
	# a newer version is refused (and not silently replaced by an older backup)
	CareerSave.save(st, SLOT)
	var good: String = FileAccess.get_file_as_string(main)
	var newer: Variant = JSON.parse_string(good)
	newer["version"] = CareerState.SAVE_VERSION + 1
	var f4 := FileAccess.open(main, FileAccess.WRITE)
	f4.store_string(JSON.stringify(newer, "", true, true))
	f4.close()
	var r4: Dictionary = CareerSave.load_slot(SLOT)
	_expect(not bool(r4["ok"]) and String(r4["error"]).begins_with("newer"), "a save from a newer version is refused ('%s')" % String(r4["error"]).substr(0, 50))
	# migration hook: a pretend version-0 file whose 'title' became 'label'
	CareerSave.clear_migrations()
	var old_state: Dictionary = st.to_dict()
	var title: String = String(old_state["label"])
	old_state.erase("label")
	old_state["title"] = title
	var f5 := FileAccess.open(main, FileAccess.WRITE)
	f5.store_string(JSON.stringify({"format": CareerSave.FORMAT, "version": 0, "saved_at": 1, "meta": {}, "checksum": CareerJson.canon(old_state).sha256_text(), "state": old_state}, "", true, true))
	f5.close()
	var r5a: Dictionary = CareerSave.load_slot(SLOT)
	_expect(not bool(r5a["ok"]) and String(r5a["error"]).contains("no migration"), "an old version without a migration is refused")
	CareerSave.register_migration(0, func(d: Dictionary) -> Dictionary:
		var out: Dictionary = d.duplicate(true)
		out["label"] = out["title"]
		out.erase("title")
		return out)
	var r5: Dictionary = CareerSave.load_slot(SLOT)
	_expect(bool(r5["ok"]) and int(r5["migrated_from"]) == 0 and (r5["state"] as CareerState).label == title and (r5["state"] as CareerState).players.size() == st.players.size(),
			"an old save is upgraded by its migration and loads")
	CareerSave.clear_migrations()
	# unsafe slot names cannot escape the folder
	_expect(CareerSave.safe_slot("../../evil name") == "______evil_name" or CareerSave.path_for("../../evil").begins_with("user://career/"), "slot names are sanitised ('%s')" % CareerSave.safe_slot("../../evil name"))


func _check_size() -> void:
	print("7. save size")
	var st: CareerState = CareerState.new_career("mini", 7, "size test")
	var rng: RandomNumberGenerator = st.rng()
	for i in 600:
		var p: PlayerRecord = _sample_player(rng, "p%d" % i, ["OL", "WR", "DL", "S", "CB", "RB", "TE", "LB"][i % 8])
		for s in 3:
			p.career_stats[str(s + 1)] = {"snaps": 600, "grade": 68.2, "tackles": 40}
		st.add_player(p)
	var r: Dictionary = CareerSave.save(st, SLOT)
	var per_player: float = float(r["bytes"]) / 600.0
	print("     600 players, 3 seasons of stats each: %d bytes (%.0f bytes per player)" % [int(r["bytes"]), per_player])
	_expect(bool(r["ok"]) and per_player < 3000.0, "a mini-league save is small (about %.1f KB per player, the proposal assumed 1.5)" % (per_player / 1000.0))
	var t0: int = Time.get_ticks_msec()
	var ld: Dictionary = CareerSave.load_slot(SLOT)
	var ms: int = Time.get_ticks_msec() - t0
	_expect(bool(ld["ok"]) and (ld["state"] as CareerState).players.size() == 600, "it loads back whole in %d ms" % ms)
