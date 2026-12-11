extends SceneTree
## Plays a few games and prints the pursuit lines the run results carry.
func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var ids: Array = teams.keys()
	ids.sort()
	var pb: Playbook = Playbook.from_file()
	var seen: Dictionary = {}
	var runs: int = 0
	for i in 6:
		var gs := GameState.new()
		gs.start(teams[ids[i]], teams[ids[(i + 1) % ids.size()]], pb)
		gs.role = RoleRegistry.create("S", teams[ids[i]], "S_F")
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if String(ctx.off_call.get("type", "")) == "run":
				runs += 1
			for l in res.lines:
				if "behind" in String(l) or "late" in String(l) or "closes fast" in String(l):
					seen[String(l)] = int(seen.get(String(l), 0)) + 1
			gs.apply_result(ctx, res)
	print("runs ", runs)
	var keys: Array = seen.keys()
	keys.sort()
	for k in keys.slice(0, 12):
		print(seen[k], "  ", k)
	quit()
