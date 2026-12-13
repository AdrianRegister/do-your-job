extends SceneTree
## Where does the time of one AI game go? Times build / prepare_play / execute / apply_result and the ledger observer.
## PRESET=full godot --headless --path . --script res://tools/sim_profile.gd -- [games]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 6
	var league: League = League.load_preset(DataLoader.preset_env())
	var pb: Playbook = Playbook.from_file()
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	var ids: Array = league.team_ids()
	var t_build: int = 0
	var t_prep: int = 0
	var t_exec: int = 0
	var t_apply: int = 0
	var plays: int = 0
	var t_total: int = 0
	for i in games:
		var h: TeamRoster = rosters[ids[i % ids.size()]]
		var a: TeamRoster = rosters[ids[(i + 5) % ids.size()]]
		var t0: int = Time.get_ticks_usec()
		var ht: Team = h.build_engine_team(book)
		var at: Team = a.build_engine_team(book)
		t_build += Time.get_ticks_usec() - t0
		var gs := GameState.new()
		var ledger := GameLedger.new()
		gs.observer = Callable(ledger, "observe")
		gs.start(ht, at, pb, {"seed": 100 + i, "overtime": false, "quarter_seconds": 810, "injuries": true})
		gs.set_stadium(h.team_id)
		var guard: int = 0
		while not gs.game_over and guard < 900:
			guard += 1
			var s0: int = Time.get_ticks_usec()
			var ctx: PlayContext = gs.prepare_play()
			var s1: int = Time.get_ticks_usec()
			var res: PlayResult = gs.execute(ctx)
			var s2: int = Time.get_ticks_usec()
			gs.apply_result(ctx, res)
			var s3: int = Time.get_ticks_usec()
			t_prep += s1 - s0
			t_exec += s2 - s1
			t_apply += s3 - s2
			plays += 1
		var f0: int = Time.get_ticks_usec()
		ledger.absorb_box(gs)
		t_apply += Time.get_ticks_usec() - f0
		t_total += Time.get_ticks_usec() - t0
	print("per game ms: total %.0f | build teams %.0f | prepare_play %.0f | execute %.0f | apply_result(+observer+box) %.0f | plays/game %.0f" % [
			t_total / 1000.0 / games, t_build / 1000.0 / games, t_prep / 1000.0 / games, t_exec / 1000.0 / games, t_apply / 1000.0 / games, float(plays) / games])
	quit()
