extends SceneTree
## Average game rating by position group (the shadow grades every player gets), TFL and sacks per game.  Run before and after a stat change.
##   godot --headless --path . --script res://tools/rating_avg_check.gd -- <games>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 40
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var sums: Dictionary = {}
	var tfl: float = 0.0
	var sacks: float = 0.0
	for g in games:
		var gs := GameState.new()
		var led := GameLedger.new()
		gs.observer = Callable(led, "observe")
		gs.start(teams[ids[g % ids.size()]], teams[ids[(g * 7 + 3) % ids.size()]], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			gs.apply_result(ctx, res)
		var prev: Dictionary = led.preview(gs)
		for id in prev:
			var e: Dictionary = prev[id]
			var d: Dictionary = e["d"]
			tfl += float(d.get("tfl", 0.0))
			sacks += float(d.get("sacks", 0.0))
			if float(e["rating"]) < 0.0:
				continue
			var grp: String = RecapPlayers.pos_label(String(e["slot"]), String(e["pos"]))
			if ["DE", "DT"].has(grp):
				grp = "DL"
			elif ["OLB", "MLB"].has(grp):
				grp = "LB"
			elif ["CB"].has(grp):
				grp = "CB"
			elif ["FS", "SS"].has(grp):
				grp = "S"
			else:
				continue
			var s: Array = sums.get(grp, [0, 0.0])
			s[0] += 1
			s[1] += float(e["rating"])
			sums[grp] = s
	for grp2 in ["DL", "LB", "CB", "S"]:
		var v: Array = sums.get(grp2, [0, 0.0])
		print("%s: %d player-games, average rating %.2f" % [grp2, v[0], v[1] / maxf(1.0, float(v[0]))])
	print("TFL per game (both teams) %.2f, sacks per game %.2f" % [tfl / games, sacks / games])
	quit(0)
