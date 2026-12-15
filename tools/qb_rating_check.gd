extends SceneTree
## Does the QB game rating (GameRating.rate("QB")) follow how the quarterback played? Plays AI games, builds each starting QB's box score and
## EPA per dropback, and prints the rating's mean / spread, its correlation with passer rating, EPA per dropback and the team's points,
## and the mean rating by EPA bucket.
## godot --headless --path . --script res://tools/qb_rating_check.gd -- <games>
func _corr(x: Array, y: Array) -> float:
	var n: int = x.size()
	var mx: float = 0.0
	var my: float = 0.0
	for i in n:
		mx += float(x[i])
		my += float(y[i])
	mx /= n
	my /= n
	var sxy: float = 0.0
	var sxx: float = 0.0
	var syy: float = 0.0
	for i in n:
		sxy += (float(x[i]) - mx) * (float(y[i]) - my)
		sxx += (float(x[i]) - mx) * (float(x[i]) - mx)
		syy += (float(y[i]) - my) * (float(y[i]) - my)
	return sxy / sqrt(maxf(sxx * syy, 1e-9))


func _initialize() -> void:
	var games: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 200
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var R: Array = []
	var PR: Array = []
	var EPA: Array = []
	var PTS: Array = []
	var YPA: Array = []
	var CMP: Array = []
	var INTS: Array = []
	var SK: Array = []
	var rows: Array = []
	for g in games:
		var a: Team = teams[ids[g % ids.size()]]
		var b: Team = teams[ids[(g + 1 + g / ids.size()) % ids.size()]]
		var gs := GameState.new()
		gs.start(a, b, pb, {"seed": 7000 + g})
		var st: Dictionary = {}
		for t in [a, b]:
			st[t.id] = {"att": 0.0, "cmp": 0.0, "yds": 0.0, "td": 0.0, "ints": 0.0, "sacked": 0.0, "snaps": 0.0, "epa": 0.0, "db": 0.0}
		var guard: int = 0
		while not gs.game_over and guard < 700:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			var off: Team = gs.offense
			var was_conv: bool = gs.conv_team != null
			gs.apply_result(ctx, res)
			if ctx.kind != "scrimmage" or was_conv:
				continue
			var d: Dictionary = st[off.id]
			d["snaps"] += 1.0
			var o: String = res.outcome
			if o == "complete" or o == "incomplete" or o == "interception":
				d["att"] += 1.0
				d["db"] += 1.0
				d["epa"] += res.epa
				if o == "complete":
					d["cmp"] += 1.0
					d["yds"] += float(res.yards)
					if res.touchdown:
						d["td"] += 1.0
				elif o == "interception":
					d["ints"] += 1.0
			elif o == "sack" or (o == "fumble_lost" and String(ctx.off_call.get("type", "")) == "pass"):
				d["sacked"] += 1.0
				d["db"] += 1.0
				d["epa"] += res.epa
		for t in [a, b]:
			var d2: Dictionary = st[t.id]
			var r: float = GameRating.rate("QB", {"snaps": d2["snaps"], "pass_att": d2["att"], "pass_cmp": d2["cmp"], "pass_yds": d2["yds"], "pass_td": d2["td"], "ints": d2["ints"], "sacked": d2["sacked"]})
			if r < 0.0 or d2["db"] < 10.0:
				continue
			var att: float = d2["att"]
			var pr: float = (clampf((d2["cmp"] / att - 0.3) * 5.0, 0.0, 2.375) + clampf((d2["yds"] / att - 3.0) * 0.25, 0.0, 2.375) + clampf(d2["td"] / att * 20.0, 0.0, 2.375) + clampf(2.375 - d2["ints"] / att * 25.0, 0.0, 2.375)) / 6.0 * 100.0
			R.append(r)
			PR.append(pr)
			EPA.append(d2["epa"] / d2["db"])
			PTS.append(float(gs.score[t.id]))
			YPA.append(d2["yds"] / att)
			CMP.append(d2["cmp"] / att)
			INTS.append(d2["ints"])
			SK.append(d2["sacked"])
			print("ROW %.2f,%d,%d,%d,%d,%d,%d,%.4f,%d" % [r, int(d2["att"]), int(d2["cmp"]), int(d2["yds"]), int(d2["td"]), int(d2["ints"]), int(d2["sacked"]), d2["epa"] / d2["db"], int(gs.score[t.id])])
	var n: int = R.size()
	var m: float = 0.0
	for r in R:
		m += float(r)
	m /= n
	var v: float = 0.0
	for r in R:
		v += (float(r) - m) * (float(r) - m)
	print("QB games ", n, "  mean rating ", snappedf(m, 0.1), "  sd ", snappedf(sqrt(v / n), 0.1), "  min ", snappedf(R.min(), 0.1), "  max ", snappedf(R.max(), 0.1))
	print("corr with: passer rating ", snappedf(_corr(R, PR), 0.01), "  EPA/dropback ", snappedf(_corr(R, EPA), 0.01), "  points scored ", snappedf(_corr(R, PTS), 0.01), "  ypa ", snappedf(_corr(R, YPA), 0.01), "  comp% ", snappedf(_corr(R, CMP), 0.01), "  ints ", snappedf(_corr(R, INTS), 0.01), "  sacked ", snappedf(_corr(R, SK), 0.01))
	print("corr of EPA/dropback with: passer rating ", snappedf(_corr(EPA, PR), 0.01), "  points ", snappedf(_corr(EPA, PTS), 0.01))
	var edges: Array = [-9.0, -0.3, -0.15, -0.05, 0.05, 0.15, 0.3, 9.0]
	for i in range(edges.size() - 1):
		var s: float = 0.0
		var c: int = 0
		var pr_s: float = 0.0
		for k in n:
			var e: float = float(EPA[k])
			if e >= float(edges[i]) and e < float(edges[i + 1]):
				s += float(R[k])
				pr_s += float(PR[k])
				c += 1
		if c > 0:
			print("EPA/dropback [%+.2f, %+.2f)  games %3d  mean rating %.1f  mean passer rating %.0f" % [float(edges[i]), float(edges[i + 1]), c, s / c, pr_s / c])
	quit()
