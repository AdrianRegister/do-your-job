extends SceneTree
## As the free safety: every assist he is credited with on a completed pass, and whether he could have been there.
##   godot --headless --path . --script res://tools/fs_assist_check.gd -- [games=20]
func _initialize() -> void:
	var games: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 20
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var book: ChoiceBook = ChoiceBook.shared()
	var n_ast: int = 0
	var n_other: int = 0
	var n_far: int = 0
	var shown: int = 0
	for g in games:
		var gs := GameState.new()
		gs.start(teams["KC"], teams[String(ids[(g + 1) % ids.size()]) if String(ids[(g + 1) % ids.size()]) != "KC" else String(ids[(g + 2) % ids.size()])], pb, {"seed": 500 + g})
		var role: PlayerRole = RoleRegistry.create("S", teams["KC"], "S_F")
		gs.role = role
		var guard: int = 0
		while not gs.game_over and guard < 600:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			if ctx.kind == "scrimmage" and ctx.def_team == teams["KC"]:
				var m: Matchup = role.primary_matchup(ctx)
				if m != null and role.is_on_field(ctx):
					for grp in role.presnap_groups(ctx, m):
						gs.choose(role, ctx, m, String(grp["id"]), book.stance_pick(grp, "coach", ctx))
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and ctx.def_team == teams["KC"] and res.outcome == "complete" and res.assist_slots.has("S_F"):
				n_ast += 1
				var jobs: Array = []
				for mm in ctx.matchups:
					if String(mm.def_slot) == "S_F":
						jobs.append("%s%s" % [mm.role, "(target)" if String(mm.off_slot) == res.target_slot else ""])
				var al: Vector2 = ctx.def_align.get("S_F", Vector2(13.0, 0.0))
				var spot: Vector2 = Vector2(float(res.yards), 0.0)
				if jobs.any(func(j): return String(j).begins_with("help") and not String(j).contains("target")):
					n_other += 1
				if shown < 6:
					shown += 1
					print("  assist: yards %d, FS jobs %s, FS at (%.0f,%.0f), tackler %s" % [res.yards, str(jobs), al.x, al.y, res.tackler_slot])
			gs.apply_result(ctx, res)
	print("FS assists on completed passes: %d; while on deep help over a different receiver: %d" % [n_ast, n_other])
	quit(0)
