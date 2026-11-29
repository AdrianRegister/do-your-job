extends SceneTree
## Debug: a defender's and the carrier's track on a run. godot --headless --path . --script res://tools/pace_dump.gd -- <run> <call> <slot> [tries]
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	for i in (int(cl[3]) if cl.size() > 3 else 6):
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[cl[0]], pb.defense[cl[1]])
		ctx.ball_on = 30
		var res: PlayResult = gs.execute(ctx)
		if res.outcome != "run" or res.yards < 1:
			continue
		var a: Dictionary = PlayAnimator.build(ctx, res, null)
		print("run +", res.yards, " tackler ", res.tackler_slot, " dur ", snappedf(float(a["duration"]), 0.1))
		for k in ["d:" + cl[2], "o:" + (res.carrier_slot if res.carrier_slot != "" else "RB")]:
			var pts: Array = []
			for kf in a["tracks"][k]:
				pts.append("%.2f:(%.1f,%.1f)" % [kf[0], kf[1].x, kf[1].y])
			print("  ", k, " ", " ".join(pts))
		for m in ctx.matchups:
			if String(m.def_slot) == cl[2]:
				print("  job ", m.role, " ", m.off_slot)
		break
	quit(0)
