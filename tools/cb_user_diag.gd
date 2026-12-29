extends SceneTree
## The user's corner in three game paths, same rosters and opponents:
##   sim   - the league's plain sim (he is an AI corner)
##   user  - the user's own game path, bot with default choices (target-avoidance meter live)
##   flat  - the user's path with the target-avoidance meter held at 0
## Prints his coverage line in each. Never saves.
##   godot --headless --path . --script res://tools/cb_user_diag.gd -- <slot> <games per path>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var slot: String = a[0] if a.size() > 0 else "career_1"
	var n: int = int(a[1]) if a.size() > 1 else 40
	var res: Dictionary = CareerSave.load_slot(slot)
	var st: CareerState = res["state"]
	var user: PlayerRecord = st.user_player()
	user.injury = {}
	user.weeks_out = 0.0
	var uid: String = user.id
	var team: String = user.team_id
	(st.rosters[team] as TeamRoster).auto_depth(st.players)
	var pb: Playbook = CareerSeason.pb()
	var opps: Array = []
	for t in st.rosters:
		if t != team:
			opps.append(t)
	var tot: Dictionary = {"sim": {}, "user": {}, "flat": {}}
	var avoid_sum: float = 0.0
	var avoid_n: int = 0
	for i in n:
		var opp: String = opps[(i * 7) % opps.size()]
		var is_home: bool = i % 2 == 0
		var h: String = team if is_home else opp
		var aw: String = opp if is_home else team
		var r: Dictionary = GameRunner.play(st.players, st.rosters[h], st.rosters[aw], pb, 5000 + i, false)
		_add(tot["sim"], (r["lines"] as Dictionary).get(uid, {}))
		for mode in ["user", "flat"]:
			var setup: Dictionary = CareerSeason.prepare_user_game(st, 1 + (i % 17), {"home": h, "away": aw, "opp": opp, "is_home": is_home})
			if setup.has("bye"):
				print("bye/inactive: ", setup)
				quit(1)
				return
			var gs: GameState = setup["gs"]
			var guard: int = 0
			while not gs.game_over and guard < 900:
				guard += 1
				if mode == "flat":
					gs.flavor = 0.0
				var ctx: PlayContext = gs.prepare_play()
				if mode == "user":
					avoid_sum += gs.flavor
					avoid_n += 1
				var pr: PlayResult = gs.execute(ctx)
				gs.apply_result(ctx, pr)
			var led: GameLedger = setup["ledger"]
			led.absorb_box(gs)
			_add(tot[mode], led.lines.get(uid, {}))
	print("%s  (%d games a path)" % [user.full_name if "full_name" in user else uid, n])
	for mode in ["sim", "user", "flat"]:
		var t: Dictionary = tot[mode]
		var tg: float = maxf(1.0, float(t.get("cov_tgt", 0)))
		var sn: float = maxf(1.0, float(t.get("snaps_def", 0)))
		var dr: float = maxf(1.0, float(t.get("d_route", 0)))
		print("%-5s snaps %5d  tgt %4d  tgt/100 snaps %5.1f  tgt/route %.3f  cmp%% %5.1f  yds/tgt %5.2f  int %2d  pd %3d  route win %5.1f%%  yac won %d/%d" % [mode,
				int(sn), int(tg), 100.0 * tg / sn, tg / dr, 100.0 * float(t.get("cov_rec", 0)) / tg, float(t.get("cov_yds", 0)) / tg,
				int(t.get("cov_int", 0)), int(t.get("cov_pd", 0)), 100.0 * float(t.get("d_route_w", 0)) / dr, int(t.get("d_yac_w", 0)), int(t.get("d_yac", 0))])
	print("mean target-avoidance meter in the user path: %+.2f" % (avoid_sum / maxf(1.0, float(avoid_n))))
	quit(0)


func _add(into: Dictionary, line: Dictionary) -> void:
	for k in line:
		if typeof(line[k]) == TYPE_FLOAT or typeof(line[k]) == TYPE_INT:
			into[k] = float(into.get(k, 0.0)) + float(line[k])
