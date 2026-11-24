extends SceneTree
## Explosive catches where the deep-help safety WON his rep on the receiver who got the ball: is he still running ahead of
## the receiver at the end (a "lead blocker")? He should slip (down) or trail.
## godot --headless --path . --script res://tools/help_anim_check.gd -- [tries]

func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var tries: int = int(cl[0]) if cl.size() > 0 else 3000
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var role: PlayerRole = RoleRegistry.create("S", teams["PHI"], "S_F")
	gs.role = role
	var pass_ids: Array = pb.offense.keys().filter(func(k): return String(pb.offense[k]["type"]) == "pass" and not bool(pb.offense[k].get("screen", false)))
	var burned: int = 0
	var slipped: int = 0
	var trailed: int = 0
	var ahead: int = 0
	var ex: Array = []
	for i in tries:
		var o: String = String(pass_ids[randi() % pass_ids.size()])
		var d: String = String(pb.defense.keys()[randi() % pb.defense.size()])
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d], 0.0, "11", "base", 0.0, "doubles")
		ctx.ball_on = 40
		var res: PlayResult = gs.execute(ctx)
		if res.outcome != "complete" or not res.explosive or res.touchdown and false:
			continue
		var hm: Matchup = null
		for m in ctx.matchups:
			if m.role == "help" and m.off_slot == res.target_slot and not m.won:
				hm = m
		if hm == null:
			continue
		var a: Dictionary = PlayAnimator.build(ctx, res, role)
		burned += 1
		var dk: String = "d:" + String(hm.def_slot)
		var ok: String = "o:" + String(hm.off_slot)
		if (a["down"] as Dictionary).has(dk):
			slipped += 1
			continue
		var dp: Vector2 = PlayAnimator.sample(a["tracks"][dk], 0.95)
		var rp: Vector2 = PlayAnimator.sample(a["tracks"][ok], 0.95)
		if dp.x > rp.x + 1.0:
			ahead += 1
			if ex.size() < 3:
				ex.append("%s vs %s: safety x %.1f, receiver x %.1f" % [o, d, dp.x, rp.x])
		else:
			trailed += 1
	print("explosive catches against a safety who won his help rep: %d | he slips: %d | he trails: %d | still running AHEAD of the receiver at the end: %d" % [burned, slipped, trailed, ahead])
	for e in ex:
		print("  e.g. ", e)
	quit()
