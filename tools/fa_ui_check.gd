extends SceneTree
## The hub's free agency / trade notice / deals screens build without errors.  CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/fa_ui_check.gd
var fails: int = 0
var hub: CareerHubScreen
var frame: int = 0
var st: CareerState


func ok(c: bool, msg: String) -> void:
	print(("  [pass] " if c else "FAIL: ") + msg)
	if not c:
		fails += 1


func _count_buttons(n: Node) -> int:
	var c: int = 1 if n is Button else 0
	for ch in n.get_children():
		c += _count_buttons(ch)
	return c


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	st = CareerState.new_career(DataLoader.preset_env(), 5)
	var req: Dictionary = {"position": "CB", "slot": "CB_L", "archetype": PlayerFactory.archetype_list("CB")[0]["id"], "points": {}, "letter": "B", "name": "Ui Tester", "number": 21, "college": "Test State", "height_in": 72, "weight_lb": 195}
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
	hub = CareerHubScreen.new()
	hub.state = st
	root.add_child(hub)


func _process(_d: float) -> bool:
	frame += 1
	if frame < 3:
		return false
	var rec: PlayerRecord = st.user_player()
	# a trade notice
	st.settings["trade_notice"] = {"season": 2026, "from": "DAL", "to": rec.team_id, "text": "You have been traded.", "price": "A team gave up a first.", "contract": Contracts.describe(rec.contract), "tier": "backup"}
	hub._refresh()
	ok(_count_buttons(hub.action_box) >= 2, "the trade notice shows with its button")
	st.settings.erase("trade_notice")
	# free agency, in the offseason it replaces the practice choices; here (a game week) it replaces the week
	FreeAgency.user_offers(st)
	hub._refresh()
	var offers: Array = st.settings["fa_offers"]["offers"]
	ok(_count_buttons(hub.action_box) >= offers.size() and offers.size() > 0, "one sign button per offer (%d)" % offers.size())
	hub._on_fa_pick(0)
	ok(not st.settings.has("fa_offers"), "picking an offer clears the offers")
	# cut: a free agent hub
	FreeAgency.release(st, rec, "play")
	FreeAgency.user_offers(st)
	hub._refresh()
	ok(hub.header.text.contains("Free agent"), "the cut hub says free agent")
	hub._on_fa_pick(0)
	ok(rec.team_id != "", "signed after the cut")
	hub._show_overlay("trades")
	ok(_count_buttons(hub.action_box) >= 1, "the deals page builds")
	print("DONE fails=%d" % fails)
	quit(1 if fails > 0 else 0)
	return true
