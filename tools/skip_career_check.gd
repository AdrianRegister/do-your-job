extends SceneTree
## "Skip to my snaps" in a career game as a rookie backup: with the option on, the game plays itself up to his first snap.
## CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/skip_career_check.gd
var main: Control
var frames: int = 0
var setup: Dictionary = {}
var started: bool = false
var snaps_mine: int = 0


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	if OS.get_environment("INJURY_SCALE") != "":
		InjuryModel.scale = float(OS.get_environment("INJURY_SCALE"))   # (a high rate: the user's player gets hurt in the game)
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 42)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": "man_shutdown", "points": {"speed": 5}, "letter": "D", "name": "Bench Tester", "number": 21, "height_in": 72, "weight": 190}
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
	setup = CareerSeason.prepare_user_game(st, 1)
	print("user status: ", st.user_player().status, " slot ", st.user_player().slot, " game kind ", setup.get("kind", "?"))
	Engine.time_scale = 40.0
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	if main == null:
		return false
	frames += 1
	if frames == 4 and not started:
		started = true
		main.skip_pref = true
		main.skip_chk.button_pressed = true
		main.call("start_career_game", setup, Callable(), 1)
		return false
	if not started or main.busy:
		return false
	if frames > 6000:
		print("TIMEOUT phase ", main.phase)
		quit(1)
		return true
	match main.phase:
		"presnap":
			if main.cur_m != null or not main._not_involved(main.ctx):
				snaps_mine += 1
				print("first snap of mine reached after %d plays (game clock Q%d), status: %s" % [main.game.plays_run, main.game.quarter, main.game.status_text()]) if snaps_mine == 1 else null
			main.call("_on_action")
		"postsnap":
			main.call("_on_action")
		"final":
			print("game over: my snaps %d, plays %d, skipped log present: %s, injury events %d (mine %d)" % [snaps_mine, main.game.plays_run, main.log_box.get_parsed_text().contains("Skipped"), main.game.injury_events.size(), main.game.injury_events.filter(func(e): return bool(e["user"])).size()])
			print("log mentions injury: ", main.log_box.get_parsed_text().contains("INJURY"), " | stinger: ", main.log_box.get_parsed_text().contains("shaken up"))
			quit(0)
			return true
	return false
