extends SceneTree
## Schedule and standings rules: godot --headless --path . --script res://tools/standings_check.gd

var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var league: League = League.load_preset(DataLoader.preset_env())
	# schedules: valid for many seeds, deterministic, different for different seeds
	var bad: int = 0
	var streaks: int = 0
	for seed in 40:
		var s: LeagueSchedule = LeagueSchedule.generate(league, seed)
		if not s.validate(league).is_empty():
			bad += 1
		streaks += s._streak_cost()
	ok(bad == 0, "40 generated schedules are valid (%d bad)" % bad)
	print("average awkward spots per schedule (3 home/away in a row or a rematch in back-to-back weeks): %.2f" % (float(streaks) / 40.0))
	var a: LeagueSchedule = LeagueSchedule.generate(league, 5)
	var b: LeagueSchedule = LeagueSchedule.generate(league, 5)
	var c: LeagueSchedule = LeagueSchedule.generate(league, 6)
	ok(JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()), "same seed, same schedule")
	ok(JSON.stringify(a.to_dict()) != JSON.stringify(c.to_dict()), "another seed, another schedule")
	ok(a.week_count() == 15 and a.total_games() == league.team_count() * league.games_per_team() / 2, "15 weeks, full game count")
	var byes: Dictionary = {}
	for t in league.team_ids():
		byes[a.bye_week(t)] = true
		ok(a.games_for(t).size() == 14, "%s has 14 games" % t)
	ok(byes.size() >= 2 and not byes.has(0), "byes are spread over weeks")
	var back: LeagueSchedule = LeagueSchedule.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	ok(back.validate(league).is_empty(), "a saved schedule loads and is valid")

	# standings and tiebreakers
	var st := Standings.new(league.team_ids(), 2026, 3)
	# BAL and PIT both finish 1-0 against everyone else but split their games; BAL beats PIT head to head
	st.add_game(league, 1, "BAL", "PIT", 20, 10)
	st.add_game(league, 2, "PIT", "BAL", 30, 31)   # BAL wins again
	st.add_game(league, 3, "PIT", "CIN", 40, 0)
	st.add_game(league, 3, "BAL", "CLE", 21, 20)
	# BAL 3-0, PIT 1-2 -> BAL first
	var o: Array = st.order(["PIT", "BAL"])
	ok(o[0] == "BAL", "better record first")
	# a two-team tie on record: head to head decides even though the other has the better point difference
	var s2 := Standings.new(league.team_ids(), 2026, 3)
	s2.add_game(league, 1, "DAL", "NYG", 10, 9)     # DAL beats NYG
	s2.add_game(league, 2, "NYG", "WAS", 50, 0)     # NYG gets a big win
	s2.add_game(league, 3, "WAS", "DAL", 30, 3)     # DAL loses to WAS
	# DAL 1-1, NYG 1-1 (also WAS 1-1): three-way tie
	var o3: Array = s2.order(["DAL", "NYG", "WAS"])
	print("three-way tie order: ", o3)
	ok(o3.size() == 3, "three teams ordered")
	var s3 := Standings.new(league.team_ids(), 2026, 3)
	s3.add_game(league, 1, "DAL", "NYG", 10, 9)
	s3.add_game(league, 2, "NYG", "PHI", 50, 0)
	s3.add_game(league, 3, "PHI", "DAL", 30, 3)
	# DAL 1-1, NYG 1-1, PHI 1-1 but NFC conference all; use a 2-team tie instead:
	var s4 := Standings.new(league.team_ids(), 2026, 3)
	s4.add_game(league, 1, "DAL", "NYG", 10, 9)
	s4.add_game(league, 2, "DAL", "BAL", 0, 40)    # DAL 1-1, out-of-conference loss
	s4.add_game(league, 3, "NYG", "CIN", 50, 0)    # NYG 1-1, out-of-conference win but lost to DAL
	s4.add_game(league, 4, "NYG", "WAS", 30, 3)    # NYG 2-1 -> not tied; make a tie instead:
	var s5 := Standings.new(league.team_ids(), 2026, 3)
	s5.add_game(league, 1, "DAL", "NYG", 10, 9)
	s5.add_game(league, 2, "NYG", "CIN", 50, 0)
	s5.add_game(league, 3, "DAL", "BAL", 0, 40)
	var o5: Array = s5.order(["DAL", "NYG"])    # both 1-1: DAL won head to head
	ok(o5[0] == "DAL", "head to head breaks a two-team tie (point difference would pick NYG)")
	# no head to head: conference record, then point difference
	var s6 := Standings.new(league.team_ids(), 2026, 3)
	s6.add_game(league, 1, "DAL", "PHI", 10, 3)      # DAL conf win
	s6.add_game(league, 2, "WAS", "BAL", 10, 3)      # WAS non-conf win
	s6.add_game(league, 3, "DAL", "CIN", 3, 30)      # DAL non-conf loss  -> 1-1
	s6.add_game(league, 4, "WAS", "NYG", 3, 30)      # WAS conf loss      -> 1-1
	ok(s6.order(["WAS", "DAL"])[0] == "DAL", "conference record breaks the tie when they did not play each other")
	var s7 := Standings.new(league.team_ids(), 2026, 3)
	s7.add_game(league, 1, "BAL", "CIN", 30, 3)
	s7.add_game(league, 2, "PIT", "CLE", 21, 20)
	ok(s7.order(["PIT", "BAL"])[0] == "BAL", "point difference after the records, the conference record and head to head are equal")
	# coin: deterministic and seed dependent
	var c1 := Standings.new(league.team_ids(), 2026, 1)
	var c2 := Standings.new(league.team_ids(), 2026, 1)
	ok(c1.order(["BAL", "CIN", "PIT", "CLE"]) == c2.order(["BAL", "CIN", "PIT", "CLE"]), "the coin flip is repeatable")
	var firsts: Dictionary = {}
	for sd in 30:
		var cs := Standings.new(league.team_ids(), 2026, sd)
		firsts[cs.order(["BAL", "CIN", "PIT", "CLE"])[0]] = true
	ok(firsts.size() >= 3, "the coin flip is not always the same team (%d different winners)" % firsts.size())
	# seeds: two per conference
	var s8 := Standings.new(league.team_ids(), 2026, 3)
	s8.add_game(league, 1, "BAL", "CIN", 20, 10)
	s8.add_game(league, 2, "PHI", "DAL", 20, 10)
	s8.add_game(league, 3, "PIT", "CLE", 20, 10)
	ok(s8.seeds(league, "AFC", 2).size() == 2 and s8.seeds(league, "NFC", 2).size() == 2, "two seeds per conference")
	ok(["BAL", "PIT"].has(s8.seeds(league, "AFC", 2)[0]), "seed 1 is a team with a win")
	# a saved table loads
	var back2: Standings = Standings.from_dict(JSON.parse_string(JSON.stringify(s8.to_dict())))
	ok(back2.order(league.team_ids()) == s8.order(league.team_ids()), "a saved table orders the same after loading")
	ok(back2.record_text("BAL") == "1-0", "records survive a save")
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
