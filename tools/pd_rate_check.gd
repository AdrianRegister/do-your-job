extends SceneTree
## Passes defensed per team game, and the share of incompletions credited to a defender. godot --headless --path . --script res://tools/pd_rate_check.gd -- [games]
const WorldTeams = preload("res://tools/world_teams.gd")

func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 40
	var teams: Dictionary = WorldTeams.load_teams()   # (PRESET=full: the 32-team career rosters, tools/world_teams.gd)
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var pd: int = 0
	var inc: int = 0
	var att: int = 0
	var tracked: int = 0
	for g in games:
		var u: Team = teams[ids[g % ids.size()]]
		var o: Team = teams[ids[(g + 1 + g / ids.size()) % ids.size()]]
		if u == o:
			o = teams[ids[(g + 2) % ids.size()]]
		var gs := GameState.new()
		gs.start(u, o, pb, {"seed": 9000 + g})
		var guard: int = 0
		while not gs.game_over and guard < 600:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and String(ctx.off_call["type"]) == "pass" and res.outcome != "sack":
				att += 1
				if res.outcome == "incomplete":
					inc += 1
					if res.defended_by != "":
						pd += 1
			gs.apply_result(ctx, res)
		for k in gs.tracker.players:
			tracked += int(gs.tracker.players[k].get("pd", 0))
	print("tracker PD per team game %.1f" % (float(tracked) / float(games * 2)))
	print("games %d: passes defended per team game %.1f, incompletions per team game %.1f, share credited %.0f%%  (NFL 2023-25: 4.3 PD per team game)" % [games, float(pd) / float(games * 2), float(inc) / float(games * 2), 100.0 * float(pd) / float(maxi(inc, 1))])
	quit(0)
