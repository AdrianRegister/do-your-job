extends SceneTree
## Measures the sums behind the model-based grading baselines (data/baselines.json, confidence "model").
## Plays full games with one role attached (the player never chooses), for every team and each slot, and prints the
## summed tallies as one JSON line per slot: {"group", "slot", "games", "tally": {...}}.
## godot --headless --path . --script res://tools/baseline_measure.gd -- <group> <slot,slot,...> [games per team] [first game index]
## then tools/baseline_apply.py turns the lines into baseline values.
## PRESET=full (or another league preset): plays the career rosters of that league instead of the six Quick Game teams
## (tools/world_teams.gd), with regular-season overtime and home stadiums; each team still plays <games per team> games.

const WorldTeams = preload("res://tools/world_teams.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var group: String = args[0] if args.size() > 0 else "LB"
	var slots: PackedStringArray = (args[1] if args.size() > 1 else "LB_L,LB_M,LB_R").split(",")
	var games: int = int(args[2]) if args.size() > 2 else 4
	var first: int = int(args[3]) if args.size() > 3 else 0   # first game index (the opponent rotation), to split a long run over processes
	var teams: Dictionary = WorldTeams.load_teams()
	print("BASELINE_TEAMS %s (%d teams)" % [WorldTeams.label(), teams.size()])
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for slot in slots:
		var sums: Dictionary = {}
		var n_games: int = 0
		for i in ids.size():
			var tid: String = ids[i]
			for g in range(first, first + games):
				var oid: String = ids[(i + 1 + g) % ids.size()]
				if WorldTeams.active():
					oid = WorldTeams.opponent(ids, i, g)
				elif oid == tid:
					oid = ids[(i + 2 + g) % ids.size()]
				var gs := GameState.new()
				gs.start(teams[tid], teams[oid], pb, WorldTeams.game_options())
				WorldTeams.set_site(gs, tid)
				var role: PlayerRole = RoleRegistry.create(group, teams[tid], String(slot))
				gs.role = role
				var guard: int = 0
				while not gs.game_over and guard < 500:
					guard += 1
					var ctx: PlayContext = gs.prepare_play()
					var res: PlayResult = gs.execute(ctx)
					gs.apply_result(ctx, res)
				n_games += 1
				var gr: float = role.grade()
				if gr >= 0.0:
					sums["_grade_sum"] = float(sums.get("_grade_sum", 0.0)) + gr
					sums["_grade_n"] = float(sums.get("_grade_n", 0.0)) + 1.0
				for k in role.tally:
					var v: Variant = role.tally[k]
					if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
						sums[k] = float(sums.get(k, 0.0)) + float(v)
		print("BASELINE_ROW " + JSON.stringify({"group": group, "slot": String(slot), "games": n_games, "tally": sums}))
	quit()
