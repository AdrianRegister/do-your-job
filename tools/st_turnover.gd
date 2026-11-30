extends SceneTree
## Why do kickers, punters and snappers change teams? Plays seasons of the 32-team league and, at every offseason, sorts each specialist
## job that changed hands by cause (retired, released or left in free agency, outplayed by a new man) and by where the new man came from.
##   PRESET=full godot --headless --path . --script res://tools/st_turnover.gd -- <seasons> <seed>


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var seasons: int = int(a[0]) if a.size() > 0 else 2
	var seed: int = int(a[1]) if a.size() > 1 else 5
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), seed)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": "balanced", "points": {}, "letter": "B", "name": "Report Tester", "number": 50, "height_in": 74, "weight_lb": 240}
	var rec: PlayerRecord = PlayerFactory.create_user_player(st.new_player_id(2026), req, st.rng())["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.advance()
	CareerSetup.start_league(st)
	CareerSetup.prepare_draft(st)
	CareerSetup.run_user_combine(st, {"skip": [], "extra": "none"})
	st.advance()
	CareerSetup.run_draft(st)
	st.advance()
	st.advance()
	var before: Dictionary = {}
	for yr in seasons:
		CareerSeason.begin(st)
		for i in 3:
			CareerSeason.offseason_block(st, "install", "")
		for i in 4:
			CareerSeason.offseason_block(st, "technique", String(Practice.clusters(rec.position)[0]["id"]))
		CareerSeason.preseason_step(st)
		if not before.is_empty():
			_compare(st, before, int(st.season.get("year", 0)))      # (after the cut-down: the rosters teams really open the season with)
			before = {}
			if yr >= seasons - 1:
				break
		while st.calendar.is_phase("regular_season"):
			CareerSeason.auto_week(st)
			_audit(st, "week %d of %d" % [st.calendar.week(), yr])
		CareerPlayoffs.auto(st)
		CareerSeasonEnd.run(st)
		st.advance()
		_audit(st, "after the playoffs %d" % yr)
		before = _snapshot(st)
		var off: Dictionary = CareerOffseason.run(st, true)
		_audit(st, "after the offseason %d" % yr)
		st.advance()
		st.advance()
		st.advance()
		if bool(off["retired"]):
			break
	quit(0)


var _audit_n: int = 0


## Every player on a roster must say he is on that roster, and be on one roster only.
func _audit(st: CareerState, where: String) -> void:
	var seen: Dictionary = {}
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		for id in r.active_ids + r.practice_ids + r.ir_ids:
			var rec: PlayerRecord = st.players[id]
			if (rec.team_id != tid or seen.has(id)) and _audit_n < 12:
				_audit_n += 1
				print("AUDIT %s: %s (%s %s, status %s, team_id '%s') is listed on %s%s" % [where, rec.name, rec.position, DepthRules.detail_of(rec), rec.status, rec.team_id, tid, (" and on " + String(seen[id])) if seen.has(id) else ""])
			seen[id] = tid


func _snapshot(st: CareerState) -> Dictionary:
	var out: Dictionary = {}
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		for job in ["K", "P", "LS"]:
			if r.specials.has(job):
				out["%s|%s" % [tid, job]] = String(r.specials[job])
	return out


func _compare(st: CareerState, before: Dictionary, year: int) -> void:
	var causes: Dictionary = {}
	var kept: int = 0
	var lines: Array = []
	for key in before:
		var tid: String = String(key).split("|")[0]
		var job: String = String(key).split("|")[1]
		var r: TeamRoster = st.rosters[tid]
		var old_id: String = String(before[key])
		var new_id: String = String(r.specials.get(job, ""))
		if new_id == old_id:
			kept += 1
			continue
		var old_rec: PlayerRecord = st.players.get(old_id)
		var new_rec: PlayerRecord = st.players.get(new_id) if new_id != "" else null
		var why: String = "?"
		if new_id == "":
			why = "NO REPLACEMENT"
		elif old_rec == null:
			why = "old record gone"
		elif old_rec.status == "retired":
			why = "retired"
		elif old_rec.team_id != tid:
			var how: String = "contract ended, not kept"
			for tr in st.transactions:
				if String(tr.get("player", "")) == old_id and String(tr.get("a", "")) in [tid, ""] or (String(tr.get("player", "")) == old_id and String(tr.get("b", "")) == tid):
					how = String(tr.get("kind", "?"))
			why = "left the team: %s" % how
		elif not r.active_ids.has(old_id):
			why = "still on the team, not active (%s)" % old_rec.status
		else:
			why = "still active, outrated (%d vs %d)" % [roundi(CareerProgression.overall(old_rec)), roundi(CareerProgression.overall(new_rec)) if new_rec != null else 0]
		var src: String = "-"
		if new_rec != null:
			var drafted_now: bool = int(new_rec.draft.get("season", 0)) >= year - 1 and new_rec.age <= 23
			src = "rookie" if drafted_now else ("free agent signing" if new_rec.age > 23 else "young vet")
		var cat: String = "%s | new man: %s" % [why.split(" (")[0], src]
		causes[cat] = int(causes.get(cat, 0)) + 1
		lines.append("%s %s: %s -> %s" % [tid, job, why, src])
	print("\n=== offseason into %d: %d specialist jobs kept, %d changed hands ===" % [year, kept, before.size() - kept])
	var keys: Array = causes.keys()
	keys.sort_custom(func(a, b): return int(causes[a]) > int(causes[b]))
	for k in keys:
		print("  %3d  %s" % [int(causes[k]), k])
	for l in lines.slice(0, 12):
		print("     ", l)
