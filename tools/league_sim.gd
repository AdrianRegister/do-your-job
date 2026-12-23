extends SceneTree
## Phase 1 acceptance: plays whole seasons of the 8-team league with no human.
##   godot --headless --path . --script res://tools/league_sim.gd -- <seasons> <seed>
## Schedule, 14 games each, standings, playoffs (conference championships and the Super Bowl), league leaders, the ledger
## against the box scores, league-wide numbers against the Quick Game's NFL benchmarks, and the time and memory cost.

var passed: int = 0
var failed: int = 0
var book: Dictionary = {}
var rosters: Dictionary = {}
var league: League
var pb: Playbook


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(args[0]) if args.size() > 0 else 1
	var seed: int = int(args[1]) if args.size() > 1 else 1
	league = League.load_preset(DataLoader.preset_env())
	pb = Playbook.from_file()
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		rosters[tid] = r
	var team_wins: Dictionary = {}
	var titles: Dictionary = {}
	var total: Dictionary = {"games": 0, "plays": 0, "ties": 0, "ot": 0, "points": 0, "rush_att": 0, "rush_yds": 0, "pass_att": 0, "pass_comp": 0,
			"pass_yds": 0, "sacks": 0, "ints": 0, "fumbles": 0, "first_downs": 0, "explosive": 0, "penalties": 0}
	var t0: int = Time.get_ticks_msec()
	var game_ms: int = 0
	var last_ledger: Dictionary = {}
	var spread: Array = []
	for si in seasons:
		var year: int = 2026 + si
		var sched: LeagueSchedule = LeagueSchedule.generate(league, seed * 1000 + si)
		var problems: Array = sched.validate(league)
		ok(problems.is_empty(), "schedule %d valid: %s" % [year, str(problems.slice(0, 3))])
		var st := Standings.new(league.team_ids(), year, seed + si)
		var ledger: Dictionary = {}
		var box: Dictionary = {}    # team -> summed team stats
		for w in sched.weeks:
			for g in w["games"]:
				var gseed: int = (seed * 100003 + si * 7919 + int(w["week"]) * 131 + String(g["home"]).hash() % 9973) % 2000000000 + 1
				var g0: int = Time.get_ticks_msec()
				var res: Dictionary = GameRunner.play(book, rosters[g["home"]], rosters[g["away"]], pb, gseed, false)
				game_ms += Time.get_ticks_msec() - g0
				st.add_game(league, int(w["week"]), String(g["home"]), String(g["away"]), int(res["home_score"]), int(res["away_score"]), bool(res["ot"]))
				GameLedger.merge_lines(ledger, res["lines"])
				_tally(total, box, res)
		# standings must add up
		var wins: int = 0
		var losses: int = 0
		for t in st.teams:
			ok(st.games_played(t) == league.games_per_team(), "%s played %d games" % [t, st.games_played(t)])
			wins += int(st.teams[t]["w"])
			losses += int(st.teams[t]["l"])
			team_wins[t] = int(team_wins.get(t, 0)) + int(st.teams[t]["w"])
		ok(wins == losses, "wins equal losses")
		var rows: Array = []
		for t2 in st.order(league.team_ids()):
			rows.append("%s %s" % [t2, st.record_text(t2)])
		print("%d standings: %s" % [year, " | ".join(rows)])
		var ranked: Array = st.order(league.team_ids())
		spread.append(int(st.teams[ranked[0]]["w"]) - int(st.teams[ranked[ranked.size() - 1]]["w"]))
		# playoffs: top 2 per conference, conference championship (higher seed hosts), Super Bowl (neutral: AFC listed home)
		var champs: Dictionary = {}
		for conf in league.conference_ids():
			var sd: Array = st.seeds(league, String(conf), 2)
			ok(sd.size() == 2, "two seeds in %s" % conf)
			var res2: Dictionary = GameRunner.play(book, rosters[sd[0]], rosters[sd[1]], pb, seed * 31 + si * 17 + String(conf).hash() % 1000 + 1, true)
			ok(res2["winner"] != "", "a playoff game has a winner")
			GameLedger.merge_lines(ledger, res2["lines"])
			champs[conf] = res2["winner"]
			total["ot"] = int(total["ot"]) + (1 if res2["ot"] else 0)
		var sb: Dictionary = GameRunner.play(book, rosters[champs["AFC"]], rosters[champs["NFC"]], pb, seed * 53 + si * 29 + 5, true)
		ok(sb["winner"] != "", "the Super Bowl has a winner")
		titles[sb["winner"]] = int(titles.get(sb["winner"], 0)) + 1
		print("   champions: AFC %s, NFC %s; Super Bowl %s %d - %s %d%s" % [champs["AFC"], champs["NFC"], sb["home"], sb["home_score"], sb["away"], sb["away_score"], " (OT)" if sb["ot"] else ""])
		GameLedger.merge_lines(ledger, sb["lines"])
		last_ledger = ledger
		_check_ledger(ledger, box)
		if si == seasons - 1:
			_leaders(ledger)
	var secs: float = float(Time.get_ticks_msec() - t0) / 1000.0
	var tg: float = maxf(float(total["games"]), 1.0)
	print("\n== League numbers over %d regular-season games (Quick Game reference in brackets) ==" % total["games"])
	print("points/team/game %.1f [~22]  plays/game %.1f [~127 both teams]  ties %.1f%% [~4.7]" % [float(total["points"]) / tg / 2.0, float(total["plays"]) / tg, 100.0 * float(total["ties"]) / tg])
	print("ypc %.2f [4.3]  comp %.1f%% [65]  ypa %.2f [7.4]  pass rate %.1f%% [59]  sack rate %.1f%% [~6.5]  int rate %.1f%% [~2.2]" % [
			float(total["rush_yds"]) / maxf(float(total["rush_att"]), 1.0), 100.0 * float(total["pass_comp"]) / maxf(float(total["pass_att"]), 1.0),
			float(total["pass_yds"]) / maxf(float(total["pass_att"]), 1.0),
			100.0 * (float(total["pass_att"]) + float(total["sacks"])) / maxf(float(total["pass_att"]) + float(total["sacks"]) + float(total["rush_att"]), 1.0),
			100.0 * float(total["sacks"]) / maxf(float(total["pass_att"]) + float(total["sacks"]), 1.0), 100.0 * float(total["ints"]) / maxf(float(total["pass_att"]), 1.0)])
	var avg: Array = []
	for t3 in league.team_ids():
		avg.append("%s %.1f" % [t3, float(team_wins.get(t3, 0)) / float(seasons)])
	print("average wins per season (of 14): ", " | ".join(avg))
	print("best-to-worst win spread per season: ", spread, "  titles: ", titles)
	print("cost: %.1f s total, %.0f ms per game (engine), ledger lines %d, ledger counters %d" % [secs, float(game_ms) / tg, last_ledger.size(), _counter_count(last_ledger)])
	# what the ledger costs: the same eight games with and without the observer
	var with_ms: int = 0
	var without_ms: int = 0
	for i in 8:
		var h: String = String(league.team_ids()[i % 8])
		var a: String = String(league.team_ids()[(i + 3) % 8])
		var c0: int = Time.get_ticks_msec()
		GameRunner.play(book, rosters[h], rosters[a], pb, 777 + i, false, 810, true)
		var c1: int = Time.get_ticks_msec()
		GameRunner.play(book, rosters[h], rosters[a], pb, 777 + i, false, 810, false)
		var c2: int = Time.get_ticks_msec()
		with_ms += c1 - c0
		without_ms += c2 - c1
	print("ledger cost: %.0f ms per game with it, %.0f ms without (%.0f%% more)" % [with_ms / 8.0, without_ms / 8.0, 100.0 * (float(with_ms) / float(maxi(without_ms, 1)) - 1.0)])
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _counter_count(ledger: Dictionary) -> int:
	var n: int = 0
	for uid in ledger:
		n += (ledger[uid] as Dictionary).size()
	return n


func _tally(total: Dictionary, box: Dictionary, res: Dictionary) -> void:
	total["games"] = int(total["games"]) + 1
	total["plays"] = int(total["plays"]) + int(res["plays"])
	total["points"] = int(total["points"]) + int(res["home_score"]) + int(res["away_score"])
	total["ties"] = int(total["ties"]) + (1 if res["winner"] == "" else 0)
	for tid in res["team_stats"]:
		var ts: Dictionary = res["team_stats"][tid]
		total["rush_att"] = int(total["rush_att"]) + int(ts["rush_att"])
		total["rush_yds"] = int(total["rush_yds"]) + int(ts["rush_yds"])
		total["pass_att"] = int(total["pass_att"]) + int(ts["pass_att"])
		total["pass_comp"] = int(total["pass_comp"]) + int(ts["pass_comp"])
		total["pass_yds"] = int(total["pass_yds"]) + int(ts["pass_yds"])
		total["sacks"] = int(total["sacks"]) + int(ts["sacks_taken"])
		total["ints"] = int(total["ints"]) + int(ts["ints"])
		if not box.has(tid):
			box[tid] = {}
		for k in ts:
			box[tid][k] = int(box[tid].get(k, 0)) + int(ts[k])


## The ledger's player box-score lines against the team box scores (they come from the same plays, so they must agree).
func _check_ledger(ledger: Dictionary, box: Dictionary) -> void:
	var by_team: Dictionary = {}
	for uid in ledger:
		var tid: String = String(uid).split("-")[0]
		if not by_team.has(tid):
			by_team[tid] = {}
		for k in ledger[uid]:
			by_team[tid][k] = float(by_team[tid].get(k, 0.0)) + float(ledger[uid][k])
	# the playoff games are in the ledger but not in `box`: compare only what a playoff game cannot spoil by checking >=
	for tid2 in box:
		var l: Dictionary = by_team.get(tid2, {})
		var b: Dictionary = box[tid2]
		ok(float(l.get("pass_yds", 0.0)) >= float(b["pass_yds"]) - 0.5, "%s: ledger passing yards %.0f vs box %d" % [tid2, float(l.get("pass_yds", 0.0)), int(b["pass_yds"])])
		ok(float(l.get("pass_att", 0.0)) >= float(b["pass_att"]) - 0.5, "%s: ledger attempts" % tid2)
		ok(float(l.get("rush_att", 0.0)) >= float(b["rush_att"]) - 0.5, "%s: ledger carries %.0f vs box %d" % [tid2, float(l.get("rush_att", 0.0)), int(b["rush_att"])])
		ok(float(l.get("rec", 0.0)) >= float(b["pass_comp"]) - 0.5, "%s: ledger receptions" % tid2)
	var snaps_ok: bool = true
	for uid2 in ledger:
		var line: Dictionary = ledger[uid2]
		if float(line.get("games", 0.0)) > 17.0 or float(line.get("snaps", 0.0)) > 17.0 * 140.0:
			snaps_ok = false
	ok(snaps_ok, "no player has impossible games or snaps")


func _leaders(ledger: Dictionary) -> void:
	# NFL typical leaders over 17 games (2023-25, .claude/skills/nfl-stats/references/benchmarks.md), scaled to this league's season
	var k: float = float(league.games_per_team()) / 17.0
	print("\n== League leaders, last season (%d games + playoffs; NFL 17-game leaders scaled x%.2f in brackets) ==" % [league.games_per_team(), k])
	_top(ledger, "pass_yds", "passing yards", 4, "[~%d]" % roundi(4750.0 * k))
	_top(ledger, "rush_yds", "rushing yards", 4, "[~%d]" % roundi(1700.0 * k))
	_top(ledger, "rec_yds", "receiving yards", 5, "[~%d]" % roundi(1770.0 * k))
	_top(ledger, "sacks", "sacks", 5, "[~%d]" % roundi(20.0 * k))
	_top(ledger, "def_ints", "interceptions", 4, "[~%.1f]" % (8.0 * k))
	_top(ledger, "tackles", "tackles (solo + assists)", 4, "[~%d]" % roundi(180.0 * k))
	_top(ledger, "pass_td", "passing touchdowns", 3, "[~%d]" % roundi(42.0 * k))


func _top(ledger: Dictionary, key: String, label: String, n: int, ref: String) -> void:
	var rows: Array = []
	for uid in ledger:
		var l: Dictionary = ledger[uid]
		var v: float = float(l.get(key, 0.0))
		if key == "tackles":
			v = float(l.get("solo", 0.0)) + float(l.get("ast", 0.0))
		if v > 0.0:
			rows.append([v, uid])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var parts: Array = []
	for i in mini(n, rows.size()):
		var rec: PlayerRecord = book[rows[i][1]]
		parts.append("%s (%s) %s" % [rec.name, rec.team_id, str(snappedf(rows[i][0], 0.5))])
	print("%-26s %s  %s" % [label, ref, ", ".join(parts)])
