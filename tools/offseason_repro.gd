extends SceneTree
## Runs the offseason of a saved career in memory (nothing is saved) to reproduce a crash.  godot --headless --path . --script res://tools/offseason_repro.gd -- <slot>
func _initialize() -> void:
	var slot: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else CareerSave.main_slot()
	var r: Dictionary = CareerSave.load_slot(slot)
	var st: CareerState = r["state"]
	print("loaded: ", st.calendar.describe())
	var out: Dictionary = CareerOffseason.run(st, false, false)
	print("offseason ran: ", out.keys())
	quit(0)
