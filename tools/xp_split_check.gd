extends SceneTree
## Where the user's experience comes from: practice blocks versus games, season by season, and the growth factor it buys
## next to an AI player of the same depth-chart tier (CareerProgression.auto_xp_by_tier).
##   godot --headless --path . --script res://tools/xp_split_check.gd -- <position> <letter> <seasons> <seed> [plan]
## plan: "typical" (technique, install, film: the career_sim plan) or "hard" (scout team every block).


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var pos: String = a[0] if a.size() > 0 else "RB"
	var letter: String = a[1] if a.size() > 1 else "B"
	var seasons: int = int(a[2]) if a.size() > 2 else 2
	var seed_v: int = int(a[3]) if a.size() > 3 else 1
	var plan_id: String = a[4] if a.size() > 4 else "typical"
	_run(pos, letter, seasons, seed_v, plan_id)
	quit(0)


func _run(pos: String, letter: String, seasons: int, seed_v: int, plan_id: String) -> void:
	var plan: Array = ["scout_team"] if plan_id == "hard" else ["technique", "install", "film"]
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed_v)
	var archs: Array = PlayerFactory.archetype_list(pos)
	var slots: Array = PlayerFactory.slots_for(pos)
	var req: Dictionary = {"position": pos, "slot": String(slots[0]), "archetype": String(archs[0]["id"]), "points": {}, "letter": letter,
			"name": "Xp Test", "number": 22, "college": "Test State", "height_in": 72, "weight_lb": 220}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "interviews"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	var cluster: String = String(Practice.clusters(pos)[0]["id"])
	var tiers: Dictionary = CareerProgression.data()["auto_xp_by_tier"]
	for yr in seasons:
		CareerSeason.begin(st)
		var o0: float = CareerProgression.overall(rec)
		for i in 7:
			CareerSeason.offseason_block(st, String(plan[i % plan.size()]) if plan_id == "hard" else ("install" if i < 3 else "technique"), cluster)
		CareerSeason.preseason_step(st)
		var path: String = ""
		var tier_count: Dictionary = {}
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st, plan)
			path += String(rec.squad_tier).substr(0, 1).to_upper()
			tier_count[rec.squad_tier] = int(tier_count.get(rec.squad_tier, 0)) + 1
		CareerPlayoffs.auto(st)
		var snaps: int = 0
		var games: int = 0
		for r in st.season["results"]:
			if int(r["snaps"]) > 0:
				snaps += int(r["snaps"])
				games += 1
		var bank: float = rec.xp_bank
		var gxp: float = float(Practice.prep_of(rec).get("game_xp", 0.0))
		var main_tier: String = rec.squad_tier
		var best: int = -1
		for t in tier_count:
			if int(tier_count[t]) > best:
				best = int(tier_count[t])
				main_tier = String(t)
		var ai_bank: float = float(tiers.get(main_tier, 450.0))
		CareerSeasonEnd.run(st)
		st.advance()
		var off: Dictionary = CareerOffseason.run(st)
		print("XPSPLIT %s %s %s seed %d season %d age %d | %s | tier %s | games %d snaps %d (%.0f a game) | practice %.0f games %.0f (%.0f%%) bank %.0f | factor %.3f vs AI %s %.3f | ovr %.1f -> %.1f" % [
				pos, letter, plan_id, seed_v, yr + 1, int(off.get("age", rec.age)) - 1, path, main_tier, games, snaps, float(snaps) / maxf(1.0, float(games)),
				bank - gxp, gxp, 100.0 * gxp / maxf(1.0, bank), bank, CareerProgression.xp_factor(bank), main_tier, CareerProgression.xp_factor(ai_bank),
				o0, float(off.get("after", 0.0))])
		if bool(off.get("retired", false)):
			break
		st.advance()
		st.advance()
		st.advance()
