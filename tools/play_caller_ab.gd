extends SceneTree
## Coaching carousel Phase 3: what the head coach as play-caller changes. Plays the same games twice: A with every side called by its
## coordinator, B with the head coach calling his side when he is the better play-caller. Prints the league's scoring in both, and the
## point margin of the teams whose head coach calls a side (B minus A).
##   PRESET=full godot --headless --path . --script res://tools/play_caller_ab.gd -- <seasons>


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 2
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 5)
	st.advance()
	CareerSetup.start_league(st)
	var pb: Playbook = Playbook.from_file()
	var hc_off: Dictionary = {}
	var hc_def: Dictionary = {}
	for tid in st.rosters:
		hc_off[tid] = String(CoachingStaff.play_caller(st, String(tid), "offense")["title"]) == "HC" and not (CoachingStaff.play_caller(st, String(tid), "offense")["coordinator"] as Dictionary).is_empty()
		hc_def[tid] = String(CoachingStaff.play_caller(st, String(tid), "defense")["title"]) == "HC" and not (CoachingStaff.play_caller(st, String(tid), "defense")["coordinator"] as Dictionary).is_empty()
	var res: Dictionary = {}
	for mode in ["A", "B"]:
		for tid2 in st.rosters:
			var r: TeamRoster = st.rosters[tid2]
			r.calls = {}
			if mode == "A":
				if r.staff.has("oc"):
					r.calls["offense"] = String(r.staff["oc"])
				if r.staff.has("dc"):
					r.calls["defense"] = String(r.staff["dc"])
			CoachingStaff.sync(st, String(tid2))
		var pts: Dictionary = {}
		var total: float = 0.0
		var games: int = 0
		for s in seasons:
			var sched: LeagueSchedule = LeagueSchedule.generate(st.league, 7 + s)
			for w in sched.weeks:
				var jobs: Array = []
				for g in w["games"]:
					jobs.append({"book": st.players, "home": st.rosters[g["home"]], "away": st.rosters[g["away"]], "pb": pb, "seed": int(w["week"]) * 977 + String(g["home"]).hash() % 9973 + 1 + s * 31})
				for gr in GameRunner.play_many(jobs, 6):
					var h: String = String(gr["home"])
					var aw: String = String(gr["away"])
					for side in [[h, int(gr["home_score"]), int(gr["away_score"])], [aw, int(gr["away_score"]), int(gr["home_score"])]]:
						var row: Array = pts.get(side[0], [0, 0, 0])
						pts[side[0]] = [int(row[0]) + 1, int(row[1]) + int(side[1]), int(row[2]) + int(side[2])]
					total += float(gr["home_score"]) + float(gr["away_score"])
					games += 1
		res[mode] = {"pts": pts, "ppg": total / float(maxi(games, 1)) / 2.0, "games": games}
	print("league points per team-game: A (coordinators) %.2f, B (head coaches call when better) %.2f, %d games each" % [float(res["A"]["ppg"]), float(res["B"]["ppg"]), int(res["A"]["games"])])
	for grp in [["HC calls the offense", hc_off], ["HC calls the defense", hc_def]]:
		var d_for: float = 0.0
		var d_against: float = 0.0
		var n: int = 0
		for tid3 in grp[1]:
			if not bool(grp[1][tid3]):
				continue
			var ra: Array = res["A"]["pts"][tid3]
			var rb: Array = res["B"]["pts"][tid3]
			d_for += float(rb[1]) / float(rb[0]) - float(ra[1]) / float(ra[0])
			d_against += float(rb[2]) / float(rb[0]) - float(ra[2]) / float(ra[0])
			n += 1
		print("%s (%d teams): points for %+.2f, against %+.2f a game (B minus A)" % [grp[0], n, d_for / maxf(n, 1), d_against / maxf(n, 1)])
	quit(0)
