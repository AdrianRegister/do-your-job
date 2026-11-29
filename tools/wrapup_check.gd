extends SceneTree
## Season wrap-up on a COPY of a save (slot dyj_test): completes the last history row (MVP, bracket) and builds the screen's text.
## CAREER_SLOT=dyj_test godot --headless --path . --script res://tools/wrapup_check.gd
func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	var slot: String = CareerSave.main_slot()
	var st: CareerState = CareerSave.load_slot(slot)["state"]
	print("history rows ", st.history.size(), " season ", st.season.get("year"), " has awards ", st.season.has("awards"))
	CareerSeasonEnd.complete_row(st)
	var row: Dictionary = st.history[st.history.size() - 1]
	print("winners ", (row["awards"]["winners"] as Dictionary).keys(), " mvp ", st.players[String(row["awards"]["winners"].get("MVP", st.user_player_id))].name)
	print("playoff rounds ", (row.get("playoffs", {}) as Dictionary).get("rounds", []).size(), " candidates ", (row["awards"].get("candidates", {}) as Dictionary).keys())
	var scr := SeasonWrapupScreen.new()
	scr.state = st
	root.add_child(scr)
	await process_frame
	await process_frame
	print("tabs ", scr.tabs.get_tab_count())
	for i in scr.tabs.get_tab_count():
		var c: Control = scr.tabs.get_child(i)
		if c is RichTextLabel:
			print("--- ", c.name, "\n", (c as RichTextLabel).get_parsed_text().substr(0, 1500))
		else:
			for cc in _all_rich(c):
				print("--- ", c.name, " / part\n", (cc as RichTextLabel).get_parsed_text().substr(0, 700))
	CareerSave.save(st, slot)
	var back: CareerState = CareerSave.load_slot(slot)["state"]
	print("reload: mvp kept ", (back.history[back.history.size() - 1]["awards"]["winners"] as Dictionary).has("MVP"))
	CareerSave.delete_slot(slot)
	quit(0)


func _all_rich(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is RichTextLabel:
			out.append(c)
		else:
			out.append_array(_all_rich(c))
	return out
