extends Control
## Menu + game screen + recap, built in code. One button drives everything:
##   presnap  -> "Snap the ball"  -> the play animates, THEN the result text appears
##   postsnap -> "Next play"      -> coordinators send in the next call
##   (game over) -> recap screen with your position stats

const GREEN := "#6ddf7a"
const RED := "#ff6b6b"
const MUTED := "muted"
const GOLD := "accent"

var teams: Dictionary = {}
var playbook: Playbook
var game: GameState
var role: PlayerRole
var ctx: PlayContext
var phase: String = "menu"
var busy: bool = false

var _pending_log: String = ""
var _pending_odds: String = ""

# menu
var menu_root: Control
var team_opt: OptionButton
var opp_opt: OptionButton
var opp_keys: Array = []
var group_opt: OptionButton
var slot_opt: OptionButton
var team_keys: Array = []
var group_keys: Array = []
var slot_keys: Array = []

# game
var game_root: Control
var recap_root: Control
var score_label: Label
var field: FieldView
var rep_label: RichTextLabel         # result of your last rep (right column)
# the pre-snap card (popup)
var popup_root: Control
var pop_title: Label
var pop_calls: RichTextLabel
var pop_assign: RichTextLabel
var pop_snap: Button
var pop_hide: Button
var _popup_hidden: bool = false
var _pop_calls_text: String = ""
var _pop_assign_text: String = ""
var log_box: RichTextLabel
var action_btn: Button
var you_panel: StatPanel
var opp_panel: StatPanel
var _snap_m: Matchup = null          # the matchup of the snap being shown (the defender's card is corrected to it afterwards)
var odds_label: RichTextLabel
var odds_bar: ProgressBar
var decision_box: VBoxContainer
var mom_bar: ProgressBar
var mom_label: Label
var flavor_lbl: Label
var live_box: RichTextLabel
var auto_off: bool = false          # tools can switch the auto-play off
var cur_m: Matchup
var stance: String = "balanced"      # the stance for the technique groups: coach | conservative | balanced | aggressive
var picks: Dictionary = {}           # group id -> option key: choices you made yourself, kept from snap to snap (read groups are not kept)
var _stance_slot: String = ""        # whose stance and picks these are (they reset when you change spot)
const STANCES: Array = [["coach", "Coach's call"], ["conservative", "Conservative"], ["balanced", "Balanced"], ["aggressive", "Aggressive"]]
const STANCE_TIPS: Dictionary = {
	"coach": "The coach picks the best option on what you can see: your man's style, and your read (a wrong read gives a wrong call).",
	"conservative": "Safe options: low risk, low stamina cost, no flags.",
	"balanced": "The default option in every group.",
	"aggressive": "The high-risk, high-reward option in every group."}


func _ready() -> void:
	teams = DataLoader.load_teams()
	playbook = Playbook.from_file()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_window().theme = UiTheme.theme()
	add_child(UiTheme.background())

	_build_menu()
	_build_game()
	_build_popup()
	_show_menu()


# ------------------------------------------------------------------- menu

func _build_menu() -> void:
	menu_root = CenterContainer.new()
	menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu_root)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiTheme.sp(36))
	menu_root.add_child(cols)

	# ---- left: the title and the career (the main way to play)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(470, 0)
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.add_theme_constant_override("separation", UiTheme.sp(10))
	cols.add_child(left)
	var title := Label.new()
	title.text = "Do Your Job"
	title.theme_type_variation = &"LabelTitle"
	title.add_theme_font_size_override("font_size", UiTheme.fs(54))
	left.add_child(title)
	var sub := Label.new()
	sub.text = "The coordinator calls the play. You win your matchup."
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.role(sub, MUTED)
	left.add_child(sub)
	left.add_child(_gap(18))
	left.add_child(_menu_section("CAREER"))
	continue_btn = UiTheme.button("Continue career", "primary")
	continue_btn.pressed.connect(_on_continue_career)
	left.add_child(continue_btn)
	var career_btn := UiTheme.button("New career: create a player")
	career_btn.pressed.connect(_open_career_create)
	left.add_child(career_btn)
	saves_btn = UiTheme.button("Saved careers")
	saves_btn.pressed.connect(_open_slots)
	left.add_child(saves_btn)
	_refresh_continue()
	left.add_child(_gap(18))
	left.add_child(_menu_section("APPEARANCE"))
	var ts := ThemeSwitch.new()
	ts.theme_type_variation = &""
	ts.alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(ts)
	left.add_child(_gap(10))
	var note := Label.new()
	note.text = "Ratings are approximate, hand-assigned (see data/teams.json)."
	note.add_theme_font_size_override("font_size", UiTheme.fs(11))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.role(note, "faint")
	left.add_child(note)

	# ---- right: a single exhibition game
	var card := UiTheme.card()
	card.custom_minimum_size = Vector2(600, 0)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cols.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.sp(8))
	card.add_child(box)
	box.add_child(_menu_section("QUICK GAME"))
	team_keys = teams.keys()
	team_keys.sort()
	team_opt = _add_option(box, "Team")
	for k in team_keys:
		team_opt.add_item((teams[k] as Team).display_name())
	team_opt.item_selected.connect(_on_team_changed)

	opp_opt = _add_option(box, "Opponent")
	opp_opt.item_selected.connect(func(_i: int) -> void: _refresh_ratings())

	var groups: Dictionary = RoleRegistry.all_positions()
	group_keys = RoleRegistry.ORDER.duplicate()
	group_opt = _add_option(box, "Position")
	for g in group_keys:
		var playable: bool = RoleRegistry.is_available(String(g))
		group_opt.add_item(String(groups[g]["label"]) + ("" if playable else "  (coming soon)"))
		group_opt.set_item_disabled(group_opt.item_count - 1, not playable)
	group_opt.item_selected.connect(_refresh_slots)

	slot_opt = _add_option(box, "Spot")

	box.add_child(_build_ratings_card())

	var start := UiTheme.button("Kick off", "primary")
	start.pressed.connect(_start_game)
	box.add_child(start)

	_on_team_changed(0)


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _menu_section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"LabelSection"
	return l


var career_screen: CareerCreateScreen


func _open_career_create() -> void:
	if OS.get_environment("CAREER_SLOT") == "" and CareerSave.slot_count() >= CareerSave.MAX_SLOTS:
		_open_slots()      # every slot is in use: delete one first
		return
	career_screen = CareerCreateScreen.new()
	career_screen.closed.connect(_close_career_create)
	career_screen.created.connect(_open_career_intro)
	add_child(career_screen)
	menu_root.visible = false


var intro_screen: CareerIntroScreen


func _open_career_intro(st: CareerState) -> void:
	_close_career_create()
	menu_root.visible = false
	intro_screen = CareerIntroScreen.new()
	intro_screen.state = st
	intro_screen.closed.connect(_close_career_intro)
	add_child(intro_screen)


func _close_career_intro() -> void:
	var st: CareerState = intro_screen.state if intro_screen != null else null
	if intro_screen != null:
		intro_screen.queue_free()
		intro_screen = null
	if st != null and not st.calendar.in_intro:
		_open_career_hub(st)
		return
	menu_root.visible = true


var hub_screen: CareerHubScreen
var stats_screen: StatsTableScreen
var hall_screen: HallOfFameScreen
var wrapup_screen: SeasonWrapupScreen
var my_page: PlayerPageScreen


func _open_stats() -> void:
	if hub_screen == null:
		return
	hub_screen.visible = false
	stats_screen = StatsTableScreen.new()
	stats_screen.state = hub_screen.state
	stats_screen.closed.connect(_close_stats)
	add_child(stats_screen)


func _open_team() -> void:
	if hub_screen == null:
		return
	hub_screen.visible = false
	stats_screen = StatsTableScreen.new()
	stats_screen.state = hub_screen.state
	stats_screen.my_team = true
	stats_screen.closed.connect(_close_stats)
	add_child(stats_screen)


func _open_hall() -> void:
	if hub_screen == null:
		return
	hub_screen.visible = false
	hall_screen = HallOfFameScreen.new()
	hall_screen.state = hub_screen.state
	hall_screen.closed.connect(_close_hall)
	add_child(hall_screen)


func _close_hall() -> void:
	if hall_screen != null:
		hall_screen.queue_free()
		hall_screen = null
	if hub_screen != null:
		hub_screen.visible = true


func _open_wrapup(year: int) -> void:
	if hub_screen == null or hub_screen.state.history.is_empty():
		return
	hub_screen.visible = false
	wrapup_screen = SeasonWrapupScreen.new()
	wrapup_screen.state = hub_screen.state
	wrapup_screen.year = year
	wrapup_screen.closed.connect(_close_wrapup)
	add_child(wrapup_screen)


func _open_my_player() -> void:
	if hub_screen == null:
		return
	hub_screen.visible = false
	my_page = PlayerPageScreen.new()
	my_page.state = hub_screen.state
	my_page.player_id = hub_screen.state.user_player_id
	my_page.back_text = "Back to the hub"
	my_page.closed.connect(_close_my_player)
	add_child(my_page)


func _close_my_player() -> void:
	if my_page != null:
		my_page.queue_free()
		my_page = null
	if hub_screen != null:
		hub_screen.visible = true


func _close_wrapup() -> void:
	if wrapup_screen != null:
		wrapup_screen.queue_free()
		wrapup_screen = null
	if hub_screen != null:
		hub_screen.visible = true


func _close_stats() -> void:
	if stats_screen != null:
		stats_screen.queue_free()
		stats_screen = null
	if hub_screen != null:
		hub_screen.visible = true


func _open_career_hub(st: CareerState) -> void:
	menu_root.visible = false
	hub_screen = CareerHubScreen.new()
	hub_screen.state = st
	hub_screen.closed.connect(_close_career_hub)
	hub_screen.play_game.connect(_on_hub_play)
	hub_screen.open_stats.connect(_open_stats)
	hub_screen.open_team.connect(_open_team)
	hub_screen.open_hall.connect(_open_hall)
	hub_screen.open_wrapup.connect(_open_wrapup)
	hub_screen.open_my_player.connect(_open_my_player)
	hub_screen.open_career_over.connect(func() -> void: _open_career_over(hub_screen.state))
	hub_screen.open_combine.connect(_open_next_combine)
	add_child(hub_screen)


var over_screen: CareerOverScreen


## A career that ended: its summary, and the way to a new player (the world goes on).
func _open_career_over(st: CareerState) -> void:
	if hub_screen != null:
		hub_screen.queue_free()
		hub_screen = null
	menu_root.visible = false
	over_screen = CareerOverScreen.new()
	over_screen.state = st
	over_screen.closed.connect(_close_career_over)
	over_screen.new_player.connect(func() -> void: _open_next_create(st))
	add_child(over_screen)


func _close_career_over() -> void:
	if over_screen != null:
		over_screen.queue_free()
		over_screen = null
	menu_root.visible = true
	_refresh_continue()


## The creation screen for the next player of an existing career (the same world, the same save).
func _open_next_create(st: CareerState) -> void:
	if over_screen != null:
		over_screen.visible = false
	career_screen = CareerCreateScreen.new()
	career_screen.extend_state = st
	career_screen.closed.connect(func() -> void:
		career_screen.queue_free()
		career_screen = null
		if over_screen != null and st.career_over():
			over_screen.visible = true      # he did not make the new player: the summary is still the way on
		else:
			if over_screen != null:
				over_screen.queue_free()
				over_screen = null
			menu_root.visible = true        # (the new player is made and saved: back to the menu, the career continues from there)
			_refresh_continue())
	career_screen.created.connect(func(state_back: CareerState) -> void:
		career_screen.queue_free()
		career_screen = null
		if over_screen != null:
			over_screen.queue_free()
			over_screen = null
		_open_career_hub(state_back))
	add_child(career_screen)


## The combine of a new player (a prospect in a world that is already running).
func _open_next_combine() -> void:
	if hub_screen == null:
		return
	hub_screen.visible = false
	intro_screen = CareerIntroScreen.new()
	intro_screen.state = hub_screen.state
	intro_screen.solo = true
	intro_screen.closed.connect(func() -> void:
		if intro_screen != null:
			intro_screen.queue_free()
			intro_screen = null
		if hub_screen != null:
			hub_screen.visible = true
			hub_screen._refresh())
	add_child(intro_screen)


func _close_career_hub() -> void:
	if hub_screen != null:
		hub_screen.queue_free()
		hub_screen = null
	menu_root.visible = true
	_refresh_continue()


func _on_hub_play(setup: Dictionary, speed: int) -> void:
	hub_screen.visible = false
	start_career_game(setup, Callable(self, "_on_hub_game_done"), speed)


func _on_hub_game_done(setup: Dictionary) -> void:
	if hub_screen != null:
		hub_screen.visible = true
		hub_screen.after_game(setup)


var continue_btn: Button
var saves_btn: Button
var slots_screen: CareerSlotsScreen


func _refresh_continue() -> void:
	if continue_btn == null:
		return
	var slots: Array = CareerSave.list_slots()
	var latest: String = CareerSave.latest_slot()
	continue_btn.disabled = latest == ""
	continue_btn.text = "Continue career"
	if latest != "" and OS.get_environment("CAREER_SLOT") == "":
		for m in slots:
			if String(m["slot"]) == latest:
				continue_btn.text = "Continue: %s (%s, %s)" % [String(m["player"]), String(m["position"]), String(m["when"])]
	if saves_btn != null:
		saves_btn.text = "Saved careers (%d)" % slots.size() if slots.size() > 0 else "Saved careers"


func _on_continue_career() -> void:
	var slot: String = CareerSave.latest_slot()
	if slot != "":
		_load_slot(slot)


## Loads a saved career and opens it (the combine or draft screen if it was saved during the intro).
func _load_slot(slot: String) -> void:
	var res: Dictionary = CareerSave.load_slot(slot)
	if not bool(res["ok"]):
		return
	if OS.get_environment("CAREER_SLOT") == "":
		CareerSave.active_slot = slot
	var st: CareerState = res["state"]
	if st.calendar.in_intro:
		_open_career_create_from(st)
		return
	if st.career_over():
		_open_career_over(st)      # his career ended: the summary first, then a new player
		return
	_open_career_hub(st)


func _open_slots() -> void:
	slots_screen = CareerSlotsScreen.new()
	slots_screen.closed.connect(_close_slots)
	slots_screen.load_slot.connect(func(slot: String) -> void:
		_close_slots()
		_load_slot(slot))
	slots_screen.new_career.connect(func() -> void:
		_close_slots()
		_open_career_create())
	add_child(slots_screen)
	menu_root.visible = false


func _close_slots() -> void:
	if slots_screen != null:
		slots_screen.queue_free()
		slots_screen = null
	menu_root.visible = true
	_refresh_continue()


## A career saved during the intro (combine or draft not finished): resumes at the combine / draft screen.
func _open_career_create_from(st: CareerState) -> void:
	menu_root.visible = false
	intro_screen = CareerIntroScreen.new()
	intro_screen.state = st
	intro_screen.closed.connect(_close_career_intro)
	add_child(intro_screen)


func _close_career_create() -> void:
	if career_screen != null:
		career_screen.queue_free()
		career_screen = null
	menu_root.visible = true


func _add_option(parent: Control, caption: String) -> OptionButton:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = caption
	lbl.custom_minimum_size = Vector2(110, 0)
	UiTheme.role(lbl, MUTED)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(opt)
	parent.add_child(row)
	return opt


const RATING_ROWS := [
	["overall", "Team overall"],
	["off_run", "Offense: run"],
	["off_pass", "Offense: pass"],
	["def_run", "Defense: run"],
	["def_pass", "Defense: pass"],
	["oc", "Offensive coord."],
	["dc", "Defensive coord."],
]

var rating_head_a: Label
var rating_head_b: Label
var rating_cells: Dictionary = {}   # key -> {bar_a, val_a, bar_b, val_b}


## Team rating card: the selected team next to its opponent, each out of 100.
func _build_ratings_card() -> Control:
	var panel := UiTheme.card("soft")
	var mg := MarginContainer.new()
	panel.add_child(mg)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", UiTheme.sp(14))
	grid.add_theme_constant_override("v_separation", UiTheme.sp(6))
	mg.add_child(grid)

	var corner := Label.new()
	corner.text = "TEAM RATINGS (out of 100)"
	corner.add_theme_font_size_override("font_size", UiTheme.fs(11))
	UiTheme.role(corner, MUTED)
	grid.add_child(corner)
	rating_head_a = Label.new()
	rating_head_b = Label.new()
	for h in [rating_head_a, rating_head_b]:
		h.add_theme_font_size_override("font_size", UiTheme.fs(14))
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(h)

	for row in RATING_ROWS:
		var lbl := Label.new()
		lbl.text = String(row[1])
		lbl.custom_minimum_size = Vector2(120, 0)
		if String(row[0]) == "overall":
			lbl.add_theme_font_size_override("font_size", UiTheme.fs(16))
		grid.add_child(lbl)
		var cell: Dictionary = {}
		for who in ["a", "b"]:
			var hb := HBoxContainer.new()
			hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_theme_constant_override("separation", UiTheme.sp(8))
			var bar := ProgressBar.new()
			bar.min_value = 50   # bars span 50-100 so small differences are visible
			bar.max_value = 100
			bar.show_percentage = false
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.custom_minimum_size = Vector2(80, 12)
			var val := Label.new()
			val.custom_minimum_size = Vector2(30, 0)
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			hb.add_child(bar)
			hb.add_child(val)
			grid.add_child(hb)
			cell["bar_" + who] = bar
			cell["val_" + who] = val
		rating_cells[String(row[0])] = cell
	return panel


func _rating_role(v: float) -> String:
	if v >= 82.0:
		return "good"
	if v >= 75.0:
		return "warn"
	return "bad"


func _refresh_ratings() -> void:
	if rating_head_a == null or team_opt == null:
		return
	var team: Team = teams[team_keys[team_opt.selected]]
	var other: Team = teams[opp_keys[opp_opt.selected]]
	var ra: Dictionary = team.ratings()
	var rb: Dictionary = other.ratings()
	rating_head_a.text = "%s (your team)" % team.nickname
	rating_head_b.text = "%s (opponent)" % other.nickname
	for row in RATING_ROWS:
		var key: String = String(row[0])
		var cell: Dictionary = rating_cells[key]
		for pair in [["a", ra], ["b", rb]]:
			var v: float = float((pair[1] as Dictionary)[key])
			(cell["bar_" + pair[0]] as ProgressBar).value = v
			(cell["bar_" + pair[0]] as ProgressBar).theme_type_variation = &"BarGood" if v >= 82.0 else (&"BarWarn" if v >= 75.0 else &"BarBad")
			var vl: Label = cell["val_" + pair[0]]
			vl.text = str(roundi(v))
			UiTheme.role(vl, _rating_role(v))


func _on_team_changed(_index: int = 0) -> void:
	_refresh_opponents()
	_refresh_slots()


## Opponent list = every team except yours; keeps the previous choice when still valid.
func _refresh_opponents() -> void:
	var mine: String = String(team_keys[team_opt.selected])
	var prev: String = ""
	if opp_opt.selected >= 0 and opp_opt.selected < opp_keys.size():
		prev = String(opp_keys[opp_opt.selected])
	opp_opt.clear()
	opp_keys = []
	for k in team_keys:
		if String(k) != mine:
			opp_keys.append(String(k))
			opp_opt.add_item((teams[k] as Team).display_name())
	var idx: int = opp_keys.find(prev)
	opp_opt.select(idx if idx >= 0 else 0)


func _refresh_slots(_index: int = 0) -> void:
	var team: Team = teams[team_keys[team_opt.selected]]
	var groups: Dictionary = RoleRegistry.all_positions()
	var g: Dictionary = groups[group_keys[group_opt.selected]]
	slot_opt.clear()
	slot_keys = (g["slots"] as Array).duplicate()
	for s in slot_keys:
		var p: Player = team.starters[String(s)] if team.starters.has(String(s)) else team.special(String(s))      # (a kicker or punter is not a field slot)
		slot_opt.add_item("%s: %s (#%d)" % [Slots.label(String(s)), p.full_name, p.number])
	_refresh_ratings()


func _show_menu() -> void:
	phase = "menu"
	if speed_row != null and speed_row.visible:
		Engine.time_scale = _base_scale
		speed_row.visible = false
	menu_root.visible = true
	game_root.visible = false
	if recap_root != null:
		recap_root.visible = false


# ------------------------------------------------------------------- game UI

func _build_game() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTheme.sp(18))
	add_child(margin)
	game_root = margin

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", UiTheme.sp(20))
	margin.add_child(hb)

	# left column: scoreboard, big field, play-by-play log, button
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", UiTheme.sp(12))
	hb.add_child(left)

	score_label = Label.new()
	score_label.add_theme_font_size_override("font_size", UiTheme.fs(22))
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wrap(score_label)
	left.add_child(score_label)

	field = FieldView.new()
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.size_flags_stretch_ratio = 3.2
	field.custom_minimum_size = Vector2(0, 320)
	left.add_child(field)

	log_box = RichTextLabel.new()
	log_box.bbcode_enabled = true
	log_box.scroll_following = true
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.size_flags_stretch_ratio = 1.0
	log_box.custom_minimum_size = Vector2(0, 150)
	log_box.add_theme_font_size_override("normal_font_size", UiTheme.fs(16))
	log_box.add_theme_font_size_override("bold_font_size", UiTheme.fs(16))
	left.add_child(log_box)

	action_btn = UiTheme.button("", "primary")
	action_btn.custom_minimum_size = Vector2(0, 54)
	action_btn.add_theme_font_size_override("font_size", UiTheme.fs(20))
	action_btn.pressed.connect(_on_action)
	left.add_child(action_btn)
	speed_row = HBoxContainer.new()
	speed_row.visible = false
	speed_row.add_theme_constant_override("separation", UiTheme.sp(8))
	var spl := Label.new()
	spl.text = "Game speed:"
	spl.add_theme_font_size_override("font_size", UiTheme.fs(13))
	speed_row.add_child(spl)
	speed_opt = OptionButton.new()
	for i in GAME_SPEEDS.size():
		speed_opt.add_item(String(GAME_LABELS[i]))
	speed_opt.item_selected.connect(func(i: int) -> void: Engine.time_scale = _base_scale * float(GAME_SPEEDS[i]))
	speed_row.add_child(speed_opt)
	skip_chk = CheckBox.new()
	skip_chk.text = "Skip to my snaps"
	skip_chk.tooltip_text = "Whenever you are not on the field (a backup or role player), the game plays itself instantly up to your next snap."
	skip_chk.add_theme_font_size_override("font_size", UiTheme.fs(13))
	skip_chk.button_pressed = skip_pref
	skip_chk.toggled.connect(func(on: bool) -> void:
		skip_pref = on
		if on and phase == "presnap" and not busy and _not_involved(ctx):
			_skip_to_my_snap())
	speed_row.add_child(skip_chk)
	skip_btn = Button.new()
	skip_btn.text = "Skip to my next snap"
	skip_btn.visible = false
	skip_btn.add_theme_font_size_override("font_size", UiTheme.fs(13))
	skip_btn.pressed.connect(_skip_to_my_snap)
	speed_row.add_child(skip_btn)
	left.add_child(speed_row)

	# right column: your player, your last rep, momentum, the matchup, live stats
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(430, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hb.add_child(scroll)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", UiTheme.sp(14))
	scroll.add_child(right)

	you_panel = StatPanel.new("YOU")
	right.add_child(you_panel)

	rep_label = RichTextLabel.new()
	rep_label.bbcode_enabled = true
	rep_label.fit_content = true
	rep_label.scroll_active = false
	rep_label.custom_minimum_size = Vector2(0, 40)
	right.add_child(rep_label)

	mom_label = Label.new()
	mom_label.add_theme_font_size_override("font_size", UiTheme.fs(13))
	UiTheme.role(mom_label, MUTED)
	_wrap(mom_label)
	right.add_child(mom_label)
	mom_bar = ProgressBar.new()
	mom_bar.min_value = -3
	mom_bar.max_value = 3
	mom_bar.show_percentage = false
	mom_bar.custom_minimum_size = Vector2(0, 12)
	right.add_child(mom_bar)
	flavor_lbl = Label.new()
	flavor_lbl.add_theme_font_size_override("font_size", UiTheme.fs(13))
	UiTheme.role(flavor_lbl, MUTED)
	_wrap(flavor_lbl)
	right.add_child(flavor_lbl)

	opp_panel = StatPanel.new("YOUR MATCHUP")
	right.add_child(opp_panel)
	live_box = RichTextLabel.new()
	live_box.bbcode_enabled = true
	live_box.fit_content = true
	live_box.scroll_active = false
	live_box.custom_minimum_size = Vector2(0, 120)
	right.add_child(live_box)


# ------------------------------------------------------------ the pre-snap card

func _section_head(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(13))
	UiTheme.role(l, GOLD)
	return l


func _card_text(fit: bool = true) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = fit
	r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", UiTheme.fs(16))
	r.add_theme_font_size_override("bold_font_size", UiTheme.fs(16))
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


## Everything you need to know before the snap, in one card: the calls, your assignment, your choices and
## a summary of the matchup odds. Built once; refreshed for every snap you are in.
func _build_popup() -> void:
	popup_root = Control.new()
	popup_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup_root.mouse_filter = Control.MOUSE_FILTER_STOP
	popup_root.visible = false
	add_child(popup_root)
	var dim := ColorRect.new()
	dim.color = UiTheme.col("dim")
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup_root.add_child(dim)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.07
	panel.anchor_right = 0.93
	panel.anchor_top = 0.015
	panel.anchor_bottom = 0.985
	panel.theme_type_variation = &"Card"
	popup_root.add_child(panel)

	var mg := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mg.add_theme_constant_override("margin_" + side, UiTheme.sp(18))
	panel.add_child(mg)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UiTheme.sp(9))
	mg.add_child(vb)

	pop_title = Label.new()
	pop_title.add_theme_font_size_override("font_size", UiTheme.fs(22))
	pop_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wrap(pop_title)
	vb.add_child(pop_title)
	vb.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiTheme.sp(32))
	vb.add_child(cols)
	var lc := VBoxContainer.new()
	lc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lc.size_flags_stretch_ratio = 1.5
	lc.add_theme_constant_override("separation", UiTheme.sp(6))
	cols.add_child(lc)
	lc.add_child(_section_head("PLAY CALLS"))
	pop_calls = _card_text()
	lc.add_child(pop_calls)

	var rc := VBoxContainer.new()
	rc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rc.add_theme_constant_override("separation", UiTheme.sp(6))
	cols.add_child(rc)
	rc.add_child(_section_head("PLAY SUMMARY"))
	odds_label = _card_text()
	rc.add_child(odds_label)
	odds_bar = ProgressBar.new()
	odds_bar.min_value = 0
	odds_bar.max_value = 100
	odds_bar.show_percentage = false
	odds_bar.custom_minimum_size = Vector2(0, 18)
	rc.add_child(odds_bar)
	rc.add_child(_section_head("YOUR ASSIGNMENT"))
	pop_assign = _card_text()
	rc.add_child(pop_assign)

	vb.add_child(HSeparator.new())
	vb.add_child(_section_head("YOUR CHOICES"))
	var cs := ScrollContainer.new()
	cs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cs.custom_minimum_size = Vector2(0, 140)
	vb.add_child(cs)
	decision_box = VBoxContainer.new()
	decision_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decision_box.add_theme_constant_override("separation", UiTheme.sp(16))
	decision_box.visible = false
	cs.add_child(decision_box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTheme.sp(12))
	vb.add_child(row)
	pop_hide = Button.new()
	pop_hide.text = "Peek at the field"
	pop_hide.custom_minimum_size = Vector2(190, 52)
	pop_hide.pressed.connect(_hide_popup)
	row.add_child(pop_hide)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	pop_snap = UiTheme.button("", "primary")
	pop_snap.text = "Snap the ball"
	pop_snap.custom_minimum_size = Vector2(300, 52)
	pop_snap.add_theme_font_size_override("font_size", UiTheme.fs(20))
	pop_snap.pressed.connect(_on_action)
	row.add_child(pop_snap)


func _open_popup(calls: String, assign: String) -> void:
	_pop_calls_text = calls
	_pop_assign_text = assign
	pop_title.text = "PRE-SNAP  -  " + game.status_text()
	pop_calls.clear()
	pop_calls.append_text(UiTheme.bb(calls))
	pop_assign.clear()
	pop_assign.append_text(UiTheme.bb(assign))
	pop_snap.text = "Snap the ball"
	if ctx != null and ctx.kind != "scrimmage":
		pop_snap.text = {"punt": "Punt it", "kickoff": "Kick off"}.get(ctx.kind, "Kick it")
	pop_snap.disabled = false
	_popup_hidden = false
	popup_root.visible = true
	action_btn.visible = false


func _close_popup() -> void:
	popup_root.visible = false
	_popup_hidden = false
	action_btn.visible = true


## Lets the player look at the field before committing; the main button reopens the card.
func _hide_popup() -> void:
	popup_root.visible = false
	_popup_hidden = true
	action_btn.visible = true
	action_btn.text = "Open the play card"


# ------------------------------------------------------------------- flow

func _start_game() -> void:
	var user_team: Team = teams[team_keys[team_opt.selected]]
	var opp_team: Team = teams[opp_keys[opp_opt.selected]]
	var group: String = String(group_keys[group_opt.selected])
	var slot: String = String(slot_keys[slot_opt.selected])
	game = GameState.new()
	recap_ledger = GameLedger.new()
	game.observer = Callable(recap_ledger, "observe")
	game.record_kicks = true
	game.start(user_team, opp_team, playbook)
	game.set_stadium(user_team.id)      # (a quick game is played at your team's home field)
	stance = "balanced"
	picks.clear()
	_stance_slot = ""
	role = RoleRegistry.create(group, user_team, slot)
	game.role = role
	_update_momentum()
	log_box.clear()
	log_box.append_text(UiTheme.bb("[b]%s[/b] vs [b]%s[/b]. %s win the toss and receive.\n" %
			[user_team.display_name(), opp_team.display_name(), user_team.nickname]))
	menu_root.visible = false
	if recap_root != null:
		recap_root.visible = false
	game_root.visible = true
	busy = false
	_next_call()


var recap_ledger: GameLedger = null   # watches every play of this game, for the recap's player stats tab
var career_setup: Dictionary = {}     # a career game in progress (see CareerSeason.prepare_user_game); empty in Quick Game
var career_done: Callable = Callable()
var auto_delay: float = 0.7           # seconds between the snaps that play themselves (the ticker speed)
const GAME_SPEEDS: Array = [1.0, 2.0, 3.0]       # the whole game, animations and pauses included (Engine.time_scale)
const GAME_LABELS: Array = ["Normal", "2x faster", "3x faster"]
var _base_scale: float = 1.0          # the engine's time scale outside a game (tests run it fast)
var speed_row: HBoxContainer
var speed_opt: OptionButton
var skip_chk: CheckBox
var skip_btn: Button
static var skip_pref: bool = false    # "Skip to my snaps": remembered between games


## Starts the user's career game from CareerSeason.prepare_user_game(). `done` is called when the user leaves the recap.
func start_career_game(setup: Dictionary, done: Callable, speed: int = 1) -> void:
	career_setup = setup
	career_done = done
	auto_delay = [0.7, 0.3, 0.06][clampi(speed, 1, 3) - 1]
	_base_scale = Engine.time_scale if Engine.time_scale != 1.0 or _base_scale == 1.0 else _base_scale
	Engine.time_scale = _base_scale * float(GAME_SPEEDS[speed_opt.selected])
	speed_row.visible = true
	game = setup["gs"]
	game.record_kicks = true
	role = setup["role"]
	recap_ledger = setup["ledger"]
	if not game.observer.is_valid():
		game.observer = Callable(recap_ledger, "observe")      # a practice squad game: nothing is merged, but the recap still shows everyone
	_update_momentum()
	log_box.clear()
	var half: String = " (half-length game)" if String(setup["kind"]) == "practice_squad" else ""
	log_box.append_text(UiTheme.bb("[b]%s[/b] vs [b]%s[/b]%s.
" % [game.user_team.display_name(), game.opp_team.display_name(), half]))
	if bool(setup.get("snow", false)):
		log_box.append_text(UiTheme.bb("[color=#cfe3ff]Snow is falling: the field is covered.[/color]\n"))
	menu_root.visible = false
	if recap_root != null:
		recap_root.visible = false
	game_root.visible = true
	busy = false
	_next_call()


func _leave_recap() -> void:
	if not career_setup.is_empty():
		var cb: Callable = career_done
		var setup: Dictionary = career_setup
		career_setup = {}
		career_done = Callable()
		auto_delay = 0.7
		speed_row.visible = false
		Engine.time_scale = _base_scale
		game_root.visible = false
		if recap_root != null:
			recap_root.visible = false
		if cb.is_valid():
			cb.call(setup)
		return
	_show_menu()


## Space does what the big button does: confirm the pre-snap choices (snap the ball) and go to the next play.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo or event.keycode != KEY_SPACE:
		return
	if game_root == null or not game_root.is_visible_in_tree() or (recap_root != null and recap_root.visible):
		return
	if phase != "presnap" and phase != "postsnap":
		return
	var fo: Control = get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit:
		return
	get_viewport().set_input_as_handled()
	_on_action()


func _on_action() -> void:
	if busy:
		return
	match phase:
		"presnap":
			if _popup_hidden:
				_open_popup(_pop_calls_text, _pop_assign_text)
				return
			_snap()
		"postsnap":
			_next_call()
		"final":
			_show_recap()


func _next_call() -> void:
	ctx = game.prepare_play()
	if not game.kick_log.is_empty():
		_play_kick_log()
		return
	_present_call()


## Shows the call that was just prepared (ctx).
func _present_call() -> void:
	phase = "presnap"
	for line in game.sub_log:
		var mine: bool = String(line).contains(role.me.full_name)
		log_box.append_text(UiTheme.bb("[color=%s]%s[/color]\n" % ["#ffd54a" if mine else "#9aa7b8", String(line)]))
	_refresh_presnap()
	match ctx.kind:
		"punt":
			action_btn.text = "Punt team on the field"
		"field_goal":
			action_btn.text = "Field goal attempt"
		"kneel", "spike", "hail_mary":
			action_btn.text = {"kneel": "Take a knee", "spike": "Spike it", "hail_mary": "Hail Mary!"}[ctx.kind]
		"xp", "kickoff":
			action_btn.text = "Kick it" if role.involved(ctx) else "Watch the kick"
		_:
			action_btn.text = "Snap the ball" if role.is_on_field(ctx) else "Watch the play"
	_maybe_auto(ctx)


## Is your player out of this snap (sideline, bench, special teams)?
func _not_involved(c: PlayContext) -> bool:
	return not role.involved(c)


## Plays the game on without animation until your player is in a snap again (or the game ends): the backup or role player's way to get
## to his snaps quickly. Everything counts as normal (stats, fatigue, substitutions); only the animation and the play-by-play are skipped.
func _skip_to_my_snap() -> void:
	if busy or phase != "presnap" or not _not_involved(ctx) or game.game_over:
		return
	busy = true
	decision_box.visible = false
	popup_root.visible = false
	skip_btn.visible = false
	var n: int = 0
	var key_lines: Array = []
	var from_text: String = game.status_text()
	while n < 700:
		var res: PlayResult = game.execute(ctx)
		var events: Array = game.apply_result(ctx, res)
		n += 1
		for e in events:
			var s: String = String(e)
			for kw in ["TOUCHDOWN", "ield goal", "afety", "ntercept", "umble", "return it"]:
				if s.contains(kw):
					key_lines.append(s)
					break
		if game.game_over:
			break
		ctx = game.prepare_play()
		if not _not_involved(ctx):
			break
		for line in game.sub_log:
			if String(line).contains(role.me.full_name):
				key_lines.append("[color=#ffd54a]%s[/color]" % String(line))
	var summary: String = "[color=#7fa6d6][b]Skipped %d plays[/b] (from %s)[/color]\n" % [n, from_text]
	for kl in key_lines:
		summary += "[color=#9aa7b8]%s[/color]\n" % String(kl)
	log_box.append_text(UiTheme.bb(summary))
	busy = false
	score_label.text = game.scoreboard_text()
	_update_momentum()
	rep_label.clear()
	if game.game_over:
		phase = "final"
		action_btn.visible = true
		action_btn.disabled = false
		action_btn.text = "See the recap"
		skip_btn.visible = false
		return
	game.kick_log.clear()      # (the kickoffs of the skipped stretch are not animated)
	_present_call()


## When your player is not part of the snap (sideline, bench, special teams) the game plays itself.
func _maybe_auto(c: PlayContext) -> void:
	var involved: bool = not _not_involved(c)
	skip_btn.visible = not involved and not auto_off and not game.game_over and not career_setup.is_empty()
	if involved or auto_off:
		return
	if skip_pref and not career_setup.is_empty():
		call_deferred("_skip_to_my_snap")
		return
	var token: PlayContext = c
	await get_tree().create_timer(auto_delay).timeout
	if phase == "presnap" and not busy and ctx == token:
		_snap()


func _field_state(with_players: bool, m: Matchup) -> Dictionary:
	var user_has_ball: bool = game.offense == game.user_team
	var direction: float = 1.0 if user_has_ball else -1.0
	var los: float = float(game.ball_on) if user_has_ball else float(100 - game.ball_on)
	var fd: float = clampf(los + direction * float(game.to_go), 0.0, 100.0)
	var foe: String = role.their_slot(m) if (m != null and not role.hides_play()) else ""
	var st: Dictionary = {
		"los_abs": los, "dir": direction, "first_down_abs": fd,
		"left_color": game.user_team.color, "right_color": game.opp_team.color,
		"left_name": game.user_team.nickname.to_upper(), "right_name": game.opp_team.nickname.to_upper(),
		"snow": bool(career_setup.get("snow", false)),
		"off_color": game.offense.color, "def_color": game.defense().color,
		"show_players": with_players,
		"you_slot": role.slot if (with_players and m != null) else "",
		"you_on_offense": role.side == "offense",
		"foe_slot": foe,
	}
	if ctx != null and ["punt", "field_goal", "xp", "kickoff"].has(ctx.kind):
		# a kick: the spot and the direction come from the kick itself (a kickoff or an extra point is not at the ball's old spot)
		_kick_field(st, ctx.off_team, float(ctx.ball_on), ctx.kind)
		st["off_color"] = ctx.off_team.color
		st["def_color"] = ctx.def_team.color
	return st


## The field for a kick by `kicking` from `spot` (yards from its own goal line): the spot, the direction and the two units.
func _kick_field(st: Dictionary, kicking: Team, spot: float, kind: String) -> void:
	var user_kicks: bool = kicking == game.user_team
	st["dir"] = 1.0 if user_kicks else -1.0
	st["los_abs"] = spot if user_kicks else 100.0 - spot
	st["first_down_abs"] = -60.0
	st["show_players"] = false
	st["dots"] = KickAnimator.formation(kind)


## Kickoffs the computer takes (the opening kickoff, the kick after a score) play before the next call.
func _play_kick_log() -> void:
	var e: Dictionary = game.kick_log.pop_front()
	var recv: Team = e["team"]
	var kicking: Team = game.other(recv)
	var st: Dictionary = {
		"left_color": game.user_team.color, "right_color": game.opp_team.color,
		"left_name": game.user_team.nickname.to_upper(), "right_name": game.opp_team.nickname.to_upper(),
		"snow": bool(career_setup.get("snow", false)),
		"off_color": kicking.color, "def_color": recv.color, "you_on_offense": true,
	}
	_kick_field(st, kicking, 35.0, "kickoff")
	field.set_state(st)
	phase = "kick_anim"
	busy = true
	action_btn.disabled = true
	var ko: Dictionary = (e["ko"] as Dictionary).duplicate()
	ko["call"] = String(e.get("call", "deep"))
	field.play(KickAnimator.kickoff(ko), _after_kick_log)


func _after_kick_log() -> void:
	busy = false
	if not game.kick_log.is_empty():
		_play_kick_log()
		return
	_present_call()


func _refresh_presnap() -> void:
	score_label.text = game.scoreboard_text()
	var m: Matchup = role.primary_matchup(ctx)
	PlayAnimator.apply_formation(ctx if ctx.kind == "scrimmage" else null)
	field.set_state(_field_state(ctx.kind == "scrimmage" or ["kneel", "spike", "hail_mary"].has(ctx.kind), m))
	rep_label.clear()

	var calls_text: String = ""
	var assign_text: String = ""
	var note: String = ""        # a situational line for the play-by-play when there is no card
	if ctx.kind != "scrimmage" and role.involved(ctx):
		_kick_presnap()          # a human kicker or punter: the kick has a card of its own
		return
	if ctx.kind == "punt":
		note = "[color=#9aa7b8][b]%s[/b] face 4th & %d at %s: [b]punt[/b]. Your unit is on the sideline.[/color]" % [
				ctx.off_team.nickname, ctx.to_go, game.spot_text()]
		_clear_cards("Special teams")
	elif ctx.kind == "field_goal":
		note = "[color=#9aa7b8][b]%s[/b] send out the field-goal unit from %s.[/color]" % [ctx.off_team.nickname, game.spot_text()]
		_clear_cards("Special teams")
	elif ["kneel", "spike", "hail_mary"].has(ctx.kind):
		var what: Dictionary = {
			"kneel": "The offense lines up in victory formation: [b]QB kneel[/b] to run out the clock.",
			"spike": "No timeouts left: the QB will [b]spike the ball[/b] to stop the clock.",
			"hail_mary": "Time for one last heave: [b]HAIL MARY[/b] from %s." % game.spot_text()}
		note = "[color=#ffd54a][b]%s[/b]: %s[/color]" % [ctx.off_team.nickname, what[ctx.kind]]
		_clear_cards("Special situation")
	else:
		var oc: Dictionary = ctx.off_call
		var dc: Dictionary = ctx.def_call
		# You know your own side's call. The other side's call is hidden: you read the look (the formation, personnel, down and distance...).
		var off_known: String = "[b]%s offense[/b] (OC %s): [color=#ffd54a][b]%s[/b][/color]\n[color=#9aa7b8]%s[/color]\n\n" % [
				ctx.off_team.nickname, ctx.off_team.oc_name, String(oc["name"]), String(oc["description"])]
		var def_known: String = "[b]%s defense[/b] (DC %s): [color=#ffd54a][b]%s[/b][/color]\n[color=#9aa7b8]%s[/color]\n\n" % [
				ctx.def_team.nickname, ctx.def_team.dc_name, String(dc["name"]),
				String(dc["label"]) if ctx.package == "base" else "%s, %s" % [_pkg_label(ctx.package), String(dc["coverage"])]]
		var off_hidden: String = "[b]%s offense[/b] (OC %s): [color=#9aa7b8]the call is hidden: read the look.[/color]\n\n" % [ctx.off_team.nickname, ctx.off_team.oc_name]
		var def_hidden: String = "[b]%s defense[/b] (DC %s): [color=#9aa7b8]the call is hidden: read the look.[/color]\n\n" % [ctx.def_team.nickname, ctx.def_team.dc_name]
		calls_text = (off_known + def_hidden) if role.side == "offense" else (off_hidden + def_known)
		calls_text += _scheme_line()
		if m != null and role.hides_play():
			# a defender does not know the play: the card shows what his call asks of him, not the matchup he will get
			assign_text = "[color=#ffd54a][b]%s[/b][/color]\n%s" % [Slots.label(role.slot), role.presnap_text(ctx)]
			var foe_p: Player = role.call_foe(ctx)
			if foe_p != null:
				var bits: Array = []
				for k in role.call_foe_keys(ctx):
					bits.append("%s %d" % [String(k).replace("_", " "), roundi(foe_p.stat(String(k)))])
				assign_text += "\n\n[b]%s:[/b] %s, %s\n[color=#9aa7b8]%s[/color]" % [
						("The man you cover" if String(ctx.def_call.get("coverage", "")) == "man" else "The receiver nearest your zone") if role.call_job(ctx) == "cover" else "Across from you", Slots.label(role.call_foe_slot(ctx)), foe_p.full_name, ", ".join(bits)]
			_show_hidden_cards()
		elif m != null:
			assign_text = "[color=#ffd54a][b]%s[/b][/color]\n%s\n\n[b]Facing:[/b] %s, %s" % [
					Slots.label(role.slot), role.assignment_text(ctx), Slots.label(role.their_slot(m)), role.their_player(m).full_name]
			_show_cards(m)
		elif role.on_bench():
			note = "[color=#ffd54a]%s[/color]" % _bench_text()
			_clear_cards("On the bench")
		elif not ctx.slot_active(role.side == "offense", role.slot):
			var pk: String = _pers_label(ctx.personnel) if role.side == "offense" else _pkg_label(ctx.package)
			note = "[color=#ffd54a]You are on the sideline this snap: the coaches sent out %s.[/color]" % pk
			_clear_cards("Sideline (package)")
		else:
			note = "[color=#9aa7b8]Your unit is on the sideline. Nothing to do but watch.[/color]"
			_clear_cards("Sideline")
	_build_decisions(m)
	if m != null and ctx.kind == "scrimmage" and role.is_on_field(ctx):
		_open_popup(calls_text, assign_text)
	else:
		_close_popup()
		if note != "":
			log_box.append_text(UiTheme.bb(note + "\n"))


var kick_picks: Dictionary = {}      # a human kicker's technique picks stay from kick to kick (the aim does not: the wind changes)


## The card of a kick the human kicker or punter takes: his man, the returner, the call, the wind read and the menu.
func _kick_presnap() -> void:
	var returning: bool = bool(ctx.kick.get("user_ret", false))
	var gunning: bool = bool(ctx.kick.get("user_gun", false))
	you_panel.show_player(role.me, "%s  -  %s" % ["Returner" if returning else ("Gunner" if gunning else role.group_label), game.user_team.display_name()],
			["speed", "blocking", "man_coverage", "tackling"] if gunning else role.call("card_stat_keys"))
	var foe: Player = null
	if gunning:
		opp_panel.clear("The jammer: a man from %s's punt return unit (coordinator %s)" % [ctx.def_team.nickname, ctx.def_team.st_name])
	elif returning:
		foe = ctx.off_team.special("P" if ctx.kind == "punt" else "K")
		opp_panel.show_player(foe, "%s  -  %s" % ["Punter" if ctx.kind == "punt" else "Kicker", ctx.off_team.display_name()],
				["punt_power", "hang_time"] if ctx.kind == "punt" else ["kick_power", "kickoff"])
	elif ctx.kind == "punt":
		foe = ctx.def_team.special("PR")
	elif ctx.kind == "kickoff":
		foe = ctx.def_team.special("KR")
	if returning or gunning:
		pass
	elif foe != null:
		opp_panel.show_player(foe, "Returner  -  %s" % ctx.def_team.display_name(), ["speed", "elusiveness", "vision"])
	else:
		opp_panel.clear("The rush: %s (special teams coordinator %s)" % [ctx.def_team.nickname, ctx.def_team.st_name])
	_build_kick_decisions()
	_refresh_kick_card()
	var assign: String = "[color=#ffd54a][b]%s[/b][/color]\nThe head coach and the coordinators chose the kick. You choose how it is hit: technique, trajectory and the aim into the wind. Point at an option to see what it does." % Slots.label(role.slot)
	if gunning:
		assign = "[color=#ffd54a][b]Gunner[/b][/color]\nThe coordinator called the punt. You get off the line and down the field: choose the release that beats the man across from you. Win the rep and the punt is downed or the returner has no room."
	elif returning:
		assign = "[color=#ffd54a][b]Returner[/b][/color]\nThe coordinators called the kick and the return. You decide how you take it: the approach, the lane (read the coverage) and the catch. Point at an option to see what it does."
	_open_popup(String(role.call("card_text", ctx)), assign)


func _build_kick_decisions() -> void:
	cur_m = null
	_clear_children(decision_box)
	var groups: Array = role.choice_groups(ctx, null)
	if bool(ctx.kick.get("user_ret", false)):
		groups = KickChoices.return_groups(ctx.kind, ctx.kick)
	elif bool(ctx.kick.get("user_gun", false)):
		groups = KickChoices.gunner_groups(ctx.kick)
	decision_box.visible = not groups.is_empty()
	if groups.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = mini(groups.size(), 3)
	grid.add_theme_constant_override("h_separation", UiTheme.sp(22))
	grid.add_theme_constant_override("v_separation", UiTheme.sp(12))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decision_box.add_child(grid)
	var info := Label.new()
	info.add_theme_font_size_override("font_size", UiTheme.fs(15))
	UiTheme.role(info, "text")
	info.text = "Point at an option to see what it does."
	_wrap(info)
	decision_box.add_child(info)
	var last_info: Array = [info.text]
	for g in groups:
		var gid: String = String(g["id"])
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", UiTheme.sp(5))
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(box)
		var head := Label.new()
		head.text = String(g["head"])
		head.add_theme_font_size_override("font_size", UiTheme.fs(15))
		UiTheme.role(head, GOLD)
		_wrap(head)
		box.add_child(head)
		if String(g.get("read_text", "")) != "":
			var rl := _card_text()
			rl.add_theme_font_size_override("normal_font_size", UiTheme.fs(14))
			rl.add_theme_font_size_override("bold_font_size", UiTheme.fs(14))
			rl.append_text(UiTheme.bb(String(g["read_text"])))
			box.add_child(rl)
		if bool(g.get("no_buttons", false)):
			continue         # a read with nothing to choose
		var btns := HFlowContainer.new()
		btns.add_theme_constant_override("h_separation", UiTheme.sp(6))
		btns.add_theme_constant_override("v_separation", UiTheme.sp(6))
		box.add_child(btns)
		var bgroup := ButtonGroup.new()
		var sel: String = String(g["default"])
		if gid != "aim" and gid != "lane" and kick_picks.has(gid):
			for o0 in g["options"]:
				if String(o0["key"]) == String(kick_picks[gid]):
					sel = String(kick_picks[gid])
		game.choose_kick(ctx, gid, sel)
		for o in g["options"]:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = bgroup
			b.text = String(o["label"])
			b.tooltip_text = String(o["desc"])
			_style_choice_button(b)
			b.button_pressed = String(o["key"]) == sel
			var line: String = "%s: %s" % [String(o["label"]), String(o["desc"])]
			b.mouse_entered.connect(func() -> void: info.text = line)
			b.mouse_exited.connect(func() -> void: info.text = String(last_info[0]))
			var okey: String = String(o["key"])
			b.pressed.connect(func() -> void:
				last_info[0] = line
				if gid != "aim" and gid != "lane":
					kick_picks[gid] = okey
				_on_kick_choice(gid, okey))
			btns.add_child(b)
			if b.button_pressed:
				last_info[0] = line
				info.text = line


func _on_kick_choice(group_id: String, key: String) -> void:
	if busy or phase != "presnap":
		return
	game.choose_kick(ctx, group_id, key)
	_refresh_kick_card()


## The summary column of a kick: what the kicker's own read says of the kick with the picks made.
func _refresh_kick_card() -> void:
	var q: float = float(role.call("quoted_chance", ctx))
	odds_label.clear()
	if bool(ctx.kick.get("user_gun", false)):
		var shown: int = int((ctx.kick.get("jam_hint", {}) as Dictionary).get("shown", 0))
		var gq: float = KickChoices.gunner_win_chance(KickChoices.player_gunner_rating(role.me), ctx.def_team.unit_edge(), ctx.choices, shown)
		odds_bar.value = gq * 100.0
		odds_label.append_text(UiTheme.bb("[b]Your read of the rep[/b]\nAbout [b]%d%%[/b] to beat the jam with this release.\n[color=#9aa7b8]It is a read of the jammer, not the jammer: you can be wrong.[/color]" % roundi(gq * 100.0)))
	elif bool(ctx.kick.get("user_ret", false)):
		odds_bar.value = 0.0
		var fx: Dictionary = KickChoices.return_effects(ctx.choices, int(ctx.kick.get("lane", 1)))
		odds_label.append_text(UiTheme.bb("[b]Your return[/b]\n[color=#9aa7b8]%s. A returner with the lane right gains about 2 yards a return and more big plays; the read can be wrong.[/color]" % (
				"Fair catch: no return and no risk" if String(fx["rpick"]) == "fair" else "Fumble risk about %.1f%% a return" % (float(fx["rfum"]) * 100.0))))
	elif q >= 0.0:
		odds_bar.value = q * 100.0
		odds_label.append_text(UiTheme.bb("[b]Your read of the kick[/b]\nAbout [b]%d%%[/b] to be good with these picks.\n[color=#9aa7b8]It is a read of the wind, not the wind: the real chance can differ.[/color]" % roundi(q * 100.0)))
	else:
		odds_bar.value = 0.0
		odds_label.append_text(UiTheme.bb("[b]Your kick[/b]\n[color=#9aa7b8]Technique and aim change where it goes: no single odds for it.[/color]"))
	if not career_setup.is_empty():
		odds_label.append_text(UiTheme.bb("\nPreparation: [color=%s]%+.1f rating[/color]" % [GREEN if game.user_bonus >= 0.0 else RED, game.user_bonus]))


## The line under a human kick's result: what the kick was against what he read.
func _kick_line(res: PlayResult, read_chance: float) -> String:
	var sp: Dictionary = res.special
	match ctx.kind:
		"field_goal", "xp":
			var good: bool = bool(sp.get("good", false))
			var detail: String = "BLOCKED" if bool(sp.get("blocked", false)) else ("GOOD" if good else "NO GOOD")
			return "[color=%s][b]YOUR KICK - %s[/b][/color] (the real chance was %d%%; your read said about %d%%)\n" % [GREEN if good else RED, detail, roundi(float(sp.get("chance", 0.0)) * 100.0), roundi(read_chance * 100.0)]
		"punt" when bool(ctx.kick.get("user_gun", false)):
			var won: bool = bool(sp.get("gun_won", false))
			return "[color=%s][b]YOUR REP - %s[/b][/color] (the punt: %s, %d net)\n" % [GREEN if won else RED, "you beat the jam and get down the field" if won else "you are jammed and the coverage is a step late", String(sp.get("kind", "")).replace("_", " "), int(sp.get("net", 0))]
		"punt" when bool(ctx.kick.get("user_ret", false)):
			var pk: String = String(sp.get("kind", ""))
			var lane_ok: bool = bool(KickChoices.return_effects(ctx.choices, int(ctx.kick.get("lane", 1)))["lane_hit"])
			return "[color=#9aa7b8][b]YOUR RETURN[/b] - %s%s%s[/color]\n" % [pk.replace("_", " "), (": %d yards" % int(sp.get("ret", 0))) if pk == "return" or pk == "fumble" else "", (" (you read the lane %s)" % ("right" if lane_ok else "wrong")) if pk == "return" else ""]
		"kickoff" when bool(ctx.kick.get("user_ret", false)):
			var kk: String = String(sp.get("kind", ""))
			var lane_ok2: bool = bool(KickChoices.return_effects(ctx.choices, int(ctx.kick.get("lane", 1)))["lane_hit"])
			return "[color=#9aa7b8][b]YOUR RETURN[/b] - %s%s: you start at your %d%s[/color]\n" % [kk.replace("_", " "), (" for %d yards" % int(sp.get("ret", 0))) if kk == "return" or kk == "td" or kk == "fumble" else "", int(sp.get("start", 30)), (" (you read the lane %s)" % ("right" if lane_ok2 else "wrong")) if kk == "return" else ""]
		"punt":
			return "[color=#9aa7b8][b]YOUR PUNT[/b] - %s: %d gross, %d net.[/color]\n" % [String(sp.get("kind", "")).replace("_", " "), int(sp.get("gross", 0)), int(sp.get("net", 0))]
		"kickoff":
			return "[color=#9aa7b8][b]YOUR KICKOFF[/b] - %s (%s call): they start at their %d.[/color]\n" % [String(sp.get("kind", "")).replace("_", " "), String(sp.get("call", "deep")), int(sp.get("start", 30))]
	return ""


## Why the user is on the bench this snap, in the coach's words.
func _bench_text() -> String:
	var who: String = role.team.player_at(role.slot).full_name
	match role.me.bench_reason:
		"tired":
			return "The coach has you on the bench to catch your breath (%d%% stamina). %s is in your spot." % [roundi(role.me.energy), who]
		"comfortable lead":
			return "The coach is resting you with the lead comfortable. %s is in your spot." % who
		"game in hand":
			return "The game is in hand, so the coach is giving the backups snaps. %s is in your spot." % who
		"planned rotation":
			return "The coaches rotate in %s for a couple of snaps, as they plan to." % who
		"injured":
			return "You are hurt (%s) and out for the game. %s is in your spot." % [String(role.me.injury_text), who]
		"rotation over", "rested", "back in, the game is close":
			return "%s is in your spot for now." % who
		_:
			return "You are not in the lineup on this snap: %s is ahead of you on the depth chart." % who


## Rating points YOUR side gets from the call pairing and its coordinator this snap.
func _your_plan_adj() -> float:
	# (the scheme edge between the two calls is not part of this: it would give the hidden call away)
	if role.side == "offense":
		return ctx.oc_adj + ctx.momentum_adj
	return ctx.dc_adj + ctx.def_momentum_adj


## Who has the scheme edge, the two coordinators, and any pre-snap reads.
func _scheme_line() -> String:
	# (the scheme edge between the two calls is not shown before the snap: it would give the hidden call away)
	var s: String = "[color=#9aa7b8]OC %s (%d) vs DC %s (%d)[/color]\n" % [ctx.off_team.oc_name,
			roundi(ctx.off_team.oc_rating()), ctx.def_team.dc_name, roundi(ctx.def_team.dc_rating())]
	s += "[color=#9aa7b8]%s vs %s[/color]\n" % [String(ctx.off_team.nickname) + " " + _pers_label(ctx.personnel), _pkg_label(ctx.package) + ", " + _front_label(ctx.front)]
	var qb_lbl: String = String(playbook.qb_depth.get(ctx.qb_class, {}).get("label", ctx.qb_class))
	var form_lbl: String = _form_label(ctx.formation)
	s += "[color=#9aa7b8]Formation: %s%s[/color]\n" % [form_lbl, "" if form_lbl.to_lower().contains(qb_lbl.to_lower()) else ", " + qb_lbl]
	if ctx.shifted_from != "":
		s += "[color=#ffd54a]Shift: the offense moves from %s to %s%s.[/color]\n" % [_form_label(ctx.shifted_from), _form_label(ctx.formation),
				" and the defense is caught in the wrong package" if ctx.shift_caught else " and the defense re-sets"]
	if not ctx.motion.is_empty():
		var mo: Dictionary = ctx.motion
		var mover: Player = ctx.off_team.player_at(String(mo["slot"]))
		var tell: String = "nobody follows, a safety rotates: zone" if String(mo["tell"]) == "zone" else "nobody to follow: man"
		if mo.has("follow"):
			tell = "%s follows him: man coverage" % ctx.def_team.player_at(String(mo["follow"]["def"])).full_name
		elif String(mo["tell"]) == "zone" and not mo.has("rotate"):
			tell = "nobody follows: zone"
		s += "[color=#ffd54a]Motion: %s goes in %s. %s.[/color]\n" % [mover.full_name, String(mo["label"]), tell.substr(0, 1).to_upper() + tell.substr(1)]
	if not ctx.mismatch.is_empty():
		var yours: bool = role != null and (String(ctx.mismatch["recv"]) == role.slot or String(ctx.mismatch["def"]) == role.slot)
		var good_for_me: bool = (String(ctx.mismatch["by"]) == "OC") == (role.side == "offense")
		var col: String = ("#6ddf7a" if good_for_me else "#ff9a9a") if yours else "#ffd54a"
		s += "[color=%s][b]%s[/b][/color]\n" % [col, String(ctx.mismatch["text"])]
	if ctx.dc_read:
		s += "[i]%s read the formation and switched his call.[/i]\n" % ctx.def_team.dc_name
	if ctx.audible:
		s += "[i]%s audibled at the line.[/i]\n" % ctx.off_team.oc_name
	return s


## Let a label wrap onto several lines instead of pushing the layout off screen.
func _wrap(l: Label) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 120.0


func _pers_label(p: String) -> String:
	return String(playbook.personnel.get(p, {}).get("label", p))


func _form_label(f: String) -> String:
	return String(playbook.formations.get(f, {}).get("label", f))


func _front_label(f: String) -> String:
	return String(playbook.fronts.get(f, {}).get("label", f))


func _pkg_label(p: String) -> String:
	return String(playbook.packages.get(p, {}).get("label", p))


func _show_cards(m: Matchup) -> void:
	var me: Player = role.your_player(m)
	var foe: Player = role.their_player(m)
	you_panel.show_player(me, "%s  -  %s" % [Slots.label(role.slot), game.user_team.display_name()],
			role.your_stat_keys(m))
	opp_panel.show_player(foe, "%s  -  %s" % [Slots.label(role.their_slot(m)), ctx.def_team.display_name()],
			role.their_stat_keys(m))
	# Read-driven picks (a route choice) must not show up in the odds: that would give away the read.
	var hidden_b: float = 0.0
	for gid in ctx.choice_fx:
		if bool(ctx.choice_fx[gid].get("hidden", false)):
			hidden_b += float(ctx.choice_fx[gid].get("bonus", 0.0))
	if role.side == "offense":
		m.off_bonus -= hidden_b
	else:
		m.def_bonus -= hidden_b
	var p: float = role.your_win_prob(m)
	var adj: float = role.your_stamina_adj(m)
	var rating_you: float = role.your_rating(m)
	var rating_them: float = role.their_rating(m)
	if role.side == "offense":
		m.off_bonus += hidden_b
	else:
		m.def_bonus += hidden_b
	odds_bar.value = p * 100.0
	odds_label.clear()
	var plan: float = _your_plan_adj()
	var extra: String = ""
	if role.side == "offense" and m.role == "rush" and m.off_slot != "QB" and (ctx.prot_rush != 0.0 or ctx.reads.has("defense_look")):
		extra += "\nProtection call: [color=%s]%+.1f rating[/color]" % [GREEN if ctx.prot_rush >= 0.0 else RED, ctx.prot_rush]
	var shown_bonus: float = 0.0
	var any_shown: bool = false
	for gid in ctx.choice_fx:
		if not bool(ctx.choice_fx[gid].get("hidden", false)):   # read-driven picks stay a surprise
			shown_bonus += float(ctx.choice_fx[gid].get("bonus", 0.0))
			any_shown = true
	if not career_setup.is_empty():
		var prep: float = game.user_bonus
		extra += "\nPreparation (scheme mastery, film study, readiness): [color=%s]%+.1f rating[/color]" % [GREEN if prep >= 0.0 else RED, prep]
	if any_shown:
		extra += "\nYour choice: [color=%s]%+.1f rating[/color]" % [GREEN if shown_bonus >= 0.0 else RED, shown_bonus]
	odds_label.append_text(UiTheme.bb("[b]%s[/b]\nYour rating [color=#ffd54a]%.0f[/color] vs [color=#ff9a9a]%.0f[/color]  |  win chance [b]%d%%[/b]\nStamina %d%% vs %d%%  ([color=%s]%+.1f rating[/color])\nGame plan: coordinator + momentum  ([color=%s]%+.1f rating[/color])%s" % [
			role.matchup_label(m), rating_you, rating_them, roundi(p * 100.0),
			roundi(me.energy), roundi(foe.energy), GREEN if adj >= 0.0 else RED, adj,
			GREEN if plan >= 0.0 else RED, plan, extra]))


## The cards of a defender before the snap: his own player, the foe and the odds stay hidden until the play shows who he faces.
func _show_hidden_cards() -> void:
	you_panel.show_player(role.me, "%s  -  %s" % [Slots.label(role.slot), game.user_team.display_name()], [])
	var foe: Player = role.call_foe(ctx)
	if foe != null:
		# the man the call ties him to is known from the alignment (his man, the blocker across from him)
		opp_panel.show_player(foe, "%s  -  %s" % [Slots.label(role.call_foe_slot(ctx)), ctx.off_team.display_name()], role.call_foe_keys(ctx))
	else:
		opp_panel.clear("No set man: you are deep, so who you face depends on the play.")
	odds_bar.value = 0.0
	odds_label.clear()
	odds_label.append_text(UiTheme.bb("[color=#9aa7b8]Read the look and make your calls. Your matchup, and its odds, show after the snap.[/color]"))


func _clear_cards(msg: String) -> void:
	you_panel.show_player(role.me, Slots.label(role.slot) + "  -  " + game.user_team.display_name(), [])
	opp_panel.clear(msg)
	odds_bar.value = 0.0
	odds_label.clear()
	odds_label.append_text(UiTheme.bb("[color=#9aa7b8]No matchup this snap.[/color]"))


func _snap() -> void:
	busy = true
	decision_box.visible = false
	popup_root.visible = false
	_popup_hidden = false
	action_btn.visible = true
	action_btn.disabled = true
	var header: String = game.status_text()
	var m: Matchup = role.primary_matchup(ctx)
	var kick_mine: bool = ctx.kind != "scrimmage" and role.involved(ctx)
	var read_chance: float = float(role.call("quoted_chance", ctx)) if kick_mine else -1.0
	var res: PlayResult = game.execute(ctx)
	var anim: Dictionary = PlayAnimator.build(ctx, res, role)
	var events: Array = game.apply_result(ctx, res)
	m = role.decisive_matchup(ctx, res, m)      # (the rep that decided the play, when the ball went to another of his receivers)

	# Compose the result text now, but only reveal it when the animation ends.
	var out: String = "\n[color=#7fa6d6][b]%s[/b][/color]\n" % header
	if ctx.kind == "scrimmage":
		out += "[color=#9aa7b8]%s calls %s (%s)  vs  %s calls %s (%s)[/color]\n" % [ctx.off_team.oc_name, String(ctx.off_call["name"]),
				_form_label(ctx.formation), ctx.def_team.dc_name, String(ctx.def_call["name"]), _pkg_label(ctx.package) + ", " + _front_label(ctx.front)]
	for line in res.lines:
		if String(line).begins_with("EXPLOSIVE"):
			out += "[color=#ffd54a][b]%s[/b][/color]\n" % String(line)
		else:
			out += "%s\n" % String(line)
	_pending_odds = ""
	if kick_mine and not res.outcome.begins_with("fake"):
		out += _kick_line(res, read_chance)
	if m != null and m.rolled:
		var won: bool = role.you_won(m)
		var col: String = GREEN if won else RED
		if not role.rep_mattered(m, res):
			out += "[color=#9aa7b8]YOUR REP - %s (%d%% chance, rolled %.2f): it did not affect the play, so it counts neither for nor against you.[/color]\n" % [
					role.grade_text(m), roundi(role.your_win_prob(m) * 100.0), m.roll]
		else:
			out += "[color=%s][b]YOUR REP - %s[/b][/color] (%d%% chance, rolled %.2f): %s\n" % [
					col, role.grade_text(m), roundi(role.your_win_prob(m) * 100.0), m.roll, role.outcome_text(m)]
		_pending_odds = "[b]%s[/b]\n[color=%s][b]%s[/b][/color]  (%d%% chance, rolled %.2f)" % [
				m.label, col, role.grade_text(m), roundi(role.your_win_prob(m) * 100.0), m.roll]
	elif m != null:
		out += "[color=#9aa7b8]Your rep was not decisive on this play.[/color]\n"
	if m != null and role.side == "offense":
		var line_txt: String = ""
		for om in ctx.matchups:
			if om.is_blocking() and om.rolled:
				line_txt += "%s %s   " % [om.off_slot, "W" if om.won else "L"]
		if line_txt != "":
			out += "[color=#9aa7b8]The line: %s[/color]\n" % line_txt
	for e in events:
		out += "[b]%s[/b]\n" % String(e)
	_pending_log = out
	_snap_m = m

	field.play(anim, _after_snap)


func _after_snap() -> void:
	log_box.append_text(UiTheme.bb(_pending_log))
	if _snap_m != null and role.side == "defense" and _snap_m.rolled:
		# the card shown before the snap was the man the alignment pointed at: now show the man he really faced
		opp_panel.show_player(role.their_player(_snap_m), "%s  -  %s" % [Slots.label(role.their_slot(_snap_m)), ctx.off_team.display_name()], role.their_stat_keys(_snap_m))
	_snap_m = null
	rep_label.clear()
	if _pending_odds != "":
		rep_label.append_text(UiTheme.bb(_pending_odds))
	busy = false
	action_btn.disabled = false
	score_label.text = game.scoreboard_text()
	_update_momentum()
	# The field keeps showing the finished play (players frozen where they ended)
	# until the next call is made.
	if game.game_over:
		phase = "final"
		action_btn.text = "See the recap"
	else:
		phase = "postsnap"
		action_btn.text = "Next play"
		if not auto_off and not role.involved(ctx) and skip_pref and not career_setup.is_empty():
			_next_call()   # (the next call skips ahead by itself)
		elif not auto_off and not role.involved(ctx):
			# you were not in that snap: keep the game moving
			var token: PlayContext = ctx
			await get_tree().create_timer(0.6).timeout
			if phase == "postsnap" and not busy and ctx == token:
				_next_call()


# ------------------------------------------------------------ pre-snap decisions

func _clear_children(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _choice_style(bg: Color, border: Color, width: int = 2) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(width)
	st.set_corner_radius_all(10)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	return st


## Big toggle cards instead of small buttons: the selected one is outlined in gold.
func _style_choice_button(b: Button) -> void:
	b.custom_minimum_size = Vector2(104, 40)
	b.add_theme_font_size_override("font_size", UiTheme.fs(15))
	b.theme_type_variation = &"ButtonChoice"


## One block per choice group the role offers on this snap (technique, protection call, ...).
func _build_decisions(m: Matchup) -> void:
	cur_m = m
	_clear_children(decision_box)
	if m == null or ctx.kind != "scrimmage" or not role.is_on_field(ctx):
		decision_box.visible = false
		return
	var groups: Array = role.presnap_groups(ctx, m)
	decision_box.visible = not groups.is_empty()
	if groups.is_empty():
		return
	if _stance_slot != role.slot:
		_stance_slot = role.slot
		stance = "balanced"
		picks.clear()
	# The stance row: one pick sets every technique group (and the coach's call the read groups too); your own picks stay from snap to snap.
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", UiTheme.sp(8))
	decision_box.add_child(srow)
	var slab := Label.new()
	slab.text = "Stance"
	slab.add_theme_font_size_override("font_size", UiTheme.fs(15))
	UiTheme.role(slab, GOLD)
	srow.add_child(slab)
	var sgroup := ButtonGroup.new()
	for st in STANCES:
		var sb := Button.new()
		sb.toggle_mode = true
		sb.button_group = sgroup
		sb.text = String(st[1])
		sb.tooltip_text = String(STANCE_TIPS[String(st[0])])
		_style_choice_button(sb)
		sb.custom_minimum_size = Vector2(120, 34)
		sb.button_pressed = stance == String(st[0])
		var skey: String = String(st[0])
		sb.pressed.connect(func() -> void:
			stance = skey
			picks.clear()
			_build_decisions(cur_m))
		srow.add_child(sb)
	var snote := Label.new()
	snote.text = "  + your own picks stay" if not picks.is_empty() else ""
	snote.add_theme_font_size_override("font_size", UiTheme.fs(14))
	UiTheme.role(snote, "muted")
	srow.add_child(snote)
	# The groups sit side by side in a grid (no scrolling to reach them); one shared line under the grid explains whatever option
	# the mouse is on, or the one last picked.
	var cols: int = 1 if groups.size() <= 1 else (2 if groups.size() <= 2 or groups.size() == 4 else 3)
	var grid := GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", UiTheme.sp(22))
	grid.add_theme_constant_override("v_separation", UiTheme.sp(12))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decision_box.add_child(grid)
	var info := Label.new()
	info.add_theme_font_size_override("font_size", UiTheme.fs(15))
	UiTheme.role(info, "text")
	info.text = "Point at an option to see what it does."
	_wrap(info)
	decision_box.add_child(info)
	var last_info: Array = [info.text]
	for g in groups:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", UiTheme.sp(5))
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(box)
		var head := Label.new()
		var when: String = String(g.get("when", ""))
		head.text = String(g["head"]) + ("  (if it is a %s)" % when if when != "" else "")
		head.add_theme_font_size_override("font_size", UiTheme.fs(15))
		UiTheme.role(head, GOLD)
		_wrap(head)
		box.add_child(head)
		if String(g.get("read_text", "")) != "":
			var rl := _card_text()
			rl.add_theme_font_size_override("normal_font_size", UiTheme.fs(14))
			rl.add_theme_font_size_override("bold_font_size", UiTheme.fs(14))
			rl.append_text(UiTheme.bb(String(g["read_text"])))
			box.add_child(rl)
		var btns := HFlowContainer.new()
		btns.add_theme_constant_override("h_separation", UiTheme.sp(6))
		btns.add_theme_constant_override("v_separation", UiTheme.sp(6))
		box.add_child(btns)
		var group := ButtonGroup.new()
		var sel: String = _stance_key(g)
		game.choose(role, ctx, m, String(g["id"]), sel)   # (a group that does not apply to this play is ignored)
		for o in g["options"]:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = group
			var bonus: float = float(o["bonus"])
			var show_bonus: bool = String(g["handler"]) == "matchup" and not is_zero_approx(bonus) and (not role.hides_play() or bool(g.get("style_known", false)))
			b.text = String(o["label"]) + ("\n%+.0f rating" % bonus if show_bonus else "")
			b.tooltip_text = String(o["desc"])
			_style_choice_button(b)
			b.button_pressed = String(o["key"]) == sel
			var line: String = "%s: %s" % [String(o["label"]), String(o["desc"])]
			b.mouse_entered.connect(func() -> void: info.text = line)
			b.mouse_exited.connect(func() -> void: info.text = String(last_info[0]))
			b.pressed.connect(func() -> void:
				last_info[0] = line
				if String(g.get("read", "")) == "":
					picks[String(g["id"])] = String(o["key"])   # a technique pick stays for the next snaps
				_on_choice(String(g["id"]), String(o["key"]), null))
			btns.add_child(b)
			if b.button_pressed:
				last_info[0] = line
				info.text = line
	# the odds on the card include the choices that were applied just now
	if role.hides_play():
		_show_hidden_cards()
	else:
		_show_cards(m)


## The option for a group on this snap: your own pick if you made one (technique groups only), else what the stance picks.
func _stance_key(g: Dictionary) -> String:
	var gid: String = String(g["id"])
	if String(g.get("read", "")) == "" and picks.has(gid):
		for o in g["options"]:
			if String(o["key"]) == String(picks[gid]):
				return String(picks[gid])
	return ChoiceBook.shared().stance_pick(g, stance, ctx)


## A choice button was pressed (also used by the test tools).
func _on_choice(group_id: String, key: String, desc: Label = null) -> void:
	if cur_m == null or busy or phase != "presnap":
		return
	game.choose(role, ctx, cur_m, group_id, key)
	if desc != null:
		# (a defender's description comes from the card's own group: whether the group applied to this play must not show)
		var shown_group: Dictionary = {}
		if role.hides_play():
			for pg in role.presnap_groups(ctx, cur_m):
				if String(pg["id"]) == group_id:
					shown_group = pg
		else:
			shown_group = role.find_group(ctx, cur_m, group_id)
		for o in shown_group.get("options", []):
			if String(o["key"]) == key:
				desc.text = String(o["desc"])
	if role.hides_play():
		_show_hidden_cards()   # the odds of a matchup he does not know yet stay hidden, however he chooses
	else:
		_show_cards(cur_m)


func _update_live_stats() -> void:
	if live_box == null or game == null or role == null:
		return
	var t: String = "[b][color=#ffd54a]YOUR GAME STATS[/color][/b]  [color=#9aa7b8]%s[/color]
" % role.me.full_name
	for l in role.live_stat_lines():
		t += "[color=#c9d3e0]%s[/color]
" % String(l)
	t += "[color=#9aa7b8]Stamina %d%%[/color]" % roundi(role.me.energy)
	live_box.clear()
	live_box.append_text(UiTheme.bb(t))


func _update_momentum() -> void:
	var v: float = game.momentum
	mom_bar.value = v
	mom_bar.theme_type_variation = &"BarGood" if v >= 0.0 else &"BarBad"
	mom_label.text = "%s: %+.1f" % [role.momentum_label(), v]
	flavor_lbl.visible = role.flavor_label() != ""
	flavor_lbl.text = "%s: %+.1f" % [role.flavor_label(), game.flavor]
	_update_live_stats()


# ------------------------------------------------------------------- recap

func _show_recap() -> void:
	game_root.visible = false
	if recap_root != null:
		recap_root.queue_free()
	var u: int = int(game.score[game.user_team.id])
	var o: int = int(game.score[game.opp_team.id])
	var verdict: String = "TIE"
	if u > o:
		verdict = "WIN"
	elif o > u:
		verdict = "LOSS"

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTheme.sp(28))
	add_child(margin)
	recap_root = margin

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UiTheme.sp(14))
	margin.add_child(vb)

	var title := Label.new()
	title.text = "FINAL  -  %s %d, %s %d  (%s)" % [game.user_team.nickname, u,
			game.opp_team.nickname, o, verdict]
	title.add_theme_font_size_override("font_size", UiTheme.fs(32))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(tabs)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", UiTheme.sp(20))
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var recap_scroll := ScrollContainer.new()   # a long recap scrolls instead of running off the screen
	recap_scroll.name = "Summary"
	recap_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	recap_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(recap_scroll)
	recap_scroll.add_child(cols)
	tabs.add_child(_players_tab())

	# your performance
	var g: float = role.grade()
	var head: String = "%s  #%d %s" % [Slots.label(role.slot), role.me.number, role.me.full_name]
	var grade_text: String = "Overall grade: [b]%d[/b]  (%s)" % [roundi(g), _grade_word(g)] if g >= 0.0 else "You did not take a snap."
	var perf_rows: Array = []
	for r in role.recap_rows():
		perf_rows.append([String(r[0]), String(r[1])])
	cols.add_child(_recap_card("YOUR PERFORMANCE", head, grade_text, perf_rows, 2))
	var ret_rows: Array = _return_rows()
	if not ret_rows.is_empty():
		cols.add_child(_recap_card("YOUR SPECIAL TEAMS", "#%d %s" % [role.me.number, role.me.full_name], "", ret_rows, 2))

	# team stats
	var team_rows: Array = []
	team_rows.append(["", game.user_team.nickname, game.opp_team.nickname])
	team_rows.append_array(game.tracker.team_rows(game.user_team, game.opp_team, game.score))
	cols.add_child(_recap_card("TEAM STATS", "%s vs %s" % [game.user_team.display_name(),
			game.opp_team.display_name()], "", team_rows, 3))

	var back := Button.new()
	back.text = "Back to menu" if career_setup.is_empty() else "Continue"
	back.custom_minimum_size = Vector2(0, 46)
	back.add_theme_font_size_override("font_size", UiTheme.fs(18))
	back.pressed.connect(_leave_recap)
	vb.add_child(back)


## The returner's own numbers of this game (kickoff and punt returns he took), or [] when he took none.
func _return_rows() -> Array:
	if role == null or role.me == null or role.has_method("kicks"):
		return []
	var d: Dictionary = game.st_lines.get(GameLedger.pid(role.me), {})
	var kr: int = int(d.get("kr", 0))
	var pr: int = int(d.get("pr", 0))
	var fc: int = int(d.get("pr_fc", 0))
	var gr: int = int(d.get("gun_reps", 0))
	if kr + pr + fc + gr == 0:
		return []
	var rows: Array = []
	if gr > 0:
		rows.append(["Gunner reps (jams beaten)", "%d (%d)" % [gr, int(d.get("gun_wins", 0))]])
		rows.append(["Punts downed by you", str(int(d.get("downs", 0)))])
		rows.append(["Special teams tackles", str(int(d.get("st_tackles", 0)))])
		if kr + pr + fc == 0:
			return rows
	rows.append(["Kickoff returns", "%d for %d yards%s" % [kr, int(d.get("kr_yds", 0)), (" (%.1f a return; NFL: about 23)" % (float(d.get("kr_yds", 0)) / float(kr))) if kr > 0 else ""]])
	rows.append(["Kickoff return touchdowns", str(int(d.get("kr_td", 0)))])
	rows.append(["Punt returns", "%d for %d yards%s" % [pr, int(d.get("pr_yds", 0)), (" (%.1f a return; NFL: about 9)" % (float(d.get("pr_yds", 0)) / float(pr))) if pr > 0 else ""]])
	rows.append(["Fair catches", str(fc)])
	rows.append(["Fumbles", str(int(d.get("fumbles", 0)))])
	return rows


## The recap's player stats tab: a table of every player who took a snap, both teams (see RecapTable).
func _players_tab() -> Control:
	var holder := MarginContainer.new()
	holder.name = "Player stats"
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if recap_ledger == null:
		var none := Label.new()
		none.text = "No player stats were kept for this game."
		holder.add_child(none)
		return holder
	var prev: Dictionary = recap_ledger.preview(game)
	var me_id: String = GameLedger.pid(role.me) if role != null and role.me != null else ""
	if me_id != "" and prev.has(me_id) and role.grade() >= 0.0:
		prev[me_id]["rating"] = roundf(role.grade() * 10.0) / 10.0      # your own rating is the grade you see on the left
	var table := RecapTable.new()
	table.prev = prev
	table.me_id = me_id
	table.team_ids = [game.user_team.id, game.opp_team.id]
	table.team_names = [game.user_team.display_name(), game.opp_team.display_name()]
	holder.add_child(table)
	return holder


func _grade_word(g: float) -> String:
	if g >= 90.0:
		return "elite"
	if g >= 80.0:
		return "excellent"
	if g >= 70.0:
		return "good"
	if g >= 60.0:
		return "average"
	if g >= 50.0:
		return "below average"
	return "poor"


func _recap_card(tag: String, heading: String, sub_bbcode: String, rows: Array, columns: int) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.35 if columns == 2 else 1.0
	var mg := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		mg.add_theme_constant_override("margin_" + side, UiTheme.sp(14))
	panel.add_child(mg)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UiTheme.sp(6))
	mg.add_child(vb)

	var t := Label.new()
	t.text = tag
	t.add_theme_font_size_override("font_size", UiTheme.fs(12))
	UiTheme.role(t, MUTED)
	vb.add_child(t)
	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", UiTheme.fs(22))
	_wrap(h)
	vb.add_child(h)
	if sub_bbcode != "":
		var s := RichTextLabel.new()
		s.bbcode_enabled = true
		s.fit_content = true
		s.append_text(UiTheme.bb(sub_bbcode))
		vb.add_child(s)

	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", UiTheme.sp(24))
	grid.add_theme_constant_override("v_separation", UiTheme.sp(6))
	vb.add_child(grid)
	for r in rows:
		for i in columns:
			var cell := Label.new()
			cell.text = String(r[i])
			cell.add_theme_font_size_override("font_size", UiTheme.fs(16))
			_wrap(cell)   # every cell wraps, so a long value never pushes the other card off screen
			if i == 0:
				cell.custom_minimum_size.x = 200.0   # wide enough to wrap sensibly, never one letter per line
				UiTheme.role(cell, MUTED)
			else:
				cell.custom_minimum_size.x = 110.0
			grid.add_child(cell)
	return panel
