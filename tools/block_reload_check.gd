extends SceneTree
## Practice blocks survive a save and reload (no stacking experience by reloading): godot --headless --path . --script res://tools/block_reload_check.gd
func _initialize() -> void:
	var st: CareerState = CareerState.new_career("mini", 3)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "B", "name": "Block Tester", "number": 50, "height_in": 74, "weight_lb": 240}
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
	while not st.calendar.is_phase("regular_season"):
		if st.calendar.is_phase("preseason"):
			CareerSeason.preseason_step(st)
		else:
			CareerSeason.offseason_block(st, "install", "")
	var fails: int = 0
	var left: int = Practice.blocks_per_week()
	for i in 3:
		CareerSeason.do_block(st, "scout_team", String(Practice.clusters(st.user_player().position)[0]["id"]))
	var xp: float = st.user_player().xp_bank
	print("blocks used before saving: ", CareerSeason.blocks_done(st), " xp ", xp)
	CareerSave.save(st, "blocktest")
	var back: CareerState = CareerSave.load_slot("blocktest")["state"]
	var n: int = CareerSeason.blocks_done(back)
	print("blocks used after reload: ", n, " xp ", back.user_player().xp_bank)
	if n != left or absf(back.user_player().xp_bank - xp) > 0.01:
		fails += 1
		print("FAIL")
	DirAccess.remove_absolute(CareerSave.path_for("blocktest"))
	print("passed" if fails == 0 else "failed")
	quit(fails)
