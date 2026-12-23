extends SceneTree
## League-wide play totals over many AI-vs-AI games (to compare the engine before and after a rule change).
## godot --headless --path . --script res://tools/league_stats.gd -- [games per team]
const WorldTeams = preload("res://tools/world_teams.gd")

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var per_team: int = int(args[0]) if args.size() > 0 else 8
	var teams: Dictionary = WorldTeams.load_teams()   # (PRESET=full: the 32-team career rosters, tools/world_teams.gd)
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var t: Dictionary = {}
	var games: int = 0
	for i in ids.size():
		for g in per_team:
			var oid: String = ids[(i + 1 + g) % ids.size()]
			if oid == ids[i]:
				oid = ids[(i + 2 + g) % ids.size()]
			var gs := GameState.new()
			gs.start(teams[ids[i]], teams[oid], pb)
			gs.role = RoleRegistry.create("S", teams[ids[i]], "S_F")
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				if ctx.kind == "scrimmage":
					var typ: String = String(ctx.off_call.get("type", ""))
					var o: String = res.outcome
					if typ == "run" and (o == "run" or o == "fumble_lost"):
						_a(t, "run_att", 1)
						_a(t, "run_yds", res.yards)
						_a(t, "run_expl", 1 if res.explosive else 0)
						_a(t, "run_10p", 1 if res.yards >= 10 else 0)
						_a(t, "run_stuff", 1 if res.yards <= 0 else 0)
					elif typ == "pass" and o != "penalty":
						_a(t, "pass_plays", 1)
						if o == "complete":
							_a(t, "pass_comp", 1)
							_a(t, "pass_yds", res.yards)
							_a(t, "pass_expl", 1 if res.explosive else 0)
							_a(t, "pass_20p", 1 if res.yards >= 20 else 0)
						elif o == "interception":
							_a(t, "pass_int", 1)
						elif o == "sack":
							_a(t, "sack", 1)
						if o == "incomplete" or o == "complete" or o == "interception":
							_a(t, "pass_att", 1)
					_a(t, "td", 1 if res.touchdown else 0)
				gs.apply_result(ctx, res)
			games += 1
			var pts: float = 0.0
			for v in gs.score.values():
				pts += float(v)
			_a(t, "points", pts)
	print("LEAGUE_STATS ", JSON.stringify({"games": games, "t": t}))
	quit()

func _a(d: Dictionary, k: String, v: float) -> void:
	d[k] = float(d.get(k, 0.0)) + v
