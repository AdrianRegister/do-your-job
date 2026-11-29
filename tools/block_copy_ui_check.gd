extends SceneTree
## Opens a COPY of a save through the real Continue button and prints what the hub offers. CAREER_SLOT=dyj_test
var main: Control
var frames: int = 0
func _initialize() -> void:
	if not CareerSave.test_slot_or_quit(self):
		return
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)
func _process(_d: float) -> bool:
	if main == null:
		return false
	frames += 1
	if frames == 4:
		main.call("_on_continue_career")
	if frames == 10:
		var hub: CareerHubScreen = main.hub_screen
		print("hub week_blocks ", hub.week_blocks, " phase ", hub.state.calendar.describe())
		var texts: Array = []
		for c in hub.action_box.get_children():
			if c is Label:
				texts.append((c as Label).text)
			elif c is Button:
				texts.append("[" + (c as Button).text.replace("\n", " / ") + "]")
		print(texts)
		CareerSave.delete_slot(CareerSave.main_slot())
		quit(0)
		return true
	return false
