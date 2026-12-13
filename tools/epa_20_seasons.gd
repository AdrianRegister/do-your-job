extends SceneTree
## Plays many full league seasons (offseasons included: draft, progression, free agency, trades) and reports, season by season, whether EPA, DVOA and the
## roster-expected model stay consistent, with the slopes recalibrated before every game week from the season's own rows.
##   CAREER_SLOT=zz_e20 PRESET=full godot --headless --path . --script res://tools/epa_20_seasons.gd -- <seasons> <seed>
func _corr(a: Array, b: Array) -> float:
	var n: float = float(a.size())
	var ma: float = 0.0
	var mb: float = 0.0
	for i in a.size():
		ma += float(a[i])
		mb += float(b[i])
	ma /= n
	mb /= n
	var c: float = 0.0
	var va: float = 0.0
	var vb: float = 0.0
	for i in a.size():
		c += (float(a[i]) - ma) * (float(b[i]) - mb)
		va += pow(float(a[i]) - ma, 2.0)
		vb += pow(float(b[i]) - mb, 2.0)
	return c / sqrt(va * vb)


func _sd(a: Array) -> float:
	var m: float = 0.0
	for v in a:
		m += float(v)
	m /= float(a.size())
	var s: float = 0.0
	for v2 in a:
		s += (float(v2) - m) * (float(v2) - m)
	return sqrt(s / float(a.size()))


func _mean(a: Array) -> float:
	var m: float = 0.0
	for v in a:
		m += float(v)
	return m / float(maxi(a.size(), 1))


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 20
	var seed: int = int(a[1]) if a.size() > 1 else 11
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
	var orig: Dictionary = {}
	for tgt in RosterExpect.TARGETS:
		orig[tgt] = RosterExpect.model()[tgt]["slope"]
	print("season | rows | pass/rush/all EPA | DVOA lvl, mean off, sd total | EPA sd off/def | roster: r(exp,act) recal vs fixed, over sd | ppg | rating mean off_pass/def_pass | slope off_pass/def_pass (orig %.4f/%.4f) | sec" % [float(orig["off_epa"][0]), float(orig["def_epa"][0])])
	for yr in seasons:
		var t0: int = Time.get_ticks_msec()
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
		CareerSeason.preseason_step(st)
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st)
		RosterExpect.refresh(st)      # (the last week's results too)
		var rows: Array = st.season.get("team_games", [])
		var np: float = 0.0
		var ep: float = 0.0
		var nr: float = 0.0
		var er: float = 0.0
		var pts: float = 0.0
		for r in rows:
			np += float(r["n_pass"])
			ep += float(r["epa_pass"])
			nr += float(r["n_rush"])
			er += float(r["epa_rush"])
		var epa: Dictionary = CareerSeason.epa_table(st)
		var dv: Dictionary = CareerSeason.dvoa_table(st)
		var s: Standings = CareerSeason.standings(st)
		for tid in s.teams:
			pts += float(s.teams[tid]["pf"])
		var ngames: float = float(s.games.size())
		var ratings: Dictionary = RosterExpect.team_ratings(st)
		var tab_re: Dictionary = RosterExpect.season_table(st)
		var tab_fx: Dictionary = RosterExpect.table(ratings, epa, dv, s.teams)       # the shipped slopes, never recalibrated
		var ex: Array = []
		var ac: Array = []
		var exf: Array = []
		var ov: Array = []
		var tot: Array = []
		var off_all: Array = []
		var def_all: Array = []
		var offr: Array = []
		var op: Array = []
		var dp: Array = []
		for tid2 in tab_re:
			ex.append(tab_re[tid2]["exp_net"])
			ac.append(tab_re[tid2]["act_net"])
			exf.append(tab_fx[tid2]["exp_net"])
			ov.append(tab_re[tid2]["over"])
			tot.append(dv[tid2]["total"])
			off_all.append(epa[tid2]["off_all"])
			def_all.append(epa[tid2]["def_all"])
			offr.append(dv[tid2]["off_raw"])
			op.append(ratings[tid2]["off_pass"])
			dp.append(ratings[tid2]["def_pass"])
		var sl: Dictionary = RosterExpect.current_slopes(st)
		print("%2d (%d) | %d | %+.3f / %+.3f / %+.3f | %.2f, %+.2f%%, %.1f | %.3f / %.3f | %.3f vs %.3f, %.3f | %.1f | %.1f / %.1f | %.4f / %.4f | %d s" % [yr + 1, int(st.season["year"]), rows.size(), ep / np, er / nr, (ep + er) / (np + nr),
				float(dv[dv.keys()[0]]["level"]), _mean(offr), _sd(tot), _sd(off_all), _sd(def_all), _corr(ex, ac), _corr(exf, ac), _sd(ov), pts / ngames / 2.0, _mean(op), _mean(dp),
				float(sl["off_epa"][0]), float(sl["def_epa"][0]), (Time.get_ticks_msec() - t0) / 1000])
		var po: Dictionary = CareerPlayoffs.auto(st)
		CareerSeasonEnd.run(st)
		st.advance()
		var off: Dictionary = CareerOffseason.run(st, true)
		if bool(off["retired"]):
			print("(the test player retired)")
			break
		st.advance()
		st.advance()
		st.advance()
	print("done")
	quit(0)
