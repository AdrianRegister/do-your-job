extends SceneTree
## Real-UI version: blocks done through the hub, "save and exit", Continue.
## CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/block_reload_ui_check.gd
var main: Control
var frames: int = 0
var stage: String = "start"


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 42)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": "man_shutdown", "points": {"speed": 5}, "letter": "A", "name": "Hub Tester", "number": 21, "height_in": 72, "weight_lb": 195}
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
	if main == null:
		return false
	frames += 1
	if main.busy:
		return false
	match stage:
		"start":
			if frames == 4:
				main.call("_on_continue_career")
				stage = "hub"
		"hub":
			var hub: CareerHubScreen = main.hub_screen
			if hub == null or frames % 2 == 0:
				return false
			var cal: CareerCalendar = hub.state.calendar
			if cal.is_phase("otas") or cal.is_phase("training_camp"):
				hub.picked_option = "install"
				hub.call("_on_block", false)
			elif cal.is_phase("preseason"):
				hub.call("_on_preseason")
			elif cal.is_phase("regular_season"):
				stage = "blocks"
		"blocks":
			var hub2: CareerHubScreen = main.hub_screen
			if hub2.week_blocks < 3:
				hub2.picked_option = "scout_team"
				hub2.call("_on_block", true)
				return false
			print("after 3 blocks: week_blocks ", hub2.week_blocks, " xp ", hub2.state.user_player().xp_bank, " week ", hub2.state.calendar.week())
			hub2.call("_save_and_close")
			stage = "reload"
			frames = 0
		"reload":
			if frames == 4:
				main.call("_on_continue_career")
			if frames == 8:
				var hub3: CareerHubScreen = main.hub_screen
				print("after reload: hub ", hub3, " week_blocks ", hub3.week_blocks if hub3 != null else -1, " xp ", hub3.state.user_player().xp_bank if hub3 != null else -1)
				CareerSave.delete_slot(CareerSave.main_slot())
				quit(0)
				return true
	return false
