extends SceneTree
## How a starting corner's reps split by matchup kind (route vs man / vs zone, yac, wr_block...), and the man share of pass plays.
##   PRESET=full godot --headless --path . --script res://tools/cb_rep_mix.gd -- [games]
const WorldTeams = preload("res://tools/world_teams.gd")


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(a[0]) if a.size() > 0 else 64
	var teams: Dictionary = WorldTeams.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var kinds: Dictionary = {}
	var passes: int = 0
	var man_passes: int = 0
	for g in n:
		var h: String = ids[g % ids.size()]
		var aw: String = ids[(g * 7 + 3) % ids.size()]
		if aw == h:
			aw = ids[(g + 1) % ids.size()]
		var gs := GameState.new()
		gs.start(teams[h], teams[aw], pb, {"seed": 900 + g})
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
			if ctx.kind != "scrimmage":
				continue
			if String(ctx.off_call["type"]) != "run":
				passes += 1
				if (ctx.def_call.get("tags", []) as Array).has("man"):
					man_passes += 1
			for m in ctx.matchups:
				var real_l: String = ctx.real_d("CB_L")
				var real_r: String = ctx.real_d("CB_R")
				if m.def_slot == real_l or m.def_slot == real_r:
					var key: String = "%s/%s%s" % [m.kind, m.role, "" if m.rolled else " (unrolled)"]
					kinds[key] = int(kinds.get(key, 0)) + 1
	print("pass plays %d, man calls %.1f%%" % [passes, 100.0 * man_passes / maxf(1.0, passes)])
	var keys: Array = kinds.keys()
	keys.sort_custom(func(x, y): return int(kinds[x]) > int(kinds[y]))
	for k in keys:
		print("  %-40s %6d  (%.1f a game a corner)" % [k, int(kinds[k]), float(kinds[k]) / n / 2.0])
	quit(0)
