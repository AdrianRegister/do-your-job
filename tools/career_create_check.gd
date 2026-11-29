extends SceneTree
## Drives the career creation screen: godot --headless --path . --script res://tools/career_create_check.gd [-- shot_dir]
## (with a shot_dir and a window it also saves screenshots)

var main: Control
var frames: int = 0
var passed: int = 0
var failed: int = 0
var shot_dir: String = ""


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var args: PackedStringArray = OS.get_cmdline_user_args()
	shot_dir = args[0] if args.size() > 0 else ""
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _shot(name: String) -> void:
	if shot_dir != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [shot_dir, name])


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.call("_open_career_create")
	if frames == 6:
		var s: CareerCreateScreen = main.career_screen
		ok(s != null and s.create_btn.disabled, "the create button waits for a name")
		_shot("create_0")
		# a left tackle, pass protector, B potential, spend the pool
		s.pos_opt.select(0)
		s.call("_on_position_changed", 0)
		s.call("_on_random_name")
		var n1: String = s.name_edit.text
		s.call("_on_random_name")
		ok(n1.split(" ").size() >= 2 and s.name_edit.text.split(" ").size() >= 2 and n1 != s.name_edit.text, "the random name button gives a first and last name, a different one each time (%s, %s)" % [n1, s.name_edit.text])
		ok(not s.create_btn.disabled or s.error_label.text != "", "a random name is accepted by the form (error: %s)" % s.error_label.text)
		s.name_edit.text = "Test Lineman"
		s.name_edit.text_changed.emit("Test Lineman")
		s.number_spin.value = 72
		for i in 12:
			s.call("_bump", "pass_block", 1)
		ok(int(s.points.get("pass_block", 0)) == 5, "at most 5 points go into one stat")
		for i in 6:
			s.call("_bump", "strength", 1)
		ok(s._spent() == 8, "the pool is 8 points (spent %d)" % s._spent())
		ok(not s.create_btn.disabled, "a named player can be created")
		s.letter_opt.select(CareerPotential.letters().find("C"))
		s.letter_opt.item_selected.emit(s.letter_opt.selected)
		# switch to a cornerback: the stat list and slots change and the points reset
		s.pos_opt.select(6)
		s.call("_on_position_changed", 6)
		ok(s.stat_rows.has("man_coverage") and s._spent() == 0, "changing position resets the build")
		s.pos_opt.select(0)
		s.call("_on_position_changed", 0)
		s.call("_bump", "pass_block", 1)
		s.call("_bump", "pass_block", 1)
	if frames == 7:
		_shot("create_1")
	if frames == 8:
		main.career_screen.call("_on_create")
	if frames == 9:
		var s2: CareerCreateScreen = main.career_screen
		ok(s2.created_state != null and bool(s2.created_save.get("ok", false)), "the career is created and saved")
		var loaded: Dictionary = CareerSave.load_slot(CareerSave.main_slot())
		ok(bool(loaded["ok"]), "the saved career loads: %s" % str(loaded.get("error", "")))
		if bool(loaded["ok"]):
			var st: CareerState = loaded["state"]
			var p: PlayerRecord = st.user_player()
			ok(p != null and p.name == "Test Lineman" and p.number == 72 and p.age == 21, "the loaded player is the one created")
			ok(p.position == "OL" and p.detail == "T" and p.slot == "LT", "OL / T / LT")
			ok(String(p.potential["letter"]) == "C" and p.has_complete_stats(), "potential C and a complete stat block")
			print("created: ", p.name, " overall ", snappedf(CareerProgression.overall(p), 0.1), " ceiling ", p.potential["ceiling"], " growth ", p.potential["growth"])
	if frames == 10:
		_shot("create_2")
		main.career_screen.created.emit(main.career_screen.created_state)
	if frames == 12:
		var intro: CareerIntroScreen = main.intro_screen
		ok(intro != null and intro.stage == "combine" and main.career_screen == null, "the combine screen opens")
		_shot("combine_0")
		(intro.attend["bench"] as CheckBox).button_pressed = false
		intro.extra_opt.select(2)
		intro.call("_on_run_combine")
	if frames == 14:
		var intro2: CareerIntroScreen = main.intro_screen
		var u: PlayerRecord = intro2.state.user_player()
		ok(u.combine.has("grade") and (u.combine["skipped"] as Array) == ["bench"] and not intro2.next_btn.disabled, "the combine ran with the bench press skipped")
		ok(not u.combine["results"].has("bench") and u.combine["results"].has("forty"), "no bench result, a 40 time")
		_shot("combine_1")
		intro2.call("_build_draft")
	if frames == 16:
		var intro3: CareerIntroScreen = main.intro_screen
		ok(intro3.stage == "draft" and intro3.engine.done and intro3.engine.picks.size() == 7 * intro3.state.league.team_count(), "the draft has run")
		intro3.call("_skip_draft")
		_shot("draft_0")
	if frames == 18:
		var intro4: CareerIntroScreen = main.intro_screen
		var u2: PlayerRecord = intro4.state.user_player()
		ok(u2.team_id != "" and u2.contract.get("level", "") == "rookie", "the user was signed by %s" % u2.team_id)
		print("draft result: ", intro4.summary_text.replace("
", " | "))
		intro4.closed.emit()
	if frames == 20:
		ok(main.intro_screen == null and main.menu_root.visible, "back at the menu")
		var loaded2: Dictionary = CareerSave.load_slot(CareerSave.main_slot())
		ok(bool(loaded2["ok"]), "the career after the draft loads")
		if bool(loaded2["ok"]):
			var st2: CareerState = loaded2["state"]
			ok(st2.user_player().team_id != "" and st2.rosters.size() == st2.league.team_count(), "the loaded career has the user on a team and a roster for every team of the league (%d)" % st2.rosters.size())
		CareerSave.delete_slot(CareerSave.main_slot())
		print("passed %d, failed %d" % [passed, failed])
		quit(1 if failed > 0 else 0)
		return true
	return false
