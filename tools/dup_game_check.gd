extends SceneTree
## A duplicate game in the standings (a team twice in one week) is repaired on read. Uses a copy of slot CAREER_SLOT's save, read-only.
func _initialize() -> void:
	var slot: String = OS.get_environment("CAREER_SLOT")
	var st: CareerState = CareerSave.load_slot(slot).get("state")
	if st == null:
		print("no save")
		quit(1)
		return
	var s: Standings = CareerSeason.standings(st)
	var ut: String = CareerSeason.user_team_id(st)
	print("user team record ", s.record_text(ut), " games ", s.games_played(ut))
	quit(0)
