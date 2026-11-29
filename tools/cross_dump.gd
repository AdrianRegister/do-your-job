extends SceneTree
## Debug: how far a defender travels laterally in one play. godot --headless --path . --script res://tools/cross_dump.gd -- <play> <call> <form> <defslot> <tries>
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var o: String = cl[0]
	var d: String = cl[1]
	var form: String = cl[2]
	var dslot: String = cl[3]
	var tries: int = int(cl[4]) if cl.size() > 4 else 4
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var shown: int = 0
	for i in tries:
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d], 0.0, "11", "nickel", 0.0, form)
		ctx.ball_on = 40
		var res: PlayResult = gs.execute(ctx)
		var a: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("CB", teams["PHI"], dslot))
		var tr: Array = a["tracks"].get("d:" + dslot, [])
		if tr.is_empty():
			continue
		var ymin: float = 1e9
		var ymax: float = -1e9
		for kf in tr:
			ymin = minf(ymin, kf[1].y)
			ymax = maxf(ymax, kf[1].y)
		var jobs: Array = []
		for m in ctx.matchups_for_defense_slot(dslot):
			jobs.append("%s %s" % [m.role, m.off_slot])
		print("%s target %s tackler %s span %.0f (%.0f..%.0f) jobs %s" % [res.outcome, res.target_slot, res.tackler_slot, ymax - ymin, ymin, ymax, str(jobs)])
		if ymax - ymin > 18.0 and shown < 2:
			shown += 1
			var pts: Array = []
			for kf2 in tr:
				pts.append("%.2f:(%.1f,%.1f)" % [kf2[0], kf2[1].x, kf2[1].y])
			print("   d ", " ".join(pts).substr(0, 500))
			for k in a["tracks"]:
				if String(k).begins_with("o:") and not String(k).begins_with("o:LT") and (a["tracks"][k] as Array).size() > 1:
					var tt: Array = a["tracks"][k]
					print("   ", k, " ", "%.1f,%.1f -> %.1f,%.1f" % [tt[0][1].x, tt[0][1].y, tt[tt.size() - 1][1].x, tt[tt.size() - 1][1].y])
	quit(0)
