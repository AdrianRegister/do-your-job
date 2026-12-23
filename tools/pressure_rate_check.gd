extends SceneTree
## OL pressure rate: sims full games and prints each team's pass-protection snaps, pressures and the recap row ("20.0 reps/pressure
## (5.0%)"), for the offensive line (TE/RB/FB blocks are left out). Checks that the players' ledger counters (pp_snaps, pp_press) add up to the team totals.
## godot --headless --path . --script res://tools/pressure_rate_check.gd -- [games]

func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 10
	var teams: Dictionary = DataLoader.load_teams()
	var ids: Array = teams.keys()
	var pb: Playbook = Playbook.from_file()
	var tot := {"ol": 0, "olp": 0}
	var mismatches: int = 0
	for g in games:
		var a: Team = teams[ids[(2 * g) % ids.size()]]
		var b: Team = teams[ids[(2 * g + 1) % ids.size()]]
		var gs := GameState.new()
		var ledger := GameLedger.new()
		gs.observer = Callable(ledger, "observe")
		gs.start(a, b, pb, {"seed": 1000 + g})
		var guard: int = 0
		while not gs.game_over and guard < 400:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
		for r in gs.tracker.team_rows(a, b, gs.score):
			if String(r[0]).ends_with("pass protection"):
				print("game %d %s-%s  %-26s %-32s | %s" % [g + 1, a.id, b.id, r[0], r[1], r[2]])
		for t in [a, b]:
			var ts: Dictionary = gs.tracker.teams[t.id]
			tot["ol"] += int(ts["ol_pp"])
			tot["olp"] += int(ts["ol_pp_press"])
			var snaps: float = 0.0
			var press: float = 0.0
			for p in (t as Team).all_players():
				var d: Dictionary = ledger.lines.get(GameLedger.pid(p), {})
				snaps += float(d.get("pp_snaps", 0.0))
				press += float(d.get("pp_press", 0.0))
			if int(snaps) != int(ts["ol_pp"]) or int(press) != int(ts["ol_pp_press"]):
				mismatches += 1
				print("  MISMATCH %s: players %d/%d vs team %d/%d" % [t.id, snaps, press, int(ts["ol_pp"]), int(ts["ol_pp_press"])])
	print("ALL  OL: %s   ledger/team mismatches: %d" % [StatTracker.pp_text(tot["ol"], tot["olp"]), mismatches])
	quit()
