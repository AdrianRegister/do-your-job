extends "res://tools/anim_audit.gd"
## Touchdown animations: every run and pass play against every defensive call, snapped from the red zone (and from midfield, for the
## long ones), keeping only the touchdowns. Each gets the full anim_audit checks plus: the carrier finishes INSIDE the end zone (a few
## yards past the goal line, never out the back), the ball ends in his hands, and the play's duration still holds the whole run.
## godot --headless --path . --script res://tools/td_anim_check.gd -- [reps per pairing, default 1] [old | compare]

var depth_sum: float = 0.0
var depth_min: float = 99.0
var depth_max: float = -99.0
var compare: bool = false
var old_issues: Dictionary = {}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var reps: int = int(args[0]) if args.size() > 0 else 1
	PlayAnimator.td_finish = not (args.size() > 1 and args[1] == "old")      # "old": the previous ending, to compare
	compare = args.size() > 1 and args[1] == "compare"      # "compare": each snap drawn both ways, the generic issue counts side by side
	seed(7)
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var gs := GameState.new()
	gs.start(teams["KC"], teams["PHI"], pb)
	var role: PlayerRole = RoleRegistry.create("S", teams["PHI"], "S_F")
	gs.role = role
	var pkgs: Array = pb.packages.keys().filter(func(k): return not String(k).begins_with("_"))
	for o in pb.offense:
		var play: Dictionary = pb.offense[o]
		var ptype: String = String(play["type"])
		if ptype != "pass" and ptype != "run":
			continue
		for d in pb.defense:
			var got: int = 0
			for r in reps * 40:
				if got >= reps:
					break
				var spot: int = [95, 92, 88, 80, 50][r % 5]
				gs.ball_on = spot
				var plist: Array = play.get("personnel", ["11"])
				var pers: String = String(plist[randi() % plist.size()])
				var pkg: String = String(pkgs[randi() % pkgs.size()])
				if pers == "13" or pers == "22":
					pkg = "base"
				var ftab: Array = Coordinator.formation_table(pb, play, pers, {}).keys()
				var form: String = String(ftab[randi() % ftab.size()]) if not ftab.is_empty() else "ace"
				var ctx: PlayContext = gs.resolver.build_context(teams["KC"], teams["PHI"], play, pb.defense[d], 0.0, pers, pkg, 0.0, form, "", "")
				ctx.ball_on = spot
				var res: PlayResult = gs.execute(ctx)
				if not res.touchdown or res.outcome == "penalty":
					continue
				got += 1
				if compare:      # the same snap drawn the old way first, its issues counted on their own
					var keep: Dictionary = issues
					issues = old_issues
					PlayAnimator.td_finish = false
					_check(String(o), String(d), ctx, res, PlayAnimator.build(ctx, res, role))
					PlayAnimator.td_finish = true
					old_issues = issues
					issues = keep
				var a: Dictionary = PlayAnimator.build(ctx, res, role)
				total_anims += 1
				_check(String(o), String(d), ctx, res, a)
				_td_check(String(o), String(d), ctx, res, a)
	print("audited %d touchdown animations" % total_anims)
	if total_anims > 0:
		print("carrier depth past the goal line at the end: avg %.1f, min %.1f, max %.1f yds" % [depth_sum / total_anims, depth_min, depth_max])
	if compare:
		print("generic issues, old ending -> new ending (same snaps):")
		var cats: Dictionary = {}
		for c in old_issues:
			cats[c] = true
		for c in issues:
			cats[c] = true
		for c in cats:
			print("  %-50s %5d -> %5d" % [c, int(old_issues.get(c, {}).get("count", 0)), int(issues.get(c, {}).get("count", 0))])
	if issues.is_empty():
		print("NO ISSUES")
	for cat in issues:
		print("[%d] %s" % [issues[cat]["count"], cat])
		for ex in issues[cat]["examples"]:
			print("      e.g. ", ex)
	quit(0 if issues.is_empty() and total_anims > 0 else 1)


func _td_check(o: String, d: String, ctx: PlayContext, res: PlayResult, a: Dictionary) -> void:
	var tag: String = "%s vs %s [%s %d] from %d" % [o, d, res.outcome, res.yards, ctx.ball_on]
	if res.lines.has("FUMBLE!"):
		return      # (fumbled at the goal line and fallen on in the end zone: drawn as the pile on the loose ball, not a run in)
	var goal_x: float = float(100 - ctx.ball_on)
	var ball: Array = a["ball"]
	var bend: Vector2 = ball[ball.size() - 1][1]
	var ckey: String = ""
	var best: float = 1e9
	for k in a["tracks"]:
		if String(k).begins_with("o:"):
			var dd: float = _pos(a, String(k), 1.0).distance_to(bend)
			if dd < best:
				best = dd
				ckey = String(k)
	if best > 1.0:
		_flag("TD: ball not in a carrier's hands at the end", "%s dist %.1f" % [tag, best])
		return
	var depth: float = _pos(a, ckey, 1.0).x - goal_x
	depth_sum += depth
	depth_min = minf(depth_min, depth)
	depth_max = maxf(depth_max, depth)
	if depth < 2.0:
		_flag("TD: carrier stops on (or short of) the goal line", "%s %s depth %.1f" % [tag, ckey, depth])
	if depth > 9.8:
		_flag("TD: carrier runs out the back of the end zone", "%s %s depth %.1f" % [tag, ckey, depth])
