extends SceneTree
## Why did a player (not) get an award? Prints the group's top scores with each metric's z-score, from a saved career (read only, nothing is saved).
##   godot --headless --path . --script res://tools/awards_why.gd -- <slot> <position> [name fragment]
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var slot: String = a[0] if a.size() > 0 else CareerSave.main_slot()
	var pos: String = a[1] if a.size() > 1 else "S"
	var frag: String = a[2] if a.size() > 2 else ""
	var r: Dictionary = CareerSave.load_slot(slot)
	if not r.has("state"):
		print("load failed: ", r)
		quit(1)
		return
	var st: CareerState = r["state"]
	var year: int = int(st.season.get("year", st.calendar.year()))
	print("career %s, season %d, phase %s" % [slot, year, st.calendar.describe()])
	var sc: Dictionary = CareerAwards.scores(st, year)
	var arr: Array = sc.get(pos, [])
	print("%s: %d eligible" % [pos, arr.size()])
	var user: String = st.user_player_id
	for i in arr.size():
		var e: Dictionary = arr[i]
		var rec: PlayerRecord = st.players[e["id"]]
		var show: bool = i < 8 or e["id"] == user or (frag != "" and rec.name.to_lower().contains(frag.to_lower()))
		if not show:
			continue
		var line: Dictionary = st.ledger.get(e["id"], {})
		var rt: float = float(line.get("rating_t", 0.0)) / 10.0 / maxf(float(line.get("rating_n", 1.0)), 1.0)
		var zs: Array = []
		for k in e["z"]:
			zs.append("%s %+.1f" % [k, float(e["z"][k])])
		print("#%2d %-22s %s %s  score %+.2f  games %d  game rating %.1f  tkl %d  int %d  pd %d  team win%% %.2f | %s" % [i + 1, rec.name, rec.team_id, rec.position, float(e["score"]), int(line.get("games", 0)), rt,
				int(line.get("solo", 0)) + int(line.get("ast", 0)), int(line.get("def_ints", 0)), int(line.get("pd", 0)), CareerSeason.standings(st).win_pct(rec.team_id), ", ".join(zs)])
	quit(0)
