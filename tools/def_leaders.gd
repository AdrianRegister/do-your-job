extends SceneTree
## Simulates full games between random matchups (no human) and lists the defensive leaders, NFL-style.
## godot --headless --path . --script res://tools/def_leaders.gd -- [games]
## Columns: SOLO / AST / TOT tackles (a shared tackle is an assist for each man), SACK (halves allowed), TFL,
## STF (run stuffs for no gain), PD (passes defensed, interceptions included), INT, FF, FR.

var agg: Dictionary = {}   # "TEAM:Name" -> summed counters
var team_games: Dictionary = {}   # team id -> games played in the sample (to scale to a 17-game season)
const KEYS := ["solo", "ast", "sacks", "sack_yds", "tfl", "stf", "pd", "def_ints", "ff", "fr"]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 50
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var plays: int = 0
	for g in games:
		var a: String = String(ids[rng.randi() % ids.size()])
		var b: String = a
		while b == a:
			b = String(ids[rng.randi() % ids.size()])
		team_games[a] = int(team_games.get(a, 0)) + 1
		team_games[b] = int(team_games.get(b, 0)) + 1
		var gs := GameState.new()
		gs.start(teams[a], teams[b], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage":
				plays += 1
			gs.apply_result(ctx, res)
		for k in gs.tracker.players:
			var d: Dictionary = gs.tracker.players[k]
			if not agg.has(k):
				agg[k] = {"name": d["name"], "team": d["team"], "pos": d["pos"]}
				for key in KEYS:
					agg[k][key] = 0.0
			for key in KEYS:
				agg[k][key] = float(agg[k][key]) + float(d.get(key, 0))
	var tot: Dictionary = {}
	for key in KEYS:
		tot[key] = 0.0
	for k in agg:
		for key in KEYS:
			tot[key] += float(agg[k][key])
	var team_games: float = float(games) * 2.0
	print("%d full games (%d scrimmage plays). Per team per game: %.1f tackles (%.1f solo + %.1f assists), %.2f sacks, %.1f passes defensed, %.2f interceptions, %.2f forced fumbles, %.2f fumble recoveries" % [
			games, plays, (tot["solo"] + tot["ast"]) / team_games, tot["solo"] / team_games, tot["ast"] / team_games,
			tot["sacks"] / team_games, tot["pd"] / team_games, tot["def_ints"] / team_games, tot["ff"] / team_games, tot["fr"] / team_games])
	_table("MOST TACKLES", "tot", 10)
	_table("MOST PASSES DEFENSED", "pd", 10)
	_table("MOST SACKS", "sacks", 10)
	_table("MOST INTERCEPTIONS", "def_ints", 10)
	_table("MOST TACKLES FOR LOSS", "tfl", 5)
	_table("MOST FORCED FUMBLES", "ff", 5)
	_table("MOST FUMBLE RECOVERIES", "fr", 5)
	quit()


func _val(d: Dictionary, key: String) -> float:
	if key == "tot":
		return float(d["solo"]) + float(d["ast"])
	return float(d[key])


func _table(title: String, key: String, n: int) -> void:
	var arr: Array = []
	for k in agg:
		if _val(agg[k], key) > 0.0:
			arr.append(agg[k])
	arr.sort_custom(func(x, y): return _val(x, key) > _val(y, key) or (_val(x, key) == _val(y, key) and String(x["name"]) < String(y["name"])))
	print("\n%s" % title)
	print("  %-3s %-22s %-3s %-2s  %5s %5s %5s %6s  %5s %5s %5s %4s %4s %3s %3s" % ["RK", "NAME", "TM", "PS", "SOLO", "AST", "TOT", "TOT/17", "SACK", "TFL", "STF", "PD", "INT", "FF", "FR"])
	for i in mini(n, arr.size()):
		var d: Dictionary = arr[i]
		var tg: float = maxf(float(team_games.get(d["team"], 1)), 1.0)
		print("  %-3d %-22s %-3s %-2s  %5d %5d %5d %6.0f  %5.1f %5.1f %5.1f %4d %4d %3d %3d" % [i + 1, d["name"], d["team"], d["pos"], int(d["solo"]), int(d["ast"]),
				int(d["solo"]) + int(d["ast"]), (float(d["solo"]) + float(d["ast"])) * 17.0 / tg, float(d["sacks"]), float(d["tfl"]), float(d["stf"]), int(d["pd"]), int(d["def_ints"]), int(d["ff"]), int(d["fr"])])
