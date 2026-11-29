extends SceneTree
## Drives the career hub through the postseason with the real UI code: playoffs, awards, season review, the league draft and free
## agency steps, the summary and leaders panels. godot --headless --path . --script res://tools/postseason_ui_check.gd [-- shot_dir]

var main: Control
var frames: int = 0
var passed: int = 0
var failed: int = 0
var shot_dir: String = ""
var st: CareerState
var stage: String = "play"
var seen: Dictionary = {}


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _shot(name: String) -> void:
	if shot_dir != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [shot_dir, name])


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	shot_dir = a[0] if a.size() > 0 else ""
	Engine.time_scale = 20.0
	st = CareerState.new_career(DataLoader.preset_env(), 21)
	var req: Dictionary = {"position": "WR", "slot": "WR1", "archetype": "route_technician", "points": {}, "letter": "A", "name": "Post Tester", "number": 11, "height_in": 72, "weight_lb": 200}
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
	CareerSeason.begin(st)
	for i in 3:
		CareerSeason.offseason_block(st, "install", "")
	for i in 4:
		CareerSeason.offseason_block(st, "technique", "routes")
	CareerSeason.preseason_step(st)
	while st.calendar.is_phase("regular_season"):
		CareerSeason.auto_week(st, ["technique", "install", "film"], true)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames > 6000:
		print("TIMEOUT stage=", stage, " phase=", st.calendar.describe())
		quit(1)
		return true
	if frames == 4:
		main.call("_open_career_hub", st)
		return false
	var hub: CareerHubScreen = main.hub_screen
	if hub == null or frames < 8 or frames % 3 != 0 or hub.busy_label.text != "":
		return false
	var cal: CareerCalendar = hub.state.calendar
	if cal.is_phase("playoffs"):
		seen["playoffs"] = true
		var idx: int = int(cal.current()["index"]) - 1
		if not seen.has("po_shot"):
			seen["po_shot"] = true
			_shot("hub_playoffs")
		if not CareerPlayoffs.user_game(st, idx).is_empty() and hub.po_result.is_empty():
			hub.call("_on_sim_playoff", idx)
		else:
			hub.call("_on_playoff_continue", idx)
	elif cal.is_phase("awards"):
		seen["awards"] = true
		if not seen.has("aw_shot"):
			seen["aw_shot"] = true
			hub.call("_refresh")
			_shot("hub_awards")
		ok(st.history.size() == 1 and String(st.history[0]["champion"]) != "", "the awards step recorded the season and the champion")
		hub.call("_on_awards_continue")
	elif cal.is_phase("season_review"):
		seen["review"] = true
		hub.call("_refresh")
		if not seen.has("rv_shot"):
			seen["rv_shot"] = true
			_shot("hub_review")
		if not hub.review_result.is_empty() and bool(hub.review_result["retired"]):
			ok(true, "the player retired: the final summary shows")
			_shot("hub_final")
			stage = "end"
		else:
			hub.call("_on_review_continue")
	elif cal.is_phase("ai_draft") or cal.is_phase("free_agency"):
		seen[String(cal.current()["phase"])] = true
		hub.call("_refresh")
		hub.call("_on_pass_continue")
	elif cal.is_phase("otas"):
		ok(seen.has("playoffs") and seen.has("awards") and seen.has("review") and seen.has("ai_draft") and seen.has("free_agency"), "every postseason step was shown on the way to the next season")
		ok(hub.state.calendar.season == 2, "season 2 has begun")
		hub.call("_show_overlay", "summary")
		_shot("hub_summary")
		hub.call("_show_overlay", "leaders")
		_shot("hub_leaders")
		var back: Dictionary = CareerSave.load_slot(CareerSave.main_slot())
		ok(bool(back["ok"]), "the career saved during the postseason loads")
		CareerSave.delete_slot(CareerSave.main_slot())
		print("passed %d, failed %d" % [passed, failed])
		quit(1 if failed > 0 else 0)
		return true
	return false
