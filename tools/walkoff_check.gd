extends SceneTree
## Walk-off kick setup: godot --headless --path . --script res://tools/walkoff_check.gd
## Tied game, 4th quarter, ball at various distances and clocks: prints what the offense does each snap until the drive ends.
func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for case in [[90, 140, 1, 0], [92, 100, 2, -2], [75, 100, 2, 0], [58, 9, 3, 0], [60, 9, 3, 0], [64, 30, 4, 0]]:
		var kinds: Dictionary = {}
		for g in 30:
			var gs := GameState.new()
			gs.start(teams[ids[0]], teams[ids[1]], pb, {"seed": 500 + g})
			gs.quarter = 4
			gs.clock = int(case[1])
			gs.down = int(case[2])
			gs.to_go = 10
			gs.ball_on = int(case[0])
			var off_id: String = gs.offense.id
			var def_id: String = gs.defense().id
			gs.score[off_id] = 20 + int(case[3])
			gs.score[def_id] = 20
			var first: String = ""
			var seq: Array = []
			var guard: int = 0
			var start_off: Team = gs.offense
			while guard < 10 and gs.offense == start_off and not gs.game_over:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				seq.append(ctx.kind + "@" + str(gs.clock))
				var res: PlayResult = gs.execute(ctx)
				gs.apply_result(ctx, res)
				if ctx.kind == "field_goal":
					break
			var key: String = " > ".join(seq.slice(0, 6))
			kinds[key] = int(kinds.get(key, 0)) + 1
		print("ball_on %d (%d yd kick) clock %d down %d diff %d:" % [case[0], 100 - case[0] + 17, case[1], case[2], case[3]])
		var ks: Array = kinds.keys()
		ks.sort_custom(func(a, b): return kinds[a] > kinds[b])
		for k in ks.slice(0, 3):
			print("   %2d x  %s" % [kinds[k], k])
	quit(0)
