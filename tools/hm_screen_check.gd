extends SceneTree
## Prints where the hail-mary defenders end up and where the center meets the safety on a screen.
func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	gs.ball_on = 55
	var ctx := PlayContext.new()
	ctx.kind = "hail_mary"
	ctx.off_team = teams["KC"]
	ctx.def_team = teams["PHI"]
	ctx.ball_on = 55
	var res: PlayResult = gs.execute(ctx)
	var a: Dictionary = PlayAnimator.build(ctx, res, null)
	print("hail mary: duration %.1fs landing x=%.0f" % [a["duration"], float(100 - 55) + 4.0])
	for k in ["d:DE_L", "d:LB_M", "d:CB_L", "d:S_F", "o:WR1", "o:TE"]:
		var e: Vector2 = PlayAnimator.sample(a["tracks"][k], 1.0)
		var m: Vector2 = PlayAnimator.sample(a["tracks"][k], 0.5)
		print("  %s start %s mid %s end (%.1f, %.1f)" % [k, str(PlayAnimator.sample(a["tracks"][k], 0.0)), str(m), e.x, e.y])
	var c2: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense["screen"], pb.defense["cover3"])
	var r2: PlayResult = gs.execute(c2)
	var a2: Dictionary = PlayAnimator.build(c2, r2, null)
	for m in c2.matchups:
		if m.role == "screen":
			var ot: Array = a2["tracks"]["o:" + m.off_slot]
			var dt: Array = a2["tracks"]["d:" + m.def_slot]
			print("screen %s vs %s: o start %s d start %s | at t=0.3 o %s d %s | t=0.5 o %s d %s" % [m.off_slot, m.def_slot,
					str(PlayAnimator.sample(ot, 0.0)), str(PlayAnimator.sample(dt, 0.0)),
					str(PlayAnimator.sample(ot, 0.3)), str(PlayAnimator.sample(dt, 0.3)),
					str(PlayAnimator.sample(ot, 0.5)), str(PlayAnimator.sample(dt, 0.5))])
	quit()
