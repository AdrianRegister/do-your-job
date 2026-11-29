extends SceneTree
## Pancakes per game by OL slot (and run-block reps / win rate).  godot --headless --path . --script res://tools/pancake_check.gd -- <games per slot>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 10
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for slot in ["LT", "LG", "C", "RG", "RT"]:
		var pan: int = 0
		var rr: int = 0
		var rw: int = 0
		for g in games:
			var gs := GameState.new()
			gs.start(teams[ids[g % ids.size()]], teams[ids[(g * 7 + 3) % ids.size()]], pb)
			var role: PlayerRole = RoleRegistry.create("OL", gs.user_team, slot)
			gs.role = role
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				gs.apply_result(ctx, res)
			pan += int(role.tally["pancakes"])
			rr += int(role.tally["run_reps"])
			rw += int(role.tally["run_wins"])
		print("%s: %.2f pancakes/game, %.1f run reps/game, run win %.0f%%, pancakes per 100 run reps %.1f" % [slot, float(pan) / games, float(rr) / games, 100.0 * rw / maxf(1.0, rr), 100.0 * pan / maxf(1.0, rr)])
	quit(0)
