class_name CareerHubScreen
extends Control
## Career mode hub: where the calendar is, your status, the standings, the news, and the one thing to do now (a practice
## block, cut-down day, the week's blocks and game). Set `state` before adding to the tree. Signals: play_game(setup) asks
## the main screen to play the user's snaps; closed returns to the menu.

signal closed
signal play_game(setup: Dictionary, speed: int)
signal open_stats
signal open_team
signal open_wrapup(year: int)
signal open_my_player
signal open_hall
signal open_career_over          # the user ended his career (or the game retired him): his career summary
signal open_combine              # a new player (a prospect) goes to the combine

const MUTED := "muted"
const GOLD := "accent"
const GREEN := "good"
const RED := "bad"
var SLOT: String = CareerSave.main_slot()
const TIER_TEXT: Dictionary = {"starter": "Starter", "role": "Role player", "backup": "Backup", "practice_squad": "Practice squad"}

var state: CareerState
var speed: int = 1
var picked_option: String = ""
var picked_cluster: String = ""
var week_blocks: int:                # blocks done this game week (kept in the career save, not here)
	get:
		return CareerSeason.blocks_done(state)
var week_setup: Dictionary = {}    # the prepared game of this week (after the blocks)
var last_result: Dictionary = {}
var header: Label
var action_box: VBoxContainer
var busy_label: Label
var spinner: Spinner
var team_btn: Button
var end_btn: Button
var end_dialog: ConfirmationDialog
var other_page: PlayerPageScreen     # a player's page opened from the hub (the league leaders)


## A spinning arc shown while a week is simulated.
class Spinner extends Control:
	var _a: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(26, 26)
		visible = false

	func _process(delta: float) -> void:
		_a += delta * 6.0
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size / 2.0
		var r: float = minf(size.x, size.y) / 2.0 - 3.0
		draw_arc(c, r, 0.0, TAU, 32, UiTheme.col("surface3"), 3.0, true)
		draw_arc(c, r, _a, _a + PI * 1.2, 24, UiTheme.col("primary"), 3.0, true)


## Runs `work` on a worker thread while the spinner turns (the screen stays alive), then returns what it returned.
func _busy(text: String, work: Callable) -> Variant:
	busy_label.text = text
	spinner.visible = true
	var th := Thread.new()
	th.start(work)
	while th.is_alive():
		await get_tree().process_frame
	var out: Variant = th.wait_to_finish()
	spinner.visible = false
	busy_label.text = ""
	return out


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiTheme.background())
	var shell := HBoxContainer.new()
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 0)
	add_child(shell)
	shell.add_child(_build_sidebar())
	# ---- the content: a title row, then the one thing to do now beside the status, standings and news
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTheme.sp(20))
	shell.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UiTheme.sp(10))
	margin.add_child(root)
	header = _label("", 24)
	header.theme_type_variation = &"LabelHeading"
	root.add_child(header)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiTheme.sp(14))
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)
	# the action area: a card that scrolls when it is taller than the window (the matchup card, free agency offers)
	var main_card := UiTheme.card()
	main_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_card.size_flags_stretch_ratio = 1.7
	cols.add_child(main_card)
	var right_in_card := VBoxContainer.new()
	right_in_card.add_theme_constant_override("separation", UiTheme.sp(8))
	main_card.add_child(right_in_card)
	var action_scroll := ScrollContainer.new()
	action_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	action_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_in_card.add_child(action_scroll)
	action_box = VBoxContainer.new()
	action_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_box.add_theme_constant_override("separation", UiTheme.sp(8))
	action_scroll.add_child(action_box)
	var busy_row := HBoxContainer.new()
	busy_row.add_theme_constant_override("separation", UiTheme.sp(10))
	right_in_card.add_child(busy_row)
	spinner = Spinner.new()
	busy_row.add_child(spinner)
	busy_label = _label("", 16, GOLD, false)
	busy_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	busy_row.add_child(busy_label)
	end_dialog = ConfirmationDialog.new()
	end_dialog.title = "End your career?"
	end_dialog.ok_button_text = "Yes, end his career"
	end_dialog.cancel_button_text = "Keep playing"
	end_dialog.confirmed.connect(_end_career)
	add_child(end_dialog)
	CareerSeason.begin(state)
	_refresh()


var nav_home: Button


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"LabelSection"
	return l


func _nav(box: VBoxContainer, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = &"ButtonNav"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(action)
	box.add_child(b)
	return b


## Navigation, grouped by what it is about: where you are now, you, your team, the league, and the file itself.
func _build_sidebar() -> Control:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"CardNav"
	panel.custom_minimum_size = Vector2(270, 0)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", UiTheme.sp(2))
	scroll.add_child(v)
	var brand := Label.new()
	brand.text = "DO YOUR JOB"
	brand.theme_type_variation = &"LabelHeading"
	brand.add_theme_font_size_override("font_size", UiTheme.fs(19))
	v.add_child(brand)
	v.add_child(_gap(10))
	v.add_child(_section("NOW"))
	nav_home = _nav(v, "This week", _build_action)
	v.add_child(_gap(10))
	v.add_child(_section("ME"))
	_nav(v, "My player", func() -> void: open_my_player.emit())
	v.add_child(_gap(10))
	v.add_child(_section("TEAM"))
	team_btn = _nav(v, "My team", func() -> void: open_team.emit())
	_nav(v, "Trades", _show_overlay.bind("trades"))
	v.add_child(_gap(10))
	v.add_child(_section("LEAGUE"))
	_nav(v, "Division standings", _show_overlay.bind("standings"))
	_nav(v, "League leaders", _show_overlay.bind("leaders"))
	_nav(v, "Team EPA and DVOA", _show_overlay.bind("epa"))
	_nav(v, "Roster vs results", _show_overlay.bind("roster"))
	_nav(v, "Coaches and front offices", _show_overlay.bind("coaches"))
	_nav(v, "Player stats", func() -> void: open_stats.emit())
	_nav(v, "Season wrap-up", func() -> void:
		CareerSeasonEnd.complete_row(state)
		open_wrapup.emit(0))
	_nav(v, "Hall of Fame", func() -> void: open_hall.emit())
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size = Vector2(0, 20)
	v.add_child(spacer)
	v.add_child(HSeparator.new())
	v.add_child(_section("GAME"))
	var sp_row := HBoxContainer.new()
	sp_row.add_theme_constant_override("separation", UiTheme.sp(8))
	v.add_child(sp_row)
	var sp_lbl := _label("Ticker", 14, MUTED, false)
	sp_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sp_row.add_child(sp_lbl)
	var sp := OptionButton.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.add_item("Normal")
	sp.add_item("Fast")
	sp.add_item("Very fast")
	sp.item_selected.connect(func(i: int) -> void: speed = i + 1)
	sp_row.add_child(sp)
	var ts := ThemeSwitch.new()
	ts.switched.connect(_refresh)
	v.add_child(ts)
	_nav(v, "Save and exit to menu", _save_and_close)
	end_btn = UiTheme.button("End career", "danger")
	end_btn.pressed.connect(_confirm_end_career)
	v.add_child(end_btn)
	return panel


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _label(text: String, size: int = 14, color: String = "text", wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	UiTheme.role(l, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l


func _clear(box: Control) -> void:
	for c in box.get_children():
		c.queue_free()


func _save_and_close() -> void:
	CareerSave.save(state, SLOT)
	closed.emit()


func _user() -> PlayerRecord:
	return state.user_player()


# ------------------------------------------------------------------------ view

func _refresh() -> void:
	var rec: PlayerRecord = _user()
	var on_team: bool = rec.team_id != "" and state.rosters.has(rec.team_id)
	team_btn.disabled = not on_team
	end_btn.disabled = rec.status == "prospect"
	if rec.status == "prospect":
		# a new player waiting for his draft: the league plays on without him
		header.text = "%s    Draft prospect" % state.calendar.describe()
		_build_action()
		return
	if not on_team:
		# released: a free agent until he picks an offer
		header.text = "%s    Free agent" % state.calendar.describe()
		_build_action()
		return
	var team: TeamRoster = state.rosters[rec.team_id]
	header.text = "%s    %s" % [state.calendar.describe(), team.display_name()]
	_build_action()


func _build_action() -> void:
	_clear(action_box)
	var cal: CareerCalendar = state.calendar
	_trade_notice_box()
	_headlines_box()
	if _user().status == "prospect" and not CareerWorld.at_draft(state):
		_prospect_panel()
		return
	if state.settings.has("fa_offers") and not cal.is_phase("season_review") and not cal.is_phase("ai_draft"):
		_fa_panel()      # a contract that ran out (or a release): the offers replace the usual offseason and practice choices
		return
	if cal.is_phase("otas") or cal.is_phase("training_camp"):
		_practice_panel("Rehabilitation block" if not InjuryCare.available(_user()) else "Practice block", "")
	elif cal.is_phase("preseason"):
		action_box.add_child(_label("CUT-DOWN DAY", 22))
		action_box.add_child(_label("The coaches set the final roster and tell you where you stand.", 14, MUTED))
		var b := Button.new()
		b.text = "Find out"
		b.custom_minimum_size = Vector2(0, 44)
		b.pressed.connect(_on_preseason)
		action_box.add_child(b)
	elif cal.is_phase("regular_season"):
		_week_panel()
	elif cal.is_phase("playoffs"):
		_playoff_panel()
	elif cal.is_phase("awards"):
		_awards_panel()
	elif cal.is_phase("season_review"):
		_review_panel()
	else:
		_pass_panel()


# ----------------------------------------------------------------- postseason

var po_result: Dictionary = {}       # the user's last playoff game, shown until he continues
var awards_done: bool = false
var review_result: Dictionary = {}


func _playoff_panel() -> void:
	var idx: int = int(state.calendar.current()["index"]) - 1
	CareerPlayoffs.begin(state)
	var games: Array = CareerPlayoffs.round_games(state, idx)
	action_box.add_child(_label(String(state.league.playoff_rounds()[idx]["label"]).to_upper(), 22))
	for g in games:
		var mine: bool = g["home"] == _user().team_id or g["away"] == _user().team_id
		action_box.add_child(_label("%s host %s" % [state.rosters[g["home"]].display_name(), state.rosters[g["away"]].display_name()], 15, GOLD if mine else "text"))
	if not po_result.is_empty() and int(po_result.get("round", -1)) == idx:
		action_box.add_child(_label("%s: %s %d - %d" % [String(po_result["label"]), "WIN" if bool(po_result["won"]) else "LOSS", int(po_result["us"]), int(po_result["them"])], 22, GREEN if bool(po_result["won"]) else RED))
		var c := Button.new()
		c.text = "Continue"
		c.custom_minimum_size = Vector2(0, 44)
		c.pressed.connect(_on_playoff_continue.bind(idx))
		action_box.add_child(c)
		return
	var ug: Dictionary = CareerPlayoffs.user_game(state, idx)
	if ug.is_empty():
		var why: String = "Your team is not in this round."
		if _user().status != "active" and not games.is_empty():
			why = "Practice squad players do not play in the playoffs." if _user().status != "ir" else "You are on injured reserve."
		elif not InjuryCare.available(_user()) and not games.is_empty():
			why = "You are injured and inactive for this round."
		action_box.add_child(_label(why, 14, MUTED))
		var w := Button.new()
		w.text = "Watch the round (simulate)"
		w.custom_minimum_size = Vector2(0, 44)
		w.pressed.connect(_on_playoff_continue.bind(idx))
		action_box.add_child(w)
		return
	_matchup_card(String(_user().team_id), String(ug["away"]) if String(ug["home"]) == _user().team_id else String(ug["home"]), String(ug["home"]))
	var go := Button.new()
	go.text = "Play the game"
	go.custom_minimum_size = Vector2(0, 48)
	go.pressed.connect(_on_play_playoff.bind(idx))
	action_box.add_child(go)
	var sim := Button.new()
	sim.text = "Sim my game (the bot plays your snaps)"
	sim.pressed.connect(_on_sim_playoff.bind(idx))
	action_box.add_child(sim)


func _on_play_playoff(idx: int) -> void:
	week_setup = CareerPlayoffs.prepare_user_game(state, idx)
	play_game.emit(week_setup, speed)


func _on_sim_playoff(idx: int) -> void:
	var setup: Dictionary = CareerPlayoffs.prepare_user_game(state, idx)
	CareerSeason.bot_play(setup)
	_finish_playoff(setup)


func _finish_playoff(setup: Dictionary) -> void:
	po_result = CareerPlayoffs.finish_user_game(state, setup)
	po_result["round"] = int(setup["round"])
	CareerSave.save(state, SLOT)
	_refresh()


func _on_playoff_continue(idx: int) -> void:
	_clear(action_box)
	await _busy("Simulating the rest of the round...", func() -> int:
		CareerPlayoffs.finish_round(state, idx)
		return 0)
	po_result = {}
	CareerSave.save(state, SLOT)
	_refresh()


func _awards_panel() -> void:
	if not awards_done:
		CareerSeasonEnd.run(state)
		awards_done = true
		CareerSave.save(state, SLOT)
	var year: int = int(state.season["year"])
	var aw: Dictionary = state.history[state.history.size() - 1]
	action_box.add_child(_label("%d AWARDS" % year, 22))
	var champ: String = String(aw["champion"])
	if champ != "":
		action_box.add_child(_label("Champions: %s" % state.rosters[champ].display_name(), 16, GOLD))
	CareerSeasonEnd.complete_row(state)       # an older save: add the MVP and the bracket
	aw = state.history[state.history.size() - 1]
	var names: Dictionary = {"MVP": "Most Valuable Player", "OPOY": "Offensive Player of the Year", "DPOY": "Defensive Player of the Year", "OROY": "Offensive Rookie of the Year", "DROY": "Defensive Rookie of the Year"}
	for award in ["MVP", "OPOY", "DPOY", "OROY", "DROY"]:
		var wid: String = String(aw["awards"]["winners"].get(award, ""))
		if wid != "":
			var w: PlayerRecord = state.players[wid]
			action_box.add_child(_label("%s: %s (%s, %s)" % [names[award], w.name, w.team_id, w.position], 14))
	var mine: Array = []
	for a in _user().accolades:
		if int(a["season"]) == year:
			mine.append(String(a["award"]))
	action_box.add_child(_label("Your season: " + (", ".join(mine) if not mine.is_empty() else "no awards"), 16, GREEN if not mine.is_empty() else MUTED))
	var wr := Button.new()
	wr.text = "Season wrap-up: All-Pro teams, Pro Bowl, playoffs, standings"
	wr.custom_minimum_size = Vector2(0, 44)
	wr.pressed.connect(func() -> void: open_wrapup.emit(year))
	action_box.add_child(wr)
	var b := Button.new()
	b.text = "On to the offseason"
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(_on_awards_continue)
	action_box.add_child(b)


func _on_awards_continue() -> void:
	awards_done = false
	state.advance()
	CareerSave.save(state, SLOT)
	_refresh()


func _review_panel() -> void:
	if review_result.is_empty() and int(state.settings.get("offseason_year", 0)) == state.calendar.year():
		# the offseason already ran (the game was saved and loaded at this step): it does not run twice
		action_box.add_child(_label("SEASON REVIEW", 22))
		action_box.add_child(_label("The offseason is done: the league is ready for the draft and free agency.", 14, MUTED))
		var cb := Button.new()
		cb.text = "Continue to the league draft and free agency"
		cb.custom_minimum_size = Vector2(0, 44)
		cb.pressed.connect(_on_review_continue)
		action_box.add_child(cb)
		return
	if review_result.is_empty():
		review_result = CareerOffseason.run(state, false, false)      # (free agency and extensions are the user's choice)
		CareerSave.save(state, SLOT)
	var rec: PlayerRecord = _user()
	action_box.add_child(_label("SEASON REVIEW", 22))
	if bool(review_result["retired"]):
		action_box.add_child(_label("%s retires at %d. His career is over." % [rec.name, rec.age], 18, GOLD))
		var sb := Button.new()
		sb.text = "See his career summary"
		sb.custom_minimum_size = Vector2(0, 44)
		sb.pressed.connect(func() -> void: open_career_over.emit())
		action_box.add_child(sb)
		return
	if review_result.has("drafted"):
		action_box.add_child(_label("THE DRAFT: " + String(review_result["drafted"]), 18, GOLD))
	var up: bool = float(review_result["after"]) >= float(review_result["before"])
	action_box.add_child(_label("%s: overall %d -> %d, now %d years old." % [rec.name, roundi(float(review_result["before"])), roundi(float(review_result["after"])), rec.age], 16, GREEN if up else RED))
	if review_result.has("free_agency"):
		action_box.add_child(_label(String(review_result["free_agency"]["text"]), 15, GOLD))
	elif bool(review_result.get("fa_pending", false)):
		action_box.add_child(_label("Your contract is up (or you were let go). Free agency opens after the draft: the teams that want you will make their offers.", 15, GOLD))
	if review_result.has("extension"):
		var ex: Dictionary = review_result["extension"]
		action_box.add_child(_label("EXTENSION OFFER: the %s want to keep you: %s a year for %d years (%s total). Turn it down and you reach free agency after next season." % [state.rosters[rec.team_id].nickname, Contracts.money(int(ex["salary_k"])), int(ex["years"]), Contracts.money(int(ex["salary_k"]) * int(ex["years"]))], 15, GOLD))
		var acc := Button.new()
		acc.text = "Accept the extension"
		acc.pressed.connect(_on_extension.bind(true))
		action_box.add_child(acc)
		var dec := Button.new()
		dec.text = "Decline and test free agency"
		dec.pressed.connect(_on_extension.bind(false))
		action_box.add_child(dec)
	elif review_result.has("extension_text") and String(review_result["extension_text"]) != "":
		action_box.add_child(_label(String(review_result["extension_text"]), 15, GOLD))
	var hall_votes: Array = state.hall.get("votes", [])
	if not hall_votes.is_empty() and int((hall_votes.back() as Dictionary)["year"]) == state.calendar.year():
		var hv: Dictionary = hall_votes.back()
		var hv_top: Array = []
		for hr in (hv["rows"] as Array).slice(0, 3):
			hv_top.append("%s %d%%" % [String(hr["name"]), roundi(100.0 * float(hr["share"]))])
		action_box.add_child(_label("Hall of Fame vote: " + (("class of " + ", ".join(hv["class"])) if not (hv["class"] as Array).is_empty() else "nobody reached %d%%" % roundi(100.0 * float(HallOfFame.cfg()["elect_share"]))) + ".  Top vote-getters: " + ", ".join(hv_top) + ".", 13, MUTED))
	var lg: Dictionary = review_result["league"]
	action_box.add_child(_label("Around the league: %d players retired, %d rookies joined." % [int(lg["retired"]), int(lg["rookies"])], 13, MUTED))
	var b := Button.new()
	b.text = "Continue to the league draft and free agency"
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(_on_review_continue)
	action_box.add_child(b)


## A trade of the user's player: who, what they paid, his contract. Shown until he dismisses it.
func _trade_notice_box() -> void:
	var n: Dictionary = state.settings.get("trade_notice", {})
	if n.is_empty():
		return
	action_box.add_child(_label("YOU HAVE BEEN TRADED", 22, GOLD))
	action_box.add_child(_label(String(n["text"]), 15))
	action_box.add_child(_label(String(n["price"]), 14, MUTED))
	action_box.add_child(_label("Your contract with them: %s. They see you as a %s." % [String(n["contract"]), String(n["tier"]).replace("_", " ")], 14, MUTED))
	var ok := Button.new()
	ok.text = "Got it"
	ok.pressed.connect(func() -> void:
		state.settings.erase("trade_notice")
		CareerSave.save(state, SLOT)
		_refresh())
	action_box.add_child(ok)
	action_box.add_child(HSeparator.new())


## Free agency for the user: the interested teams, what they offer and the role they promise.
func _fa_panel() -> void:
	var data: Dictionary = state.settings["fa_offers"]
	var rec: PlayerRecord = _user()
	var cut: bool = rec.team_id == ""
	action_box.add_child(_label("FREE AGENCY", 22))
	var why: String = "You were released: your contract is void and you are a free agent." if cut else "Your contract has run out. You are a free agent."
	action_box.add_child(_label("%s  Teams that want you (%s, overall %d, age %d). Compare them, then sign with one:" % [why, DepthRules.detail_of(rec), roundi(CareerProgression.overall(rec)), rec.age], 14, MUTED))
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", UiTheme.sp(10))
	action_box.add_child(list)
	var offers: Array = data["offers"]
	for i in offers.size():
		list.add_child(_offer_card(i, offers[i], rec, cut))


func _offer_card(i: int, o: Dictionary, rec: PlayerRecord, cut: bool) -> PanelContainer:
	var tid: String = String(o["team"])
	var tr: TeamRoster = state.rosters[tid]
	var own: bool = tid == String(rec.contract.get("team", rec.team_id)) and not cut
	var pitch: Dictionary = TeamPitch.build(state, tid, rec, o)
	var panel := UiTheme.card("mine" if own else "soft")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiTheme.sp(4))
	panel.add_child(v)
	v.add_child(_label("%s%s" % [tr.display_name(), "  (your team)" if own else ""], 18, GOLD if own else "text"))
	v.add_child(_label("%s a year for %d year%s (%s total).  They see you as a %s." % [Contracts.money(int(o["salary_k"])), int(o["years"]), "" if int(o["years"]) == 1 else "s", Contracts.money(int(o["salary_k"]) * int(o["years"])), String(o["tier"]).replace("_", " ")], 15, GREEN))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiTheme.sp(16))
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", UiTheme.sp(1))
	cols.add_child(left)
	left.add_child(_label("Team rating %d (#%d)   Offense %d   Defense %d" % [roundi(float(pitch["rating"])), int(pitch["rank"]), roundi(float(pitch["off"])), roundi(float(pitch["def"]))], 13))
	var last: String = "Last season: %s%s" % [String(pitch["last_record"]), "  (champions)" if bool(pitch["champion"]) else ""]
	left.add_child(_label(last, 13))
	var mode_col: String = GREEN if String(pitch["mode"]) == "WIN NOW" else (GOLD if String(pitch["mode"]) == "BALANCED" else "accent")
	left.add_child(_label("GM %s: %s" % [String(pitch["gm"]), String(pitch["mode"])], 14, mode_col))
	left.add_child(_label("    %s%s" % [String(pitch["mode_text"]), ("; team %s" % String(pitch["trend"])) if String(pitch["trend"]) != "" else ""], 11, MUTED))
	left.add_child(_label("Coaches: HC %s; offense called by %s %s (%d), defense by %s %s (%d), ST %s (%d)" % [String(pitch["hc"]), String(pitch.get("oc_title", "OC")), String(pitch["oc"]), int(pitch["oc_rating"]),
			String(pitch.get("dc_title", "DC")), String(pitch["dc"]), int(pitch["dc_rating"]), String(pitch["st"]), int(pitch["st_rating"])], 11, MUTED))
	left.add_child(_label("Roster: starters average %.1f years old.  Cap space after your deal: %s." % [float(pitch["avg_age"]), Contracts.money(int(pitch["cap_space"]))], 11, MUTED))
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", UiTheme.sp(1))
	cols.add_child(right)
	right.add_child(_label("Star players", 12, GOLD))
	for s in pitch["stars"]:
		right.add_child(_label("%s  %s (%d, age %d)" % [String(s["pos"]), String(s["name"]), int(s["ovr"]), int(s["age"])], 12))
		right.add_child(_label("    %s" % String(s["contract"]), 11, MUTED))
	v.add_child(_label("At your position (%s): you would rank #%d of %d on this team by rating." % [String(pitch["position"]), int(pitch["my_rank"]), int(pitch["peers_n"])], 13, GOLD))
	if (pitch["ahead"] as Array).is_empty():
		v.add_child(_label("    Nobody else is on the roster at your position.", 11, MUTED))
	for a in pitch["ahead"]:
		v.add_child(_label("    %s%s (%d, age %d), %s" % ["Starter: " if bool(a["starter"]) else "Backup: ", String(a["name"]), int(a["ovr"]), int(a["age"]), String(a["contract"])], 11, MUTED))
	var b := Button.new()
	b.text = "Sign with the %s" % tr.nickname
	b.custom_minimum_size = Vector2(0, 36)
	b.pressed.connect(_on_fa_pick.bind(i))
	v.add_child(b)
	return panel


func _on_fa_pick(index: int) -> void:
	var text: String = FreeAgency.user_accept(state, index)
	state.log_event("free_agency", text)
	if not review_result.is_empty():
		review_result["free_agency"] = {"text": text}
	last_result = {}
	CareerSave.save(state, SLOT)
	_refresh()


func _on_extension(accept: bool) -> void:
	var text: String = FreeAgency.user_extension(state, accept)
	review_result.erase("extension")
	review_result["extension_text"] = text
	CareerSave.save(state, SLOT)
	_refresh()


## The new player's panel: he is a prospect, the league plays on. The combine, then simulate to the draft.
func _prospect_panel() -> void:
	var rec: PlayerRecord = _user()
	action_box.add_child(_label("DRAFT PROSPECT", 22))
	action_box.add_child(_label("%s enters the %d draft, at the start of the next season. Until then the league plays without a player of yours: there is nothing to practise and no game to play." % [rec.name, int(rec.draft.get("season", 0))], 14, MUTED))
	if bool(rec.combine.get("ran", false)):
		action_box.add_child(_label("Combine done: athletic score %s, grade %d. Your stock is %.1f." % [str(rec.combine.get("athletic", "-")), roundi(float(rec.combine.get("grade", 0.0))), float(rec.combine.get("stock", 0.0))], 15, GREEN))
	else:
		action_box.add_child(_label("Run the combine before the draft: skip it and the scouts rate you as you are, with no chance to move your stock.", 14, GOLD))
		var cb := Button.new()
		cb.text = "Go to the combine"
		cb.custom_minimum_size = Vector2(0, 44)
		cb.pressed.connect(func() -> void: open_combine.emit())
		action_box.add_child(cb)
	var sb := Button.new()
	sb.text = "Simulate the league to the draft"
	sb.custom_minimum_size = Vector2(0, 44)
	sb.pressed.connect(_on_sim_to_draft)
	action_box.add_child(sb)


func _on_sim_to_draft() -> void:
	var done: Variant = await _busy("Simulating the league to the draft...", func() -> int: return CareerWorld.sim_to_draft(state))
	CareerSave.save(state, SLOT)
	_refresh()
	if int(done) <= 0:
		return


func _confirm_end_career() -> void:
	var rec: PlayerRecord = _user()
	end_dialog.dialog_text = "End %s's career?\n\nHe retires now: he leaves his team, and you see the summary of his whole career. The league goes on, and you create a new player who is drafted at the start of the next season. His career cannot be taken back." % rec.name
	end_dialog.popup_centered(Vector2i(560, 220))


func _end_career() -> void:
	CareerRetire.end_career(state)
	CareerSave.save(state, SLOT)
	open_career_over.emit()


func _on_review_continue() -> void:
	review_result = {}
	state.advance()    # season review -> the league draft
	CareerSave.save(state, SLOT)
	_refresh()


func _pass_panel() -> void:
	action_box.add_child(_label(String(state.calendar.current()["label"]).to_upper(), 22))
	action_box.add_child(_label("The league does its business: the other teams draft and sign players.", 14, MUTED))
	var b := Button.new()
	b.text = "Continue"
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(_on_pass_continue)
	action_box.add_child(b)


func _on_pass_continue() -> void:
	state.advance()
	CareerSave.save(state, SLOT)
	_refresh()


func _show_overlay(kind: String) -> void:
	_clear(action_box)
	if kind == "trades":
		_trades_panel()
	elif kind == "epa":
		_epa_panel()
	elif kind == "roster":
		_roster_panel()
	elif kind == "standings":
		_standings_panel()
	elif kind == "coaches":
		_coaches_panel()
	else:
		_leaders_panel()
	var b := Button.new()
	b.text = "Back"
	b.pressed.connect(_build_action)
	action_box.add_child(b)


## A plain table: cols [[title, min width]], rows of texts; the row `mark` (or -1) is drawn in the accent colour.
func _plain_tree(cols: Array, rows: Array, min_h: int, mark: int = -1) -> Tree:
	var t := Tree.new()
	t.custom_minimum_size = Vector2(0, min_h)
	t.hide_root = true
	t.column_titles_visible = true
	t.select_mode = Tree.SELECT_ROW
	t.add_theme_font_size_override("font_size", UiTheme.fs(13))
	t.columns = cols.size()
	for i in cols.size():
		t.set_column_title(i, String(cols[i][0]))
		t.set_column_custom_minimum_width(i, int(float(cols[i][1]) * 1.2))
		t.set_column_expand(i, i == 0)
	var root_item: TreeItem = t.create_item()
	for ri in rows.size():
		var it: TreeItem = t.create_item(root_item)
		var row: Array = rows[ri]
		for ci in row.size():
			it.set_text(ci, String(row[ci]))
			if ri == mark:
				it.set_custom_color(ci, UiTheme.col(GOLD))
	return t


static func _seat(sec: String) -> String:
	return {"hot seat": "HOT", "warm seat": "warm", "new": "new", "secure": "secure", "stable": "stable", "owner": "owner"}.get(sec, sec)


## The league's coaches and front offices: every team's GM and staff (who calls the plays, what they cost), the coaches out of work, and
## the news of the carousel.
func _coaches_panel() -> void:
	var mine: String = _user().team_id
	action_box.add_child(_label("COACHES AND FRONT OFFICES", 22))
	action_box.add_child(_label("Every team's general manager (and the window he has declared), head coach and coordinators. Ratings are the mean of play calling and adaptability; a head coach who is better than his coordinator calls that side himself. Seat: how the owner sees the job after the last seasons over (or under) what the roster should do (owner: a GM who owns the team). Pay: the staff's salaries this season; owed: what the owner still pays coaches he fired. Coaches are paid by the owner, outside the salary cap.", 13, MUTED))
	var lr: Array = CoachReport.league_rows(state)
	var rows: Array = []
	var mark: int = -1
	for i in lr.size():
		var r: Dictionary = lr[i]
		if String(r["id"]) == mine:
			mark = i
		rows.append([String(r["id"]), String(r["gm"]), String(r["window"]), _seat(String(r["gm_security"])), String(r["hc"]),
				"%.0f %s" % [float(r["hc_rating"]), String(r["hc_letter"])], str(int(r["hc_tenure"])), _seat(String(r["hc_security"])),
				String(r["calls_off"]), String(r["calls_def"]), String(r["def_lineup"]), String(r["oc"]), String(r["dc"]), String(r["st"]),
				Contracts.money(int(r["payroll"])), Contracts.money(int(r["owed"])) if int(r["owed"]) > 0 else "-"])
	action_box.add_child(_plain_tree([["TEAM", 70], ["GM", 130], ["WINDOW", 86], ["SEAT", 50], ["HEAD COACH", 130], ["RTG", 56], ["YRS", 32], ["SEAT", 50],
			["OFF. CALLS", 140], ["DEF. CALLS", 140], ["FAVOURED LINEUP", 165], ["OC", 140], ["DC", 140], ["ST", 140], ["PAY", 60], ["OWED", 60]], rows, 420, mark))
	action_box.add_child(_section("COACHING POOL"))
	var pr: Array = CoachReport.pool_rows(state)
	if pr.is_empty():
		action_box.add_child(_label("Nobody is out of work: every coach without a job has been hired or has retired.", 13, MUTED))
	else:
		action_box.add_child(_label("%d coach%s without a job, best first. Teams with an opening hire from here (or promote from within); a good coach asks for more and may turn down a losing team. Form: his last job's results over expected." % [pr.size(), "" if pr.size() == 1 else "es"], 13, MUTED))
		var prow: Array = []
		for p in pr:
			prow.append([String(p["name"]) + (" (former HC)" if bool(p["former_hc"]) else ""), str(int(p["age"])), String(p["side"]), "%.0f %s" % [float(p["rating"]), String(p["letter"])],
					String(p["last"]), ("%+.2f" % float(p["standing"])) if p["standing"] != null else "-", Contracts.money(int(p["ask"])), str(int(p["idle"])),
					String(p["lineup"]) if String(p["lineup"]) != "" else "-"])
		action_box.add_child(_plain_tree([["COACH", 190], ["AGE", 40], ["SIDE", 70], ["RTG", 54], ["LAST JOB", 110], ["FORM", 54], ["ASKS", 64], ["IDLE", 40], ["FAVOURED LINEUP", 165]], prow, mini(420, 60 + 26 * prow.size())))
	action_box.add_child(_section("NEWS"))
	var nw: Array = CoachReport.news(state, 60)
	if nw.is_empty():
		action_box.add_child(_label("No front office or coaching news yet: the carousel turns at the end of the season (and, rarely, during it).", 13, MUTED))
	var last_year: int = -1
	for e in nw:
		if int(e["year"]) != last_year:
			last_year = int(e["year"])
			action_box.add_child(_label(str(last_year), 14, MUTED))
		action_box.add_child(_label(String(e["text"]), 13, GOLD if bool(e["major"]) else "text"))


## The latest big front office and coaching news (a head coach or a GM fired or hired) of this season, on the week's page.
func _headlines_box() -> void:
	var yr: int = state.calendar.year()
	var nw: Array = CoachReport.news(state, 4, true).filter(func(e): return int(e["year"]) == yr)
	if nw.is_empty():
		return
	action_box.add_child(_section("AROUND THE LEAGUE"))
	for e in nw.slice(0, 3):
		action_box.add_child(_label(String(e["text"]), 13, MUTED))
	var more := Button.new()
	more.text = "Coaches and front offices"
	more.theme_type_variation = &"ButtonNav"
	more.pressed.connect(_show_overlay.bind("coaches"))
	action_box.add_child(more)
	action_box.add_child(HSeparator.new())


## Every division of the league, grouped by conference, each in standings order (the league's tiebreakers). Your team's row
## is highlighted.
func _standings_panel() -> void:
	var mine_id: String = _user().team_id
	var s: Standings = CareerSeason.standings(state)
	action_box.add_child(_label("DIVISION STANDINGS", 22))
	action_box.add_child(_label("%d season.  Record W-L(-T), points for and against, point differential. Divisions in standings order." % int(state.season.get("year", 0)), 13, MUTED))
	for c in state.league.conferences:
		# one card per conference, its divisions two by two inside it
		var conf_card := UiTheme.card()
		conf_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_box.add_child(conf_card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", UiTheme.sp(8))
		conf_card.add_child(cv)
		cv.add_child(_section(String(c.get("label", c["id"])).to_upper()))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", UiTheme.sp(12))
		grid.add_theme_constant_override("v_separation", UiTheme.sp(12))
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_child(grid)
		for d in c["divisions"]:
			grid.add_child(_division_table(String(d.get("label", d["id"])), d["teams"] as Array, s, mine_id))


func _division_table(title: String, team_ids: Array, s: Standings, mine_id: String) -> Control:
	var card := UiTheme.card("soft")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiTheme.sp(2))
	card.add_child(v)
	v.add_child(_label(title, 15, GOLD, false))
	var heads: Array = ["", "W-L", "PF", "PA", "DIFF"]
	v.add_child(_standings_row(heads, true, false))
	var ids: Array = []
	for t in team_ids:
		ids.append(String(t))
	for t in s.order(ids):
		var r: Dictionary = s.teams.get(t, {})
		var pf: int = int(r.get("pf", 0))
		var pa: int = int(r.get("pa", 0))
		var tname: String = "%s  %s" % [t, String(state.league.teams.get(t, {}).get("nickname", ""))]
		var vals: Array = [tname, s.record_text(t), str(pf), str(pa), ("%+d" % (pf - pa)) if pf != pa else "0"]
		v.add_child(_standings_row(vals, false, t == mine_id))
	return card


## One standings line: a team column that stretches, then fixed-width number columns. `mine` puts an accent band behind it.
func _standings_row(vals: Array, head: bool, mine: bool) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	for i in vals.size():
		var col_role: String = MUTED if head else (GOLD if mine else "text")
		var lb := _label(String(vals[i]), 12 if head else 14, col_role, false)
		if i == 0:
			lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lb.custom_minimum_size = Vector2(128, 0)
			lb.clip_text = true
			lb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else:
			lb.custom_minimum_size = Vector2(46, 0)
			lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(lb)
	if not mine:
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_left", UiTheme.sp(6))
		pad.add_theme_constant_override("margin_right", UiTheme.sp(6))
		pad.add_theme_constant_override("margin_top", UiTheme.sp(3))
		pad.add_theme_constant_override("margin_bottom", UiTheme.sp(3))
		pad.add_child(h)
		return pad
	var band := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	var acc: Color = UiTheme.col("accent")
	sb.bg_color = Color(acc.r, acc.g, acc.b, 0.35)
	sb.border_color = acc
	sb.border_width_left = 4
	sb.set_corner_radius_all(4)
	sb.content_margin_left = UiTheme.sp(6)
	sb.content_margin_right = UiTheme.sp(6)
	sb.content_margin_top = UiTheme.sp(3)
	sb.content_margin_bottom = UiTheme.sp(3)
	band.add_theme_stylebox_override("panel", sb)
	band.add_child(h)
	return band


## Every trade, signing and cut of this season around the league (the front offices run it all), grouped by game week, the
## latest week first; deals made outside the regular season (week 0) come last. Deals that involve your team are highlighted.
var trades_filter: String = "all"      # all | trade | signing | cut


func _trades_panel() -> void:
	var tid: String = _user().team_id
	var year: int = state.calendar.year()
	action_box.add_child(_label("TRADES AND SIGNINGS", 22))
	action_box.add_child(_label("The %d season, the latest week first.  Trade deadline: week %d.  Deals involving your team are highlighted." % [year, TradeEngine.deadline_week()], 13, MUTED))
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", UiTheme.sp(6))
	action_box.add_child(frow)
	var fg := ButtonGroup.new()
	for f in [["all", "All"], ["trade", "Trades"], ["signing", "Signings"], ["cut", "Cuts"]]:
		var fb := Button.new()
		fb.text = String(f[1])
		fb.toggle_mode = true
		fb.button_group = fg
		fb.button_pressed = trades_filter == String(f[0])
		var fk: String = String(f[0])
		fb.pressed.connect(func() -> void:
			trades_filter = fk
			_show_overlay("trades"))
		frow.add_child(fb)
	# this season's deals, newest first, bucketed by week
	var by_week: Dictionary = {}
	for i in range(state.transactions.size() - 1, -1, -1):
		var t: Dictionary = state.transactions[i]
		if int(t.get("season", 0)) != year:
			continue
		var kind: String = String(t.get("kind", ""))
		var group: String = "trade" if kind == "trade" else ("cut" if kind == "cut" else "signing")
		if trades_filter != "all" and group != trades_filter:
			continue
		var wk: int = int(t.get("week", 0))
		if not by_week.has(wk):
			by_week[wk] = []
		(by_week[wk] as Array).append(t)
	if by_week.is_empty():
		action_box.add_child(_label("No deals yet this season.", 14, MUTED))
		return
	var weeks: Array = by_week.keys()
	weeks.sort_custom(func(a, b): return (int(a) if int(a) > 0 else -1) > (int(b) if int(b) > 0 else -1))
	for wk in weeks:
		var list: Array = by_week[wk]
		action_box.add_child(_section(("WEEK %d" % int(wk)) if int(wk) > 0 else "OFFSEASON AND PRESEASON"))
		var card := UiTheme.card("soft")
		action_box.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", UiTheme.sp(4))
		card.add_child(v)
		for t in list:
			v.add_child(_deal_row(t, tid))


func _deal_row(t: Dictionary, tid: String) -> Control:
	var kind: String = String(t.get("kind", ""))
	var tag: String = "TRADE" if kind == "trade" else ("CUT" if kind == "cut" else "SIGNING")
	var tag_role: String = GOLD if kind == "trade" else ("bad" if kind == "cut" else "good")
	var mine: bool = tid != "" and (String(t.get("a", "")) == tid or String(t.get("b", "")) == tid)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.sp(10))
	var tl := _label(tag, 12, tag_role, false)
	tl.custom_minimum_size = Vector2(70, 0)
	h.add_child(tl)
	var body := _label(String(t.get("text", "")), 13, GOLD if mine else "text")
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(body)
	if not mine:
		return h
	var band := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	var acc: Color = UiTheme.col("accent")
	sb.bg_color = Color(acc.r, acc.g, acc.b, 0.35)
	sb.border_color = acc
	sb.border_width_left = 4
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	band.add_theme_stylebox_override("panel", sb)
	band.add_child(h)
	return band


## Every team's expected points added (EPA) per play this season. Offense: what its passes and rushes added per play. Defense: what the
## opposing offenses added per play against it (lower is better). Net = offense minus defense. A click on a column sorts by it.
var epa_sort: String = "net"
var epa_desc: bool = true
var epa_tree: Tree
var epa_note: Label
var _epa_rows: Array = []


const EPA_COLS: Array = [["TEAM", "id", 70, "t"], ["REC", "rec", 70, "c"], ["GP", "games", 44, "n"], ["OFFENSE", "off_all", 92, "e"], ["PASS", "off_pass", 78, "e"], ["RUSH", "off_rush", 78, "e"],
		["DEFENSE", "def_all", 92, "e"], ["NET", "net", 78, "e"],
		["SUCC%", "succ", 80, "x"], ["SUCC PASS%", "succ_pass", 100, "x"], ["SUCC RUN%", "succ_rush", 96, "x"], ["SUCC% ALLOWED", "succ_def", 120, "x"],
		["OFF DVOA", "dv_off", 90, "d"], ["DEF DVOA", "dv_def", 90, "d"], ["DVOA", "dv_total", 80, "d"],
		["OL REPS/PRESS", "ol_pp_per", 112, "pp"], ["OL PRESS%", "ol_pp_pct", 90, "pp"],
		["3RD DOWN", "third_pct", 112, "cv"], ["4TH DOWN", "fourth_pct", 100, "cv"],
		["EXPL%", "expl_pct", 80, "x"], ["EXPL RUN%", "expl_run_pct", 92, "x"], ["EXPL PASS%", "expl_pass_pct", 96, "x"], ["EXPL% ALLOWED", "expl_def_pct", 116, "x"],
		["PEN/G", "pen_g", 76, "g"], ["PEN YDS/G", "pen_yds_g", 96, "g"], ["DPI/G", "dpi_g", 76, "g"], ["DPI YDS/G", "dpi_yds_g", 96, "g"], ["OPI/G", "opi_g", 76, "g"]]
## Penalty columns (a game; fewer is better: they sort lowest first).
const EPA_PEN: Array = ["pen_g", "pen_yds_g", "dpi_g", "dpi_yds_g", "opi_g"]
## Columns where -1 means "nothing kept" (sorted last either way, shown as "-").
const EPA_OPTIONAL: Array = ["succ", "succ_pass", "succ_rush", "succ_def", "ol_pp_per", "ol_pp_pct", "third_pct", "fourth_pct", "expl_pct", "expl_run_pct", "expl_pass_pct", "expl_def_pct", "pen_g", "pen_yds_g", "dpi_g", "dpi_yds_g", "opi_g"]


func _epa_panel() -> void:
	action_box.add_child(_label("TEAM EPA AND DVOA, %d" % int(state.season.get("year", 0)), 22))
	action_box.add_child(_label("EPA is the expected points added per play, against what an average team gets from the same down, distance and spot. Offense: passes and rushes. Defense: what offenses got against it (lower is better). Net = offense minus defense.", 13, MUTED))
	action_box.add_child(_label("Success rate: the share of plays that added points (EPA above zero). PASS% is out of dropbacks (sacks and QB scrambles count), RUN% out of designed runs; penalty snaps do not count. ALLOWED: what offenses did against the defense (lower is better). The NFL is around 45%.", 13, MUTED))
	action_box.add_child(_label("3rd and 4th down: the share of those snaps the offense turned into a first down or a touchdown (fake punts and field goals count on 4th down; snaps wiped out by a penalty do not).", 13, MUTED))
	action_box.add_child(_label("Explosive plays: runs of 10+ yards and completions of 20+, as a share of runs and dropbacks (sacks count; penalty snaps, a long pass interference included, do not). RUN% is out of designed runs, PASS% out of dropbacks (a QB scramble of 10+ counts there). ALLOWED: what offenses did against the defense (lower is better).", 13, MUTED))
	action_box.add_child(_label("Penalties a game: the flags the team committed and the yards they cost (half the distance near a goal line). DPI: defensive pass interference, a spot foul and a first down for the offense; OPI: offensive pass interference, 10 yards and the down replayed. Fewer is better.", 13, MUTED))
	action_box.add_child(_label("DVOA is a percentage: how much more (or less) a team earns per play than an average team from the same situations, adjusted for the opponents it has faced. Offense: higher is better. Defense: lower is better. DVOA = offense minus defense. A simplified version of the real metric.", 13, MUTED))
	epa_note = _label("", 12, MUTED)
	epa_tree = Tree.new()
	epa_tree.custom_minimum_size = Vector2(0, 460)
	epa_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	epa_tree.hide_root = true
	epa_tree.column_titles_visible = true
	epa_tree.select_mode = Tree.SELECT_ROW
	epa_tree.add_theme_font_size_override("font_size", UiTheme.fs(14))
	epa_tree.column_title_clicked.connect(func(col: int, _btn: int) -> void:
		var key: String = String(EPA_COLS[col][1])
		if epa_sort == key:
			epa_desc = not epa_desc
		else:
			epa_sort = key
			epa_desc = key != "def_all" and key != "dv_def" and key != "id" and key != "ol_pp_pct" and key != "expl_def_pct" and key != "succ_def" \
					and not EPA_PEN.has(key)      # (lower is better on defense, in pressure rate, explosives and success allowed, and penalties; teams A to Z)
		_epa_fill())
	action_box.add_child(epa_tree)
	action_box.add_child(epa_note)
	var s: Standings = CareerSeason.standings(state)
	var tab: Dictionary = CareerSeason.epa_table(state)
	var dv: Dictionary = CareerSeason.dvoa_table(state)
	_epa_rows.clear()
	for tid in tab:
		var t: Dictionary = (tab[tid] as Dictionary).duplicate()
		t["id"] = String(tid)
		var d: Dictionary = dv.get(tid, {})
		t["dv_off"] = float(d.get("off", 0.0))
		t["dv_def"] = float(d.get("def", 0.0))
		t["dv_total"] = float(d.get("total", 0.0))
		t["rec"] = s.record_text(String(tid)) if s.teams.has(tid) else ""
		t["net"] = float(t["off_all"]) - float(t["def_all"])
		_epa_rows.append(t)
	_epa_fill()


func _epa_fill() -> void:
	var key: String = epa_sort
	var desc: bool = epa_desc
	_epa_rows.sort_custom(func(a, b) -> bool:
		var va: Variant = a.get(key, 0)
		var vb: Variant = b.get(key, 0)
		if typeof(va) == TYPE_STRING or typeof(vb) == TYPE_STRING:
			return String(va) > String(vb) if desc else String(va) < String(vb)
		if EPA_OPTIONAL.has(key) and (float(va) < 0.0) != (float(vb) < 0.0):
			return float(vb) < 0.0      # no pass-pro snaps or attempts kept (-1): last either way
		return float(va) > float(vb) if desc else float(va) < float(vb))
	epa_tree.clear()
	epa_tree.columns = EPA_COLS.size()
	var sort_col: int = -1
	for i in EPA_COLS.size():
		if String(EPA_COLS[i][1]) == key:
			sort_col = i
		epa_tree.set_column_title(i, String(EPA_COLS[i][0]) + ((" v" if desc else " ^") if i == sort_col else ""))
		epa_tree.set_column_custom_minimum_width(i, int(float(EPA_COLS[i][2]) * 1.25))
	var root_item: TreeItem = epa_tree.create_item()
	var mine: String = _user().team_id
	var max_games: int = 0
	for r in _epa_rows:
		max_games = maxi(max_games, int(r["games"]))
		var it: TreeItem = epa_tree.create_item(root_item)
		for i2 in EPA_COLS.size():
			var kind: String = String(EPA_COLS[i2][3])
			var v: Variant = r.get(String(EPA_COLS[i2][1]), "")
			match kind:
				"e":
					it.set_text(i2, "%+.3f" % float(v))
					if (i2 == 6 and float(v) < -0.02) or (i2 != 6 and float(v) > 0.02):
						it.set_custom_color(i2, UiTheme.col("good"))      # better than an average team
					elif (i2 == 6 and float(v) > 0.02) or (i2 != 6 and float(v) < -0.02):
						it.set_custom_color(i2, Color(1.0, 0.55, 0.55))
				"p":
					it.set_text(i2, "%d%%" % roundi(100.0 * float(v)))
				"d":
					it.set_text(i2, "%+.1f%%" % float(v))
					var good: bool = float(v) < -2.0 if String(EPA_COLS[i2][1]) == "dv_def" else float(v) > 2.0
					var bad: bool = float(v) > 2.0 if String(EPA_COLS[i2][1]) == "dv_def" else float(v) < -2.0
					if good:
						it.set_custom_color(i2, UiTheme.col("good"))
					elif bad:
						it.set_custom_color(i2, Color(1.0, 0.55, 0.55))
				"n":
					it.set_text(i2, str(int(v)))
				"pp":
					it.set_text(i2, "-" if float(v) < 0.0 else ("%.1f%%" % float(v) if String(EPA_COLS[i2][1]) == "ol_pp_pct" else "%.1f" % float(v)))
				"cv":      # a conversion rate with its counts: "41.2% (40/97)"
					var pre: String = String(EPA_COLS[i2][1]).trim_suffix("_pct")
					it.set_text(i2, "-" if float(v) < 0.0 else "%.1f%% (%d/%d)" % [float(v), int(r.get(pre + "_conv", 0)), int(r.get(pre + "_att", 0))])
				"x":      # a rate in %: "10.4%" (explosive plays, success)
					it.set_text(i2, "-" if float(v) < 0.0 else "%.1f%%" % float(v))
				"g":      # a count a game: "5.8" flags, "0.41" pass interference
					var ck: String = String(EPA_COLS[i2][1])
					it.set_text(i2, "-" if float(v) < 0.0 else ("%.1f" % float(v) if ck == "pen_g" or ck.ends_with("yds_g") else "%.2f" % float(v)))
				_:
					it.set_text(i2, String(v))
			if kind != "t":
				it.set_text_alignment(i2, HORIZONTAL_ALIGNMENT_CENTER if kind == "c" else HORIZONTAL_ALIGNMENT_RIGHT)
			if i2 == sort_col:
				it.set_custom_bg_color(i2, UiTheme.col("primary_soft"))
		if String(r["id"]) == mine:
			it.set_custom_color(0, UiTheme.col("accent"))
			it.set_text(0, String(r["id"]) + " (you)")
	if _epa_rows.is_empty():
		epa_note.text = "No games have been played yet."
	else:
		epa_note.text = "%d teams. Click a column to sort by it.%s" % [_epa_rows.size(), "  Only %d game%s so far: the numbers move a lot early in a season." % [max_games, "" if max_games == 1 else "s"] if max_games < 5 else ""]


## Which teams are over- or under-achieving for their rosters: what the roster's ratings say a team should earn (expected net EPA per play and
## DVOA) against what it has earned, and its record against the Pythagorean one (what its points scored and allowed deserve).
var rx_sort: String = "over"
var rx_desc: bool = true
var rx_tree: Tree
var rx_note: Label
var _rx_rows: Array = []

const RX_COLS: Array = [["TEAM", "id", 78, "t"], ["REC", "rec", 70, "c"], ["GP", "games", 44, "n"], ["EXPECTED EPA", "exp_net", 112, "e"], ["ACTUAL EPA", "act_net", 100, "e"], ["OVER / UNDER", "over", 104, "o"],
		["EXPECTED DVOA", "exp_dvoa", 118, "d"], ["ACTUAL DVOA", "act_dvoa", 104, "d"], ["OVER / UNDER", "over_dvoa", 104, "od"], ["PYTH. WINS", "pyth_w", 90, "w"], ["WINS +/-", "luck", 82, "ow"]]


func _roster_panel() -> void:
	action_box.add_child(_label("ROSTER VS RESULTS, %d" % int(state.season.get("year", 0)), 22))
	action_box.add_child(_label("Expected: what a team's roster (its offense, defense and coordinators, as they stand now) should earn per play, net of its defense, compared with the league. Actual: what it has earned. Over / under = actual minus expected: positive means the team is doing better than its roster says. The same for DVOA, in points. Pythagorean wins are the record its points scored and allowed deserve; WINS +/- is the record minus that (luck, close games).", 13, MUTED))
	rx_note = _label("", 12, MUTED)
	rx_tree = Tree.new()
	rx_tree.custom_minimum_size = Vector2(0, 460)
	rx_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rx_tree.hide_root = true
	rx_tree.column_titles_visible = true
	rx_tree.select_mode = Tree.SELECT_ROW
	rx_tree.add_theme_font_size_override("font_size", UiTheme.fs(14))
	rx_tree.column_title_clicked.connect(func(col: int, _btn: int) -> void:
		var key: String = String(RX_COLS[col][1])
		if rx_sort == key:
			rx_desc = not rx_desc
		else:
			rx_sort = key
			rx_desc = key != "id"
		_rx_fill())
	action_box.add_child(rx_tree)
	action_box.add_child(rx_note)
	var s: Standings = CareerSeason.standings(state)
	var tab: Dictionary = RosterExpect.season_table(state)
	_rx_rows.clear()
	for tid in tab:
		var r: Dictionary = (tab[tid] as Dictionary).duplicate()
		r["id"] = String(tid)
		r["rec"] = s.record_text(String(tid)) if s.teams.has(tid) else ""
		_rx_rows.append(r)
	_rx_fill()


func _rx_fill() -> void:
	var key: String = rx_sort
	var desc: bool = rx_desc
	_rx_rows.sort_custom(func(a, b) -> bool:
		var va: Variant = a.get(key, 0)
		var vb: Variant = b.get(key, 0)
		if typeof(va) == TYPE_STRING or typeof(vb) == TYPE_STRING:
			return String(va) > String(vb) if desc else String(va) < String(vb)
		return float(va) > float(vb) if desc else float(va) < float(vb))
	rx_tree.clear()
	rx_tree.columns = RX_COLS.size()
	var sort_col: int = -1
	for i in RX_COLS.size():
		if String(RX_COLS[i][1]) == key:
			sort_col = i
		rx_tree.set_column_title(i, String(RX_COLS[i][0]) + ((" v" if desc else " ^") if i == sort_col else ""))
		rx_tree.set_column_custom_minimum_width(i, int(float(RX_COLS[i][2]) * 1.25))
	var root_item: TreeItem = rx_tree.create_item()
	var mine: String = _user().team_id
	var max_games: int = 0
	for r in _rx_rows:
		max_games = maxi(max_games, int(r["games"]))
		var it: TreeItem = rx_tree.create_item(root_item)
		for i2 in RX_COLS.size():
			var kind: String = String(RX_COLS[i2][3])
			var v: Variant = r.get(String(RX_COLS[i2][1]), "")
			var signed_v: float = 0.0
			var thr: float = 0.0
			match kind:
				"e":
					it.set_text(i2, "%+.3f" % float(v))
				"o":
					it.set_text(i2, "%+.3f" % float(v))
					signed_v = float(v)
					thr = 0.07
				"d":
					it.set_text(i2, "%+.1f%%" % float(v))
				"od":
					it.set_text(i2, "%+.1f" % float(v))
					signed_v = float(v)
					thr = 10.0
				"w":
					it.set_text(i2, "%.1f" % float(v))
				"ow":
					it.set_text(i2, "%+.1f" % float(v))
					signed_v = float(v)
					thr = 1.5
				"n":
					it.set_text(i2, str(int(v)))
				_:
					it.set_text(i2, String(v))
			if thr > 0.0:
				if signed_v > thr:
					it.set_custom_color(i2, UiTheme.col("good"))
				elif signed_v < -thr:
					it.set_custom_color(i2, Color(1.0, 0.55, 0.55))
			if kind != "t":
				it.set_text_alignment(i2, HORIZONTAL_ALIGNMENT_CENTER if kind == "c" else HORIZONTAL_ALIGNMENT_RIGHT)
			if i2 == sort_col:
				it.set_custom_bg_color(i2, UiTheme.col("primary_soft"))
		if String(r["id"]) == mine:
			it.set_custom_color(0, UiTheme.col("accent"))
			it.set_text(0, String(r["id"]) + " (you)")
	if _rx_rows.is_empty():
		rx_note.text = "No games have been played yet."
	else:
		var nm: Dictionary = state.season.get("norm", {})
		var league_txt: String = ("  League average EPA per play: pass %+.3f, rush %+.3f." % [float(nm["epa_pass"]), float(nm["epa_rush"])]) if nm.has("epa_pass") else ""
		rx_note.text = "%d teams.%s Green: clearly better than the roster says; red: clearly worse (about one season's typical spread). Rosters are as they stand now, so trades and injuries since the early weeks show up as over / under.%s" % [_rx_rows.size(), league_txt, ("  Only %d game%s so far: mostly noise." % [max_games, "" if max_games == 1 else "s"]) if max_games < 8 else ""]


func _leaders_panel() -> void:
	var lp := LeadersPanel.new()
	lp.state = state
	lp.open_player.connect(_open_player_page.bind("Back to league leaders"))
	action_box.add_child(lp)


## Any player's page over the hub (from the league leaders); its back button returns to where it was opened.
func _open_player_page(id: String, back: String) -> void:
	if other_page != null or not state.players.has(id):
		return
	other_page = PlayerPageScreen.new()
	other_page.state = state
	other_page.player_id = id
	other_page.back_text = back
	other_page.closed.connect(func() -> void:
		other_page.queue_free()
		other_page = null)
	add_child(other_page)


func _practice_panel(title: String, opponent_note: String, game_week: bool = false) -> void:
	var rec: PlayerRecord = _user()
	var roster: TeamRoster = state.rosters[rec.team_id]
	action_box.add_child(_label(title.to_upper(), 22))
	if opponent_note != "":
		action_box.add_child(_label(opponent_note, 14, MUTED))
	action_box.add_child(_label("Pick what you work on. Every choice has a cost.", 14, MUTED))
	var avail: Array = Practice.available(rec, state.players, roster, game_week)
	if picked_option == "" or not avail.any(func(o): return String(o["id"]) == picked_option):
		picked_option = String(avail[0]["id"])
	for o in avail:
		var b := Button.new()
		b.toggle_mode = true
		b.theme_type_variation = &"ButtonChoice"
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.button_pressed = String(o["id"]) == picked_option
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 54)
		b.text = "%s\n+ %s   - %s" % [String(o["label"]), String(o["benefit"]), String(o["drawback"])]
		b.pressed.connect(_pick_option.bind(String(o["id"])))
		action_box.add_child(b)
	var opt: Dictionary = Practice.option(picked_option)
	if bool(opt.get("needs_cluster", false)):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiTheme.sp(10))
		var work_lbl := _label("Work on:", 14, "text", false)
		work_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(work_lbl)
		var cl := OptionButton.new()
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cl.custom_minimum_size = Vector2(0, 36)
		var clusters: Array = Practice.clusters(rec.position)
		for c in clusters:
			cl.add_item("%s (%s)" % [String(c["label"]), ", ".join((c["stats"] as Array).map(func(x): return String(x).replace("_", " ")))])
		var idx: int = 0
		for i in clusters.size():
			if String(clusters[i]["id"]) == picked_cluster:
				idx = i
		cl.select(idx)
		picked_cluster = String(clusters[idx]["id"])
		cl.item_selected.connect(func(i: int) -> void: picked_cluster = String(clusters[i]["id"]))
		row.add_child(cl)
		action_box.add_child(row)
	var go := Button.new()
	var all_rehab: bool = _rehab_week()
	go.text = "Do all %d rehab sessions" % (Practice.blocks_per_week() - week_blocks) if all_rehab else "Do it"
	go.custom_minimum_size = Vector2(0, 44)
	go.pressed.connect(_on_block.bind(game_week))
	action_box.add_child(go)


func _pick_option(id: String) -> void:
	picked_option = id
	_build_action()


func _week_panel() -> void:
	var week: int = state.calendar.week()
	var info: Dictionary = CareerSeason.user_game(state, week)
	var rec: PlayerRecord = _user()
	if not last_result.is_empty() and int(last_result.get("week", 0)) == week:
		_result_panel()
		return
	if info.is_empty():
		action_box.add_child(_label("WEEK %d: BYE WEEK" % week, 22))
		action_box.add_child(_label("No game this week. Practice, then rest.", 14, MUTED))
	else:
		var opp: TeamRoster = state.rosters[info["opp"]]
		var s: Standings = CareerSeason.standings(state)
		action_box.add_child(_label("WEEK %d: %s %s (%s)" % [week, "vs" if bool(info["is_home"]) else "at", opp.display_name(), s.record_text(String(info["opp"]))], 22))
		if rec.status != "active":
			action_box.add_child(_label("You are on the practice squad: your game is a half-length game against their practice squad.", 13, MUTED))
	var hurt: bool = not InjuryCare.available(rec)
	if hurt:
		action_box.add_child(_label("INJURED: %s" % InjuryCare.describe(rec), 15, RED))
		if not info.is_empty():
			action_box.add_child(_label("You are inactive for this game; the team plays without you.", 13, MUTED))
	elif rec.rust > 0:
		action_box.add_child(_label("You are back from injury: a little rusty for %d more game%s." % [rec.rust, "" if rec.rust == 1 else "s"], 13, MUTED))
	if week_blocks < Practice.blocks_per_week():
		_practice_panel("Rehabilitation, %d session%s this week" % [Practice.blocks_per_week() - week_blocks, "" if Practice.blocks_per_week() - week_blocks == 1 else "s"] if hurt else "Practice, block %d of %d" % [week_blocks + 1, Practice.blocks_per_week()], "", not info.is_empty())
		return
	var p: Dictionary = Practice.prep_of(rec)
	action_box.add_child(_label("Practice is done. Readiness for the game: %d%%.%s" % [roundi(Practice.ready_for_game(rec)), ("  Film study bonus +%.1f." % float(p["film_bonus"])) if float(p["film_bonus"]) > 0.0 else ""], 15, GREEN))
	if not info.is_empty():
		_matchup_card(String(rec.team_id), String(info["opp"]), String(info["home"]))
	var go := Button.new()
	go.custom_minimum_size = Vector2(0, 48)
	if info.is_empty() or hurt:
		go.text = "Finish the week"
		go.pressed.connect(_on_bye_done)
	else:
		go.text = "Play the game"
		go.pressed.connect(_on_play)
		var sim := Button.new()
		sim.text = "Sim my game (the bot plays your snaps)"
		sim.pressed.connect(_on_sim_mine)
		action_box.add_child(sim)
	action_box.add_child(go)


## The matchup card above the play / sim buttons: both teams' record, rating and stars with their season stats, and the odds.
func _matchup_card(me: String, opp: String, home: String) -> void:
	var d: Dictionary = MatchupPreview.build(state, me, opp, home)
	var panel := UiTheme.card("soft")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiTheme.sp(6))
	panel.add_child(v)
	v.add_child(_label("MATCHUP", 13, MUTED))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.sp(12))
	v.add_child(top)
	var odds: Dictionary = d
	top.add_child(_team_column(d["me"], true, home == me))
	var mid := VBoxContainer.new()
	mid.custom_minimum_size = Vector2(150, 0)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	var p_me: float = float(odds["p_me"])
	var fav_me: bool = float(odds["spread"]) >= 0.0
	var sp: float = absf(float(odds["spread"]))
	mid.add_child(_center_label("ODDS", 13, MUTED))
	mid.add_child(_center_label("%s %s" % [String((odds["me"] if fav_me else odds["opp"])["id"]), "PICK'EM" if sp < 0.25 else "-%.1f" % sp], 18, GOLD))
	mid.add_child(_center_label("Moneyline  %s  /  %s" % [MatchupPreview.ml_text(int(odds["ml_me"])), MatchupPreview.ml_text(int(odds["ml_opp"]))], 13))
	mid.add_child(_center_label("Win chance  %d%%  /  %d%%" % [roundi(p_me * 100.0), roundi((1.0 - p_me) * 100.0)], 13))
	mid.add_child(_center_label("Over/under  %.1f" % float(odds["total"]), 13, MUTED))
	top.add_child(mid)
	top.add_child(_team_column(d["opp"], false, home != me))
	var stars := HBoxContainer.new()
	stars.add_theme_constant_override("separation", UiTheme.sp(14))
	v.add_child(stars)
	for tb in [d["me"], d["opp"]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", UiTheme.sp(1))
		col.add_child(_label("%s stars" % String(tb["id"]), 12, GOLD))
		for s in tb["stars"]:
			var nm: String = "%s  %s (%d)" % [String(s["pos"]), String(s["name"]), int(s["ovr"])]
			col.add_child(_label(nm, 12, RED if String(s["out"]) != "" else "text"))
			col.add_child(_label("    %s" % (String(s["out"]) if String(s["out"]) != "" else String(s["stats"])), 11, MUTED))
		stars.add_child(col)
	var inj := HBoxContainer.new()
	inj.add_theme_constant_override("separation", UiTheme.sp(14))
	v.add_child(inj)
	for tb2 in [d["me"], d["opp"]]:
		var ic := VBoxContainer.new()
		ic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ic.add_theme_constant_override("separation", UiTheme.sp(1))
		var list: Array = tb2["injured"]
		ic.add_child(_label("%s injuries (%d)" % [String(tb2["id"]), list.size()], 12, RED if not list.is_empty() else MUTED))
		if list.is_empty():
			ic.add_child(_label("    none", 11, MUTED))
		for k in mini(list.size(), 5):
			var e: Dictionary = list[k]
			ic.add_child(_label("%s  %s (%d): %s" % [String(e["pos"]), String(e["name"]), int(e["ovr"]), String(e["text"])], 11, MUTED))
		if list.size() > 5:
			ic.add_child(_label("    and %d more" % (list.size() - 5), 11, MUTED))
		inj.add_child(ic)
	var me_t: String = "(you are at home)" if home == me else "(you are away)"
	v.add_child(_label("Spread = expected margin from the teams' ratings (there is no home-field edge in this game). %s" % me_t, 11, MUTED))
	action_box.add_child(panel)


func _center_label(t: String, size: int = 14, color: String = "text") -> Label:
	var l: Label = _label(t, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _team_column(tb: Dictionary, is_me: bool, hosting: bool) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", UiTheme.sp(1))
	c.add_child(_label("%s%s" % [String(tb["name"]), "  (home)" if hosting else ""], 16, GOLD if is_me else "text"))
	c.add_child(_label("%s   %s" % [String(tb["record"]), ("%.1f pts for, %.1f against a game" % [float(tb["pf"]), float(tb["pa"])]) if int(tb["games"]) > 0 else "no games yet"], 12, MUTED))
	c.add_child(_label("Rating %d  (#%d)    Offense %d    Defense %d" % [roundi(float(tb["overall"])), int(tb["rank"]), roundi(float(tb["off"])), roundi(float(tb["def"]))], 12))
	return c


func _result_panel() -> void:
	var r: Dictionary = last_result
	var won: bool = int(r["us"]) > int(r["them"])
	var tie: bool = int(r["us"]) == int(r["them"])
	action_box.add_child(_label("FINAL: %s %d - %d" % [("WIN" if won else ("TIE" if tie else "LOSS")), int(r["us"]), int(r["them"])], 26, GREEN if won else (GOLD if tie else RED)))
	if String(r["kind"]) == "inactive":
		action_box.add_child(_label("You were inactive (injured): the team played without you.", 15))
	else:
		action_box.add_child(_label("%d snaps, grade %s, +%d xp%s." % [int(r["snaps"]), str(r["grade"]) if int(r["snaps"]) > 0 else "-", roundi(float(r.get("xp", 0.0))), " (half-length practice squad game)" if String(r["kind"]) == "practice_squad" else ""], 15))
	var ev: Dictionary = last_result.get("evaluation", {})
	if bool(ev.get("changed", false)):
		action_box.add_child(_label(String(ev["text"]), 16, GOLD))
	var b := Button.new()
	b.text = "Continue"
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func() -> void:
		last_result = {}
		_refresh())
	action_box.add_child(b)


# ---------------------------------------------------------------------- actions

func _on_block(game_week: bool) -> void:
	var cal: CareerCalendar = state.calendar
	if cal.is_phase("regular_season"):
		if _rehab_week():
			# rehabilitation is the only thing an injured player can do: one click does the rest of the week's sessions
			var left: int = Practice.blocks_per_week() - CareerSeason.blocks_done(state)
			for i in left - 1:
				CareerSeason.do_block(state, picked_option, picked_cluster)
		CareerSeason.do_block(state, picked_option, picked_cluster)
	else:
		CareerSeason.offseason_block(state, picked_option, picked_cluster)
	CareerSave.save_async(state, SLOT)
	_refresh()


## An injured player in a game week: rehabilitation is his only option, so all the week's sessions are done with one click.
func _rehab_week() -> bool:
	return state.calendar.is_phase("regular_season") and not InjuryCare.available(_user()) and CareerSeason.blocks_done(state) < Practice.blocks_per_week()


func _on_preseason() -> void:
	CareerSeason.preseason_step(state)
	CareerSave.save(state, SLOT)
	_refresh()


func _on_play() -> void:
	var week: int = state.calendar.week()
	week_setup = CareerSeason.prepare_user_game(state, week)
	play_game.emit(week_setup, speed)


## Called by the main screen when the user leaves the game recap.
func after_game(setup: Dictionary) -> void:
	if setup.has("round"):
		_finish_playoff(setup)
	else:
		_finish(setup)


func _on_sim_mine() -> void:
	var week: int = state.calendar.week()
	var setup: Dictionary = CareerSeason.prepare_user_game(state, week)
	CareerSeason.bot_play(setup)
	_finish(setup)


func _finish(setup: Dictionary) -> void:
	_clear(action_box)
	var week: int = int(setup["week"])
	var both: Array = await _busy("Simulating the rest of the week's games...", func() -> Array:
		var r: Dictionary = CareerSeason.finish_user_game(state, setup)
		var f: Dictionary = CareerSeason.finish_week(state, week)
		return [r, f])
	var res: Dictionary = both[0]
	var fin: Dictionary = both[1]
	res["evaluation"] = fin["evaluation"]
	last_result = res
	week_setup = {}
	CareerSave.save(state, SLOT)
	# the calendar has moved on: show the result for the week just played
	_refresh_after_week(week)


func _on_bye_done() -> void:
	var week: int = state.calendar.week()
	_clear(action_box)
	var fin: Dictionary = await _busy("Simulating the week's games...", func() -> Dictionary:
		return CareerSeason.finish_week(state, week))
	last_result = (fin["result"] as Dictionary).duplicate()      # a hurt player still sees his team's result
	if not last_result.is_empty():
		last_result["evaluation"] = fin["evaluation"]
	CareerSave.save(state, SLOT)
	_refresh_after_week(week)


func _refresh_after_week(week: int) -> void:
	_refresh()
	if not last_result.is_empty() and not state.settings.has("fa_offers"):
		_clear(action_box)
		_trade_notice_box()
		_result_panel()
