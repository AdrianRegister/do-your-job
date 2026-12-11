class_name CareerIntroScreen
extends Control
## Career mode, screens 2 and 3: the combine and the draft. Set `state` (a created career) before adding it to the tree.
## The combine screen lets the user skip drills, choose an extra (interviews or a pro-day re-run), and shows the results,
## his athletic score, grade and projected round. The draft screen reveals the 56 picks one after another.

signal closed

const MUTED := "muted"
const GOLD := "accent"
const GREEN := "good"
var SLOT: String = CareerSave.main_slot()
const ATHLETIC: Array = ["forty", "bench", "vertical", "broad", "cone", "shuttle"]

var state: CareerState
var solo: bool = false             # only the combine, for a new player in a world that is already running (the draft is the league's)
var engine: DraftEngine
var stage: String = "combine"
var root_box: Control
var attend: Dictionary = {}        # drill -> CheckBox
var extra_opt: OptionButton
var pro_opt: OptionButton
var run_btn: Button
var results_box: VBoxContainer
var next_btn: Button
var board: RichTextLabel
var draft_status: Label
var skip_btn: Button
var _timer: Timer
var _reveal: int = 0
var _user_pick_index: int = -1
var summary_text: String = ""
var tier_names: Dictionary = {"starter": "Starter", "role": "Role player", "backup": "Backup", "practice_squad": "Practice squad"}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiTheme.background())
	if solo:
		_build_combine()
		return
	if state.rosters.is_empty():
		CareerSetup.start_league(state)
		engine = CareerSetup.prepare_draft(state)
		CareerSave.save(state, SLOT)
		_build_combine()
		return
	# resuming a saved intro: the league and the class already exist
	engine = CareerSetup.engine(state)
	if engine.done:
		if state.calendar.in_intro:
			state.advance()
		closed.emit()
	elif bool(state.user_player().combine.get("ran", false)):
		_build_draft()
	else:
		_build_combine()


func _label(text: String, size: int = 14, color: String = "text", wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	UiTheme.role(l, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l


func _swap(new_root: Control) -> void:
	if root_box != null:
		root_box.queue_free()
	root_box = new_root
	add_child(root_box)


# --------------------------------------------------------------------- combine

func _build_combine() -> void:
	stage = "combine"
	var user: PlayerRecord = state.user_player()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiTheme.sp(40))
	center.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(440, 0)
	left.add_theme_constant_override("separation", UiTheme.sp(8))
	var left_card := UiTheme.card()
	left_card.add_child(left)
	cols.add_child(left_card)
	var ttl := _label("The combine", 30)
	ttl.theme_type_variation = &"LabelHeading"
	left.add_child(ttl)
	left.add_child(_label("%s, %s, %d in, %d lb. Overall %d, maximum potential %s." % [user.name, String(PlayerFactory.archetype(user.position, user.archetype).get("label", user.position)),
			user.height_in, user.weight_lb, roundi(CareerProgression.overall(user)), String(user.potential["letter"])], 14, MUTED))
	if solo:
		left.add_child(_label("The draft is at the start of the next season: the combine moves your stock before it.", 14, GOLD))
	else:
		var proj: Dictionary = engine.projection(user.id)
		left.add_child(_label("Scouts project you: %s (before the combine)." % String(proj["text"]), 14, GOLD))
	left.add_child(_label("Skipping a drill hides a weakness, but scouts treat it as a red flag (a penalty to your grade).", 13, MUTED))
	attend = {}
	for dr in Combine.drills():
		var cb := CheckBox.new()
		cb.text = Combine.label(String(dr))
		cb.button_pressed = true
		left.add_child(cb)
		attend[dr] = cb
	left.add_child(_label("Where do you put your extra effort?", 14))
	extra_opt = OptionButton.new()
	extra_opt.add_item("Rest (no extra)")
	extra_opt.add_item("Interviews with the teams (coaches like you)")
	extra_opt.add_item("Pro-day workout (re-run one drill, the better result counts)")
	left.add_child(extra_opt)
	pro_opt = OptionButton.new()
	for dr2 in Combine.drills():
		pro_opt.add_item(Combine.label(String(dr2)))
	left.add_child(pro_opt)
	run_btn = UiTheme.button("", "primary")
	run_btn.text = "Run the combine"
	run_btn.custom_minimum_size = Vector2(0, 44)
	run_btn.pressed.connect(_on_run_combine)
	left.add_child(run_btn)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(520, 0)
	right.add_theme_constant_override("separation", UiTheme.sp(6))
	var right_card := UiTheme.card()
	right_card.add_child(right)
	cols.add_child(right_card)
	results_box = VBoxContainer.new()
	results_box.add_theme_constant_override("separation", UiTheme.sp(4))
	right.add_child(results_box)
	results_box.add_child(_label("Your results will appear here.", 14, MUTED))
	next_btn = UiTheme.button("", "primary")
	next_btn.text = "Back to the league" if solo else "Continue to the draft"
	next_btn.custom_minimum_size = Vector2(0, 44)
	next_btn.disabled = true
	next_btn.pressed.connect(_back_to_league if solo else _build_draft)
	right.add_child(next_btn)
	_swap(center)


func choices() -> Dictionary:
	var skip: Array = []
	for dr in attend:
		if not (attend[dr] as CheckBox).button_pressed:
			skip.append(dr)
	var extra: String = ["none", "interviews", "pro_day"][extra_opt.selected]
	return {"skip": skip, "extra": extra, "pro_day_drill": String(Combine.drills()[pro_opt.selected])}


func _on_run_combine() -> void:
	run_btn.disabled = true
	for dr in attend:
		(attend[dr] as CheckBox).disabled = true
	extra_opt.disabled = true
	pro_opt.disabled = true
	var res: Dictionary = CareerSetup.run_user_combine(state, choices())
	if not solo:
		engine = CareerSetup.engine(state)
	for c in results_box.get_children():
		c.queue_free()
	results_box.add_child(_label("YOUR RESULTS", 22))
	var user: PlayerRecord = state.user_player()
	for dr in Combine.drills():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.sp(8))
		var nm := _label(Combine.label(String(dr)), 14, "text", false)
		nm.custom_minimum_size = Vector2(220, 0)
		row.add_child(nm)
		if (res["skipped"] as Array).has(dr):
			row.add_child(_label("skipped", 14, "bad", false))
		else:
			var v: float = float(res["results"][dr])
			var txt: String = ("%.0f%%" % v) if dr == "position" else ("%.2f" % v if dr in ["forty", "cone", "shuttle"] else "%d" % roundi(v))
			var val := _label(txt, 14, "text", false)
			val.custom_minimum_size = Vector2(60, 0)
			row.add_child(val)
			var bar := ProgressBar.new()
			bar.min_value = 0
			bar.max_value = 100
			bar.value = float(res["pct"][dr])
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(140, 14)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(bar)
			row.add_child(_label("%dth" % roundi(float(res["pct"][dr])), 13, MUTED, false))
		results_box.add_child(row)
	results_box.add_child(_label("Athletic score %.1f / 10    Combine grade %d" % [float(res["athletic"]), roundi(float(res["grade"]))], 18, GOLD))
	if solo:
		results_box.add_child(_label("Draft stock %.1f (it was %.1f before the combine). Where you go depends on the class you are in, and on what the teams need." % [float(user.combine.get("stock", 0.0)), float(user.combine.get("stock_before", 0.0))], 15, GREEN))
		CareerSave.save(state, SLOT)
		next_btn.disabled = false
		return
	var proj: Dictionary = engine.projection(user.id)
	results_box.add_child(_label("Projection now: %s (stock rank %d of %d)" % [String(proj["text"]), int(proj["rank"]), engine.class_ids.size()], 16, GREEN))
	var news: Dictionary = CareerSetup.combine_news(state, 3)
	results_box.add_child(_label("Risers: %s" % ", ".join((news["risers"] as Array).map(func(r): return _short(String(r[1])))), 13, MUTED))
	results_box.add_child(_label("Fallers: %s" % ", ".join((news["fallers"] as Array).map(func(r): return _short(String(r[1])))), 13, MUTED))
	state.advance()   # on to the draft
	CareerSave.save(state, SLOT)
	next_btn.disabled = false


func _back_to_league() -> void:
	closed.emit()


func _short(id: String) -> String:
	var r: PlayerRecord = state.players[id]
	return "%s (%s)" % [r.name, DepthRules.detail_of(r)]


# ------------------------------------------------------------------------ draft

func _build_draft() -> void:
	stage = "draft"
	var drafted: DraftEngine = CareerSetup.run_draft(state)
	engine = drafted
	CareerSave.save(state, SLOT)
	_user_pick_index = -1
	for i in drafted.picks.size():
		if String(drafted.picks[i]["id"]) == drafted.user_id:
			_user_pick_index = i
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 120
	box.offset_right = -120
	box.offset_top = 40
	box.offset_bottom = -40
	box.add_theme_constant_override("separation", UiTheme.sp(8))
	var dt := _label("The draft", 34)
	dt.theme_type_variation = &"LabelTitle"
	box.add_child(dt)
	draft_status = _label("", 16, GOLD)
	box.add_child(draft_status)
	var board_card := UiTheme.card()
	board_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(board_card)
	board = RichTextLabel.new()
	board.bbcode_enabled = true
	board.scroll_following = true
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.add_theme_font_size_override("normal_font_size", UiTheme.fs(16))
	board_card.add_child(board)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.sp(12))
	box.add_child(row)
	skip_btn = UiTheme.button("Skip to the end")
	skip_btn.pressed.connect(_skip_draft)
	row.add_child(skip_btn)
	_swap(box)
	_reveal = 0
	_timer = Timer.new()
	_timer.wait_time = 0.06
	_timer.timeout.connect(_reveal_next)
	add_child(_timer)
	_timer.start()


func _line(pk: Dictionary) -> String:
	var rec: PlayerRecord = state.players[pk["id"]]
	var team: TeamRoster = state.rosters[pk["team"]]
	var txt: String = "Round %d, pick %d (#%d): %s select %s, %s %s." % [int(pk["round"]), int(pk["pick"]), int(pk.get("overall", pk["pick"])),
			team.display_name(), rec.name, DepthRules.detail_of(rec), ("(%s)" % rec.archetype.replace("_", " ")) if rec.archetype != "" else ""]
	if String(pk["id"]) == engine.user_id:
		return "[color=#ffd54d][b]%s  THAT'S YOU![/b][/color]" % txt
	return txt


func _reveal_next() -> void:
	if _reveal >= engine.picks.size():
		_timer.stop()
		_finish_draft()
		return
	var pk: Dictionary = engine.picks[_reveal]
	board.append_text(UiTheme.bb(_line(pk) + "\n"))
	draft_status.text = "Pick %d of %d" % [_reveal + 1, engine.picks.size()]
	_reveal += 1


func _skip_draft() -> void:
	while _reveal < engine.picks.size():
		_reveal_next()


func _finish_draft() -> void:
	skip_btn.disabled = true
	var user: PlayerRecord = state.user_player()
	var d: Dictionary = user.draft
	var team: TeamRoster = state.rosters[user.team_id]
	var lines: Array = []
	if bool(d.get("undrafted", false)):
		board.append_text(UiTheme.bb("\n[color=#ff9d80]Seven rounds pass and your name is not called.[/color]\n"))
		lines.append("Undrafted. %s sign you to their practice squad." % team.display_name())
	else:
		lines.append("Drafted #%d overall (round %d) by the %s." % [int(d["pick"]), int(d["round"]), team.display_name()])
	lines.append("Squad status: %s. %s." % [String(tier_names.get(user.squad_tier, user.squad_tier)), ("You are penciled in as the starter at %s" % Slots.label(user.slot)) if team.pinned.has(user.slot) else "Earn your way up the depth chart"])
	lines.append("Rookie contract: %d years. Jersey #%d." % [int(user.contract.get("years", 0)), user.number])
	state.advance()   # rookie signing
	CareerSave.save(state, SLOT)
	draft_status.text = "The draft is over."
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", UiTheme.sp(6))
	for l in lines:
		panel.add_child(_label(String(l), 18, GOLD if lines.find(l) == 0 else "text"))
	var done := UiTheme.button("", "primary")
	done.text = "Finish (your career is saved)"
	done.custom_minimum_size = Vector2(0, 44)
	done.pressed.connect(func() -> void:
		state.advance()
		CareerSave.save(state, SLOT)
		closed.emit())
	panel.add_child(done)
	(board.get_parent().get_parent() as VBoxContainer).add_child(panel)
	summary_text = "\n".join(lines)
