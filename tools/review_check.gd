extends SceneTree
## Coaching carousel Phase 4: the end-of-season reviews. Plays full league seasons and reports, each season, the spread of the scores,
## how they line up with the raw measures, the best and worst jobs (HC, OC, DC, ST, GM), the GMs fired on the new rule (and why), and how
## many head coaches and GMs sit on a hot seat.
##   CAREER_SLOT=zz_rev PRESET=full godot --headless --path . --script res://tools/review_check.gd -- <seasons> <seed>

var fails: int = 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: " + what)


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
	return c / sqrt(maxf(va * vb, 1e-12))


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 4
	var seed: int = int(a[1]) if a.size() > 1 else 11
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "B", "name": "Review Tester", "number": 50, "height_in": 74, "weight_lb": 240}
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
	var fired_total: int = 0
	for yr in seasons:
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
		var year: int = int(st.season["year"])
		var rows: Dictionary = st.reviews.get(str(year), {})
		_check(rows.size() == st.rosters.size(), "a review for every team (%d)" % rows.size())
		var cols: Dictionary = {"team": [], "wins_over": [], "win_pct": [], "gm": [], "off": [], "over_off_epa": [], "st": [], "st_epa": []}
		for tid in rows:
			var r: Dictionary = rows[tid]
			cols["team"].append(float(r["scores"]["team"]))
			cols["wins_over"].append(float(r["wins_over"]))
			cols["win_pct"].append(float(r["win_pct"]))
			cols["gm"].append(float(r["scores"]["gm"]))
			cols["off"].append(float(r["scores"]["off"]))
			cols["over_off_epa"].append(float(r["over_off_epa"]))
			cols["st"].append(float(r["scores"]["st"]))
			cols["st_epa"].append(float(r["st_epa"]))
		print("== %d: r(team score, wins over expected) %.2f, r(team score, win pct) %.2f, r(GM score, win pct) %.2f, r(off score, off EPA over) %.2f, r(ST, ST EPA) %.2f" % [year,
				_corr(cols["team"], cols["wins_over"]), _corr(cols["team"], cols["win_pct"]), _corr(cols["gm"], cols["win_pct"]), _corr(cols["off"], cols["over_off_epa"]), _corr(cols["st"], cols["st_epa"])])
		var order: Array = rows.keys()
		order.sort_custom(func(x, y): return float(rows[x]["scores"]["team"]) > float(rows[y]["scores"]["team"]))
		for k in [0, 1, order.size() - 2, order.size() - 1]:
			var t: String = order[k]
			var rr: Dictionary = rows[t]
			print("   %s HC %s: %.1f wins vs %.1f expected, DVOA over %+.1f, EPA over %+.3f -> team %+.2f | off %+.2f def %+.2f st %+.2f | GM (%s) %+.2f" % [t, CoachingStaff.in_slot(st, t, "hc")["name"],
					float(rr["wins"]), float(rr["exp_wins"]), float(rr["over_dvoa"]), float(rr["over_epa"]), float(rr["scores"]["team"]), float(rr["scores"]["off"]), float(rr["scores"]["def"]),
					float(rr["scores"]["st"]), String(rr["mode"]), float(rr["scores"]["gm"])])
		var seats: Dictionary = {}
		for tid2 in st.rosters:
			var hc: Dictionary = CoachingStaff.in_slot(st, String(tid2), "hc")
			var lab: String = PerformanceReview.security(PerformanceReview.coach_standing(hc))
			seats["HC " + lab] = int(seats.get("HC " + lab, 0)) + 1
			var gl: String = PerformanceReview.security(PerformanceReview.gm_standing(st.gms[tid2]))
			seats["GM " + gl] = int(seats.get("GM " + gl, 0)) + 1
		print("   job security: %s" % str(seats))
		st.advance()
		var log0: int = st.log.size()
		var off: Dictionary = CareerOffseason.run(st, true)
		for i2 in range(log0, st.log.size()):
			var ln: String = String(st.log[i2].get("text", ""))
			if ln.contains("fire general manager"):
				print("   " + ln)
				fired_total += 1
		if bool(off["retired"]):
			break
		st.advance()
		st.advance()
		st.advance()
	print("GMs fired: %d in %d offseasons" % [fired_total, seasons])
	var d: Dictionary = JSON.parse_string(JSON.stringify(st.to_dict()))
	var back: CareerState = CareerState.from_dict(d)
	_check(back.reviews.size() == st.reviews.size() and (back.gms["KC"].get("reviews", []) as Array).size() == (st.gms["KC"].get("reviews", []) as Array).size(), "reviews survive a save")
	print("FAILS: %d" % fails)
	quit(0 if fails == 0 else 1)
