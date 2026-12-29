extends SceneTree
## The run-yard distribution of designed runs (scrambles apart), bucketed like the NFL table below, split into breakaways (the
## explosive overlay) and ordinary runs, plus the stuff rate and yards per carry.
##   PRESET=full TUNE='{...}' godot --headless --path . --script res://tools/run_dist_diag.gd -- [games]
## NFL 2023-25 designed runs (nflverse pbp, regular season, kneels and two-point tries out): 4.25 ypc | <=0 18.4%, 1-3 37.2%,
## 4-6 23.7%, 7-9 10.4%, 10-14 5.9%, 15-19 2.1%, 20-29 1.3%, 30-39 0.4%, 40+ 0.5% (10+ 10.3%, 20+ 2.22%, 40+ 0.50%).

const WorldTeams = preload("res://tools/world_teams.gd")
const BUCKETS: Array = [[-99, 0, "<=0"], [1, 3, "1-3"], [4, 6, "4-6"], [7, 9, "7-9"], [10, 14, "10-14"], [15, 19, "15-19"],
		[20, 29, "20-29"], [30, 39, "30-39"], [40, 99, "40+"]]
const NFL: Array = [18.4, 37.2, 23.7, 10.4, 5.9, 2.1, 1.3, 0.4, 0.5]


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(a[0]) if a.size() > 0 else 160
	var teams: Dictionary = WorldTeams.load_teams()
	var pb: Playbook = Playbook.from_file()
	WorldTeams.apply_tune(pb)
	var ids: Array = teams.keys()
	ids.sort()
	var hist: Dictionary = {"all": [], "breakaway": [], "ordinary": []}
	for k in hist:
		for i in BUCKETS.size():
			hist[k].append(0)
	var carries: int = 0
	var yds: int = 0
	var broken: int = 0
	var scr: int = 0
	var scr_yds: int = 0
	for g in n:
		var hi: int = g % ids.size()
		var gs := GameState.new()
		gs.start(teams[ids[hi]], teams[WorldTeams.opponent(ids, hi, g / ids.size())], pb, WorldTeams.game_options())
		var guard: int = 0
		while not gs.game_over and guard < 600:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and (res.outcome == "run" or res.outcome == "fumble_lost") and not ctx.conversion:
				if res.scramble:
					scr += 1
					scr_yds += res.yards
				else:
					carries += 1
					yds += res.yards
					broken += 1 if not res.broken.is_empty() else 0
					var bi: int = 0
					for i in BUCKETS.size():
						if res.yards >= int(BUCKETS[i][0]) and res.yards <= int(BUCKETS[i][1]):
							bi = i
							break
					hist["all"][bi] += 1
					hist["breakaway" if res.explosive_kind == "breakaway" else "ordinary"][bi] += 1
			gs.apply_result(ctx, res)
	print("%d games (%s): %d designed runs, %.2f ypc | carries with a broken tackle %.1f%% | scrambles %d at %.2f" % [n, WorldTeams.label(),
			carries, float(yds) / maxi(carries, 1), 100.0 * broken / maxi(carries, 1), scr, float(scr_yds) / maxi(scr, 1)])
	var line: String = "%-10s" % "bucket"
	for b in BUCKETS:
		line += "%7s" % String(b[2])
	print(line + "    10+    20+    40+")
	for k in ["all", "ordinary", "breakaway"]:
		var h: Array = hist[k]
		line = "%-10s" % k
		for c in h:
			line += "%6.1f%%" % (100.0 * c / maxi(carries, 1))
		var t10: int = 0
		for i in range(4, 9):
			t10 += int(h[i])
		print(line + "  %5.1f%% %5.2f%% %5.2f%%" % [100.0 * t10 / maxi(carries, 1), 100.0 * (int(h[6]) + int(h[7]) + int(h[8])) / maxi(carries, 1), 100.0 * int(h[8]) / maxi(carries, 1)])
	line = "%-10s" % "NFL"
	for v in NFL:
		line += "%6.1f%%" % v
	print(line + "   10.3%  2.22%  0.50%")
	quit(0)
