extends SceneTree
## Average coverage-rep win rate and grades by role (calibrates the coverage grade). godot --headless --path . --script res://tools/cov_rep_check.gd -- [games]
## Can every player be graded with his position's role (the same system as the human's grade)? Plays games with a "shadow" role on every
## non-quarterback starter, and reports the time cost and the grade distribution by position.
## godot --headless --path . --script res://tools/shadow_grade_check.gd -- [games, default 20]
func _group_of(slot: String) -> String:
	if slot in ["LT", "LG", "C", "RG", "RT"]:
		return "OL"
	if slot.begins_with("WR"):
		return "WR"
	if slot == "TE":
		return "TE"
	if slot == "RB":
		return "RB"
	if slot.begins_with("DE") or slot.begins_with("DT"):
		return "DL"
	if slot.begins_with("LB"):
		return "LB"
	if slot.begins_with("CB"):
		return "CB"
	if slot.begins_with("S_"):
		return "S"
	return ""


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 20
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var grades: Dictionary = {}
	var covs: Dictionary = {}
	var t_plain: int = 0
	var t_shadow: int = 0
	for mode in [0, 1]:
		var t0: int = Time.get_ticks_msec()
		for g in games:
			var u: Team = teams[ids[g % ids.size()]]
			var o: Team = teams[ids[(g + 1 + g / ids.size()) % ids.size()]]
			if u == o:
				o = teams[ids[(g + 2) % ids.size()]]
			var gs := GameState.new()
			gs.start(u, o, pb, {"seed": 5000 + g})
			var roles: Array = []
			if mode == 1:
				for t in [u, o]:
					for slot in t.players:
						var grp: String = _group_of(String(slot))
						if grp == "":
							continue
						var rl: PlayerRole = RoleRegistry.create(grp, t, String(slot))
						rl.strict_snaps = true
						roles.append(rl)
			var guard: int = 0
			while not gs.game_over and guard < 600:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				if mode == 1:
					for rl2 in roles:
						(rl2 as PlayerRole).sync_slot()
						(rl2 as PlayerRole).record(ctx, res)
				gs.apply_result(ctx, res)
			if mode == 1:
				for rl4 in roles:
					var tl: Dictionary = (rl4 as PlayerRole).tally
					if tl.has("cov_snaps") and int(tl["cov_snaps"]) > 0:
						var kk: String = String((rl4 as PlayerRole).group_label)
						var ac: Array = covs.get(kk, [0, 0, 0, 0.0])
						ac[0] += int(tl["cov_snaps"])
						ac[1] += int(tl["cov_wins"])
						ac[2] += int(tl["targets"])
						ac[3] += float(tl["cov_yards"])
						covs[kk] = ac
				for rl3 in roles:
					var gr: float = (rl3 as PlayerRole).grade()
					if gr >= 0.0:
						var key: String = String((rl3 as PlayerRole).group_label)
						if not grades.has(key):
							grades[key] = []
						(grades[key] as Array).append(gr)
		if mode == 0:
			t_plain = Time.get_ticks_msec() - t0
		else:
			t_shadow = Time.get_ticks_msec() - t0
	print("time per game: plain %d ms, with shadow roles %d ms (x%.1f)" % [t_plain / games, t_shadow / games, float(t_shadow) / float(maxi(t_plain, 1))])
	for kc in covs:
		var ac2: Array = covs[kc]
		print("%s: coverage snaps %d, rep win rate %.3f, target rate %.3f, yards per snap %.2f" % [kc, ac2[0], float(ac2[1]) / float(ac2[0]), float(ac2[2]) / float(ac2[0]), float(ac2[3]) / float(ac2[0])])
	for k in grades:
		var arr: Array = grades[k]
		arr.sort()
		var mean: float = 0.0
		for v in arr:
			mean += float(v)
		mean /= float(arr.size())
		var sd: float = 0.0
		for v2 in arr:
			sd += pow(float(v2) - mean, 2.0)
		sd = sqrt(sd / float(arr.size()))
		print("%-22s n %4d  mean %.1f  sd %.1f  p10 %.0f  p90 %.0f" % [k, arr.size(), mean, sd, arr[int(arr.size() * 0.1)], arr[int(arr.size() * 0.9)]])
	quit(0)
