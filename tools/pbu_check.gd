extends SceneTree
## Pass breakups: is the credited defender actually next to the ball when it arrives (in the animation)?
## godot --headless --path . --script res://tools/pbu_check.gd -- [reps per play and call, default 3]
func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var reps: int = int(cl[0]) if cl.size() > 0 else 3
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var passes: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "pass":
			passes.append(String(o))
	passes.sort()
	var calls: Array = pb.defense.keys()
	calls.sort()
	var n: int = 0
	var bins: Dictionary = {"<=1.5": 0, "1.5-3": 0, "3-5": 0, ">5": 0}
	var by_call: Dictionary = {}
	var examples: Array = []
	for o in passes:
		for d in calls:
			for r in reps:
				var pers: String = "11"
				var forms: Array = Coordinator.formation_table(pb, pb.offense[o], pers, {}).keys()
				var form: String = String(forms[randi() % forms.size()]) if not forms.is_empty() else "ace"
				var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], pb.offense[o], pb.defense[d], 0.0, pers, "nickel", 0.0, form)
				ctx.ball_on = 40
				var res: PlayResult = gs.execute(ctx)
				if res.outcome != "incomplete" or res.defended_by == "":
					continue
				var a: Dictionary = PlayAnimator.build(ctx, res, RoleRegistry.create("S", teams["PHI"], "S_F"))
				var dk: String = "d:" + res.defended_by
				if not (a["tracks"] as Dictionary).has(dk):
					continue
				var tc: float = float(a.get("t_catch", 0.8))
				var dp: Vector2 = PlayAnimator._track_at(a["tracks"][dk], tc)
				var bp: Vector2 = _ball_at(a["ball"], tc)
				var dist: float = dp.distance_to(bp)
				n += 1
				var bin: String = "<=1.5" if dist <= 1.5 else ("1.5-3" if dist <= 3.0 else ("3-5" if dist <= 5.0 else ">5"))
				bins[bin] = int(bins[bin]) + 1
				if dist > 3.0:
					by_call[d] = int(by_call.get(d, 0)) + 1
					if examples.size() < 10:
						examples.append("%s vs %s: %s %.1f yd from the ball at the catch (target %s, tc %.2f, big_hit %s)" % [o, d, res.defended_by, dist, res.target_slot, tc, res.big_hit])
	print("breakups audited: %d  distance of the credited defender to the ball when it arrives: %s" % [n, str(bins)])
	var keys: Array = by_call.keys()
	keys.sort_custom(func(x, y): return int(by_call[x]) > int(by_call[y]))
	print("calls with the most far breakups: ", keys.slice(0, 8).map(func(k): return "%s %d" % [k, by_call[k]]))
	for e in examples:
		print("  ", e)
	quit(0)


static func _ball_at(ball: Array, t: float) -> Vector2:
	if ball.is_empty():
		return Vector2.ZERO
	if t <= float(ball[0][0]):
		return ball[0][1]
	for i in range(1, ball.size()):
		if t <= float(ball[i][0]):
			var t0: float = float(ball[i - 1][0])
			var t1: float = float(ball[i][0])
			var u: float = 0.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			return (ball[i - 1][1] as Vector2).lerp(ball[i][1], u)
	return ball[ball.size() - 1][1]
