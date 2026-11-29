extends SceneTree
## Incomplete passes nobody broke up (the engine says the QB missed or the receiver dropped it): where does the ball end up in the animation?
##   godot --headless --path . --script res://tools/pass_miss_check.gd -- [plays=400]
func _initialize() -> void:
	var want: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 400
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var plays: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "pass" and not bool(pb.offense[o].get("screen", false)):
			plays.append(String(o))
	plays.sort()
	var defs: Array = pb.defense.keys()
	defs.sort()
	var n: int = 0
	var near_def: int = 0
	var near_recv: int = 0
	var by: Dictionary = {}
	var guard: int = 0
	while n < want and guard < 40000:
		guard += 1
		var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[plays[randi() % plays.size()]], pb.defense[defs[randi() % defs.size()]])
		ctx.ball_on = 30
		var res: PlayResult = gs.execute(ctx)
		if res.outcome != "incomplete" or res.defended_by != "" or res.big_hit != "" or res.target_slot == "" or res.miss_reason == "":
			continue
		n += 1
		var a: Dictionary = PlayAnimator.build(ctx, res, null)
		var ball: Array = a["ball"]
		if ball.is_empty() or not (a["tracks"] as Dictionary).has("o:" + res.target_slot):
			continue
		var end: Vector2 = ball[ball.size() - 2][1] if ball.size() >= 2 else ball[ball.size() - 1][1]      # (where it comes down, at the catch)
		var dmin: float = 1e9
		for k in a["tracks"]:
			if String(k).begins_with("d:"):
				dmin = minf(dmin, (PlayAnimator._track_at(a["tracks"][k], float(a.get("t_catch", 0.5)) + 0.06) as Vector2).distance_to(end))
		var rdist: float = (PlayAnimator._track_at(a["tracks"]["o:" + res.target_slot], 0.9) as Vector2).distance_to(end)
		var r: String = res.miss_reason
		if not by.has(r):
			by[r] = {"n": 0, "dnear": 0, "dsum": 0.0, "rsum": 0.0}
		by[r]["n"] += 1
		by[r]["dsum"] += dmin
		by[r]["rsum"] += rdist
		if dmin < 2.5:
			by[r]["dnear"] += 1
	for r2 in by:
		var b: Dictionary = by[r2]
		print("  %-11s n %3d  ball ends within 2.5 yd of a defender: %2d%%  (nearest defender %.1f yd, the target %.1f yd away)" % [r2, b["n"], 100 * b["dnear"] / maxf(b["n"], 1), b["dsum"] / maxf(b["n"], 1), b["rsum"] / maxf(b["n"], 1)])
	quit(0)
