class_name CareerSlotsScreen
extends Control
## The saved careers: one card per save slot (the player, the team, where the career stands, when it was saved) with Load and Delete (after a
## confirmation), and a button for a new career. Signals: `load_slot(slot)`, `new_career`, `closed`.

signal closed
signal load_slot(slot: String)
signal new_career

const MUTED := Color(0.62, 0.68, 0.76)
const GOLD := Color(1.0, 0.84, 0.3)

var list_box: VBoxContainer
var info: Label
var new_btn: Button
var confirm: ConfirmationDialog
var _pending: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.09, 0.12)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	var title := Label.new()
	title.text = "SAVED CAREERS"
	title.add_theme_font_size_override("font_size", 26)
	top.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	new_btn = Button.new()
	new_btn.text = "New career"
	new_btn.pressed.connect(func() -> void: new_career.emit())
	top.add_child(new_btn)
	var back := Button.new()
	back.text = "Back to the menu"
	back.pressed.connect(func() -> void: closed.emit())
	top.add_child(back)
	info = Label.new()
	info.add_theme_color_override("font_color", MUTED)
	info.add_theme_font_size_override("font_size", 13)
	root.add_child(info)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(list_box)
	confirm = ConfirmationDialog.new()
	confirm.title = "Delete this career?"
	confirm.ok_button_text = "Delete it"
	confirm.cancel_button_text = "Keep it"
	confirm.confirmed.connect(_do_delete)
	add_child(confirm)
	_rebuild()


func _rebuild() -> void:
	for c in list_box.get_children():
		c.queue_free()
	var slots: Array = CareerSave.list_slots()
	var current: String = CareerSave.main_slot()
	for m in slots:
		list_box.add_child(_card(m, String(m["slot"]) == current))
	var full: bool = slots.size() >= CareerSave.MAX_SLOTS
	new_btn.disabled = full
	if slots.is_empty():
		info.text = "No saved careers yet. Start one with New career."
	elif full:
		info.text = "All %d save slots are in use. Delete a career to start a new one." % CareerSave.MAX_SLOTS
	else:
		info.text = "%d of %d save slots in use. A new career always gets its own slot; nothing you saved is overwritten." % [slots.size(), CareerSave.MAX_SLOTS]


func _card(m: Dictionary, current: bool) -> Control:
	var panel := PanelContainer.new()
	var mg := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mg.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(mg)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	mg.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)
	var head := Label.new()
	head.text = "%s   %s%s" % [String(m.get("player", "?")), String(m.get("position", "")), ("  -  " + String(m["team"])) if String(m.get("team", "")) != "" else ""]
	head.add_theme_font_size_override("font_size", 22)
	if current:
		head.add_theme_color_override("font_color", GOLD)
	col.add_child(head)
	var line := Label.new()
	line.text = String(m.get("when", ""))
	line.add_theme_font_size_override("font_size", 15)
	col.add_child(line)
	var small := Label.new()
	small.text = "%s   |   saved %s   |   slot %s%s" % [String(m.get("league", "")), CareerSave.when_text(int(m.get("saved_at", 0))), String(m["slot"]), "   |   the career you last played" if current else ""]
	small.add_theme_font_size_override("font_size", 12)
	small.add_theme_color_override("font_color", MUTED)
	col.add_child(small)
	var load_b := Button.new()
	load_b.text = "Load"
	load_b.custom_minimum_size = Vector2(110, 44)
	load_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	load_b.pressed.connect(func() -> void: load_slot.emit(String(m["slot"])))
	row.add_child(load_b)
	var del_b := Button.new()
	del_b.text = "Delete"
	del_b.custom_minimum_size = Vector2(90, 44)
	del_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	del_b.pressed.connect(_ask_delete.bind(m))
	row.add_child(del_b)
	return panel


func _ask_delete(m: Dictionary) -> void:
	_pending = String(m["slot"])
	confirm.dialog_text = "Delete %s's career (%s, %s)?\nThis cannot be undone." % [String(m.get("player", "?")), String(m.get("team", "")), String(m.get("when", ""))]
	confirm.popup_centered(Vector2i(460, 150))


func _do_delete() -> void:
	if _pending == "":
		return
	CareerSave.delete_slot(_pending)
	_pending = ""
	_rebuild()
