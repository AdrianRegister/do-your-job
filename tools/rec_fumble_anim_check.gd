extends "res://tools/anim_audit.gd"
## The animations of fumbles after the catch (rules.rec_fumble forced on every tackled catch): every pass play (screens too) against
## every defensive call. Each animation gets the full anim_audit checks (speeds, captions, blocks, ball speed) plus these, against the log:
##  - the catch is drawn: a "catches it" caption, the ball with the receiver up to the hit, no "SACKS" caption;
##  - the ball comes out at the hit: off the receiver at the end, but near him (a loose ball at the pile), and the tackler is there;
##  - the captions tell the fumble: "FUMBLE!", the big hit ("LAYS THE WOOD") when the log has one, and who has the ball (the defender
##    the log credits with the recovery, or the offense falling on it).
## "base" as the second argument: the same plays and checks with fumbles off, on tackled catches (what the generic audit flags anyway).
## godot --headless --path . --script res://tools/rec_fumble_anim_check.gd -- [reps per pairing, default 2] [base]

var fum_issues: int = 0
var counts: Dictionary = {"fumbles": 0, "lost": 0, "big": 0}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var reps: int = int(args[0]) if args.size() > 0 else 2
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var base: bool = args.size() > 1 and args[1] == "base"
	var rf: Dictionary = pb.rules["rec_fumble"]
	rf["p"] = 0.0 if base else 1.0      # every tackled catch comes out: the animation is what is checked here, not the rate
	rf["min"] = rf["p"]
	rf["max"] = rf["p"]
	var gs := GameState.new()
	gs.start(teams["CIN"], teams["BAL"], pb)
	var role: PlayerRole = RoleRegistry.create("S", teams["BAL"], "S_F")
	gs.role = role
	var pkgs: Array = pb.packages.keys().filter(func(k): return not String(k).begins_with("_"))
	for o in pb.offense:
		var play: Dictionary = pb.offense[o]
		if String(play["type"]) != "pass":
			continue
		for d in pb.defense:
			var got: int = 0
			for r in reps * 8:
				if got >= reps:
					break
				gs.ball_on = 30
				var plist: Array = play.get("personnel", ["11"])
				var pers: String = String(plist[randi() % plist.size()])
				var pkg: String = String(pkgs[randi() % pkgs.size()])
				if pers == "13" or pers == "22":
					pkg = "base"
				var ftab: Array = Coordinator.formation_table(pb, play, pers, {}).keys()
				var form: String = String(ftab[randi() % ftab.size()]) if not ftab.is_empty() else "ace"
				var ctx: PlayContext = gs.resolver.build_context(teams["CIN"], teams["BAL"], play, pb.defense[d], 0.0, pers, pkg, 0.0, form, "", "")
				ctx.ball_on = 30
				var res: PlayResult = gs.execute(ctx)
				if not res.rec_fumble and not (base and res.outcome == "complete" and not res.touchdown and res.tackler_slot != ""):
					continue
				got += 1
				counts["fumbles"] += 1
				counts["lost"] += 1 if res.outcome == "fumble_lost" else 0
				counts["big"] += 1 if res.fumble_hit != "" else 0
				var a: Dictionary = PlayAnimator.build(ctx, res, role)
				total_anims += 1
				_check(String(o), String(d), ctx, res, a)
				if not base:
					_fum_check(String(o), String(d), ctx, res, a)
	print("audited %d catch-fumble animations: %s" % [total_anims, str(counts)])
	if issues.is_empty():
		print("NO ISSUES")
	for cat in issues:
		print("[%d] %s" % [issues[cat]["count"], cat])
		for ex in issues[cat]["examples"]:
			print("      e.g. ", ex)
	quit(0 if issues.is_empty() and total_anims > 0 else 1)


func _fum_check(o: String, d: String, ctx: PlayContext, res: PlayResult, a: Dictionary) -> void:
	var tag: String = "%s vs %s [%s %d%s] %s/%s" % [o, d, res.outcome, res.yards, " HIT" if res.fumble_hit != "" else "", ctx.formation, ctx.personnel]
	var caps: Array = a["callouts"]
	var text: String = ""
	for c in caps:
		text += String(c[1]) + " | "
	if text.contains("SACKS"):
		_flag("catch fumble drawn as a sack", "%s %s" % [tag, text])
	if not text.contains("catches it"):
		_flag("catch fumble without the catch caption", "%s %s" % [tag, text])
	if not text.contains("FUMBLE!"):
		_flag("catch fumble without a FUMBLE caption", "%s %s" % [tag, text])
	if res.fumble_hit != "" and not text.contains("LAYS THE WOOD"):
		_flag("big-hit fumble without its caption", "%s %s" % [tag, text])
	if res.outcome == "fumble_lost":
		var rn: String = PlayAnimator._nm(ctx.def_team.player_at(res.recovered_by))
		if not text.contains("Recovered by " + rn):
			_flag("lost fumble caption does not name the log's recoverer", "%s want %s: %s" % [tag, rn, text])
	elif not text.contains("fall on it"):
		_flag("offense recovery not told", "%s %s" % [tag, text])
	var rk: String = "o:" + res.target_slot
	if not (a["tracks"] as Dictionary).has(rk):
		_flag("no receiver track", tag)
		return
	var ball: Array = a["ball"]
	var at_hit: Vector2 = _ball_at(ball, PlayAnimator.T_HIT)
	if at_hit.distance_to(_pos(a, rk, PlayAnimator.T_HIT)) > 1.2:
		_flag("ball not with the receiver at the hit", "%s dist %.1f" % [tag, at_hit.distance_to(_pos(a, rk, PlayAnimator.T_HIT))])
	var bend: Vector2 = ball[ball.size() - 1][1]
	var rend: Vector2 = _pos(a, rk, 1.0)
	if bend.distance_to(rend) < 0.6:
		_flag("ball still in the receiver's hands at the end", "%s dist %.1f" % [tag, bend.distance_to(rend)])
	if bend.distance_to(rend) > 3.5:
		_flag("loose ball far from the pile", "%s dist %.1f" % [tag, bend.distance_to(rend)])
	var tk: String = String(a.get("tackler", ""))
	if tk != "" and _pos(a, tk, 1.0).distance_to(rend) > 2.5:
		_flag("tackler not at the receiver when the ball comes out", "%s %s dist %.1f" % [tag, tk, _pos(a, tk, 1.0).distance_to(rend)])
	if absf(rend.x - float(res.yards)) > 1.8:
		_flag("receiver not down at the reported spot", "%s x=%.1f" % [tag, rend.x])


static func _ball_at(ball: Array, t: float) -> Vector2:
	for i in range(1, ball.size()):
		if float(ball[i][0]) >= t:
			var t0: float = float(ball[i - 1][0])
			var t1: float = float(ball[i][0])
			var f: float = 0.0 if t1 - t0 < 0.0001 else (t - t0) / (t1 - t0)
			return (ball[i - 1][1] as Vector2).lerp(ball[i][1], f)
	return ball[ball.size() - 1][1]
