extends SceneTree
## Plays many games as ONE player and reports his line, grades and the effect of his decisions.
## godot --headless --path . --script res://tools/role_check.gd -- [team] [opp] [group] [slot] [games] [mode]
##   mode: default (never chooses) | smart (acts on his read, best option vs the opponent)
##         perfect (knows the truth) | random (picks any option)
## Works for every role that implements choice_groups(); position-specific lines are printed
## when the role's tally has them.

var teams: Dictionary
var pb: Playbook


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var team_id: String = args[0] if args.size() > 0 else "KC"
	var opp_id: String = args[1] if args.size() > 1 else "NYJ"
	var group: String = args[2] if args.size() > 2 else "OL"
	var slot: String = args[3] if args.size() > 3 else "LT"
	var games: int = int(args[4]) if args.size() > 4 else 200
	var mode: String = args[5] if args.size() > 5 else "default"
	teams = DataLoader.load_teams()
	pb = Playbook.from_file()
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var grades: Array = []
	var pts: Array = []
	var tsacks: Array = []
	var mom: Array = []
	var tally_sum: Dictionary = {}
	for g in games:
		var gs := GameState.new()
		gs.start(teams[team_id], teams[opp_id], pb)
		var role: PlayerRole = RoleRegistry.create(group, teams[team_id], slot)
		gs.role = role
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			if mode != "default" and ctx.kind == "scrimmage":
				var m: Matchup = role.primary_matchup(ctx)
				if m != null:
					for grp in role.choice_groups(ctx, m):
						gs.choose(role, ctx, m, String(grp["id"]), _pick(grp, ctx, mode, rng))
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
		grades.append(role.grade())
		pts.append(int(gs.score[team_id]))
		tsacks.append(int(gs.tracker.teams[team_id]["sacks_taken"]))
		var t: Dictionary = role.tally
		mom.append(float(t.get("momentum_net", 0.0)))
		for k in t:
			if typeof(t[k]) == TYPE_INT or typeof(t[k]) == TYPE_FLOAT:
				tally_sum[k] = float(tally_sum.get(k, 0.0)) + float(t[k])

	print("%s %s %s vs %s | %d games | mode %s" % [team_id, group, slot, opp_id, games, mode])
	print("  grade: mean %.1f | p10 %.0f p50 %.0f p90 %.0f" % [_mean(grades), _pct(grades, 0.1), _pct(grades, 0.5), _pct(grades, 0.9)])
	print("  team points/game %.1f | team sacks taken/game %.2f | momentum net %.1f" % [_mean(pts), _mean(tsacks), _mean(mom)])
	if tally_sum.has("pass_reps") and float(tally_sum["pass_reps"]) > 0.0:
		var pr: float = float(tally_sum.get("pressures", 0.0))
		print("  OL line: pass-block snaps/game %.1f | pressures/game %.2f | pressure rate %.1f%% | run-block win %.1f%%" % [
				float(tally_sum["pass_reps"]) / games, pr / games, 100.0 * pr / float(tally_sum["pass_reps"]),
				100.0 * float(tally_sum.get("run_wins", 0.0)) / maxf(float(tally_sum.get("run_reps", 1.0)), 1.0)])
	if tally_sum.has("route_reps"):
		var rr: float = maxf(float(tally_sum["route_reps"]), 1.0)
		var br: float = maxf(float(tally_sum.get("block_reps", 0.0)), 1.0)
		var tg: float = maxf(float(tally_sum.get("targets", 0.0)), 1.0)
		print("  receiver line: routes/game %.1f | route win %.1f%% | yds/route %.2f | targets/game %.1f | catch %.0f%% | rec yds/game %.1f | block reps/game %.1f | block win %.1f%% | read right %.0f%% | best route %.0f%% | opi/game %.2f | holds/game %.2f" % [
				rr / games, 100.0 * float(tally_sum["route_wins"]) / rr, float(tally_sum.get("rec_yards", 0.0)) / rr,
				tg / games, 100.0 * float(tally_sum.get("catches", 0.0)) / tg, float(tally_sum.get("rec_yards", 0.0)) / games,
				br / games, 100.0 * float(tally_sum.get("block_wins", 0.0)) / br,
				100.0 * float(tally_sum.get("reads_right", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0),
				100.0 * float(tally_sum.get("calls_best", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0),
				float(tally_sum.get("opi", 0.0)) / games, float(tally_sum.get("holds", 0.0)) / games])
	if tally_sum.has("carries"):
		var cr: float = maxf(float(tally_sum["carries"]), 1.0)
		print("  RB line: carries/game %.1f | ypc %.2f | carry win %.1f%% | broken/game %.2f | explosive/game %.2f | fumbles lost/game %.3f | targets/game %.1f | rec yds/game %.1f | read right %.0f%% | best approach %.0f%%" % [
				cr / games, float(tally_sum["rush_yds"]) / cr, 100.0 * float(tally_sum["carry_wins"]) / cr,
				float(tally_sum["broken"]) / games, float(tally_sum["explosive"]) / games, float(tally_sum["fumbles_lost"]) / games,
				float(tally_sum.get("targets", 0.0)) / games, float(tally_sum.get("rec_yards", 0.0)) / games,
				100.0 * float(tally_sum.get("reads_right", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0),
				100.0 * float(tally_sum.get("calls_best", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0)])
	if tally_sum.has("rush_reps"):
		var rr2: float = maxf(float(tally_sum["rush_reps"]), 1.0)
		var rn2: float = maxf(float(tally_sum.get("run_reps", 0.0)), 1.0)
		print("  DL line: rush reps/game %.1f | pressure rate %.1f%% | sacks/game %.2f | run reps/game %.1f | run-stop win %.1f%% | tfl/game %.2f | offside/game %.2f | read right %.0f%% | best get-off %.0f%%" % [
				rr2 / games, 100.0 * float(tally_sum["rush_wins"]) / rr2, float(tally_sum.get("sacks", 0.0)) / games,
				rn2 / games, 100.0 * float(tally_sum.get("run_wins", 0.0)) / rn2, float(tally_sum.get("tfl", 0.0)) / games,
				float(tally_sum.get("offside", 0.0)) / games,
				100.0 * float(tally_sum.get("reads_right", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0),
				100.0 * float(tally_sum.get("calls_best", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0)])
	if tally_sum.has("fit_reps"):
		var att: float = maxf(float(tally_sum["tackles"]) + float(tally_sum["missed"]), 1.0)
		var cs: float = maxf(float(tally_sum["cov_snaps"]), 1.0)
		var fr: float = maxf(float(tally_sum["fit_reps"]), 1.0)
		print("  LB line: tackles/game %.1f | missed %.0f%% | tfl/game %.2f | fit win %.1f%% | cov snaps/game %.1f | yds per cov snap %.2f | cov win %.1f%% | ints/game %.2f | blitz reps/game %.1f | read right %.0f%% | best key %.0f%%" % [
				float(tally_sum["tackles"]) / games, 100.0 * float(tally_sum["missed"]) / att, float(tally_sum["tfl"]) / games,
				100.0 * float(tally_sum["fit_wins"]) / fr, cs / games, float(tally_sum["cov_yards"]) / cs,
				100.0 * float(tally_sum["cov_wins"]) / cs, float(tally_sum["ints"]) / games, float(tally_sum.get("blitz_reps", 0.0)) / games,
				100.0 * float(tally_sum.get("reads_right", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0),
				100.0 * float(tally_sum.get("calls_best", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0)])
	if tally_sum.has("cov_snaps") and tally_sum.has("support_reps"):
		var csn: float = maxf(float(tally_sum["cov_snaps"]), 1.0)
		var tg: float = maxf(float(tally_sum["targets"]), 1.0)
		print("  CB line: cov snaps/game %.1f | targets/game %.1f | comp allowed %.0f%% | yds per cov snap %.2f | pbu/game %.2f | ints/game %.2f | pi/game %.2f | tackles/game %.2f | tfl/game %.2f | cov win %.1f%% | support win %.1f%% | read right %.0f%% | best break %.0f%%" % [
				csn / games, tg / games, 100.0 * float(tally_sum["completions"]) / tg, float(tally_sum["cov_yards"]) / csn,
				float(tally_sum["pbu"]) / games, float(tally_sum["ints"]) / games, float(tally_sum["pi"]) / games,
				float(tally_sum["tackles"]) / games, float(tally_sum["tfl"]) / games,
				100.0 * float(tally_sum["cov_wins"]) / csn,
				100.0 * float(tally_sum["support_wins"]) / maxf(float(tally_sum["support_reps"]), 1.0),
				100.0 * float(tally_sum.get("reads_right", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0),
				100.0 * float(tally_sum.get("calls_best", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0)])
	if tally_sum.has("help_reps"):
		var hr: float = maxf(float(tally_sum["help_reps"]), 1.0)
		var cs3: float = maxf(float(tally_sum["cov_snaps"]), 1.0)
		var rr3: float = maxf(float(tally_sum["run_reps"]), 1.0)
		print("  S line: help reps/game %.1f | help win %.1f%% | cov snaps/game %.1f | ypcs %.2f | ints/game %.2f | pbu/game %.2f | run reps/game %.1f | run win %.1f%% | tackles/game %.1f | missed %.0f%% | team explosive/game %.2f | read right %.0f%% | best key %.0f%%" % [
				hr / games, 100.0 * float(tally_sum["help_wins"]) / hr, cs3 / games, float(tally_sum["cov_yards"]) / cs3,
				float(tally_sum["ints"]) / games, float(tally_sum["pbu"]) / games, rr3 / games, 100.0 * float(tally_sum["run_wins"]) / rr3,
				float(tally_sum["tackles"]) / games, 100.0 * float(tally_sum["missed"]) / maxf(float(tally_sum["tackles"]) + float(tally_sum["missed"]), 1.0),
				float(tally_sum["team_explosive"]) / games,
				100.0 * float(tally_sum.get("reads_right", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0),
				100.0 * float(tally_sum.get("calls_best", 0.0)) / maxf(float(tally_sum.get("calls_made", 1.0)), 1.0)])
	if tally_sum.has("blitz_reps") and not tally_sum.has("fit_reps"):
		var br2: float = maxf(float(tally_sum["blitz_reps"]), 0.0)
		print("  DB blitz: reps/game %.2f | win %.0f%% | sacks/game %.3f" % [br2 / games, 100.0 * float(tally_sum.get("blitz_wins", 0.0)) / maxf(br2, 1.0), float(tally_sum.get("sacks", 0.0)) / games])
	quit()


## Decide one group's option the way `mode` says.
func _pick(grp: Dictionary, ctx: PlayContext, mode: String, rng: RandomNumberGenerator) -> String:
	var opts: Array = grp["options"]
	if mode == "random":
		return String(opts[rng.randi() % opts.size()]["key"])
	var book: ChoiceBook = ChoiceBook.shared()
	if String(grp["handler"]) == "matchup":
		var best: String = String(grp["default"])
		var best_b: float = 0.0
		for o in opts:
			if float(o["bonus"]) > best_b:
				best_b = float(o["bonus"])
				best = String(o["key"])
		return best
	# a call driven by a read: smart acts on what he SAW, perfect on the truth
	var rid: String = String(grp["read"])
	var truth: String = book.truth_key(rid, ctx)
	if mode == "smart":
		var seen: Dictionary = ctx.reads.get(rid, {})
		truth = String(seen.get("shown", truth))
	return book.best_option(rid, truth)


func _mean(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s: float = 0.0
	for v in a:
		s += float(v)
	return s / float(a.size())


func _pct(a: Array, p: float) -> float:
	var b: Array = a.duplicate()
	b.sort()
	return float(b[clampi(int(p * float(b.size())), 0, b.size() - 1)])
