extends SceneTree
## Pass-block reps by OL slot: how many are against a dropping defender (not graded), pressure rate and grade of the graded ones.
##   godot --headless --path . --script res://tools/ol_drop_check.gd -- <games per slot>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 20
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for slot in ["LT", "LG", "C", "RG", "RT"]:
		var rush_reps: int = 0
		var dropped: int = 0
		var graded: int = 0
		var press: int = 0
		var pg_sum: float = 0.0
		for g in games:
			var gs := GameState.new()
			gs.start(teams[ids[g % ids.size()]], teams[ids[(g * 7 + 3) % ids.size()]], pb)
			var role: PlayerRole = RoleRegistry.create("OL", gs.user_team, slot)
			gs.role = role
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var m: Matchup = role.primary_matchup(ctx)
				var res: PlayResult = gs.execute(ctx)
				if m != null and m.rolled and m.role == "rush" and ctx.off_team == gs.user_team:
					rush_reps += 1
					if bool(m.meta.get("dropping", false)):
						dropped += 1
				gs.apply_result(ctx, res)
			graded += int(role.tally["pass_reps"])
			press += int(role.tally["pressures"])
			pg_sum += role.pass_grade()
		print("%s: pass reps %d, vs dropping %d (%.0f%%), graded %d, pressure rate on graded %.1f%%, avg pass grade %.1f" % [slot, rush_reps, dropped,
				100.0 * dropped / maxf(1.0, rush_reps), graded, 100.0 * press / maxf(1.0, graded), pg_sum / games])
	quit(0)
