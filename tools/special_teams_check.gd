extends SceneTree
## Special teams: the kicking game against NFL-like averages, plus the roster side (a K, P, LS and two returners on every depth chart).
##   godot --headless --path . --script res://tools/special_teams_check.gd -- <games>
## Plays league games (GameRunner, real rosters) and prints field goal % by range, extra points, punts (gross, net, inside 20, touchbacks),
## kickoffs (touchback rate, average start) and returns.

var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(a[0]) if a.size() > 0 else 60
	var league: League = League.load_preset(DataLoader.preset_env())
	var book: Dictionary = {}
	var rosters: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
		for job in ["K", "P", "LS", "KR", "PR"]:
			ok(r.specials.has(job) and book.has(String(r.specials.get(job, ""))), "%s has a %s" % [tid, job])
		var t: Team = r.build_engine_team(book)
		ok(t.kicker != null and t.punter != null and t.long_snapper != null and t.kick_returner != null and t.punt_returner != null, "%s engine team has its specialists" % tid)
		ok(r.validate_depth(book).is_empty(), "%s depth chart still valid" % tid)
		ok(t.st_name != "" and t.st_name != "Special Teams Coordinator" and t.st_calling >= 40.0 and t.st_calling <= 99.0 and t.st_adapt >= 40.0 and t.st_adapt <= 99.0, "%s has a real special teams coordinator (%s %d/%d)" % [tid, t.st_name, roundi(t.st_calling), roundi(t.st_adapt)])
		var d_old: Dictionary = r.to_dict()
		(d_old["coordinators"] as Dictionary).erase("st")
		var r_old: TeamRoster = TeamRoster.from_dict(d_old)
		ok(String((r_old.coordinators.get("st", {}) as Dictionary).get("name", "")) == t.st_name, "%s: a save from before the coordinators gets him from the shipped data" % tid)
		for job3 in ["KR", "PR"]:
			var rr: PlayerRecord = book[String(r.specials[job3])]
			ok(not r.depth.values().has(rr.id), "%s: the %s (%s) is not one of the 22 starters" % [tid, job3, rr.name])
		for gk in ["G1", "G2"]:
			ok(r.specials.has(gk) and not r.depth.values().has(String(r.specials[gk])), "%s: gunner %s is a role player or backup" % [tid, gk])
		ok(r.st_unit(book)["ids"].size() >= 10, "%s has a special teams unit" % tid)
	if rosters.has("SEA") and rosters.has("LAR"):       # (the full 32-team preset: PRESET=full)
		var sea: Team = (rosters["SEA"] as TeamRoster).build_engine_team(book)
		var lar: Team = (rosters["LAR"] as TeamRoster).build_engine_team(book)
		ok(sea.coord_edge() > 0.7 and lar.coord_edge() < -0.6, "the Seahawks coordinator is elite (%.2f), the Rams one neglected (%.2f)" % [sea.coord_edge(), lar.coord_edge()])
	var ids: Array = rosters.keys()
	ids.sort()
	var pb: Playbook = Playbook.from_file()
	var tot: Dictionary = {}
	var points: float = 0.0
	var scores: Array = []
	for g in games:
		var h: TeamRoster = rosters[ids[g % ids.size()]]
		var aw: TeamRoster = rosters[ids[(g * 7 + 3) % ids.size()]]
		if h == aw:
			aw = rosters[ids[(g * 7 + 4) % ids.size()]]
		var res: Dictionary = GameRunner.play(book, h, aw, pb, 1000 + g, false, 810, true, false)
		points += float(res["home_score"]) + float(res["away_score"])
		for uid in res["lines"]:
			var d: Dictionary = res["lines"][uid]
			for k in ["fga", "fgm", "fga_50", "fgm_50", "fg_blocked", "xpa", "xpm", "punts", "punt_yds", "punt_net", "punt_in20", "punt_tb", "punt_blocked", "ko", "ko_tb", "ko_yds", "kr", "kr_yds", "kr_td", "pr", "pr_yds", "pr_fc", "onside", "onside_won", "pr_td", "fumbles", "punt_rough", "fakes", "fakes_good"]:
				tot[k] = float(tot.get(k, 0.0)) + float(d.get(k, 0.0))
	var gm: float = float(games)
	print("games %d, points per game (both teams) %.1f" % [games, points / gm])
	var fga: float = float(tot.get("fga", 0.0))
	print("FG: %.1f attempts/game (both teams), %.1f%% made; 50+: %.2f/game, %.1f%% made; blocked %.2f/game" % [fga / gm, 100.0 * float(tot.get("fgm", 0.0)) / maxf(fga, 1.0), float(tot.get("fga_50", 0.0)) / gm, 100.0 * float(tot.get("fgm_50", 0.0)) / maxf(float(tot.get("fga_50", 0.0)), 1.0), float(tot.get("fg_blocked", 0.0)) / gm])
	print("XP: %.1f attempts/game, %.1f%% made" % [float(tot.get("xpa", 0.0)) / gm, 100.0 * float(tot.get("xpm", 0.0)) / maxf(float(tot.get("xpa", 0.0)), 1.0)])
	var punts: float = float(tot.get("punts", 0.0))
	var pk: float = maxf(punts - float(tot.get("punt_blocked", 0.0)), 1.0)
	print("Punts: %.1f/game, gross %.1f, net %.1f, inside-20 %.0f%%, touchbacks %.0f%%, blocked %.2f/game" % [punts / gm, float(tot.get("punt_yds", 0.0)) / pk, float(tot.get("punt_net", 0.0)) / pk, 100.0 * float(tot.get("punt_in20", 0.0)) / pk, 100.0 * float(tot.get("punt_tb", 0.0)) / pk, float(tot.get("punt_blocked", 0.0)) / gm])
	print("Punt returns: %.1f/game for %.1f yards each, fair catches %.1f/game" % [float(tot.get("pr", 0.0)) / gm, float(tot.get("pr_yds", 0.0)) / maxf(float(tot.get("pr", 0.0)), 1.0), float(tot.get("pr_fc", 0.0)) / gm])
	var ko: float = float(tot.get("ko", 0.0))
	print("Kickoffs: %.1f/game, avg flight %.1f, touchbacks %.0f%%; returns %.1f/game for %.1f yards, TDs %.3f/game" % [ko / gm, float(tot.get("ko_yds", 0.0)) / maxf(ko, 1.0), 100.0 * float(tot.get("ko_tb", 0.0)) / maxf(ko, 1.0), float(tot.get("kr", 0.0)) / gm, float(tot.get("kr_yds", 0.0)) / maxf(float(tot.get("kr", 0.0)), 1.0), float(tot.get("kr_td", 0.0)) / gm])
	# the probability curve for a league-average kicker, a top kicker and a poor one
	for rating in [60.0, 75.0, 90.0]:
		var k := Player.new()
		k.stats = {"kick_power": rating, "kick_accuracy": rating, "kickoff": rating}
		var ls := Player.new()
		ls.stats = {"snap_accuracy": 75.0, "snap_speed": 75.0, "blocking": 70.0}
		var row: PackedStringArray = []
		for dist in [25, 35, 45, 50, 55, 60]:
			row.append("%d: %.0f%%" % [dist, 100.0 * SpecialTeams.fg_chance(k, ls, dist)])
		print("kicker %d -> %s; extra point %.1f%%" % [int(rating), ", ".join(row), 100.0 * SpecialTeams.xp_chance(k)])
	print("Punt return TDs %.3f/game, muffs and fumbles %.2f/game, roughing the kicker %.3f/game, fakes %.3f/game (%.0f%% work)" % [float(tot.get("pr_td", 0.0)) / gm, float(tot.get("fumbles", 0.0)) / gm, float(tot.get("punt_rough", 0.0)) / gm, float(tot.get("fakes", 0.0)) / gm, 100.0 * float(tot.get("fakes_good", 0.0)) / maxf(float(tot.get("fakes", 0.0)), 1.0)])
	print("Onside kicks: %.2f/game, recovered %.1f%%" % [float(tot.get("onside", 0.0)) / gm, 100.0 * float(tot.get("onside_won", 0.0)) / maxf(float(tot.get("onside", 0.0)), 1.0)])
	# the coordinator's calls: late and trailing, a sharp one goes for the onside kick every time and a neglected one often does not
	var crng := RandomNumberGenerator.new()
	crng.seed = 5
	var sharp_t := Team.new()
	sharp_t.st_calling = 95.0
	var weak_t := Team.new()
	weak_t.st_calling = 45.0
	var rec_t := Team.new()
	var n_sharp: int = 0
	var n_weak: int = 0
	for i in 400:
		if StCoordinator.kickoff_call(sharp_t, rec_t, {"quarter": 4, "clock": 120, "diff": -7}, crng) == "onside":
			n_sharp += 1
		if StCoordinator.kickoff_call(weak_t, rec_t, {"quarter": 4, "clock": 120, "diff": -7}, crng) == "onside":
			n_weak += 1
	print("onside when trailing by 7 with 2:00 left: sharp coordinator %d%%, neglected one %d%%" % [n_sharp / 4, n_weak / 4])
	ok(n_sharp > 360 and n_weak < 300 and n_weak > 150, "the onside call follows the coordinator (%d / %d of 400)" % [n_sharp, n_weak])
	var sq: int = 0
	for i2 in 400:
		if StCoordinator.kickoff_call(sharp_t, rec_t, {"quarter": 2, "clock": 20, "diff": 3}, crng) == "squib":
			sq += 1
	ok(sq > 200, "a sharp coordinator squibs at the end of a half with the lead (%d / 400)" % sq)
	# fakes: a sharp coordinator calls them more often, and they work more often against an unready coordinator
	var fk_sharp: int = 0
	var fk_weak: int = 0
	var ok_sharp: int = 0
	var ok_weak: int = 0
	var ready_t := Team.new()
	ready_t.st_adapt = 90.0
	var asleep_t := Team.new()
	asleep_t.st_adapt = 45.0
	for i3 in 4000:
		if StCoordinator.punt_call(sharp_t, rec_t, 50, crng, 3) == "fake":
			fk_sharp += 1
		if StCoordinator.punt_call(weak_t, rec_t, 50, crng, 3) == "fake":
			fk_weak += 1
		if StCoordinator.fake_success(sharp_t, asleep_t, "return", crng, false):
			ok_sharp += 1
		if StCoordinator.fake_success(sharp_t, ready_t, "return", crng, false):
			ok_weak += 1
		if i3 < 50:
			ok(StCoordinator.punt_call(sharp_t, rec_t, 50, crng, 12) != "fake" and StCoordinator.punt_call(sharp_t, rec_t, 10, crng, 3) != "fake", "no fake from deep in his own end or on a long fourth down")
	ok(fk_sharp > fk_weak * 1.5 and fk_sharp > 100 and fk_sharp < 700, "a sharp coordinator calls more fakes on a short fourth down (%d vs %d of 4000)" % [fk_sharp, fk_weak])
	ok(ok_sharp > ok_weak + 400, "a fake works against an unready coordinator more than a ready one (%d vs %d of 4000)" % [ok_sharp, ok_weak])
	ok(games < 60 or float(tot.get("fakes", 0.0)) > 0.0, "fakes happen in the games (%d in %d)" % [int(tot.get("fakes", 0.0)), games])
	# the coach's range follows his kicker, and the stadium
	var rg_a: Team = (rosters[ids[0]] as TeamRoster).build_engine_team(book)
	var rg_b: Team = (rosters[ids[1]] as TeamRoster).build_engine_team(book)
	var gs2 := GameState.new()
	gs2.start(rg_a, rg_b, pb, {"seed": 1})
	gs2.offense = rg_a
	gs2.quarter = 1
	gs2.down = 4
	gs2.to_go = 8
	gs2.ball_on = 55
	rg_a.kicker.stats = {"kick_power": 99.0, "kick_accuracy": 95.0, "kickoff": 90.0}
	var strong_call: String = gs2._fourth_down_choice()
	rg_a.kicker.stats = {"kick_power": 60.0, "kick_accuracy": 60.0, "kickoff": 60.0}
	var weak_call: String = gs2._fourth_down_choice()
	ok(strong_call == "field_goal" and weak_call == "punt", "a 62-yard try: the big leg kicks it (%s), the weak one punts (%s)" % [strong_call, weak_call])
	rg_a.kicker.stats = {"kick_power": 80.0, "kick_accuracy": 78.0, "kickoff": 80.0}
	gs2.set_stadium("DEN")
	var den_p: float = gs2._fg_p(60)
	gs2.set_stadium("CHI")
	var chi_p: float = gs2._fg_p(60)
	gs2.set_stadium("DET")
	var dome_p: float = gs2._fg_p(60)
	ok(den_p > dome_p + 0.04 and chi_p < dome_p - 0.02, "Denver is easier for a kicker, Chicago harder (60 yards: %.2f / %.2f / indoors %.2f)" % [den_p, chi_p, dome_p])
	ok(Stadiums.effects(Stadiums.profile("DEN"))["fshift"] > 3.0 and Stadiums.effects(Stadiums.profile("DET"))["wind"] == 0.0, "Denver's kickoffs carry, a dome has no wind")
	ok(SpecialTeams.duty_grade({}) < 0.0, "no special teams work, no duty grade")
	ok(SpecialTeams.duty_grade({"kr": 4.0, "kr_yds": 120.0}) > 75.0 and SpecialTeams.duty_grade({"kr": 4.0, "kr_yds": 60.0, "fumbles": 1.0}) < 55.0, "the duty grade follows the returns")
	var deep_t := Team.new()
	deep_t.st_calling = 70.0
	deep_t.st_adapt = 70.0
	deep_t.st_depth = 1.0
	var thin_t := Team.new()
	thin_t.st_calling = 70.0
	thin_t.st_adapt = 70.0
	thin_t.st_depth = -1.0
	ok(deep_t.unit_edge() > 0.3 and thin_t.unit_edge() < -0.3 and absf(deep_t.coord_edge()) < 0.01, "the depth of the role players moves the unit (%.2f vs %.2f)" % [deep_t.unit_edge(), thin_t.unit_edge()])
	ok(fga / gm > 1.5 and fga / gm < 6.0, "field goals attempted per game (%.2f)" % (fga / gm))
	ok(punts / gm > 5.0 and punts / gm < 14.0, "punts per game (%.2f)" % (punts / gm))
	ok(ko / gm > 3.0, "kickoffs happen (%.2f per game)" % (ko / gm))
	print("passed %d, failed %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
