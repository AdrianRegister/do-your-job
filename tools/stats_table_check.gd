extends SceneTree
## The player stats table: godot --headless --path . --script res://tools/stats_table_check.gd [-- shot_dir]
## Plays six weeks of a season, then checks the table's data (columns, sorting, ranks, filters, seasons) and drives the real screen.

var passed: int = 0
var failed: int = 0
var st: CareerState
var main: Control
var frames: int = 0
var shot_dir: String = ""
var stage: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _shot(name: String) -> void:
	if shot_dir != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [shot_dir, name])


func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	shot_dir = a[0] if a.size() > 0 else ""
	st = CareerState.new_career(DataLoader.preset_env(), 8)
	var req: Dictionary = {"position": "DL", "slot": "DE_L", "archetype": "speed_rusher", "points": {}, "letter": "A", "name": "Table Tester", "number": 91, "height_in": 76, "weight_lb": 265}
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
	CareerSeason.begin(st)
	for i in 3:
		CareerSeason.offseason_block(st, "install", "")
	for i in 4:
		CareerSeason.offseason_block(st, "technique", "pass_rush")
	CareerSeason.preseason_step(st)
	for w in 6:
		CareerSeason.auto_week(st)
	_data_checks()
	Engine.time_scale = 10.0
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _data_checks() -> void:
	for cat in StatsBoard.CATEGORIES:
		var cols: Array = StatsBoard.columns(cat)
		var rows: Array = StatsBoard.rows(st, cat)
		ok(rows.size() > 5, "%s: the table has players (%d)" % [cat, rows.size()])
		var sc: int = -1
		for i in cols.size():
			if String(cols[i][2]) == String(StatsBoard.DEFAULT_SORT[cat]):
				sc = i
		var sorted: bool = true
		for i2 in range(1, rows.size()):
			var va: float = float(rows[i2 - 1]["vals"][sc])
			var vb: float = float(rows[i2]["vals"][sc])
			if vb >= 0.0 and va >= 0.0 and va < vb:
				sorted = false
		ok(sorted, "%s: sorted best first by its default column" % cat)
		ok(int(rows[0]["rank"]) == 1, "%s: the first row is rank 1" % cat)
		for r in rows:
			ok((r["vals"] as Array).size() == cols.size(), "%s: a row has a value for every column" % cat)
			break
	# ties share a rank, and the next rank skips (1, 2, 2, 4)
	var d: Array = StatsBoard.rows(st, "defense", {}, 5)
	var ties_ok: bool = true
	for i3 in range(1, d.size()):
		var same: bool = float(d[i3]["vals"][5]) == float(d[i3 - 1]["vals"][5])
		if same != (int(d[i3]["rank"]) == int(d[i3 - 1]["rank"])):
			ties_ok = false
		if not same and int(d[i3]["rank"]) != i3 + 1:
			ties_ok = false
	ok(ties_ok, "ties share a rank and the next rank skips")
	# totals agree with the ledger
	var sacks_rows: float = 0.0
	for r2 in StatsBoard.rows(st, "defense"):
		sacks_rows += float(r2["vals"][5])
	var sacks_ledger: float = 0.0
	for uid in st.ledger:
		var rec: PlayerRecord = st.players[uid]
		if ["DL", "LB", "CB", "S"].has(rec.position):
			sacks_ledger += float((st.ledger[uid] as Dictionary).get("sacks", 0.0))
	ok(absf(sacks_rows - sacks_ledger) < 0.01, "defensive sacks in the table (%.1f) add up to the ledger (%.1f)" % [sacks_rows, sacks_ledger])
	# passing columns
	var p: Array = StatsBoard.rows(st, "passing")
	var line: Dictionary = st.ledger[p[0]["id"]]
	ok(absf(float(p[0]["vals"][4]) - 100.0 * float(line["pass_cmp"]) / float(line["pass_att"])) < 0.01, "the completion percentage is completions over attempts")
	ok(absf(float(p[0]["vals"][6]) - float(line["pass_yds"]) / float(line["pass_att"])) < 0.01, "yards per attempt is yards over attempts")
	ok(["QB"].has(st.players[p[0]["id"]].position), "the passing table lists quarterbacks")
	# filters
	var lbs: Array = StatsBoard.rows(st, "defense", {"positions": ["LB"]})
	var only_lb: bool = lbs.size() > 3
	for r3 in lbs:
		if st.players[r3["id"]].position != "LB":
			only_lb = false
	ok(only_lb, "the position filter keeps only linebackers (%d)" % lbs.size())
	var one_team: Array = StatsBoard.rows(st, "defense", {"team": "PHI"})
	var all_phi: bool = one_team.size() > 5
	for r4 in one_team:
		if r4["team"] != "PHI":
			all_phi = false
	ok(all_phi, "the team filter keeps one team (%d players)" % one_team.size())
	var afc: Array = StatsBoard.rows(st, "defense", {"conference": "AFC"})
	var nfc: Array = StatsBoard.rows(st, "defense", {"conference": "NFC"})
	var free_agents: int = 0
	for fr in StatsBoard.rows(st, "defense"):
		if fr["team"] == "FA":
			free_agents += 1
	ok(afc.size() > 5 and nfc.size() > 5 and afc.size() + nfc.size() + free_agents == StatsBoard.rows(st, "defense").size(), "the conference filter splits the league (%d + %d, %d released)" % [afc.size(), nfc.size(), free_agents])
	var named: Array = StatsBoard.rows(st, "defense", {"search": "carter"})
	var all_carter: bool = true
	for r5 in named:
		if not String(r5["name"]).to_lower().contains("carter"):
			all_carter = false
	ok(all_carter and named.size() >= 1, "the name search finds players (%d match 'carter')" % named.size())
	ok(StatsBoard.rows(st, "defense", {"min_games": 99}).size() == 0, "a minimum of 99 games leaves nobody")
	var asc: Array = StatsBoard.rows(st, "defense", {}, 4, false)
	ok(float(asc[0]["vals"][5]) <= float(asc[asc.size() - 1]["vals"][5]) or float(asc[asc.size() - 1]["vals"][5]) < 0.0, "ascending sort puts the lowest first")
	var rec_rows: Array = StatsBoard.rows(st, "receiving")
	var has_rb: bool = false
	for r6 in rec_rows:
		if st.players[r6["id"]].position == "RB":
			has_rb = true
	ok(has_rb, "running backs who were targeted show in the receiving table")
	# seasons
	var seasons: Array = StatsBoard.seasons(st)
	ok(seasons.size() == 1 and seasons[0] == str(int(st.season["year"])), "the current season is listed (%s)" % str(seasons))
	var any: PlayerRecord = st.players[StatsBoard.rows(st, "defense")[0]["id"]]
	any.career_stats["2025"] = {"team": any.team_id, "games": 12, "snaps": 700, "solo": 40, "ast": 10, "sacks": 7.5}
	ok(StatsBoard.seasons(st).has("2025"), "an earlier season on a record is listed")
	var old: Array = StatsBoard.rows(st, "defense", {"season": "2025"})
	ok(old.size() == 1 and float(old[0]["vals"][5]) == 7.5 and float(old[0]["vals"][4]) == 50.0, "an earlier season shows its own numbers (sacks %s, tackles %s)" % [str(old[0]["vals"][5]) if old.size() > 0 else "-", str(old[0]["vals"][4]) if old.size() > 0 else "-"])
	any.career_stats.erase("2025")


func _process(_d: float) -> bool:
	frames += 1
	if frames == 4:
		main.call("_open_career_hub", st)
	if frames == 8:
		main.hub_screen.open_stats.emit()
	if frames == 12:
		var s: StatsTableScreen = main.stats_screen
		ok(s != null and not main.hub_screen.visible, "the stats screen opens over the hub")
		ok(s.tree.get_root().get_child_count() > 10, "the table shows rows (%d)" % s.tree.get_root().get_child_count())
		_shot("stats_defense")
	if frames == 14:
		main.stats_screen.call("_pick_category", "passing")
	if frames == 18:
		var s2: StatsTableScreen = main.stats_screen
		ok(s2.tree.columns == 3 + StatsBoard.columns("passing").size(), "the passing table has its own columns")
		_shot("stats_passing")
		s2.call("_pick_category", "defense")
		s2.pos_opt.select(2)
		s2.pos_opt.item_selected.emit(2)
		s2.search.text = "a"
		s2.search.text_changed.emit("a")
		s2.call("_on_title", 6, 1)
	if frames == 22:
		var s3: StatsTableScreen = main.stats_screen
		var n: int = s3.tree.get_root().get_child_count()
		ok(n > 0 and n < st.league.team_count() * 8, "filters and a sort click leave a shorter table (%d rows, sorted by %d, %s)" % [n, s3.sort_col, "desc" if s3.descending else "asc"])
		_shot("stats_filtered")
		s3.closed.emit()
	if frames == 24:
		main.hub_screen.open_stats.emit()
	if frames == 27:
		var s4: StatsTableScreen = main.stats_screen
		# give the first player an accolade so the page has something to list, then click his row
		var first: TreeItem = s4.tree.get_root().get_child(0)
		var pid: String = String(first.get_metadata(0))
		(st.players[pid] as PlayerRecord).add_accolade(2025, "Pro Bowl", "PHI", "DL")
		first.select(0)
	if frames == 31:
		var s5: StatsTableScreen = main.stats_screen
		ok(s5.page != null, "clicking a row opens the player page")
		if s5.page != null:
			var rec: PlayerRecord = st.players[s5.page.player_id]
			ok(rec != null, "the page is for a real player (%s)" % rec.name)
			_shot("player_page")
			var found_name: bool = false
			for c in s5.page.find_children("*", "Label", true, false):
				if (c as Label).text == rec.name:
					found_name = true
			ok(found_name, "the page shows his name")
			var trees: Array = s5.page.find_children("*", "Tree", true, false)
			ok(trees.size() == 1 and (trees[0] as Tree).get_root().get_child_count() >= 2, "the season table has his live season and a career row")
			s5.page.closed.emit()
	if frames == 34:
		ok(main.stats_screen.page == null, "closing the page returns to the table")
		main.stats_screen.closed.emit()
	if frames == 38:
		ok(main.stats_screen == null and main.hub_screen.visible, "closing returns to the hub")
		print("passed %d, failed %d" % [passed, failed])
		quit(1 if failed > 0 else 0)
		return true
	return false
