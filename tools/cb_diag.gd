extends SceneTree
## Where the corner's targets come from: godot --headless --path . --script res://tools/cb_diag.gd -- <games> <level>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(a[0]) if a.size() > 0 else 60
	var level: float = float(a[1]) if a.size() > 1 else 90.0
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var open_t := 0; var open_c := 0; var open_y := 0; var forced_t := 0; var forced_c := 0; var forced_y := 0
	var open_int := 0; var forced_int := 0; var open_pbu := 0; var forced_pbu := 0; var drops := 0; var miss := 0
	var air := 0; var yac := 0; var expl := 0; var comps := 0
	for g in n:
		var gs := GameState.new()
		var ut: Team = teams[ids[g % ids.size()]]
		var ot: Team = teams[ids[(g * 3 + 1) % ids.size()]]
		if ut == ot:
			ot = teams[ids[(g + 2) % ids.size()]]
		gs.start(ut, ot, pb, {"seed": 9000 + g})
		var cb: Player = ut.starters["CB_L"]
		for k in cb.stats:
			cb.stats[k] = level
		var guard := 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and res.target_slot != "":
				for m in res.matchups:
					if m.role == "route" and m.def_slot == "CB_L" and m.off_slot == res.target_slot and ctx.def_team == ut:
						var open: bool = m.won
						if open: open_t += 1
						else: forced_t += 1
						match res.outcome:
							"complete":
								comps += 1
								air += res.air_yards
								yac += res.yac_yards
								if res.explosive: expl += 1
								if open: open_c += 1; open_y += res.yards
								else: forced_c += 1; forced_y += res.yards
							"interception":
								if open: open_int += 1
								else: forced_int += 1
							"incomplete":
								if res.defended_by == "CB_L":
									if open: open_pbu += 1
									else: forced_pbu += 1
								elif res.miss_reason == "dropped": drops += 1
								else: miss += 1
			gs.apply_result(ctx, res)
	var tot: int = open_t + forced_t
	print("level %d, %d games, %d targets (%.1f per 14 games)" % [roundi(level), n, tot, 14.0 * tot / n])
	print("receiver won the rep (open): %d targets (%.0f%%): %.0f%% caught, %.1f yds per target, %d INT, %d PBU" % [open_t, 100.0 * open_t / maxi(tot, 1), 100.0 * open_c / maxi(open_t, 1), float(open_y) / maxi(open_t, 1), open_int, open_pbu])
	print("covered (forced throw): %d targets (%.0f%%): %.0f%% caught, %.1f yds per target, %d INT, %d PBU" % [forced_t, 100.0 * forced_t / maxi(tot, 1), 100.0 * forced_c / maxi(forced_t, 1), float(forced_y) / maxi(forced_t, 1), forced_int, forced_pbu])
	print("incompletions not broken up: %d dropped, %d QB misses. completions: %.1f air + %.1f after the catch per catch, %.0f%% explosive" % [drops, miss, float(air) / maxi(comps, 1), float(yac) / maxi(comps, 1), 100.0 * expl / maxi(comps, 1)])
	quit(0)
