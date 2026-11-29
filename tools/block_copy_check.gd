extends SceneTree
## Uses a COPY of a save in slot dyj_test: blocks, save, reload.  CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/block_copy_check.gd
func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var slot: String = CareerSave.main_slot()
	var st: CareerState = CareerSave.load_slot(slot)["state"]
	print("loaded: ", st.calendar.describe(), " blocks used ", CareerSeason.blocks_done(st), " season keys ", st.season.keys(), " blocks_done ", st.season.get("blocks_done"))
	var n0: int = CareerSeason.blocks_done(st)
	while CareerSeason.blocks_done(st) < 3:
		CareerSeason.do_block(st, "scout_team", String(Practice.clusters(st.user_player().position)[0]["id"]))
	print("after: ", CareerSeason.blocks_done(st), " raw ", st.season.get("blocks_done"))
	CareerSave.save(st, slot)
	var back: CareerState = CareerSave.load_slot(slot)["state"]
	print("reloaded: blocks used ", CareerSeason.blocks_done(back), " raw ", back.season.get("blocks_done"))
	CareerSave.delete_slot(slot)
	quit(0)
