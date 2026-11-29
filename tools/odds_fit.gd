extends SceneTree
## Fits the pre-game odds: plays random games between league teams and prints (rating differences, margin) rows for a regression.
##   PRESET=full godot --headless --path . --script res://tools/odds_fit.gd -- <games> <seed> <out file>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(a[0]) if a.size() > 0 else 100
	var seed: int = int(a[1]) if a.size() > 1 else 1
	var out_path: String = a[2] if a.size() > 2 else "user://odds_fit.tsv"
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "S", "slot": "S_F", "archetype": PlayerFactory.archetype_list("S")[0]["id"], "points": {}, "letter": "B", "name": "Odds Tester", "number": 12, "college": "Test State", "height_in": 72, "weight_lb": 205}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	var pb: Playbook = CareerSeason.pb()
	var tids: Array = st.rosters.keys()
	tids.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var ratings: Dictionary = {}
	for tid in tids:
		ratings[tid] = (st.rosters[tid] as TeamRoster).build_engine_team(st.players).ratings()
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	f.store_line("home\taway\td_overall\td_off_run\td_off_pass\td_def_run\td_def_pass\tmargin")
	for g in n:
		var h: String = String(tids[rng.randi() % tids.size()])
		var aw: String = String(tids[rng.randi() % tids.size()])
		if h == aw:
			continue
		var res: Dictionary = GameRunner.play(st.players, st.rosters[h], st.rosters[aw], pb, seed * 100000 + g, false, 810, false, false)
		var rh: Dictionary = ratings[h]
		var ra: Dictionary = ratings[aw]
		f.store_line("%s\t%s\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%d" % [h, aw, float(rh["overall"]) - float(ra["overall"]), float(rh["off_run"]) - float(ra["off_run"]), float(rh["off_pass"]) - float(ra["off_pass"]),
				float(rh["def_run"]) - float(ra["def_run"]), float(rh["def_pass"]) - float(ra["def_pass"]), int(res["home_score"]) - int(res["away_score"])])
	f.close()
	quit(0)
