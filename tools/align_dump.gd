extends SceneTree
## Debug: where every defender lines up. godot --headless --path . --script res://tools/align_dump.gd -- <play> <call> <formation> <package> [front]
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var ctx: PlayContext = gs.resolver.build_context(teams["PHI"], teams["KC"], pb.offense[cl[0]], pb.defense[cl[1]], 0.0, "11", cl[3], 0.0, cl[2], cl[4] if cl.size() > 4 else "")
	print("def_map ", ctx.def_map, " front ", ctx.front)
	var keys: Array = ctx.def_align.keys()
	keys.sort()
	for k in keys:
		print("  ", k, " ", ctx.def_align[k], "   <- player ", ctx.def_team.player_at(String(k)).full_name if ctx.def_team.player_at(String(k)) != null else "-")
	for m in ctx.matchups_for_defense_slot("S_F"):
		print("S_F job: ", m.role, " ", m.off_slot, " off at ", ctx.off_align.get(m.off_slot))
	var res: PlayResult = gs.execute(ctx)
	var a: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("S", teams["KC"], "S_F"))
	print("outcome ", res.outcome, " target ", res.target_slot, " tackler ", res.tackler_slot, " dur ", a["duration"])
	for k in ["d:S_F", "o:RB", "d:CB4", "d:CB3"]:
		if (a["tracks"] as Dictionary).has(k):
			var pts: Array = []
			for kf in a["tracks"][k]:
				pts.append("%.2f:(%.1f,%.1f)" % [kf[0], kf[1].x, kf[1].y])
			print("  ", k, " ", " ".join(pts))
	quit(0)
