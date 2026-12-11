class_name CareerCreateScreen
extends Control
## Career mode, screen 1: create your player. Choose a position and slot, an archetype (the starting stat template), spend
## a small pool of points, choose your maximum potential, name him. "Create" starts a mini-league career and saves it.

signal closed
signal created(state: CareerState)

const MUTED := "muted"
const GOLD := "accent"
const LETTER_TEXT := {
	"A+": "Generational talent: the ceiling of a perennial All-Pro.",
	"A": "A future All-Pro if everything goes right.",
	"B+": "A Pro Bowl ceiling.",
	"B": "A quality starter for years.",
	"C+": "A solid starter at his best.",
	"C": "A role player who can start on a thin team.",
	"D+": "A backup who may get his chances.",
	"D": "A career backup: depth, special teams, a long career.",
	"F": "A practice squad lifer: a long shot to play much.",
}

var pos_id: String = "OL"
var points: Dictionary = {}
var base_stats: Dictionary = {}

var pos_opt: OptionButton
var slot_opt: OptionButton
var arch_opt: OptionButton
var letter_opt: OptionButton
var name_edit: LineEdit
var number_spin: SpinBox
var college_edit: LineEdit
var height_spin: SpinBox
var weight_spin: SpinBox
var blurb: Label
var letter_blurb: Label
var points_label: Label
var overall_label: Label
var error_label: Label
var create_btn: Button
var stat_box: VBoxContainer
var stat_rows: Dictionary = {}     # stat -> {bar, value, minus, plus}
var form_root: Control
var done_root: Control
var _slots: Array = []
var _archs: Array = []
var created_state: CareerState
var created_save: Dictionary = {}
var extend_state: CareerState         # set: a NEW player for a career that ended (same world, same save); else a whole new career


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiTheme.background())
	form_root = _build_form()
	add_child(form_root)
	_on_position_changed(0)


func _label(text: String, size: int = 14, color: String = "text") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	UiTheme.role(l, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _row(parent: Control, caption: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var l := _label(caption)
	l.custom_minimum_size = Vector2(110, 0)
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)


func _build_form() -> Control:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiTheme.sp(40))
	center.add_child(cols)

	# left: who he is
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(470, 0)
	left.add_theme_constant_override("separation", UiTheme.sp(10))
	var left_card := UiTheme.card()
	left_card.add_child(left)
	cols.add_child(left_card)
	var ttl := _label("Create your player", 30)
	ttl.theme_type_variation = &"LabelHeading"
	left.add_child(ttl)
	left.add_child(_label("You start at 21. The potential you choose sets how good a rookie you are (an A+ can start as a rookie, a C is a backup) and how far you can go.", 13, MUTED))
	pos_opt = OptionButton.new()
	for p in PlayerFactory.playable_positions():
		pos_opt.add_item(String(PlayerFactory.archetypes()["positions"][p]["label"]))
	pos_opt.item_selected.connect(_on_position_changed)
	_row(left, "Position", pos_opt)
	slot_opt = OptionButton.new()
	slot_opt.item_selected.connect(func(_i: int) -> void:
		_apply_typical_body()
		_refresh())
	_row(left, "Slot", slot_opt)
	arch_opt = OptionButton.new()
	arch_opt.item_selected.connect(_on_arch_changed)
	_row(left, "Archetype", arch_opt)
	blurb = _label("", 13, MUTED)
	left.add_child(blurb)
	letter_opt = OptionButton.new()
	for l in CareerPotential.letters():
		letter_opt.add_item(String(l))
	letter_opt.select(CareerPotential.letters().find("B"))
	letter_opt.item_selected.connect(func(_i: int) -> void: _refresh())
	_row(left, "Max potential", letter_opt)
	letter_blurb = _label("", 13, MUTED)
	left.add_child(letter_blurb)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "First Last"
	name_edit.text_changed.connect(func(_t: String) -> void: _refresh())
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", UiTheme.sp(6))
	name_row.add_child(name_edit)
	var random_btn := Button.new()
	random_btn.text = "Random name"
	random_btn.tooltip_text = "A name made the same way as every generated player's name"
	random_btn.pressed.connect(_on_random_name)
	name_row.add_child(random_btn)
	_row(left, "Name", name_row)
	number_spin = SpinBox.new()
	number_spin.min_value = 1
	number_spin.max_value = 99
	number_spin.value = 12
	_row(left, "Number", number_spin)
	college_edit = LineEdit.new()
	college_edit.placeholder_text = "College"
	college_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var college_row := HBoxContainer.new()
	college_row.add_theme_constant_override("separation", UiTheme.sp(6))
	college_row.add_child(college_edit)
	var college_btn := Button.new()
	college_btn.text = "Random college"
	college_btn.tooltip_text = "One of the country's 50 biggest college football programs (the colleges every generated prospect comes from)"
	college_btn.pressed.connect(_on_random_college)
	college_row.add_child(college_btn)
	_row(left, "College", college_row)
	height_spin = SpinBox.new()
	height_spin.min_value = 64
	height_spin.max_value = 84
	height_spin.value = 74
	height_spin.suffix = " in"
	_row(left, "Height", height_spin)
	weight_spin = SpinBox.new()
	weight_spin.min_value = 160
	weight_spin.max_value = 380
	weight_spin.value = 220
	weight_spin.suffix = " lb"
	_row(left, "Weight", weight_spin)

	# right: his ratings
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(430, 0)
	right.add_theme_constant_override("separation", UiTheme.sp(6))
	var right_card := UiTheme.card()
	right_card.add_child(right)
	cols.add_child(right_card)
	overall_label = _label("", 24, GOLD)
	right.add_child(overall_label)
	points_label = _label("", 14)
	right.add_child(points_label)
	stat_box = VBoxContainer.new()
	stat_box.add_theme_constant_override("separation", UiTheme.sp(4))
	right.add_child(stat_box)
	error_label = _label("", 13, "bad")
	right.add_child(error_label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", UiTheme.sp(12))
	right.add_child(buttons)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(back)
	var reset := Button.new()
	reset.text = "Reset points"
	reset.pressed.connect(_reset_points)
	buttons.add_child(reset)
	create_btn = UiTheme.button("", "primary")
	create_btn.text = "Start my career"
	create_btn.custom_minimum_size = Vector2(190, 44)
	create_btn.pressed.connect(_on_create)
	buttons.add_child(create_btn)
	return center


func _on_position_changed(_i: int) -> void:
	pos_id = String(PlayerFactory.playable_positions()[pos_opt.selected])
	_slots = PlayerFactory.slots_for(pos_id)
	slot_opt.clear()
	for s in _slots:
		slot_opt.add_item("%s (%s)" % [Slots.label(String(s)), String(PlayerFactory.detail_for_slot(pos_id, String(s)))])
	_archs = PlayerFactory.archetype_list(pos_id)
	arch_opt.clear()
	for a in _archs:
		arch_opt.add_item(String(a["label"]))
	_on_arch_changed(0)


func _on_arch_changed(_i: int) -> void:
	var a: Dictionary = _archs[arch_opt.selected]
	blurb.text = String(a["blurb"])
	if a.has("default_detail"):
		var want: String = String(a["default_detail"])
		for i in _slots.size():
			if PlayerFactory.detail_for_slot(pos_id, String(_slots[i])) == want:
				slot_opt.select(i)
				break
	base_stats = PlayerFactory.template_stats(pos_id, String(a["id"]))
	_apply_typical_body()
	_reset_points()


## A new position, slot or archetype puts his height and weight at the typical body for it (he can still change them).
func _apply_typical_body() -> void:
	if height_spin == null or weight_spin == null or slot_opt.selected < 0 or arch_opt.selected < 0:
		return
	var b: Dictionary = PlayerFactory.typical_body(pos_id, String(_slots[slot_opt.selected]), String(_archs[arch_opt.selected]["id"]))
	height_spin.value = int(b["height_in"])
	weight_spin.value = int(b["weight_lb"])


func _reset_points() -> void:
	points = {}
	_rebuild_stats()
	_refresh()


func _rebuild_stats() -> void:
	for c in stat_box.get_children():
		c.queue_free()
	stat_rows = {}
	for k in base_stats:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.sp(8))
		var name_l := _label(String(k).replace("_", " ").capitalize(), 14)
		name_l.custom_minimum_size = Vector2(130, 0)
		row.add_child(name_l)
		var bar := ProgressBar.new()
		bar.min_value = 25
		bar.max_value = 99
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(150, 16)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var val := _label("", 14)
		val.custom_minimum_size = Vector2(30, 0)
		row.add_child(val)
		var minus := Button.new()
		minus.text = "-"
		minus.pressed.connect(_bump.bind(String(k), -1))
		row.add_child(minus)
		var plus := Button.new()
		plus.text = "+"
		plus.pressed.connect(_bump.bind(String(k), 1))
		row.add_child(plus)
		stat_box.add_child(row)
		stat_rows[k] = {"bar": bar, "value": val, "minus": minus, "plus": plus}


func _bump(stat: String, d: int) -> void:
	var cur: int = int(points.get(stat, 0))
	var nxt: int = cur + d
	if nxt < 0 or nxt > int(PlayerFactory.archetypes()["max_per_stat"]):
		return
	if d > 0 and _spent() >= int(PlayerFactory.archetypes()["pool_points"]):
		return
	points[stat] = nxt
	_refresh()


func _spent() -> int:
	var t: int = 0
	for k in points:
		t += int(points[k])
	return t


func request() -> Dictionary:
	var slot: String = String(_slots[slot_opt.selected]) if slot_opt.selected >= 0 else ""
	return {"position": pos_id, "slot": slot, "archetype": String(_archs[arch_opt.selected]["id"]), "points": points.duplicate(),
			"letter": String(CareerPotential.letters()[letter_opt.selected]), "name": name_edit.text, "number": int(number_spin.value),
			"college": college_edit.text, "height_in": int(height_spin.value), "weight_lb": int(weight_spin.value)}


func _refresh() -> void:
	if stat_rows.is_empty() or slot_opt.selected < 0:
		return
	var req: Dictionary = request()
	var stats: Dictionary = PlayerFactory.creation_stats(req)
	for k in stat_rows:
		var v: float = float(stats[k])
		var pts: int = int(points.get(k, 0))
		stat_rows[k]["bar"].value = v
		stat_rows[k]["value"].text = str(roundi(v))
		stat_rows[k]["minus"].disabled = pts <= 0
		stat_rows[k]["plus"].disabled = pts >= int(PlayerFactory.archetypes()["max_per_stat"]) or _spent() >= int(PlayerFactory.archetypes()["pool_points"])
		UiTheme.role(stat_rows[k]["value"], GOLD if pts > 0 else "text")
	var detail: String = PlayerFactory.detail_for_slot(pos_id, String(req["slot"]))
	var o: float = DepthRules.overall_at(stats, DepthRules.kind_for_detail(detail))
	overall_label.text = "Starting overall: %d" % roundi(o)
	points_label.text = "Points to spend: %d of %d" % [int(PlayerFactory.archetypes()["pool_points"]) - _spent(), int(PlayerFactory.archetypes()["pool_points"])]
	letter_blurb.text = "%s  You choose the most you can become; you may not reach it." % String(LETTER_TEXT.get(String(req["letter"]), ""))
	error_label.text = ""
	var err: String = PlayerFactory.validate_creation(req)
	create_btn.disabled = err != ""
	if err != "" and name_edit.text.strip_edges() != "":
		error_label.text = err


var _used_names: Dictionary = {}


## A generated name, from the same function that names every generated player (PlayerFactory.random_name); it avoids the names of the
## real players on the starting rosters and the ones this button already gave.
func _on_random_name() -> void:
	if _used_names.is_empty():
		for t in DataLoader.load_teams().values():
			for p in (t as Team).all_players():
				_used_names[(p as Player).full_name] = true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	name_edit.text = PlayerFactory.random_name(rng, _used_names)
	_refresh()


## One of the fifty colleges every generated prospect's college comes from (PlayerFactory.random_college).
func _on_random_college() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	college_edit.text = PlayerFactory.random_college(rng)


func _on_create() -> void:
	if extend_state != null:
		_on_create_next()
		return
	var req: Dictionary = request()
	var seed: int = int(Time.get_ticks_usec()) % 2000000000 + 1
	var st: CareerState = CareerState.new_career("full", seed, "%s's career" % String(req["name"]).strip_edges())
	var made: Dictionary = PlayerFactory.create_user_player(st.new_player_id(st.calendar.season), req, st.rng())
	if not bool(made["ok"]):
		error_label.text = String(made["error"])
		return
	var rec: PlayerRecord = made["record"]
	st.add_player(rec)
	st.user_player_id = rec.id
	st.log_event("career", "%s creates a %s with %s potential." % [rec.name, String(PlayerFactory.archetype(rec.position, rec.archetype)["label"]), String(rec.potential["letter"])])
	created_state = st
	st.advance()   # the intro moves on to the combine
	created_save = CareerSave.save(st, CareerSave.begin_new_slot())      # a new career gets its own slot: nothing saved is overwritten
	_show_done(rec)


## The next player of a career that ended: he joins the world as a prospect of the next draft.
func _on_create_next() -> void:
	var made: Dictionary = CareerNext.add_player(extend_state, request())
	if not bool(made["ok"]):
		error_label.text = String(made["error"])
		return
	created_state = extend_state
	created_save = CareerSave.save(extend_state, CareerSave.main_slot())
	_show_done(made["record"])


func _show_done(rec: PlayerRecord) -> void:
	form_root.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", UiTheme.sp(10))
	center.add_child(box)
	box.add_child(_label(rec.name, 34))
	var arch_label: String = String(PlayerFactory.archetype(rec.position, rec.archetype)["label"])
	box.add_child(_label("#%d, %s (%s), age %d, %d in, %d lb" % [rec.number, arch_label, rec.slot, rec.age, rec.height_in, rec.weight_lb], 15, MUTED))
	box.add_child(_label("Overall %d    Maximum potential %s" % [roundi(CareerProgression.overall(rec)), String(rec.potential["letter"])], 20, GOLD))
	var saved: bool = bool(created_save.get("ok", false))
	box.add_child(_label("Career saved." if saved else "Could not save: %s" % String(created_save.get("error", "")), 14, "good" if saved else "bad"))
	box.add_child(_label(("Next: the league plays on. You enter the %d draft at the start of the next season." % int(rec.draft.get("season", 0))) if extend_state != null else "Next: the combine, then the draft.", 13, MUTED))
	var go_btn := Button.new()
	go_btn.text = "Go to the league" if extend_state != null else "Go to the combine"
	go_btn.custom_minimum_size = Vector2(0, 44)
	go_btn.pressed.connect(func() -> void: created.emit(created_state))
	box.add_child(go_btn)
	var ok_btn := Button.new()
	ok_btn.text = "Back to the menu (your player is saved)"
	ok_btn.pressed.connect(func() -> void: closed.emit())
	box.add_child(ok_btn)
	done_root = center
	add_child(center)
