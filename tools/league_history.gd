extends SceneTree
## Plays many seasons of the whole league (playoffs, awards, offseason, Hall of Fame votes) and reports what the history looks like.
##   godot --headless --path . --script res://tools/league_history.gd -- <seasons> <seed>

func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 12
	var seed: int = int(a[1]) if a.size() > 1 else 3
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "B", "name": "History Tester", "number": 50, "height_in": 74, "weight_lb": 240}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	var champs: Dictionary = {}
	var opoy: Dictionary = {}
	var dpoy: Dictionary = {}
	for yr in seasons:
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
		CareerSeason.preseason_step(st)
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st)
		var po: Dictionary = CareerPlayoffs.auto(st)
		var aw: Dictionary = CareerSeasonEnd.run(st)
		champs[po["champion"]] = int(champs.get(po["champion"], 0)) + 1
		var o: String = String(aw["winners"].get("OPOY", ""))
		var d: String = String(aw["winners"].get("DPOY", ""))
		opoy[o] = int(opoy.get(o, 0)) + 1
		dpoy[d] = int(dpoy.get(d, 0)) + 1
		print("%d: champions %s | OPOY %s (%s) | DPOY %s (%s) | OROY %s | DROY %s" % [int(st.season["year"]), po["champion"], (st.players[o] as PlayerRecord).name, (st.players[o] as PlayerRecord).position,
				(st.players[d] as PlayerRecord).name, (st.players[d] as PlayerRecord).position, (st.players[String(aw["winners"]["OROY"])] as PlayerRecord).name if aw["winners"].has("OROY") else "none", (st.players[String(aw["winners"]["DROY"])] as PlayerRecord).name if aw["winners"].has("DROY") else "none"])
		st.advance()
		var off: Dictionary = CareerOffseason.run(st, true)    # the test player never retires: the history is about the league
		if (off["inducted"] as Array).size() > 0:
			print("   Hall of Fame class: ", ", ".join(off["inducted"]))
		if bool(off["retired"]):
			print("   (the test player retired)")
			break
		st.advance()
		st.advance()
		st.advance()
	print("\n== Summary after %d seasons ==" % seasons)
	print("Championships: ", champs)
	var rep_o: int = 0
	for k in opoy:
		rep_o = maxi(rep_o, int(opoy[k]))
	print("OPOY: %d different winners in %d seasons (most wins by one player: %d); DPOY: %d different winners" % [opoy.size(), seasons, rep_o, dpoy.size()])
	var rows: Array = []
	var retired: int = 0
	for id in st.players:
		var r: PlayerRecord = st.players[id]
		if r.status == "retired" and r.retired_season > 0 and id != st.user_player_id:
			retired += 1
		var ev: Dictionary = HallOfFame.evaluate(r)
		if float(ev["score"]) > 0.0:
			rows.append([float(ev["score"]), id])
	rows.sort_custom(func(x, y): return x[0] > y[0])
	print("Retired players %d; Hall of Fame inducted so far: %d" % [retired, (st.hall["inducted"] as Array).size()])
	print("Highest Hall of Fame scores (line %s):" % str(HallOfFame.cfg()["induct_at"]))
	for i in mini(14, rows.size()):
		var r2: PlayerRecord = st.players[rows[i][1]]
		var ev2: Dictionary = HallOfFame.evaluate(r2)
		print("   %5.1f  %s (%s %s, %s, %d seasons here, peak %d) %s" % [rows[i][0], r2.name, r2.team_id, r2.position, r2.status, int(ev2["seasons"]), int(ev2["peak"]), str(ev2["parts"])])
	var dist: Array = [0, 0, 0, 0]
	for rr in rows:
		var sc: float = rr[0]
		dist[0 if sc >= 28.0 else (1 if sc >= 20.0 else (2 if sc >= 10.0 else 3))] += 1
	print("Players with any points: %d (>= 28: %d, 20-28: %d, 10-20: %d, under 10: %d)" % [rows.size(), dist[0], dist[1], dist[2], dist[3]])
	quit(0)
