extends SceneTree
## Plays many headless games and counts the end-of-half / end-of-game events.
## godot --headless --path . --script res://tools/endgame_check.gd -- [games]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 200
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var kinds: Dictionary = {}
	var timeouts_used: int = 0
	var garbage_games: int = 0
	var garbage_subs: int = 0
	var hm_td: int = 0
	var stuck: int = 0
	var ties: int = 0
	var margins: float = 0.0
	for g in games:
		var gs := GameState.new()
		gs.start(teams["KC"], teams["NYJ"], pb)
		var guard: int = 0
		var had_garbage: bool = false
		while not gs.game_over and guard < 600:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			kinds[ctx.kind] = int(kinds.get(ctx.kind, 0)) + 1
			for l in gs.sub_log:
				if String(l).contains("game in hand"):
					garbage_subs += 1
					had_garbage = true
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "hail_mary" and res.touchdown:
				hm_td += 1
			var ev: Array = gs.apply_result(ctx, res)
			for e in ev:
				if String(e).contains("timeout"):
					timeouts_used += 1
		if guard >= 600:
			stuck += 1
		if had_garbage:
			garbage_games += 1
		if gs.score["KC"] == gs.score["NYJ"]:
			ties += 1
		margins += absf(float(gs.score["KC"]) - float(gs.score["NYJ"]))
	print("games %d | stuck %d | ties %d | avg margin %.1f" % [games, stuck, ties, margins / games])
	print("play kinds per game:")
	for k in kinds:
		print("  %-12s %.2f" % [k, float(kinds[k]) / games])
	print("timeouts used per game %.2f | hail mary TDs %d | games with garbage-time subs %d (%d subs)" % [float(timeouts_used) / games, hm_td, garbage_games, garbage_subs])
	quit()
