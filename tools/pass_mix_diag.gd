extends SceneTree
## Where completions come from: pass attempts split by the target's route rep (dominant win / win / loss / beaten badly,
## screens apart) and by depth class, with completion %, yards per attempt and yards per catch for each.
##   PRESET=full TUNE='{...}' godot --headless --path . --script res://tools/pass_mix_diag.gd -- [games]

const WorldTeams = preload("res://tools/world_teams.gd")


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(a[0]) if a.size() > 0 else 120
	var teams: Dictionary = WorldTeams.load_teams()
	var pb: Playbook = Playbook.from_file()
	WorldTeams.apply_tune(pb)
	var ids: Array = teams.keys()
	ids.sort()
	var rows: Dictionary = {}   # key -> [attempts, completions, yards, air yards of completions]
	var total: int = 0
	for g in n:
		var hi: int = g % ids.size()
		var gs := GameState.new()
		gs.start(teams[ids[hi]], teams[WorldTeams.opponent(ids, hi, g / ids.size())], pb, WorldTeams.game_options())
		var guard: int = 0
		while not gs.game_over and guard < 600:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and ["complete", "incomplete", "interception"].has(res.outcome):
				var key: String = "throw-away / no target"
				if bool(ctx.off_call.get("screen", false)):
					key = "screen"
				elif res.target_slot != "":
					for m in res.matchups:
						if m.role == "route" and m.off_slot == res.target_slot:
							key = "%-13s %s" % [String(m.grade), String(m.meta.get("class", "?"))]
							break
				for k in [key, "ALL"]:
					var r: Array = rows.get(k, [0, 0, 0, 0])
					r[0] += 1
					if res.outcome == "complete":
						r[1] += 1
						r[2] += res.yards
						r[3] += res.air_yards
					rows[k] = r
				total += 1
			gs.apply_result(ctx, res)
	var keys: Array = rows.keys()
	keys.sort()
	print("%d games, %d attempts (%s)" % [n, total, WorldTeams.label()])
	print("%-26s %7s %7s %7s %7s %7s" % ["target rep / depth", "share", "comp%", "Y/A", "Y/C", "air/C"])
	for k in keys:
		var r2: Array = rows[k]
		print("%-26s %6.1f%% %6.1f%% %7.2f %7.2f %7.2f" % [k, 100.0 * r2[0] / maxi(total, 1), 100.0 * r2[1] / maxi(r2[0], 1),
				float(r2[2]) / maxi(r2[0], 1), float(r2[2]) / maxi(r2[1], 1), float(r2[3]) / maxi(r2[1], 1)])
	quit(0)
