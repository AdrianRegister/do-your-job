extends SceneTree
## The screens of ending a career and starting another: the End career button and its "are you sure" popup, the career summary screen,
## the creation screen for the next player, the combine, the simulation to the draft and the draft day panel; and continuing a saved
## career whose player retired. godot --headless --path . --script res://tools/career_next_ui_check.gd (set CAREER_SLOT)

var main: Control
var frames: int = 0
var passed: int = 0
var failed: int = 0
var stage: String = "start"
var wait: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	Engine.time_scale = 20.0
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 91)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": "man_shutdown", "points": {"speed": 5}, "letter": "A", "name": "Old Hand", "number": 21, "height_in": 72, "weight_lb": 195}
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
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if Time.get_ticks_msec() > 700000:
		print("TIMEOUT stage=", stage)
		quit(1)
		return true
	wait -= 1
	if wait > 0:
		return false
	match stage:
		"start":
			if frames < 4:
				return false
			main.call("_on_continue_career")
			stage = "hub"
			wait = 3
		"hub":
			var hub: CareerHubScreen = main.hub_screen
			ok(hub != null and hub.end_btn != null and not hub.end_btn.disabled, "the hub has an End career button")
			hub.end_btn.pressed.emit()
			wait = 3
			stage = "confirm"
		"confirm":
			var hub2: CareerHubScreen = main.hub_screen
			ok(hub2.end_dialog.visible, "the 'are you sure' popup opens")
			ok(hub2.end_dialog.dialog_text.contains("Old Hand") and hub2.end_dialog.dialog_text.contains("cannot be taken back"), "the popup says who and that it is final")
			ok(not hub2.state.career_over(), "nothing happened yet")
			hub2.end_dialog.hide()
			ok(not hub2.state.career_over(), "cancelling leaves him playing")
			hub2.end_dialog.confirmed.emit()
			wait = 3
			stage = "over"
		"over":
			ok(main.hub_screen == null and main.over_screen != null, "the career summary opens")
			var ov: CareerOverScreen = main.over_screen
			ok(ov.tabs.get_tab_count() == 4 and ov.new_btn != null, "it has Summary, Progression, Season by season and Honours, and a new player button")
			ok(ov.state.career_over() and ov.summary["name"] == "Old Hand", "it is about the retired player")
			# a saved retired career opens on the summary, not on the hub
			main.call("_close_career_over")
			wait = 3
			stage = "reload"
		"reload":
			main.call("_on_continue_career")
			wait = 3
			stage = "reloaded"
		"reloaded":
			ok(main.over_screen != null and main.hub_screen == null, "continuing a retired career shows the summary")
			main.over_screen.new_btn.pressed.emit()
			wait = 3
			stage = "create"
		"create":
			var cs: CareerCreateScreen = main.career_screen
			ok(cs != null and cs.extend_state != null, "the creation screen continues the same career")
			cs.name_edit.text = "New Blood"
			cs.name_edit.text_changed.emit("New Blood")
			cs.call("_on_create")
			wait = 2
			stage = "created"
		"created":
			var cs2: CareerCreateScreen = main.career_screen
			ok(cs2.created_state != null and cs2.created_state.user_player().name == "New Blood" and cs2.created_state.user_history.size() == 1, "the new player is made in the same career")
			ok(cs2.created_state.user_player().status == "prospect", "he is a prospect")
			cs2.created.emit(cs2.created_state)
			wait = 4
			stage = "prospect_hub"
		"prospect_hub":
			var hub3: CareerHubScreen = main.hub_screen
			ok(hub3 != null and hub3.end_btn.disabled and hub3.team_btn.disabled, "the prospect's hub: no End career, no My team")
			ok(hub3.header.text.contains("Draft prospect"), "the hub says he is a prospect")
			hub3.open_combine.emit()
			wait = 3
			stage = "combine"
		"combine":
			var intro: CareerIntroScreen = main.intro_screen
			ok(intro != null and intro.solo, "the combine opens on its own")
			intro.call("_on_run_combine")
			ok(bool(main.hub_screen.state.user_player().combine.get("ran", false)) and not intro.next_btn.disabled, "the combine ran")
			intro.next_btn.pressed.emit()
			wait = 3
			stage = "sim"
		"sim":
			var hub4: CareerHubScreen = main.hub_screen
			ok(hub4 != null and hub4.visible, "back on the hub after the combine")
			hub4.call("_on_sim_to_draft")
			stage = "simwait"
			wait = 5
		"simwait":
			var hub5: CareerHubScreen = main.hub_screen
			if hub5.spinner.visible:
				wait = 5
				return false
			ok(hub5.state.calendar.is_phase("season_review") and hub5.review_result.has("drafted"), "the league simulated to the draft and the draft day panel ran it")
			stage = "draft_day"
			wait = 3
		"draft_day":
			var hub6: CareerHubScreen = main.hub_screen
			hub6.call("_refresh")
			ok(hub6.review_result.has("drafted") or not hub6.review_result.is_empty(), "the draft day panel ran the offseason")
			ok(String(hub6.review_result.get("drafted", "")) != "" and hub6.state.user_player().team_id != "", "he was drafted: " + String(hub6.review_result.get("drafted", "")))
			print("passed %d, failed %d" % [passed, failed])
			CareerSave.delete_slot(CareerSave.main_slot())
			quit(0 if failed == 0 else 1)
			return true
	return false
