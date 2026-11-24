extends SceneTree
## Prints the ball carrier's path on a jet sweep: it should cross the formation and keep going upfield.
func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	for i in 6:
		var form: String = ["ace", "doubles"][i % 2]
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense["jet_sweep"], pb.defense["cover3"], 0.0, "11", "base", 0.0, form)
		var res: PlayResult = gs.execute(ctx)
		var a: Dictionary = PlayAnimator.build(ctx, res, null)
		var tr: Array = a["tracks"]["o:" + res.carrier_slot]
		var pts: Array = []
		for t in [0.0, 0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 0.95]:
			var p: Vector2 = PlayAnimator.sample(tr, t)
			pts.append("t%.2f(%.1f,%.1f)" % [t, p.x, p.y])
		print("%s yards %d tackler %s | %s" % [form, res.yards, res.tackler_slot, " ".join(pts)])
	quit()
