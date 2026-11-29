extends SceneTree
## Prints the defenders' tracks for one zone play (debug): godot --headless --path . --script res://tools/zone_anim_dump.gd -- <play> <call> [tries]
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var o: String = cl[0] if cl.size() > 0 else "quick_slants"
	var d: String = cl[1] if cl.size() > 1 else "cover3"
	var tries: int = int(cl[2]) if cl.size() > 2 else 6
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	for i in tries:
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d], 0.0, "11", "base", 0.0, "doubles")
		ctx.ball_on = 40
		var res: PlayResult = gs.execute(ctx)
		var a: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("CB", teams["PHI"], "CB_L"))
		if not ctx.dbl.is_empty():
			print("--- DOUBLE ", ctx.dbl)
			for k in ["o:" + String(ctx.dbl["blocker"]), "o:" + String(ctx.dbl["helper"]), "d:" + String(ctx.dbl["rusher"])]:
				var pp: Array = []
				for kf in a["tracks"][k]:
					pp.append("%.2f:(%.1f,%.1f)" % [kf[0], kf[1].x, kf[1].y])
				print("   ", k, " ", " ".join(pp).substr(0, 260))
			for c in a["callouts"]:
				if String(c[1]).contains("double") or String(c[1]).contains("help"):
					print("   callout ", c[1])
		print("=== ", res.outcome, " target ", res.target_slot, " crowd ", snappedf(res.crowd, 0.01), " int_by ", res.int_by, " window ", res.window_slots, " dur ", snappedf(float(a["duration"]), 0.1))
		for m in ctx.matchups:
			if m.role == "route" or m.role == "route_rep":
				print("   ", m.role, " ", m.off_slot, " <- ", m.def_slot, " won ", m.won, " win ", (m.meta.get("window", []) as Array).size())
		for k in a["tracks"]:
			var key: String = String(k)
			if key.begins_with("d:") and (a["tracks"][k] as Array).size() > 1 and (key.contains("LB") or key.contains("CB") or key.contains("S_")):
				var pts: Array = []
				for kf in a["tracks"][k]:
					pts.append("%.2f:(%.1f,%.1f)" % [kf[0], kf[1].x, kf[1].y])
				print("   ", key, " ", " ".join(pts))
		if (a["tracks"] as Dictionary).has("o:" + res.target_slot):
			var pts2: Array = []
			for kf in a["tracks"]["o:" + res.target_slot]:
				pts2.append("%.2f:(%.1f,%.1f)" % [kf[0], kf[1].x, kf[1].y])
			print("   target o:", res.target_slot, " ", " ".join(pts2))
	quit(0)
