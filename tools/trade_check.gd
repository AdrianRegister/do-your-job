extends SceneTree
## Several full 32-team seasons with the front offices trading: trades per season, prices, cap and roster health.
##   CAREER_PRESET=full godot --headless --path . --script res://tools/trade_check.gd -- <seasons> <seed>
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 2
	var seed: int = int(a[1]) if a.size() > 1 else 1
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "S", "slot": "S_F", "archetype": PlayerFactory.archetype_list("S")[0]["id"], "points": {}, "letter": "B", "name": "Trade Tester", "number": 12, "college": "Test State", "height_in": 72, "weight_lb": 205}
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
	var cluster: String = String(Practice.clusters("S")[0]["id"])
	for yr in seasons:
		var t0: int = Time.get_ticks_msec()
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", cluster)
		CareerSeason.preseason_step(st)
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st, ["technique", "install", "film"])
		var year: int = int(st.season["year"])
		_report(st, year, float(Time.get_ticks_msec() - t0) / 1000.0)
		CareerPlayoffs.auto(st)
		CareerSeasonEnd.run(st)
		st.advance()
		CareerOffseason.run(st)
		st.advance()
		st.advance()
		st.advance()
	quit(0)


func _report(st: CareerState, year: int, secs: float) -> void:
	var cap: int = Contracts.cap_k(year)
	var trades: Array = st.transactions.filter(func(t): return int(t["season"]) == year and String(t["kind"]) == "trade")
	var in_season: int = 0
	var weeks: Dictionary = {}
	for t in trades:
		if int(t["week"]) > 0:
			in_season += 1
			weeks[int(t["week"])] = int(weeks.get(int(t["week"]), 0)) + 1
	print("=== %d: %d trades (%d in season by week %s, %d offseason)  [%.0f s]" % [year, trades.size(), in_season, str(weeks), trades.size() - in_season, secs])
	var over: int = 0
	var lo: float = 9.0
	var hi: float = 0.0
	var sizes: Dictionary = {}
	for tid in st.rosters:
		var share: float = float(Contracts.payroll_k(st, tid)) / float(cap)
		over += 1 if share > 1.0 else 0
		lo = minf(lo, share)
		hi = maxf(hi, share)
		var n: int = (st.rosters[tid] as TeamRoster).active_ids.size()
		sizes[n] = int(sizes.get(n, 0)) + 1
	print("   payroll share %.2f..%.2f, teams over the cap %d, active roster sizes %s" % [lo, hi, over, str(sizes)])
	var shown: int = 0
	for t2 in trades:
		if shown < 14:
			print("   - wk%d %s" % [int(t2["week"]), String(t2["text"])])
			shown += 1
	var held: Dictionary = {}
	for p in st.picks:
		var k: int = 0
		held[String(p["owner"])] = int(held.get(String(p["owner"]), 0)) + 1
	var vals: Array = held.values()
	vals.sort()
	print("   picks %d on the books; per team min %d max %d" % [st.picks.size(), vals[0], vals[-1]])
	var gm_new: int = 0
	for tid2 in st.gms:
		gm_new += 0 if bool(st.gms[tid2].get("real", false)) else 1
	print("   generated (replacement) GMs so far: %d" % gm_new)
	if st.settings.has("trade_notice"):
		print("   user notice: %s | %s | %s" % [st.settings["trade_notice"]["text"], st.settings["trade_notice"]["price"], st.settings["trade_notice"]["contract"]])
