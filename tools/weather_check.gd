extends SceneTree
## How often does it snow? Late-season home games per team over many seasons, and the playoff rounds.
func _initialize() -> void:
	var weeks: int = 18
	var from_w: int = int(ceil(0.6 * float(weeks)))
	for team in ["BUF", "GB", "CLE", "CIN", "BAL", "SEA", "KC", "MIA", "MIN", "LAR"]:
		var n: int = 0
		var home_games: int = 0
		var seasons: int = 200
		for sd in seasons:
			for w in range(from_w, weeks + 1):
				if (w + sd) % 2 == 0:      # about half the weeks are home games
					home_games += 1
					if Weather.snow_game(team, w, weeks, "", sd * 7919 + 13):
						n += 1
		var po: int = 0
		for sd2 in seasons:
			if Weather.snow_game(team, 0, weeks, "wild_card", sd2 * 31 + 5):
				po += 1
		print("%s: snow in %.0f%% of late-season home games, %.0f%% of home playoff games" % [team, 100.0 * n / maxf(home_games, 1), 100.0 * po / seasons])
	var sb: int = 0
	for sd3 in 200:
		if Weather.snow_game("BUF", 0, weeks, "super_bowl", sd3):
			sb += 1
	print("Super Bowl snow games in 200 seasons (home team BUF): %d" % sb)
	var again: bool = Weather.snow_game("BUF", 15, 18, "", 77) == Weather.snow_game("BUF", 15, 18, "", 77)
	print("deterministic: ", again)
	quit(0)
