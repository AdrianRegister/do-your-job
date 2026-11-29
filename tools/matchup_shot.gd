extends SceneTree
## Renders the career hub with the matchup card to a PNG. Needs a window (not --headless):
## CAREER_SLOT=dyj_test godot --path . --script res://tools/matchup_shot.gd -- <output file> [weeks to play first]
var hub: CareerHubScreen
var st: CareerState
var frame: int = 0
var out: String = "matchup.png"


func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	out = a[0] if a.size() > 0 else "matchup.png"
	var weeks: int = int(a[1]) if a.size() > 1 else 3
	st = CareerState.new_career(DataLoader.preset_env(), 5)
	var req: Dictionary = {"position": "S", "slot": "S_F", "archetype": PlayerFactory.archetype_list("S")[0]["id"], "points": {}, "letter": "B", "name": "Card Tester", "number": 12, "college": "Test State", "height_in": 72, "weight_lb": 205}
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
	for i in 7:
		CareerSeason.offseason_block(st, "install", "")
	CareerSeason.preseason_step(st)
	for w in weeks:
		CareerSeason.auto_week(st, ["technique", "install", "film"])
	for b in 3:
		CareerSeason.do_block(st, "install", "")
	if a.size() > 2 and a[2] == "fa":
		st.user_player().contract["years"] = 0      # his deal is over: the free agency screen
		FreeAgency.user_offers(st)
	root.size = Vector2i(1280, 800)
	hub = CareerHubScreen.new()
	hub.state = st
	root.add_child(hub)


func _process(_d: float) -> bool:
	frame += 1
	if frame == 10:
		var img: Image = root.get_texture().get_image()
		img.save_png(out)
		print("saved ", out, " ", img.get_size())
		quit(0)
	return false
