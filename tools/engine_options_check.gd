extends SceneTree
## Acceptance checks for the career-mode engine options (GameState.start options):
##   1. a seeded game replays exactly (same plays, same score) and different seeds differ
##   2. quarter_seconds = 405 plays about half as many snaps as a normal game
##   3. overtime = true: no game ends tied, the first score in overtime ends the game, overtime is used about as often as ties happen
##   4. without overtime, ties still stand (the regular season is unchanged)
## godot --headless --path . --script res://tools/engine_options_check.gd -- [games per check]

var teams: Dictionary
var pb: Playbook
var ids: Array = []
var failures: int = 0


func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(cl[0]) if cl.size() > 0 else 120
	teams = DataLoader.load_teams()
	pb = Playbook.from_file()
	ids = teams.keys()
	ids.sort()
	_check_seed()
	_check_half_length(maxi(n / 3, 30))
	_check_overtime(n)
	print("")
	print("ENGINE OPTIONS: %s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(0 if failures == 0 else 1)


func _expect(ok: bool, text: String) -> void:
	print("  [%s] %s" % ["pass" if ok else "FAIL", text])
	if not ok:
		failures += 1


func _play(a: String, b: String, options: Dictionary) -> GameState:
	var gs := GameState.new()
	gs.start(teams[a], teams[b], pb, options)
	var guard: int = 0
	while not gs.game_over and guard < 700:
		guard += 1
		var ctx: PlayContext = gs.prepare_play()
		var res: PlayResult = gs.execute(ctx)
		gs.apply_result(ctx, res)
	return gs


func _check_seed() -> void:
	print("1. seeded games")
	var same: bool = true
	var differ: bool = false
	var first: String = ""
	for seed in [11, 222, 3333]:
		var g1: GameState = _play(ids[0], ids[1], {"seed": seed})
		var g2: GameState = _play(ids[0], ids[1], {"seed": seed})
		var s1: String = "%d-%d in %d plays" % [int(g1.score[ids[0]]), int(g1.score[ids[1]]), g1.plays_run]
		var s2: String = "%d-%d in %d plays" % [int(g2.score[ids[0]]), int(g2.score[ids[1]]), g2.plays_run]
		if s1 != s2:
			same = false
		if first != "" and first != s1:
			differ = true
		first = s1
		print("     seed %d: %s | replay: %s" % [seed, s1, s2])
	_expect(same, "the same seed replays the same game")
	_expect(differ, "different seeds give different games")


func _check_half_length(n: int) -> void:
	print("2. half-length games (%d games each)" % n)
	var full: float = 0.0
	var half: float = 0.0
	for i in n:
		var a: String = ids[i % ids.size()]
		var b: String = ids[(i + 1) % ids.size()]
		full += float(_play(a, b, {}).plays_run)
		half += float(_play(a, b, {"quarter_seconds": 405}).plays_run)
	var ratio: float = half / maxf(full, 1.0)
	print("     snaps per game: normal %.1f, half length %.1f (ratio %.2f)" % [full / n, half / n, ratio])
	_expect(ratio > 0.42 and ratio < 0.58, "a half-length game plays about half the snaps")


func _check_overtime(n: int) -> void:
	print("3. overtime (%d playoff-rules games, %d regular-rules games)" % [n, n])
	var ties_playoff: int = 0
	var ot_games: int = 0
	var periods: Dictionary = {}
	var bad_ot_end: int = 0
	var ot_plays: float = 0.0
	for i in n:
		var a: String = ids[i % ids.size()]
		var b: String = ids[(i + 1 + i / ids.size()) % ids.size()]
		if a == b:
			b = ids[(i + 2) % ids.size()]
		var gs: GameState = _play(a, b, {"overtime": true})
		if int(gs.score[a]) == int(gs.score[b]):
			ties_playoff += 1
		if gs.ended_in_ot or gs.ot_periods > 0:
			ot_games += 1
			periods[gs.ot_periods] = int(periods.get(gs.ot_periods, 0)) + 1
			if not gs.ended_in_ot or int(gs.score[a]) == int(gs.score[b]) or not gs.game_over:
				bad_ot_end += 1
	var ties_regular: int = 0
	for j in n:
		var a2: String = ids[j % ids.size()]
		var b2: String = ids[(j + 1 + j / ids.size()) % ids.size()]
		if a2 == b2:
			b2 = ids[(j + 2) % ids.size()]
		var g2: GameState = _play(a2, b2, {})
		if int(g2.score[a2]) == int(g2.score[b2]):
			ties_regular += 1
	print("     playoff rules: %d ties, %d games went to overtime (%.1f%%), periods %s" % [ties_playoff, ot_games, 100.0 * ot_games / n, str(periods)])
	print("     regular rules: %d ties (%.1f%%)" % [ties_regular, 100.0 * ties_regular / n])
	_expect(ties_playoff == 0, "no playoff game ends tied")
	_expect(bad_ot_end == 0, "every overtime game ends on a score (sudden death)")
	_expect(ot_games > 0, "overtime actually happens")
	_expect(ties_regular > 0, "without overtime ties still stand (regular season unchanged)")
