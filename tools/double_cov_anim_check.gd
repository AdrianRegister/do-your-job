extends SceneTree
## Man-call double coverage: when the ball goes to the doubled receiver, how far is each doubling defender from the ball at the catch?
## (The play text says "X is doubled: A on him with B", so B has to be there on the field.)
## godot --headless --path . --script res://tools/double_cov_anim_check.gd -- [tries]

func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var tries: int = int(cl[0]) if cl.size() > 0 else 4000
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var role: PlayerRole = RoleRegistry.create("LB", teams["PHI"], "LB_M")
	gs.role = role
	var pass_ids: Array = pb.offense.keys().filter(func(k): return String(pb.offense[k]["type"]) == "pass" and not bool(pb.offense[k].get("screen", false)))
	var forms: Array = ["doubles", "ace", "trips", "empty", "i_form"]
	var n: int = 0
	var far: int = 0
	var dists: Array = []
	var ex: Array = []
	for i in tries:
		var o: String = String(pass_ids[randi() % pass_ids.size()])
		var d: String = String(pb.defense.keys()[randi() % pb.defense.size()])
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d], 0.0, "11", "base", 0.0, String(forms[randi() % forms.size()]))
		ctx.ball_on = 40
		var res: PlayResult = gs.execute(ctx)
		if ctx.double_on == "" or res.target_slot != ctx.real_o(ctx.double_on):
			continue
		var a: Dictionary = PlayAnimator.build(ctx, res, role)
		var tc: float = float(a.get("t_catch", 0.5))
		var bp: Vector2 = PlayAnimator.sample(a["tracks"]["o:" + res.target_slot], tc)
		for ds in ctx.double_by:
			var dk: String = "d:" + ctx.real_d(String(ds))
			if not (a["tracks"] as Dictionary).has(dk):
				continue
			var dd: float = PlayAnimator.sample(a["tracks"][dk], tc).distance_to(bp)
			n += 1
			dists.append(dd)
			if dd > 5.0:
				far += 1
				if ex.size() < 5:
					ex.append("%s vs %s, %s doubling %s: %.1f yd from the catch" % [o, d, ds, res.target_slot, dd])
	dists.sort()
	var med: float = float(dists[dists.size() / 2]) if not dists.is_empty() else 0.0
	print("throws to a doubled receiver: %d doubler checks | median distance at the catch %.1f yd | more than 5 yd away: %d" % [n, med, far])
	for e in ex:
		print("  e.g. ", e)
	quit()
