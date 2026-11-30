extends SceneTree
## The special teams unit of every team (the role players and backups on the coverage and return units): who is on it by position,
## and the raw depth number the game normalises with (TeamRoster.ST_DEPTH_MEAN / ST_DEPTH_SD).
##   PRESET=full godot --headless --path . --script res://tools/st_unit_measure.gd


func _initialize() -> void:
	var league: League = League.load_preset(DataLoader.preset_env())
	var book: Dictionary = {}
	var raws: Array = []
	var starters_on_unit: int = 0
	var total_on_unit: int = 0
	var starter_groups: Dictionary = {}
	for tid in league.team_ids():
		var info: Dictionary = league.teams[tid]
		var r: TeamRoster = TeamRoster.load_team(String(tid), book, String(info["city"]), String(info["nickname"]))
		r.auto_depth(book)
		var u: Dictionary = r.st_unit(book)
		raws.append(float(u["raw"]))
		var by: Dictionary = {}
		for id in u["ids"]:
			var rec: PlayerRecord = book[String(id)]
			by[rec.engine_group()] = int(by.get(rec.engine_group(), 0)) + 1
			total_on_unit += 1
			if r.is_starter(rec):
				starters_on_unit += 1
				starter_groups[rec.engine_group()] = int(starter_groups.get(rec.engine_group(), 0)) + 1
		print("%s raw %.1f unit %s gunners %s/%s" % [tid, float(u["raw"]), str(by), (book[String(r.specials.get("G1", ""))] as PlayerRecord).name if r.specials.has("G1") else "-", (book[String(r.specials.get("G2", ""))] as PlayerRecord).name if r.specials.has("G2") else "-"])
	var mean: float = 0.0
	for v in raws:
		mean += float(v)
	mean /= float(raws.size())
	var sd: float = 0.0
	for v2 in raws:
		sd += pow(float(v2) - mean, 2.0)
	sd = sqrt(sd / float(raws.size()))
	print("starters on units by group: ", starter_groups)
	print("league mean %.2f, sd %.2f; starters on units %d of %d" % [mean, sd, starters_on_unit, total_on_unit])
	quit(0)
