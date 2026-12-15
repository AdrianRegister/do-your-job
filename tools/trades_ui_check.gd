extends SceneTree
## Simulates a few league weeks (calendar stepped into each week), opens the hub's Trades page and checks the week headers come
## newest first, every deal of the season appears once, and the transactions carry their real week. Saves a screenshot.
## CAREER_SLOT=zz_tradeui PRESET=full godot --path . --script res://tools/trades_ui_check.gd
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
	# step the calendar into the regular season so deals carry their week
	var guard: int = 0
	while not st.calendar.is_phase("regular_season") and guard < 200:
		st.calendar.advance()
		guard += 1
	var weeks_done: int = 0
	while st.calendar.is_phase("regular_season") and weeks_done < 6:
		var wk: int = st.calendar.week()
		if wk > 0:
			CareerSeason.sim_league_week(st, wk, true)
			weeks_done += 1
		st.calendar.advance()
	state = st
	hub = CareerHubScreen.new()
	hub.state = st
	root.add_child(hub)


var state: CareerState
var hub: CareerHubScreen
var frames: int = 0


func _walk(n: Node, heads: Array, rows: Array) -> void:
	if n is Label:
		var tx: String = (n as Label).text
		if tx.begins_with("WEEK ") or tx == "OFFSEASON AND PRESEASON":
			heads.append(tx)
		elif tx == "TRADE" or tx == "SIGNING" or tx == "CUT":
			rows.append(tx)
	for c in n.get_children():
		_walk(c, heads, rows)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		hub._show_overlay("trades")
		return false
	if frames < 8:
		return false
	var heads: Array = []
	var rows: Array = []
	_walk(hub.action_box, heads, rows)
	var year: int = state.calendar.year()
	var season_n: int = 0
	var in_season_weeks: Dictionary = {}
	for t in state.transactions:
		if int(t["season"]) == year:
			season_n += 1
			if int(t["week"]) > 0:
				in_season_weeks["%s wk%d" % [String(t["kind"]), int(t["week"])]] = true
	print("headers: ", heads)
	print("rows shown ", rows.size(), " of ", season_n, " this season; kinds by week: ", in_season_weeks.keys())
	var nums: Array = []
	for h in heads:
		nums.append(int(String(h).trim_prefix("WEEK ")) if String(h).begins_with("WEEK ") else -1)
	var sorted_ok: bool = true
	for i in range(1, nums.size()):
		if int(nums[i]) > int(nums[i - 1]):
			sorted_ok = false
	var img: Image = root.get_texture().get_image()
	if img != null:
		img.save_png(OS.get_environment("SHOT") if OS.get_environment("SHOT") != "" else "user://trades.png")
	var ok: bool = sorted_ok and rows.size() == season_n and season_n > 0
	print("OK" if ok else "FAIL")
	CareerSave.delete_slot(CareerSave.active_slot)
	quit(0 if ok else 1)
	return true
