extends SceneTree
## Average of each grade component of a linebacker slot over games (debug aid for the baselines).
## godot --headless --path . --script res://tools/lb_grade_parts.gd -- [slot] [games]

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var slot: String = args[0] if args.size() > 0 else "LB_M"
	var games: int = int(args[1]) if args.size() > 1 else 12
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var sums: Dictionary = {}
	var n: int = 0
	for i in games:
		var tid: String = ids[i % ids.size()]
		var oid: String = ids[(i + 1) % ids.size()]
		var gs := GameState.new()
		gs.start(teams[tid], teams[oid], pb)
		var role: LinebackerRole = RoleRegistry.create("LB", teams[tid], slot) as LinebackerRole
		gs.role = role
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
		n += 1
		var t: Dictionary = role.tally
		var vals: Dictionary = {"run_grade": role.run_grade(), "coverage_grade": role.coverage_grade(), "blitz_grade": role.blitz_grade(), "grade": role.grade(),
				"fit_reps": float(t["fit_reps"]), "tackles+missed": float(t["tackles"]) + float(t["missed"]), "cov_snaps": float(t["cov_snaps"]), "targets": float(t["targets"]),
				"cov_yards": float(t["cov_yards"]), "pbu": float(t["pbu"]), "ints": float(t["ints"]), "blitz_reps": float(t["blitz_reps"]), "tfl": float(t["tfl"])}
		for k in vals:
			sums[k] = float(sums.get(k, 0.0)) + float(vals[k])
	for k in sums:
		print("%-16s %.2f" % [k, float(sums[k]) / n])
	quit()
