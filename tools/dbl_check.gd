extends SceneTree
## Pass-protection double teams: how often the OC doubles, who helps, and what it does to the rushers' win rates.
## godot --headless --path . --script res://tools/dbl_check.gd -- [snaps, default 6000]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var snaps: int = int(args[0]) if args.size() > 0 else 6000
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var gs := GameState.new()
	gs.start(teams[ids[0]], teams[ids[1]], pb)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	gs.resolver.rng = rng
	var plays: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "pass" and not bool(pb.offense[o].get("screen", false)):
			plays.append(String(o))
	plays.sort()
	var calls: Array = pb.defense.keys()
	calls.sort()
	var n: int = 0
	var n_dbl: int = 0
	var n_free: int = 0
	var by_block: Dictionary = {}
	var by_help: Dictionary = {}
	var star_w: Array = [0, 0]      # [wins, reps] of the doubled blocker
	var leak_w: Array = [0, 0]
	var rest_w: Array = [0, 0]
	var sacks: Array = [0, 0, 0, 0]  # sacks, dropbacks (doubled), sacks, dropbacks (not doubled)
	for i in snaps:
		var o: String = plays[rng.randi() % plays.size()]
		var d: String = String(calls[rng.randi() % calls.size()])
		var play: Dictionary = pb.offense[o]
		var pers: String = String((play.get("personnel", ["11"]) as Array)[0])
		var forms: Array = Coordinator.formation_table(pb, play, pers, {}).keys()
		var form: String = String(forms[rng.randi() % forms.size()]) if not forms.is_empty() else "ace"
		var teams_i: int = rng.randi() % ids.size()
		var ctx: PlayContext = gs.resolver.build_context(teams[ids[teams_i]], teams[ids[(teams_i + 1) % ids.size()]], play, pb.defense[d], 0.0, pers, "base", 0.0, form)
		var res: PlayResult = gs.resolver.resolve(ctx)
		n += 1
		var dbl: bool = not ctx.dbl.is_empty()
		if dbl:
			n_dbl += 1
			n_free += 1 if bool(ctx.dbl["free"]) else 0
			by_block[ctx.dbl["blocker"]] = int(by_block.get(ctx.dbl["blocker"], 0)) + 1
			by_help[ctx.dbl["helper"]] = int(by_help.get(ctx.dbl["helper"], 0)) + 1
		var si: int = 0 if dbl else 2
		sacks[si + 1] += 1
		if res.outcome == "sack" or res.outcome == "fumble_lost" and res.blame_slot != "":
			sacks[si] += 1
		for m in ctx.matchups:
			if m.role != "rush" or m.kind != "pass_block" or not m.rolled:
				continue
			var w: int = 1 if m.won else 0
			var tgt: Array = rest_w
			if String(m.meta.get("double", "")) == "star":
				tgt = star_w
			elif String(m.meta.get("double", "")) == "leak":
				tgt = leak_w
			tgt[0] += w
			tgt[1] += 1
	print("pass snaps %d | doubled %.1f%% (free help %.0f%% of those) | blockers doubled %s | helpers %s" % [n, 100.0 * n_dbl / n, 100.0 * n_free / maxi(n_dbl, 1), str(by_block), str(by_help)])
	print("pass-block win rate: doubled blocker %.1f%% (%d), leaked helper %.1f%% (%d), everyone else %.1f%% (%d)" % [100.0 * star_w[0] / maxi(star_w[1], 1), star_w[1], 100.0 * leak_w[0] / maxi(leak_w[1], 1), leak_w[1], 100.0 * rest_w[0] / maxi(rest_w[1], 1), rest_w[1]])
	print("sack rate: doubled snaps %.2f%% | other snaps %.2f%%" % [100.0 * sacks[0] / maxi(sacks[1], 1), 100.0 * sacks[2] / maxi(sacks[3], 1)])
	quit(0)
