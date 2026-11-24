extends SceneTree
func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["BAL"], teams["CIN"], pb)
	for dname in ["cover3", "cover1_man", "cover2"]:
		var ctx: PlayContext = gs.resolver.build_context(teams["CIN"], teams["BAL"], pb.offense["screen"], pb.defense[dname])
		var res: PlayResult = gs.execute(ctx)
		var a: Dictionary = PlayAnimator.build(ctx, res, null)
		for m in ctx.matchups:
			if m.def_slot == "S_F" or m.def_slot == "S_S":
				print("%s: %s %s vs %s role=%s won=%s" % [dname, m.def_slot, m.def_player.full_name, m.off_slot, m.role, str(m.won)])
		for k in ["d:S_F", "d:S_S", "o:RB", "o:TE"]:
			var p0: Vector2 = PlayAnimator.sample(a["tracks"][k], 0.0)
			var p5: Vector2 = PlayAnimator.sample(a["tracks"][k], 0.5)
			var p9: Vector2 = PlayAnimator.sample(a["tracks"][k], 1.0)
			print("   %s: %s -> %s -> %s" % [k, str(p0), str(p5), str(p9)])
	quit()
