extends SceneTree
## Debug: as KC's middle linebacker against BAL, find snaps where the ball goes to the back although the linebacker's own
## primary rep was a dominant win, and print every matchup that involves the back or the linebacker.
func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var shown: int = 0
	var seen: int = 0
	var hits: int = 0
	for g in 60:
		var gs := GameState.new()
		gs.start(teams["KC"], teams["BAL"], pb)
		var role: PlayerRole = RoleRegistry.create("LB", teams["KC"], "LB_M")
		gs.role = role
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and String(ctx.off_call["type"]) == "pass" and res.target_slot == "RB" and role.is_on_field(ctx):
				var pm: Matchup = role.primary_matchup(ctx)
				if pm != null and pm.rolled:
					seen += 1
					if not pm.won and pm.grade == "BEATEN BADLY":   # offense lost badly = the linebacker won dominantly
						hits += 1
						if shown < 3:
							shown += 1
							print("---- %s vs %s | %s %s %s | outcome %s %d" % [ctx.off_call["id"], ctx.def_call["id"], ctx.formation, ctx.package, ctx.front, res.outcome, res.yards])
							print("  primary: role=%s off=%s def=%s kind=%s won=%s grade=%s" % [pm.role, pm.off_slot, pm.def_slot, pm.kind, str(pm.won), pm.grade])
							for m in ctx.matchups:
								if m.off_slot == "RB" or m.def_slot == "LB_M" or m.def_slot == "LB_L":
									print("   m: role=%s off=%s def=%s (%s) won=%s grade=%s rolled=%s" % [m.role, m.off_slot, m.def_slot, m.def_player.full_name, str(m.won), m.grade, str(m.rolled)])
							for l in res.lines:
								print("   > ", l)
			gs.apply_result(ctx, res)
	print("snaps with the ball to the back and my rep rolled: %d, of which my primary rep was a dominant win: %d" % [seen, hits])
	quit()
