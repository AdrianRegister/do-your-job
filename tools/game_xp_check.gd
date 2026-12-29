extends SceneTree
## The game-experience curve (Practice.game_xp) next to a practice week, and the growth factor of a season's bank.
##   godot --headless --path . --script res://tools/game_xp_check.gd


func _initialize() -> void:
	var fails: int = 0
	print("snaps | xp at grade 50 / 65 / 80")
	for n in [5, 12, 25, 40, 50, 60, 70, 80, 95]:
		print("%5d | %5.1f / %5.1f / %5.1f" % [n, Practice.game_xp(n, 50.0), Practice.game_xp(n, 65.0), Practice.game_xp(n, 80.0)])
	var week_hard: float = 3.0 * float(Practice.option("scout_team")["xp"])
	var week_typ: float = float(Practice.option("technique")["xp"]) + float(Practice.option("install")["xp"]) + float(Practice.option("film")["xp"])
	var full_game: float = Practice.game_xp(60, 65.0)
	print("practice week: typical %.0f, hard %.0f; a 60-snap average game %.0f" % [week_typ, week_hard, full_game])
	if full_game < 0.8 * week_hard or full_game > 1.2 * week_hard:
		fails += 1
		print("FAIL: a full game should be worth about one hard practice week")
	if Practice.game_xp(80, 65.0) - Practice.game_xp(60, 65.0) >= Practice.game_xp(20, 65.0):
		fails += 1
		print("FAIL: snaps past the knee should count less")
	if Practice.game_xp(60, 30.0) < 0.7 * full_game:
		fails += 1
		print("FAIL: a bad game should still teach")
	print("bank -> growth factor")
	for b in [0.0, 970.0, 1570.0, 2600.0, 3300.0, 3950.0]:
		print("%6.0f -> %.3f" % [b, CareerProgression.xp_factor(b)])
	for t in ["starter", "role", "backup", "practice_squad"]:
		print("AI %s: %.3f" % [t, CareerProgression.xp_factor(float(CareerProgression.data()["auto_xp_by_tier"][t]))])
	print("game_xp_check: %s" % ("OK" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
