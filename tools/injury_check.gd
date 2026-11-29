extends SceneTree
## League injury rate in games: plays N full games with injuries on and compares the injuries per team-game by type with the
## targets in data/career/injuries.json (game_rate), plus who gets hurt (by position) and how a game goes on after it.
## godot --headless --path . --script res://tools/injury_check.gd -- [games, default 120] [scale, default 1.0]
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 120
	InjuryModel.scale = float(a[1]) if a.size() > 1 else 1.0
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var by_type: Dictionary = {}
	var by_id: Dictionary = {}
	var by_pos: Dictionary = {}
	var snaps_pos: Dictionary = {}
	var team_games: int = 0
	var weeks_total: float = 0.0
	var time_loss: int = 0
	var stingers_back: int = 0
	var errors: int = 0
	for g in games:
		var u: Team = teams[ids[g % ids.size()]]
		var o: Team = teams[ids[(g + 1 + (g / ids.size())) % ids.size()]]
		if u == o:
			o = teams[ids[(g + 2) % ids.size()]]
		var gs := GameState.new()
		gs.start(u, o, pb, {"seed": 1000 + g, "injuries": true})
		var guard: int = 0
		while not gs.game_over and guard < 600:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
		team_games += 2
		for e in gs.injury_events:
			by_type[e["type"]] = int(by_type.get(e["type"], 0)) + 1
			by_id[e["injury"]] = int(by_id.get(e["injury"], 0)) + 1
			by_pos[e["pos"]] = int(by_pos.get(e["pos"], 0)) + 1
			if e["type"] != "stinger":
				time_loss += 1
				weeks_total += float(e["weeks"])
		# every unit still has eleven men on the field
		for t in [u, o]:
			for s in t.players:
				if t.players[s] == null:
					errors += 1
	var tgt: Dictionary = (InjuryModel.data()["game_rate"] as Dictionary)
	print("games %d (%d team-games), scale %.2f" % [games, team_games, InjuryModel.scale])
	var all_t: float = 0.0
	for t in ["stinger", "light", "moderate", "season_ending"]:
		var per: float = float(by_type.get(t, 0)) / float(team_games)
		all_t += per
		print("  %-14s %.2f per team-game (target %.2f)" % [t, per, float(tgt[t])])
	print("  time-loss injuries per team-game %.2f, average weeks out %.1f, empty slots %d" % [float(time_loss) / float(team_games), weeks_total / maxf(float(time_loss), 1.0), errors])
	print("  by position: %s" % str(by_pos))
	var ks: Array = by_id.keys()
	ks.sort()
	print("  by injury: %s" % ", ".join(ks.map(func(k): return "%s %d" % [k, by_id[k]])))
	quit(0)
