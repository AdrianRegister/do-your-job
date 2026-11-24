extends SceneTree
## Measures the league-average missed-tackle rate per position group (all six teams, every slot, no human choices).
## godot --headless --path . --script res://tools/missed_baseline.gd -- [games per slot]
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 10
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	var groups: Dictionary = {"LB": ["LB_L", "LB_M", "LB_R"], "S": ["S_F", "S_S"], "CB": ["CB_L", "CB_R"]}
	for grp in groups:
		var tack: float = 0.0
		var miss: float = 0.0
		var per_slot: Dictionary = {}
		for slot in groups[grp]:
			var t2: float = 0.0
			var m2: float = 0.0
			for i in ids.size():
				var tid: String = ids[i]
				var oid: String = ids[(i + 1) % ids.size()]
				for g in games:
					var gs := GameState.new()
					gs.start(teams[tid], teams[oid], pb)
					var role: PlayerRole = RoleRegistry.create(grp, teams[tid], slot)
					gs.role = role
					var guard: int = 0
					while not gs.game_over and guard < 500:
						guard += 1
						var ctx: PlayContext = gs.prepare_play()
						var res: PlayResult = gs.execute(ctx)
						gs.apply_result(ctx, res)
					t2 += float(role.tally.get("tackles", 0))
					m2 += float(role.tally.get("missed", 0))
			per_slot[slot] = [t2, m2]
			tack += t2
			miss += m2
		var parts: Array = []
		for s in per_slot:
			var d: Array = per_slot[s]
			parts.append("%s %.1f%% (%d tackles, %d missed)" % [s, 100.0 * d[1] / maxf(d[0] + d[1], 1.0), int(d[0]), int(d[1])])
		print("%s: missed-tackle rate %.1f%% of attempts  |  %s" % [grp, 100.0 * miss / maxf(tack + miss, 1.0), ", ".join(parts)])
	quit()
