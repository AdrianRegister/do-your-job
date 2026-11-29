extends SceneTree
## Fits the "cue model" behind the run / pass / play-action reads from real simulated snaps: for every cue a defender can see before
## the snap (quarterback depth, formation, personnel, down and distance, field zone, motion) the log-likelihood ratio of each
## play kind (naive Bayes). Prints one line "CUE_JSON {...}" for tools/cue_apply.py to merge into data/choices.json.
## godot --headless --path . --script res://tools/cue_fit.gd -- [games, default 150]

const KINDS: Array = ["run", "pass", "play_action"]


func _dd(down: int, to_go: int) -> String:
	var b: String = "short" if to_go <= 2 else ("mid" if to_go <= 6 else "long")
	if down == 1:
		return "1st"
	return "%d_%s" % [down, b]


func _zone(ball_on: int) -> String:
	if ball_on >= 95:
		return "goal"
	if ball_on >= 80:
		return "red"
	if ball_on <= 12:
		return "back"
	return "mid"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 150
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var counts: Dictionary = {}   # feature -> value -> kind -> n
	var total: Dictionary = {"run": 0, "pass": 0, "play_action": 0}
	for g in games:
		var a: String = ids[g % ids.size()]
		var b: String = ids[(g + 1 + (g / ids.size()) % (ids.size() - 1)) % ids.size()]
		if a == b:
			b = ids[(g + 2) % ids.size()]
		var gs := GameState.new()
		gs.start(teams[a], teams[b], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			if ctx.kind == "scrimmage":
				var kind: String = "run"
				if String(ctx.off_call["type"]) != "run":
					kind = "play_action" if bool(ctx.off_call.get("pa", false)) else "pass"
				total[kind] += 1
				var feats: Dictionary = {
					"qb": ctx.qb_class, "form": ctx.formation, "pers": ctx.personnel,
					"dd": _dd(ctx.down, ctx.to_go), "zone": _zone(ctx.ball_on), "motion": "yes" if not ctx.motion.is_empty() else "no"}
				for f in feats:
					var v: String = String(feats[f])
					if not counts.has(f):
						counts[f] = {}
					if not (counts[f] as Dictionary).has(v):
						counts[f][v] = {"run": 0, "pass": 0, "play_action": 0}
					counts[f][v][kind] += 1
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
	var n_all: float = float(total["run"] + total["pass"] + total["play_action"])
	var prior: Dictionary = {}
	for k in KINDS:
		prior[k] = snappedf(log(maxf(float(total[k]), 1.0) / n_all), 0.01)
	var weights: Dictionary = {}
	var labels: Dictionary = {"form": {}, "pers": {}, "qb": {}}
	for f in counts:
		weights[f] = {}
		var vals: Dictionary = counts[f]
		var alpha: float = 2.0
		for v in vals:
			var row: Dictionary = {}
			var n_v: float = 0.0
			for k in KINDS:
				n_v += float(vals[v][k])
			for k in KINDS:
				var p_v_k: float = (float(vals[v][k]) + alpha) / (float(total[k]) + alpha * float(vals.size()))
				var p_v: float = (n_v + alpha) / (n_all + alpha * float(vals.size()))
				row[k] = snappedf(log(p_v_k / p_v), 0.01)
			weights[f][v] = row
	for f in pb.formations:
		if pb.formations[f] is Dictionary:
			labels["form"][String(f)] = String(pb.formations[f].get("label", f))
	for p in pb.personnel:
		if pb.personnel[p] is Dictionary:
			labels["pers"][String(p)] = String(pb.personnel[p].get("label", p))
	for q in pb.qb_depth:
		if pb.qb_depth[q] is Dictionary:
			labels["qb"][String(q)] = String(pb.qb_depth[q].get("label", q))
	print("CUE_JSON ", JSON.stringify({"prior": prior, "weights": weights, "labels": labels, "snaps": total}))
	quit(0)
