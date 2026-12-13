extends SceneTree
## Calibrates data/ep_model.json: plays AI games, labels every scrimmage snap with the next score of its half (+7 touchdown, +3 field goal,
## +2 safety, negative when the opponent scores, 0 when the half ends first), then averages by yard line for each down (piecewise linear
## between the nodes) and fits a distance adjustment per down. Needs the full league: PRESET=full godot --headless --path . --script res://tools/ep_calibrate.gd -- [games] [write 0|1]
const NODES: Array = [1, 10, 20, 30, 40, 50, 60, 70, 80, 90, 99]
const WORKERS: int = 4
const MIN_WEIGHT: float = 30.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(args[0]) if args.size() > 0 else 500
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
	var t0: int = Time.get_ticks_msec()
	# every worker plays its own games with its own team pairs; a team may play in two games at once only if they are on different workers,
	# and engine teams are rebuilt per game, so the rosters are only read
	var out: Array = []
	out.resize(WORKERS)
	var threads: Array = []
	for w in WORKERS:
		var th := Thread.new()
		th.start(func() -> void:
			var samples: Array = []
			var i: int = w
			while i < games:
				_play(book, rosters[ids[(2 * i) % ids.size()]], rosters[ids[(2 * i + 1) % ids.size()]], pb, 9100 + i * 13, samples)
				i += WORKERS
			out[w] = samples)
		threads.append(th)
	for th in threads:
		(th as Thread).wait_to_finish()
	var samples: Array = []
	for o in out:
		samples.append_array(o)
	print("%d games, %d snaps, %d s" % [games, samples.size(), (Time.get_ticks_msec() - t0) / 1000])
	_fit(samples, games, write)
	quit()


## One game: records [down, ball_on, to_go, next-score value] for every scrimmage snap.
func _play(book: Dictionary, home: TeamRoster, away: TeamRoster, pb: Playbook, seed: int, samples: Array) -> void:
	var ht: Team = home.build_engine_team(book)
	var at: Team = away.build_engine_team(book)
	var gs := GameState.new()
	gs.start(ht, at, pb, {"seed": seed, "overtime": false, "quarter_seconds": 810, "injuries": true})
	gs.set_stadium(home.team_id)
	var pending: Array = []      # [offense id, down, ball_on, to_go]
	var pending_half: int = 1
	var guard: int = 0
	while not gs.game_over and guard < 900:
		guard += 1
		var ctx: PlayContext = gs.prepare_play()
		var res: PlayResult = gs.execute(ctx)
		var s0: Dictionary = {ht.id: int(gs.score[ht.id]), at.id: int(gs.score[at.id])}
		if ctx.kind == "scrimmage" or ctx.kind == "punt" or ctx.kind == "field_goal":      # (a punt or kick is a 4th-down snap too: its value is the usual decision's)
			pending.append([gs.offense.id, gs.down, gs.ball_on, gs.to_go])
		gs.apply_result(ctx, res)
		for tid in s0:
			var delta: int = int(gs.score[tid]) - int(s0[tid])
			if delta > 0:
				var pts: float = 7.0 if delta >= 6 else float(delta)
				for p in pending:
					samples.append([int(p[1]), int(p[2]), int(p[3]), pts if String(p[0]) == String(tid) else -pts])
				pending.clear()
		var half: int = 1 if gs.quarter <= 2 else (2 if gs.quarter <= 4 else 3)
		if half != pending_half or gs.game_over:
			for p in pending:
				samples.append([int(p[1]), int(p[2]), int(p[3]), 0.0])
			pending.clear()
			pending_half = half


func _fit(samples: Array, games: int, write: bool) -> void:
	var model: Dictionary = {"version": 1, "nodes": NODES, "down": {}, "meta": {"games": games, "snaps": samples.size(),
			"note": "next score of the half from each snap, by yard line and down; see scripts/core/ep_model.gd. Recalibrate (tools/ep_calibrate.gd) after engine rule changes."}}
	for down in range(1, 5):
		var sw: Array = []
		var sv: Array = []
		for j in NODES.size():
			sw.append(0.0)
			sv.append(0.0)
		var rows: Array = samples.filter(func(s): return int(s[0]) == down)
		for s in rows:
			var y: float = clampf(float(s[1]), 1.0, 99.0)
			var j: int = 0
			while j < NODES.size() - 2 and y > float(NODES[j + 1]):
				j += 1
			var t: float = (y - float(NODES[j])) / (float(NODES[j + 1]) - float(NODES[j]))
			sw[j] += 1.0 - t
			sv[j] += (1.0 - t) * float(s[3])
			sw[j + 1] += t
			sv[j + 1] += t * float(s[3])
		var vals: Array = []
		for j in NODES.size():
			vals.append(sv[j] / sw[j] if sw[j] > 0.0 else 0.0)
		# a node with too few snaps (4th down in your own end: nobody goes for it) is filled in from the nearest well-sampled nodes
		var good: Array = []
		for j in NODES.size():
			if sw[j] >= MIN_WEIGHT:
				good.append(j)
		for j in NODES.size():
			if sw[j] >= MIN_WEIGHT or good.is_empty():
				continue
			var lo: int = -1
			var hi: int = -1
			for g in good:
				if g < j:
					lo = g
				elif g > j and hi < 0:
					hi = g
			if lo < 0:
				vals[j] = vals[hi]
			elif hi < 0:
				vals[j] = vals[lo]
			else:
				vals[j] = lerpf(float(vals[lo]), float(vals[hi]), float(NODES[j] - NODES[lo]) / float(NODES[hi] - NODES[lo]))
		# the distance adjustment: the residual against yards to go (capped at 20)
		var mx: float = 0.0
		for s in rows:
			mx += float(mini(int(s[2]), 20))
		mx /= float(maxi(rows.size(), 1))
		var cov: float = 0.0
		var vr: float = 0.0
		for s in rows:
			var y2: float = clampf(float(s[1]), 1.0, 99.0)
			var j2: int = 0
			while j2 < NODES.size() - 2 and y2 > float(NODES[j2 + 1]):
				j2 += 1
			var t2: float = (y2 - float(NODES[j2])) / (float(NODES[j2 + 1]) - float(NODES[j2]))
			var base: float = lerpf(float(vals[j2]), float(vals[j2 + 1]), t2)
			var x: float = float(mini(int(s[2]), 20)) - mx
			cov += (float(s[3]) - base) * x
			vr += x * x
		var k: float = -cov / vr if vr > 0.0 else 0.0
		var rv: Array = []
		for v in vals:
			rv.append(snappedf(float(v), 0.001))
		model["down"][str(down)] = {"v": rv, "k": snappedf(k, 0.0001), "ref": snappedf(mx, 0.01), "n": rows.size()}
		print("down %d: n=%d  k=%.4f  ref=%.1f  EP by yard line %s" % [down, rows.size(), k, mx, str(rv)])
	if write:
		var f := FileAccess.open("res://data/ep_model.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(model, "  ", false))
		f.close()
		print("written data/ep_model.json")
