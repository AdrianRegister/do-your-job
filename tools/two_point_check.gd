extends SceneTree
## Plays full AI games and reports the two-point tries: how many, how many were good, and whether the state stays sane.
## godot --headless --path . --script res://tools/two_point_check.gd -- <games>
func _initialize() -> void:
	var games: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 200
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var tries: int = 0
	var good: int = 0
	var bad_state: int = 0
	var tds: int = 0
	var ends: int = 0
	for g in games:
		var gs := GameState.new()
		gs.start(teams[ids[g % ids.size()]], teams[ids[(g + 1 + g / ids.size()) % ids.size()]], pb, {"seed": 1000 + g})
		var guard: int = 0
		while not gs.game_over and guard < 700:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var was_conv: bool = gs.conv_team != null
			var before: int = int(gs.score[gs.offense.id])
			var off: Team = gs.offense
			var res: PlayResult = gs.execute(ctx)
			var ev: Array = gs.apply_result(ctx, res)
			if ctx.kind == "scrimmage" and res.touchdown and not was_conv:
				tds += 1
			if was_conv and ctx.kind == "scrimmage":
				if not ctx.conversion or ctx.ball_on != 98:
					bad_state += 1
				if gs.conv_team == null:          # (a penalty replays the try: still pending)
					tries += 1
					if int(gs.score[off.id]) - before == 2:
						good += 1
					if g < 4 or tries <= 3:
						print("TRY ", gs.period_text(), " ", off.id, " ", res.outcome, " ", " | ".join(ev))
		if guard >= 700:
			bad_state += 1
		ends += 1
	print("games ", ends, "  touchdowns ", tds, "  two-point tries ", tries, "  good ", good, "  bad states ", bad_state)
	quit()
