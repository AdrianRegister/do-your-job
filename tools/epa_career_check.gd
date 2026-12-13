extends SceneTree
## EPA in a career: the week's games store their per-team EPA, the season table adds up, and it survives a save and load.
## CAREER_SLOT=zz_epa PRESET=full godot --headless --path . --script res://tools/epa_career_check.gd
var passed: int = 0
var failed: int = 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var st: CareerState = CareerState.new_career(DataLoader.preset_env(), 5)
	var req: Dictionary = {"position": "LB", "slot": "LB_M", "archetype": String(PlayerFactory.archetype_list("LB")[0]["id"]), "points": {}, "letter": "B", "name": "Test Prospect", "number": 13, "height_in": 74, "weight_lb": 230}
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
	var played: int = 0
	for wk in range(1, 4):
		played += CareerSeason.sim_league_week(st, wk, true).size()
	var rows: Array = st.season.get("team_games", [])
	ok(played > 0 and rows.size() == 2 * played, "two EPA rows per game (%d rows, %d games)" % [rows.size(), played])
	var tab: Dictionary = CareerSeason.epa_table(st)
	ok(tab.size() > 0, "an EPA table with teams")
	var lo: float = 9.0
	var hi: float = -9.0
	var sum_off: float = 0.0
	var sum_def: float = 0.0
	for tid in tab:
		var t: Dictionary = tab[tid]
		lo = minf(lo, float(t["off_all"]))
		hi = maxf(hi, float(t["off_all"]))
		sum_off += float(t["off_all"])
		sum_def += float(t["def_all"])
	print("teams %d, offense EPA/play from %+.3f to %+.3f, mean offense %+.3f, mean defense %+.3f" % [tab.size(), lo, hi, sum_off / tab.size(), sum_def / tab.size()])
	ok(lo > -0.8 and hi < 0.8, "EPA per play within a sane range")
	ok(absf(sum_off - sum_def) / tab.size() < 0.03, "what offenses got equals what defenses allowed, league-wide")
	var dv: Dictionary = CareerSeason.dvoa_table(st)
	ok(dv.size() == tab.size(), "a DVOA row for every team")
	var dsum: float = 0.0
	for tid2 in dv:
		dsum += float(dv[tid2]["off"])
	print("DVOA offense: mean %+.2f%%" % [dsum / maxf(float(dv.size()), 1.0)])
	ok(absf(dsum / maxf(float(dv.size()), 1.0)) < 5.0, "offense DVOA averages about 0 across the league")
	var before: String = JSON.stringify(st.season["team_games"], "", true)
	CareerSave.save(st, CareerSave.active_slot)
	var back: Dictionary = CareerSave.load_slot(CareerSave.active_slot)
	ok(bool(back["ok"]), "the save loads")
	if bool(back["ok"]):
		var st2: CareerState = back["state"]
		ok((st2.season.get("team_games", []) as Array).size() == rows.size(), "the stored EPA rows survive a save and load")
		ok(CareerSeason.epa_table(st2).size() == tab.size(), "the table is the same after loading")
		ok(CareerSeason.dvoa_table(st2).size() == dv.size(), "the DVOA table is the same after loading")
	CareerSave.delete_slot(CareerSave.active_slot)
	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
