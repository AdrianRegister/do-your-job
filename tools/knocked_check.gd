extends SceneTree
## A defender the offense beat DOMINANTLY on his block is on the ground (gray X in the animation). Does he still get a
## tackle or an assist on the run? (He must not.)
## godot --headless --path . --script res://tools/knocked_check.gd -- [games]

func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 40
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var runs: int = 0
	var knocked_tackles: int = 0
	var knocked_assists: int = 0
	var knocked_total: int = 0
	var ex: Array = []
	for g in games:
		var gs := GameState.new()
		gs.start(teams[ids[g % ids.size()]], teams[ids[(g + 1) % ids.size()]], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and String(ctx.off_call["type"]) == "run" and res.outcome == "run":
				runs += 1
				var knocked: Dictionary = {}
				for m in ctx.matchups:
					if (m.role == "block" or m.role == "wr_block") and m.rolled and m.won and m.grade == "DOMINANT WIN":
						knocked[String(m.def_slot)] = true
				knocked_total += knocked.size()
				if knocked.has(res.tackler_slot):
					knocked_tackles += 1
					if ex.size() < 3:
						ex.append("%s vs %s: %s was knocked down but made the tackle for %d" % [ctx.off_call["id"], ctx.def_call["id"], res.tackler_slot, res.yards])
				for a in res.assist_slots:
					if knocked.has(String(a)):
						knocked_assists += 1
			gs.apply_result(ctx, res)
	print("run plays %d | defenders knocked down by a dominant block %d | of those, tackles by a knocked-down defender: %d, assists: %d" % [runs, knocked_total, knocked_tackles, knocked_assists])
	for e in ex:
		print("  e.g. ", e)
	quit()
