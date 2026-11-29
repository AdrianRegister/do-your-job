extends SceneTree
## Renders the field (snow and normal) to PNG files. Needs a window (not --headless):
## godot --path . --script res://tools/snow_shot.gd -- <output folder>
func _initialize() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "."
	var win: Window = root
	win.size = Vector2i(1000, 560)
	for snow in [true, false]:
		var f := FieldView.new()
		f.size = Vector2(1000, 520)
		root.add_child(f)
		f.set_state({"los_abs": 45.0, "dir": 1.0, "first_down_abs": 55.0, "left_color": Color(0.9, 0.35, 0.1), "right_color": Color(0.35, 0.15, 0.6),
				"left_name": "BENGALS", "right_name": "RAVENS", "off_color": Color(0.35, 0.15, 0.6), "def_color": Color(0.9, 0.35, 0.1),
				"show_players": true, "you_slot": "S_F", "you_on_offense": false, "snow": snow})
		for i in 8:
			await process_frame
		var img: Image = root.get_texture().get_image()
		img.save_png("%s/field_%s.png" % [out_dir, "snow" if snow else "green"])
		f.queue_free()
		await process_frame
	quit(0)
