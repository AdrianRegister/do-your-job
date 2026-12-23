extends SceneTree
## Coaching carousel Phase 1: the GMs' windows. Plays full league seasons and reports, each offseason, how many teams are in each window,
## how many changed, and whether the window shows in what the front offices do: the strength and age of the teams in it, the rookies they
## drafted (now against their ceiling), the free agents they signed (age) and the trades they made as buyers.
##   CAREER_SLOT=zz_gmw PRESET=full godot --headless --path . --script res://tools/gm_window_check.gd -- <seasons> <seed>

const MODES: Array = ["win_now", "balanced", "rebuild"]


func _mean(a: Array) -> float:
	var m: float = 0.0
	for v in a:
		m += float(v)
	return m / float(maxi(a.size(), 1))


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 6
	var seed: int = int(a[1]) if a.size() > 1 else 11
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "B", "name": "Window Tester", "number": 50, "height_in": 74, "weight_lb": 240}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	_report(st, "setup", {})
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	var total_changes: int = 0
	var trade_by_mode: Dictionary = {}
	for yr in seasons:
		var prev: Dictionary = GeneralManager.modes(st)
		var tx0: int = st.transactions.size()
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
		CareerSeason.preseason_step(st)
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st)
		CareerPlayoffs.auto(st)
		CareerSeasonEnd.run(st)
		st.advance()
		var off: Dictionary = CareerOffseason.run(st, true)
		var now: Dictionary = GeneralManager.modes(st)
		var changes: int = 0
		for t in now:
			if String(prev.get(t, "")) != String(now[t]):
				changes += 1
		total_changes += changes
		for i in range(tx0, st.transactions.size()):
			var tr: Dictionary = st.transactions[i]
			if String(tr.get("kind", "")) == "trade":
				var bm: String = String(prev.get(String(tr["a"]), "?"))     # (the in-season trades follow the window of that season)
				trade_by_mode[bm] = int(trade_by_mode.get(bm, 0)) + 1
		_report(st, "%d (%d) changes %d" % [yr + 1, st.calendar.year(), changes], prev)
		if bool(off["retired"]):
			print("(the test player retired)")
			break
		st.advance()
		st.advance()
		st.advance()
	var per_team: Dictionary = {}
	for m in MODES:
		var n: int = 0
		for t2 in st.gms:
			n += int(GeneralManager.window_seasons(st.gms[t2])[m])
		per_team[m] = n
	print("window changes in all: %d over %d seasons (%.1f a season)" % [total_changes, seasons, float(total_changes) / float(maxi(seasons, 1))])
	print("trades by the buyer's window: %s" % str(trade_by_mode))
	print("team-seasons by window (current GMs): %s" % str(per_team))
	print("BUF windows: %s" % str(st.gms["BUF"].get("windows", [])))
	for cid in st.coaches:
		var c: Dictionary = st.coaches[cid]
		if ["Ben Johnson", "Vic Fangio"].has(String(c["name"])):
			print("%s: age %d, rating %.1f, history %s; engine sees %s" % [c["name"], int(c["age"]), CoachingStaff.rating(c), str(c["history"]), str(st.rosters[String(c["team"])].coordinators.get(CoachingStaff.slots_of(st, cid).back(), {}))])
	print("done")
	quit(0)


## One line per window: teams, strength rank, starters' age, this year's rookies (overall / ceiling), free agents signed this year (age).
func _report(st: CareerState, label: String, _prev: Dictionary) -> void:
	var ranks: Dictionary = TradeEngine.strength_ranks(st)
	var year: int = st.calendar.year()
	var rows: Dictionary = {}
	for m in MODES:
		rows[m] = {"n": 0, "rank": [], "age": [], "rk_ovr": [], "rk_ceil": [], "fa_age": [], "score": []}
	for tid in st.rosters:
		var g: Dictionary = st.gms[tid]
		var m2: String = GeneralManager.mode(g)
		var row: Dictionary = rows[m2]
		row["n"] = int(row["n"]) + 1
		(row["rank"] as Array).append(int(ranks[tid]))
		var ws: Dictionary = GeneralManager.window_score(st, String(tid), ranks)
		(row["age"] as Array).append(float(ws["avg_age"]))
		(row["score"] as Array).append(float(ws["score"]))
		var r: TeamRoster = st.rosters[tid]
		for id in r.active_ids + r.practice_ids:
			var p: PlayerRecord = st.players[id]
			if int(p.draft.get("season", 0)) == year and not bool(p.draft.get("undrafted", true)) and int(p.draft.get("round", 9)) <= 3:
				(row["rk_ovr"] as Array).append(CareerProgression.overall(p))
				(row["rk_ceil"] as Array).append(float(p.potential.get("ceiling", 0)))
			if int(p.contract.get("signed", 0)) == year and String(p.contract.get("level", "")) == "veteran":      # (a free agent or a re-signing)
				(row["fa_age"] as Array).append(p.age)
	var parts: Array = []
	for m3 in MODES:
		var rw: Dictionary = rows[m3]
		parts.append("%s %2d: rank %4.1f, age %.1f, score %+.2f, R1-3 rookies %.1f/%.1f (%d), vet deals age %.1f (%d)" % [m3, int(rw["n"]), _mean(rw["rank"]), _mean(rw["age"]), _mean(rw["score"]),
				_mean(rw["rk_ovr"]), _mean(rw["rk_ceil"]), (rw["rk_ovr"] as Array).size(), _mean(rw["fa_age"]), (rw["fa_age"] as Array).size()])
	print("%s | %s" % [label, " | ".join(parts)])
