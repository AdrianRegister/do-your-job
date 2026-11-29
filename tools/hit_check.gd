extends SceneTree
## Big hits over the middle: how often a linebacker or safety knocks the ball loose, by situation and by hitter.
## godot --headless --path . --script res://tools/hit_check.gd -- [snaps, default 8000]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var snaps: int = int(args[0]) if args.size() > 0 else 8000
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var gs := GameState.new()
	gs.start(teams[ids[0]], teams[ids[1]], pb)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	gs.resolver.rng = rng
	var plays: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "pass" and not bool(pb.offense[o].get("screen", false)):
			plays.append(String(o))
	plays.sort()
	var calls: Array = pb.defense.keys()
	calls.sort()
	var att: int = 0
	var comp: int = 0
	var hits: int = 0
	var by_pos: Dictionary = {}
	var by_press: Array = [0, 0, 0, 0]   # [hits pressured, attempts pressured, hits clean, attempts clean]
	var depth_h: Dictionary = {}
	for i in snaps:
		var o: String = plays[rng.randi() % plays.size()]
		var d: String = String(calls[rng.randi() % calls.size()])
		var pers: String = String((pb.offense[o].get("personnel", ["11"]) as Array)[0])
		var forms: Array = Coordinator.formation_table(pb, pb.offense[o], pers, {}).keys()
		var form: String = String(forms[rng.randi() % forms.size()]) if not forms.is_empty() else "ace"
		var ti: int = rng.randi() % ids.size()
		var ctx: PlayContext = gs.resolver.build_context(teams[ids[ti]], teams[ids[(ti + 1) % ids.size()]], pb.offense[o], pb.defense[d], 0.0, pers, "base", 0.0, form)
		var res: PlayResult = gs.resolver.resolve(ctx)
		if res.outcome != "complete" and res.outcome != "incomplete" and res.outcome != "interception":
			continue
		att += 1
		comp += 1 if res.outcome == "complete" else 0
		var pressured: bool = false
		for m in ctx.matchups:
			if m.role == "rush" and m.rolled and not m.won:
				pressured = true
		by_press[1 if pressured else 3] += 1
		if res.big_hit != "":
			hits += 1
			by_press[0 if pressured else 2] += 1
			var pos: String = String(res.big_hit).substr(0, 2)
			by_pos[pos] = int(by_pos.get(pos, 0)) + 1
	print("attempts %d | completion %.1f%% | big hits %d = %.2f%% of attempts | by hitter %s" % [att, 100.0 * comp / att, hits, 100.0 * hits / att, str(by_pos)])
	print("pressured: %.2f%% of attempts, clean: %.2f%%" % [100.0 * by_press[0] / maxi(by_press[1], 1), 100.0 * by_press[2] / maxi(by_press[3], 1)])
	quit(0)
