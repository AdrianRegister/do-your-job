extends SceneTree
## Calibrates data/dvoa_model.json: the average success-points value of a pass or rush play by down and distance bucket, over many AI games.
## PRESET=full godot --headless --path . --script res://tools/dvoa_calibrate.gd -- [games] [write 0|1]
const WORKERS: int = 4
const MIN_N: int = 60


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 1500
	var write: bool = args.size() < 2 or int(args[1]) == 1
	var league: League = League.load_preset(DataLoader.preset_env())
	var pb: Playbook = Playbook.from_file()
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	var ids: Array = league.team_ids()
	GameRunner.warm_up()
	var out: Array = []
	out.resize(WORKERS)
	var threads: Array = []
	for w in WORKERS:
		var th := Thread.new()
		th.start(func() -> void:
			var acc: Dictionary = {}      # "kind|down|bucket" -> [sum, n]
			var i: int = w
			while i < games:
				_play(book, rosters[ids[(2 * i) % ids.size()]], rosters[ids[(2 * i + 1) % ids.size()]], pb, 17000 + i * 11, acc)
				i += WORKERS
			out[w] = acc)
		threads.append(th)
	for th in threads:
		(th as Thread).wait_to_finish()
	var acc_all: Dictionary = {}
	for o in out:
		for k in o:
			var a: Array = acc_all.get(k, [0.0, 0])
			a[0] += float(o[k][0])
			a[1] += int(o[k][1])
			acc_all[k] = a
	var base: Dictionary = {}
	var nb: int = DvoaModel.DIST_EDGES.size() + 1
	var total_n: int = 0
	var total_sum: float = 0.0
	for kind in ["pass", "rush"]:
		base[kind] = {}
		for down in range(1, 5):
			var arr: Array = []
			var ns: Array = []
			for b in nb:
				var a2: Array = acc_all.get("%s|%d|%d" % [kind, down, b], [0.0, 0])
				arr.append(float(a2[0]) / float(a2[1]) if int(a2[1]) >= MIN_N else -999.0)
				ns.append(int(a2[1]))
				total_n += int(a2[1])
				total_sum += float(a2[0])
			# a thin bucket takes the same bucket on 3rd down (for 4th down), else its nearest populated neighbour's value
			for b2 in nb:
				if float(arr[b2]) > -900.0:
					continue
				if down == 4 and base[kind].has("3"):
					arr[b2] = (base[kind]["3"] as Array)[b2]
					continue
				var best: int = -1
				for b3 in nb:
					if float(arr[b3]) > -900.0 and (best < 0 or absi(b3 - b2) < absi(best - b2)):
						best = b3
				arr[b2] = arr[best] if best >= 0 else 0.0
			var rounded: Array = []
			for v in arr:
				rounded.append(snappedf(float(v), 0.001))
			base[kind][str(down)] = rounded
			print("%s down %d: %s  (n %s)" % [kind, down, str(rounded), str(ns)])
	print("plays %d, mean value %.3f" % [total_n, total_sum / float(total_n)])
	if write:
		var model: Dictionary = {"version": 1, "base": base, "meta": {"games": games, "plays": total_n,
				"note": "average success-points value of a pass / rush play by down and distance bucket (1-2, 3-4, 5-7, 8-10, 11-15, 16+); see scripts/core/dvoa_model.gd"}}
		var f := FileAccess.open("res://data/dvoa_model.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(model, "  ", false))
		f.close()
		print("written data/dvoa_model.json")
	quit()


func _play(book: Dictionary, home: TeamRoster, away: TeamRoster, pb: Playbook, seed: int, acc: Dictionary) -> void:
	var ht: Team = home.build_engine_team(book)
	var at: Team = away.build_engine_team(book)
	var gs := GameState.new()
	gs.start(ht, at, pb, {"seed": seed, "overtime": false, "quarter_seconds": 810, "injuries": true})
	gs.set_stadium(home.team_id)
	var guard: int = 0
	while not gs.game_over and guard < 900:
		guard += 1
		var ctx: PlayContext = gs.prepare_play()
		var down: int = gs.down
		var to_go: int = gs.to_go
		var res: PlayResult = gs.execute(ctx)
		if ctx.kind == "scrimmage" and res.outcome != "penalty":
			var kind: String = "rush" if String(ctx.off_call["type"]) == "run" else "pass"
			var key: String = "%s|%d|%d" % [kind, clampi(down, 1, 4), DvoaModel.bucket(to_go)]
			var a: Array = acc.get(key, [0.0, 0])
			a[0] += DvoaModel.play_value(down, to_go, res.outcome, res.yards, res.touchdown)
			a[1] += 1
			acc[key] = a
		gs.apply_result(ctx, res)
