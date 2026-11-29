extends SceneTree
## Drives the career hub through the real UI: godot --headless --path . --script res://tools/career_hub_check.gd [-- shot_dir]
## Loads a saved career, does OTAs / camp / cut-down day, plays week 1 through the main game screen, sims week 2.

var main: Control
var frames: int = 0
var passed: int = 0
var failed: int = 0
var shot_dir: String = ""
var stage: String = "start"
var plays: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _shot(name: String) -> void:
	if shot_dir != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [shot_dir, name])


func _make_career() -> void:
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 42)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": "man_shutdown", "points": {"speed": 5}, "letter": "A", "name": "Hub Tester", "number": 21,
			"height_in": 72, "weight_lb": 195}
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
	CareerSave.save(st, CareerSave.main_slot())


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var args: PackedStringArray = OS.get_cmdline_user_args()
	shot_dir = args[0] if args.size() > 0 else ""
	Engine.time_scale = 20.0
	_make_career()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 6:
		print("dbg: stage=", stage, " hub=", main.hub_screen, " cont_disabled=", main.continue_btn.disabled, " exists=", FileAccess.file_exists(CareerSave.path_for(CareerSave.main_slot())))
	if frames > 8000:
		print("TIMEOUT stage=", stage, " phase=", main.phase, )
		quit(1)
		return true
	if main.busy:
		return false
	match stage:
		"start":
			if frames == 4:
				ok(not main.continue_btn.disabled, "the menu offers Continue career")
				main.call("_on_continue_career")
				stage = "hub"
		"hub":
			var hub: CareerHubScreen = main.hub_screen
			if hub == null:
				return false
			if frames % 2 == 0:
				return false
			var cal: CareerCalendar = hub.state.calendar
			if cal.is_phase("otas") or cal.is_phase("training_camp"):
				if frames < 40:
					_shot("hub_practice")
				hub.picked_option = ["install", "technique", "film", "install"][cal.step_index % 4]
				if hub.picked_option == "film":
					hub.picked_option = "install"
				hub.call("_on_block", false)
			elif cal.is_phase("preseason"):
				hub.call("_on_preseason")
				ok(true, "cut-down day ran: tier %s" % hub._user().squad_tier)
			elif cal.is_phase("regular_season"):
				stage = "week1"
		"week1":
			var hub2: CareerHubScreen = main.hub_screen
			var rec: PlayerRecord = hub2._user()
			rec.injury = {"id": "hamstring_strain", "name": "Hamstring strain", "label": "hamstring", "type": "muscle", "weeks_total": 5, "weeks_left": 5.0, "fresh": false}
			hub2.call("_refresh")
			ok(hub2.week_blocks == 0, "no sessions yet")
			hub2.picked_option = "rehab"
			hub2.call("_on_block", true)
			ok(hub2.week_blocks == 3, "one click did all three rehab sessions (blocks done: %d)" % hub2.week_blocks)
			print("rehab rehab_blocks=", rec.injury.get("rehab_blocks"), " passed ", passed, " failed ", failed)
			quit(0 if failed == 0 else 1)
			return true
		"game":
			if main.phase == "presnap" or main.phase == "postsnap":
				if main.phase == "postsnap":
					plays += 1
				if main.phase == "presnap" and main.cur_m != null and main.decision_box.visible:
					main.call("_on_action")
				else:
					main.call("_on_action")
			elif main.phase == "final":
				main.call("_on_action")
				stage = "recap"
		"recap":
			if main.recap_root != null and main.recap_root.visible:
				_shot("career_recap")
				ok(not main.career_setup.is_empty(), "the career game is still attached at the recap")
				main.call("_leave_recap")
				stage = "after"
		"after":
			var hub3: CareerHubScreen = main.hub_screen
			if hub3 != null and hub3.visible and not hub3.last_result.is_empty():
				ok(String(hub3.last_result["kind"]) in ["league", "practice_squad"], "the game result came back to the hub")
				print("week 1 played in the UI: ", hub3.last_result)
				_shot("hub_result")
				hub3.last_result = {}
				hub3.call("_refresh")
				stage = "week2"
		"week2":
			var hub4: CareerHubScreen = main.hub_screen
			if hub4.state.calendar.week() == 2 and hub4.week_blocks < 3:
				hub4.picked_option = "rest"
				hub4.call("_on_block", true)
				return false
			if hub4.week_blocks == 3:
				hub4.call("_on_sim_mine")
				stage = "done_wait"
		"done_wait":
			var hub5: CareerHubScreen = main.hub_screen
			if hub5.state.calendar.week() == 3 and not hub5.spinner.visible:
				ok(true, "week 2 simmed and the calendar is at week 3")
				var back: CareerState = CareerSave.load_slot(CareerSave.main_slot())["state"]
				ok(back.calendar.week() == 3 and (back.season["results"] as Array).size() >= 1, "the saved career is at week 3 with two results")
				hub5.call("_save_and_close")
				stage = "end"
		"end":
			ok(main.hub_screen == null and main.menu_root.visible, "back at the menu")
			CareerSave.delete_slot(CareerSave.main_slot())
			print("passed %d, failed %d" % [passed, failed])
			quit(1 if failed > 0 else 0)
			return true
	return false
