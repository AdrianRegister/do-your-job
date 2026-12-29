extends SceneTree
## The nickel grade (NickelRole) against the corner and safety grades: the league mean, the spread over players and how well a
## player's game grade follows his rating at the spot (NB overall for CB3, CB overall for CB_L, S overall for S_S).
## PRESET=full godot --headless --path . --script res://tools/nickel_grade_check.gd -- [games per team]
const WorldTeams = preload("res://tools/world_teams.gd")

const SPOTS: Array = [["NB", "CB3", "NB"], ["CB", "CB_L", "CB"], ["S", "S_S", "S"]]


func _initialize() -> void:
	var games: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 4
	var teams: Dictionary = WorldTeams.load_teams()
	var ids: Array = teams.keys()
	ids.sort()
	var pb: Playbook = Playbook.from_file()
	var out: Dictionary = {}
	for sp in SPOTS:
		out[sp[1]] = []
	for i in ids.size():
		for g in games:
			var gs := GameState.new()
			gs.start(teams[ids[i]], teams[WorldTeams.opponent(ids, i, g)], pb, WorldTeams.game_options())
			WorldTeams.set_site(gs, ids[i])
			var ledger := GameLedger.new()
			gs.observer = Callable(ledger, "observe")
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				gs.apply_result(ctx, res)
			var t: Team = teams[ids[i]]
			for sp in SPOTS:
				var p: Player = t.starters.get(String(sp[1]))
				if p == null:
					continue
				var key: String = GameLedger.pid(p) + "|" + String(sp[0])
				if not ledger._roles.has(key):
					continue
				var r: PlayerRole = ledger._roles[key]
				var gr: float = r.grade()
				if gr >= 0.0:
					(out[sp[1]] as Array).append([gr, DepthRules.overall_at(p.stats, String(sp[2]))])
	print("spot  n     mean   sd    corr(grade, rating)  per 10 rating")
	for sp in SPOTS:
		var a: Array = out[sp[1]]
		var n: float = float(a.size())
		var mx: float = 0.0
		var my: float = 0.0
		for e in a:
			mx += float(e[0]); my += float(e[1])
		mx /= n; my /= n
		var sxx: float = 0.0
		var syy: float = 0.0
		var sxy: float = 0.0
		for e in a:
			sxx += pow(float(e[0]) - mx, 2); syy += pow(float(e[1]) - my, 2); sxy += (float(e[0]) - mx) * (float(e[1]) - my)
		print("%-5s %-5d %5.1f  %5.1f  %6.3f               %+5.2f" % [sp[1], a.size(), mx, sqrt(sxx / n), sxy / sqrt(sxx * syy), 10.0 * sxy / syy])
	quit()
