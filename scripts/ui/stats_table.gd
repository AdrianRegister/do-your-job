class_name StatsTableScreen
extends Control
## The player stats table of career mode: every player's stats for the season (or an earlier one), by category, with filters
## (position, team, conference, name search, minimum games) and sorting by any column. Open it from the career hub at any time
## outside a game. Set `state` before adding to the tree. Signal `closed` goes back to the hub.

signal closed

const MUTED := "muted"
const GOLD := "accent"
const RANK_W: int = 52
const NAME_W: int = 230
const POS_W: int = 56
const COL_W: int = 64

var state: CareerState
var my_team: bool = false              # the "my team" page: only your squad (roster / practice squad), with an overview tab
var squad: String = "active"           # my team: which squad (active | practice)
var category: String = "defense"
var season: String = ""
var sort_col: int = -1
var descending: bool = true
var pos_opt: OptionButton
var team_opt: OptionButton
var conf_opt: OptionButton
var season_opt: OptionButton
var search: LineEdit
var min_gp: SpinBox
var tabs: Dictionary = {}
var group_row: HBoxContainer
var group_scroll: ScrollContainer
var tree: Tree
var info: Label
var page: PlayerPageScreen
var _pos_values: Array = []
var _seasons: Array = []
const MAX_ROWS: int = 250

# ---- the team page (my_team)
## The roster table's columns: [title, width, sort key ("" = not sortable)].
const ROSTER_COLS: Array = [["", 50, ""], ["NO.", 46, "num"], ["NAME", 220, "name"], ["POS", 58, "pos"], ["AGE", 50, "age"],
	["ABILITY", 108, "ovr"], ["OVR", 50, "ovr"], ["POTENTIAL", 108, "pot"], ["ROLE", 230, "role"], ["CONTRACT", 96, "salary"], ["YRS", 46, "yrs"],
	["GP", 46, "gp"], ["RTG", 66, "rtg"], ["SNAPS", 72, "snaps"]]
const C_NAME: int = 2
const C_ROLE: int = 8
const POS_ORDER: Array = ["QB", "RB", "FB", "WR", "TE", "OL", "DL", "LB", "CB", "S", "K", "P", "LS"]
## The starting units shown on the team page, compared with every other team: [label, positions].
const UNITS: Array = [["Quarterback", ["QB"]], ["Backs", ["RB", "FB"]], ["Receivers", ["WR"]], ["Tight ends", ["TE"]], ["Offensive line", ["OL"]],
	["Defensive line", ["DL"]], ["Linebackers", ["LB"]], ["Cornerbacks", ["CB"]], ["Safeties", ["S"]], ["Specialists", ["K", "P"]]]
const ROW_H: int = 30
var chip_row: HBoxContainer
var _chips: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiTheme.background())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTheme.sp(18))
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UiTheme.sp(8))
	if my_team:
		# the way back sits in a fixed bar above the scroll, so it is always on screen however wide or long the page is
		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", UiTheme.sp(8))
		margin.add_child(outer)
		var bar := HBoxContainer.new()
		outer.add_child(bar)
		var back := UiTheme.button("< Back to the hub")
		back.pressed.connect(func() -> void: closed.emit())
		bar.add_child(back)
		# the team page scrolls as one page (header, tiles, the whole roster), like the player page
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		outer.add_child(scroll)
		root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		root.add_theme_constant_override("separation", UiTheme.sp(10))
		scroll.add_child(root)
		_build_team(root)
		_rebuild()
		return
	margin.add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.sp(10))
	root.add_child(top)
	top.add_child(_label("PLAYER STATS", 24))
	_seasons = StatsBoard.seasons(state)
	season_opt = OptionButton.new()
	for y in _seasons:
		season_opt.add_item("%s season%s" % [y, " (current)" if y == str(int(state.season.get("year", 0))) else ""])
	season_opt.item_selected.connect(func(i: int) -> void:
		season = String(_seasons[i])
		_rebuild())
	top.add_child(season_opt)
	if not _seasons.is_empty():
		season = String(_seasons[0])
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var close := Button.new()
	close.text = "Back to the hub"
	close.pressed.connect(func() -> void: closed.emit())
	top.add_child(close)
	var tabrow := HBoxContainer.new()
	tabrow.add_theme_constant_override("separation", UiTheme.sp(6))
	root.add_child(tabrow)
	for c in StatsBoard.CATEGORIES:
		var b := Button.new()
		b.text = String(c).capitalize()
		b.toggle_mode = true
		b.button_pressed = c == category
		b.pressed.connect(_pick_category.bind(String(c)))
		tabrow.add_child(b)
		tabs[c] = b
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", UiTheme.sp(8))
	root.add_child(filters)
	filters.add_child(_label("Position", 13, MUTED))
	pos_opt = OptionButton.new()
	pos_opt.item_selected.connect(func(_i: int) -> void: _refresh())
	filters.add_child(pos_opt)
	team_opt = OptionButton.new()
	team_opt.add_item("All teams")
	conf_opt = OptionButton.new()
	conf_opt.add_item("Both")
	filters.add_child(_label("Team", 13, MUTED))
	for t in state.league.team_ids():
		team_opt.add_item(String(t))
	team_opt.item_selected.connect(func(_i: int) -> void: _refresh())
	filters.add_child(team_opt)
	filters.add_child(_label("Conference", 13, MUTED))
	for cf in state.league.conference_ids():
		conf_opt.add_item(String(cf))
	conf_opt.item_selected.connect(func(_i: int) -> void: _refresh())
	filters.add_child(conf_opt)
	filters.add_child(_label("Min games", 13, MUTED))
	min_gp = SpinBox.new()
	min_gp.min_value = 0
	min_gp.max_value = 17
	min_gp.value_changed.connect(func(_v: float) -> void: _refresh())
	filters.add_child(min_gp)
	filters.add_child(_label("Search", 13, MUTED))
	search = LineEdit.new()
	search.placeholder_text = "Player name"
	search.custom_minimum_size = Vector2(200, 0)
	search.text_changed.connect(func(_t: String) -> void: _refresh())
	filters.add_child(search)
	# the group headers sit in a clipped strip that follows the table's horizontal scroll (they must not widen the page)
	group_scroll = ScrollContainer.new()
	group_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	group_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	group_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(group_scroll)
	group_row = HBoxContainer.new()
	group_row.add_theme_constant_override("separation", UiTheme.sp(0))
	group_scroll.add_child(group_row)
	tree = Tree.new()
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.select_mode = Tree.SELECT_ROW
	tree.add_theme_font_size_override("font_size", UiTheme.fs(14))
	tree.column_title_clicked.connect(_on_title)
	tree.item_selected.connect(_on_row)
	root.add_child(tree)
	info = _label("", 12, MUTED)
	root.add_child(info)
	_rebuild()


func _process(_d: float) -> void:
	if group_scroll != null and tree != null:
		group_scroll.scroll_horizontal = int(tree.get_scroll().x)


func _label(text: String, size: int = 14, color: String = "text") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	UiTheme.role(l, color)
	return l


## A label that wraps to the width it is given (so long text never widens the page).
func _wrapped(text: String, size: int = 14, color: String = "text") -> Label:
	var l := _label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _pick_category(c: String) -> void:
	category = c
	sort_col = -1
	descending = true
	for k in tabs:
		(tabs[k] as Button).button_pressed = k == c
	_rebuild()


## The category changed: new position choices and columns.
func _rebuild() -> void:
	pos_opt.clear()
	pos_opt.add_item("All")
	_pos_values = [""]
	for p in StatsBoard.POSITIONS[category]:
		pos_opt.add_item(String(p))
		_pos_values.append(String(p))
	if my_team:
		_build_chips()
		if category == "overview":
			_rebuild_roster()
			return
	var cols: Array = StatsBoard.columns(category)
	tree.clear()
	tree.columns = 3 + cols.size()
	tree.set_column_title(0, "RK")
	tree.set_column_title(1, "NAME")
	tree.set_column_title(2, "POS")
	tree.set_column_custom_minimum_width(0, RANK_W)
	tree.set_column_custom_minimum_width(1, NAME_W)
	tree.set_column_custom_minimum_width(2, POS_W)
	for i in 3:
		tree.set_column_expand(i, false)
	for j in cols.size():
		tree.set_column_title(3 + j, String(cols[j][0]))
		tree.set_column_custom_minimum_width(3 + j, COL_W + (30 if String(cols[j][0]).length() > 6 else 0))
		tree.set_column_expand(3 + j, false)
	# the group headers above the columns (TACKLES, SACKS, ...)
	for c in group_row.get_children():
		c.queue_free()
	var lead_w: float = RANK_W + NAME_W + POS_W + 4
	var first_lbl := Label.new()
	first_lbl.custom_minimum_size = Vector2(lead_w, 0)
	group_row.add_child(first_lbl)
	var j2: int = 0
	while j2 < cols.size():
		var g: String = String(cols[j2][1])
		var w: float = 0.0
		var k: int = j2
		while k < cols.size() and String(cols[k][1]) == g:
			w += COL_W + (30 if String(cols[k][0]).length() > 6 else 0)
			k += 1
		var gl := _label(g, 12, GOLD)
		gl.custom_minimum_size = Vector2(w, 0)
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		group_row.add_child(gl)
		j2 = k
	_refresh()


## A click on a row opens that player's page.
func _on_row() -> void:
	var it: TreeItem = tree.get_selected()
	if it == null or page != null:
		return
	var id: String = String(it.get_metadata(0))
	if id == "" or not state.players.has(id):
		return
	open_player(id)


func open_player(id: String) -> void:
	page = PlayerPageScreen.new()
	page.state = state
	page.player_id = id
	if my_team:
		page.back_text = "Back to my team"
	page.closed.connect(_close_page)
	add_child(page)


func _close_page() -> void:
	if page != null:
		page.queue_free()
		page = null


func _on_title(column: int, _button: int) -> void:
	if my_team and category == "overview":
		if String(ROSTER_COLS[column][2]) == "":
			return
		if sort_col == column:
			descending = not descending
		else:
			sort_col = column
			descending = true
		_refresh()
		return
	if column < 3:
		return
	if sort_col == column - 3:
		descending = not descending
	else:
		sort_col = column - 3
		descending = true
	_refresh()


func filters() -> Dictionary:
	var f: Dictionary = {"season": season, "search": search.text, "min_games": int(min_gp.value)}
	if my_team:
		var ros: TeamRoster = state.rosters.get(state.user_player().team_id)
		f["ids"] = ((ros.active_ids if squad == "active" else (ros.practice_ids if squad == "practice" else ros.ir_ids)) if ros != null else []).duplicate()
		if (f["ids"] as Array).is_empty():
			f["ids"] = ["-"]   # (an empty squad lists nobody)
	var p: String = String(_pos_values[maxi(pos_opt.selected, 0)])
	if p != "":
		f["positions"] = [p]
	if team_opt.selected > 0:
		f["team"] = team_opt.get_item_text(team_opt.selected)
	if conf_opt.selected > 0:
		f["conference"] = conf_opt.get_item_text(conf_opt.selected)
	return f


func _refresh() -> void:
	if my_team and category == "overview":
		_refresh_roster()
		return
	var cols: Array = StatsBoard.columns(category)
	var rows: Array = StatsBoard.rows(state, category, filters(), sort_col, descending)
	var sc: int = sort_col
	if sc < 0:
		for i in cols.size():
			if String(cols[i][2]) == String(StatsBoard.DEFAULT_SORT[category]):
				sc = i
	for j in cols.size():
		var arrow: String = (" v" if descending else " ^") if j == sc else ""
		tree.set_column_title(3 + j, String(cols[j][0]) + arrow)
	tree.clear()
	var root_item: TreeItem = tree.create_item()
	var shown: int = 0
	for r in rows:
		if shown >= MAX_ROWS:
			break
		var it: TreeItem = tree.create_item(root_item)
		it.set_metadata(0, String(r["id"]))
		it.set_text(0, str(int(r["rank"])))
		var tag: String = String(r["tag"])
		var prec: PlayerRecord = state.players.get(String(r["id"]))
		if my_team:
			tag = (" (injured: %s)" % String(prec.injury.get("name", ""))) if prec != null and not prec.injury.is_empty() else ""
		it.set_text(1, "%s%s" % [String(r["name"]), tag] if my_team else "%s  %s" % [String(r["name"]), String(r["team"])])
		if my_team and prec != null and not prec.injury.is_empty():
			it.set_custom_color(1, UiTheme.col("bad"))
		if my_team:
			it.set_custom_minimum_height(ROW_H)
		it.set_text(2, String(r["pos"]))
		it.set_text_alignment(0, HORIZONTAL_ALIGNMENT_CENTER)
		it.set_text_alignment(2, HORIZONTAL_ALIGNMENT_CENTER)
		for j2 in cols.size():
			it.set_text(3 + j2, StatsBoard.format_value(float(r["vals"][j2]), int(cols[j2][3])))
			it.set_text_alignment(3 + j2, HORIZONTAL_ALIGNMENT_RIGHT)
			if j2 == sc:
				it.set_custom_bg_color(3 + j2, UiTheme.col("primary_soft"))
		if bool(r["is_user"]):
			for c in 3 + cols.size():
				it.set_custom_color(c, UiTheme.col(GOLD))
				if my_team:
					it.set_custom_bg_color(c, _soft(GOLD, 0.22))
		shown += 1
	info.text = "Showing %d of %d players. Click a column to sort by it; your player is highlighted." % [shown, rows.size()]
	_fit_tree(shown)


# ============================================================================================================ the team page
# A dashboard in the style of the player page: a header strip (team badge, standing, next game), a row of tiles (the season,
# the front office and the cap, the starting units against the league), then the squad: an overview table (ability and
# potential stars, role, contract, grade) and every stats category.

func _soft(role: String, alpha: float) -> Color:
	var c: Color = UiTheme.col(role)
	return Color(c.r, c.g, c.b, alpha)


## The page scrolls as a whole: the table is as tall as its rows.
func _fit_tree(n: int) -> void:
	if not my_team:
		return
	tree.custom_minimum_size = Vector2(0, 60 + n * (ROW_H + tree.get_theme_constant("v_separation")))
	_measure_tree.call_deferred()


## After layout: the exact height of every row (the estimate above can be a few pixels short, which shows a scrollbar).
func _measure_tree() -> void:
	var r0: TreeItem = tree.get_root()
	if r0 == null or r0.get_child_count() == 0:
		return
	var last: TreeItem = r0.get_child(r0.get_child_count() - 1)
	var rect: Rect2 = tree.get_item_area_rect(last)
	if rect.size.y <= 0.0:
		return
	tree.custom_minimum_size = Vector2(0, rect.end.y + tree.get_scroll().y + 24.0)


func _head(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"LabelSection"
	return l


## A card in a row that shares the width by `ratio`; returns the box to fill.
func _card(parent: Control, title: String, ratio: float = 1.0) -> VBoxContainer:
	var c := UiTheme.card()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = ratio
	parent.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiTheme.sp(6))
	c.add_child(v)
	if title != "":
		v.add_child(_head(title))
	return v


func _fact(grid: GridContainer, caption: String, value: String, role: String = "text") -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_label(caption.to_upper(), 11, MUTED))
	v.add_child(_label(value, 15, role))
	grid.add_child(v)


func _tinted(role: String, alpha: float) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = _soft(role, alpha)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	return p


static func ordinal(n: int) -> String:
	var suf: String = "th"
	if n % 100 < 11 or n % 100 > 13:
		suf = String(["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][n % 10])
	return "%d%s" % [n, suf]


## The division and conference of a team: {div, conf, teams (the division's ids)}.
func _division(tid: String) -> Dictionary:
	for c in state.league.conferences:
		for d in c["divisions"]:
			if (d["teams"] as Array).has(tid):
				var ids: Array = []
				for t in d["teams"]:
					ids.append(String(t))
				return {"div": String(d.get("label", d["id"])), "conf": String(c.get("label", c["id"])), "teams": ids}
	return {"div": "", "conf": "", "teams": [tid]}


func _standings() -> Standings:
	if not state.standings.has(str(int(state.season.get("year", 0)))):
		return null
	return CareerSeason.standings(state)


func _build_team(root: VBoxContainer) -> void:
	category = "overview"
	_seasons = StatsBoard.seasons(state)
	if not _seasons.is_empty():
		season = String(_seasons[0])
	var tid: String = state.user_player().team_id
	var ros: TeamRoster = state.rosters.get(tid)
	var s: Standings = _standings()
	if ros != null:
		_team_header(root, tid, ros, s)
		var tiles := HBoxContainer.new()
		tiles.add_theme_constant_override("separation", UiTheme.sp(12))
		root.add_child(tiles)
		_season_tile(tiles, tid, s)
		_office_tile(tiles, tid, ros)
		_units_tile(tiles, tid)
		_staff_card(root, tid)
	else:
		root.add_child(_label("MY TEAM: not on a team", 24))
	# ---- the squad
	var pv := _card(root, "")
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiTheme.sp(8))
	pv.add_child(head)
	var ph := _head("PLAYERS")
	ph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ph)
	var sq_group := ButtonGroup.new()
	for sq in [["active", "Roster (%d)" % (ros.active_ids.size() if ros != null else 0)], ["practice", "Practice squad (%d)" % (ros.practice_ids.size() if ros != null else 0)], ["ir", "Injured reserve (%d)" % (ros.ir_ids.size() if ros != null else 0)]]:
		var sb := Button.new()
		sb.text = String(sq[1])
		sb.toggle_mode = true
		sb.button_group = sq_group
		sb.button_pressed = squad == String(sq[0])
		var sqk: String = String(sq[0])
		sb.pressed.connect(func() -> void:
			squad = sqk
			_refresh())
		head.add_child(sb)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	season_opt = OptionButton.new()
	for y in _seasons:
		season_opt.add_item("%s season%s" % [y, " (current)" if y == str(int(state.season.get("year", 0))) else ""])
	season_opt.item_selected.connect(func(i: int) -> void:
		season = String(_seasons[i])
		_refresh())
	head.add_child(season_opt)
	head.add_child(_label("Min games", 13, MUTED))
	min_gp = SpinBox.new()
	min_gp.min_value = 0
	min_gp.max_value = 17
	min_gp.value_changed.connect(func(_v: float) -> void: _refresh())
	head.add_child(min_gp)
	search = LineEdit.new()
	search.placeholder_text = "Search the squad"
	search.custom_minimum_size = Vector2(200, 0)
	search.text_changed.connect(func(_t: String) -> void: _refresh())
	head.add_child(search)
	var tabrow := HBoxContainer.new()
	tabrow.add_theme_constant_override("separation", UiTheme.sp(6))
	pv.add_child(tabrow)
	for c in StatsBoard.ROSTER_CATEGORIES:
		var b := Button.new()
		b.text = String(c).capitalize()
		b.toggle_mode = true
		b.button_pressed = c == category
		b.pressed.connect(_pick_category.bind(String(c)))
		tabrow.add_child(b)
		tabs[c] = b
	chip_row = HBoxContainer.new()
	chip_row.add_theme_constant_override("separation", UiTheme.sp(4))
	pv.add_child(chip_row)
	# the filters the league table shows; here they stay hidden (the position is picked with the chips)
	pos_opt = OptionButton.new()
	team_opt = OptionButton.new()
	team_opt.add_item("All teams")
	conf_opt = OptionButton.new()
	conf_opt.add_item("Both")
	for o in [pos_opt, team_opt, conf_opt]:
		(o as Control).visible = false
		pv.add_child(o)
	group_scroll = ScrollContainer.new()
	group_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	group_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	group_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(group_scroll)
	group_row = HBoxContainer.new()
	group_row.add_theme_constant_override("separation", 0)
	group_scroll.add_child(group_row)
	tree = Tree.new()
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.select_mode = Tree.SELECT_ROW
	tree.add_theme_font_size_override("font_size", UiTheme.fs(14))
	tree.column_title_clicked.connect(_on_title)
	tree.item_selected.connect(_on_row)
	pv.add_child(tree)
	info = _label("", 12, MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(info)


# ------------------------------------------------------------------------------------------------------------ header and tiles

func _team_header(root: VBoxContainer, tid: String, ros: TeamRoster, s: Standings) -> void:
	var hero := UiTheme.card()
	root.add_child(hero)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.sp(18))
	hero.add_child(h)
	# the team badge in its colours
	var badge := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	var tcol := Color(ros.color_hex)
	bsb.bg_color = tcol
	bsb.set_corner_radius_all(10)
	bsb.border_color = Color(ros.alt_hex)
	bsb.set_border_width_all(3)
	badge.add_theme_stylebox_override("panel", bsb)
	badge.custom_minimum_size = Vector2(118, 104)
	var ab := Label.new()
	ab.text = tid
	ab.add_theme_font_size_override("font_size", UiTheme.fs(38))
	ab.add_theme_color_override("font_color", Color.WHITE if tcol.get_luminance() < 0.55 else Color(0.08, 0.08, 0.1))
	ab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(ab)
	h.add_child(badge)
	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", UiTheme.sp(2))
	h.add_child(info_v)
	var nm := _label(ros.display_name().to_upper(), 28)
	nm.theme_type_variation = &"LabelTitle"
	info_v.add_child(nm)
	var dv: Dictionary = _division(tid)
	info_v.add_child(_label("%s  ·  %s  ·  Head coach %s" % [dv["div"], dv["conf"], String(ros.coordinators.get("head_coach", "?"))], 16, MUTED))
	if s != null and s.teams.has(tid):
		var place: int = s.order(dv["teams"]).find(tid) + 1
		info_v.add_child(_label("%s in the %s at %s" % [ordinal(place), dv["div"], s.record_text(tid)], 16, "good"))
	info_v.add_child(_label(_next_game_text(s), 14, MUTED))
	# the headline numbers
	var r: Dictionary = s.teams.get(tid, {}) if s != null else {}
	var diff: int = int(r.get("pf", 0)) - int(r.get("pa", 0))
	var space: int = Contracts.cap_space_k(state, tid)
	for kv in [["RECORD", s.record_text(tid) if not r.is_empty() else "0-0", GOLD], ["POINT DIFF", ("%+d" % diff) if diff != 0 else "0", "good" if diff > 0 else ("bad" if diff < 0 else GOLD)],
			["CAP SPACE", Contracts.money(space), GOLD if space >= 0 else "bad"]]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.custom_minimum_size = Vector2(120, 0)
		var cap := _label(String(kv[0]), 11, MUTED)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(cap)
		var val := _label(String(kv[1]), 30, String(kv[2]))
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(val)
		h.add_child(box)


func _next_game_text(s: Standings) -> String:
	var wk: int = state.calendar.week()
	if wk <= 0:
		return state.calendar.describe()
	var g: Dictionary = CareerSeason.user_game(state, wk)
	if g.is_empty():
		return "Week %d: bye week." % wk
	var opp: String = String(g["opp"])
	var orr: TeamRoster = state.rosters.get(opp)
	return "Week %d: %s %s%s" % [wk, "vs" if bool(g["is_home"]) else "at", orr.display_name() if orr != null else opp, (" (%s)" % s.record_text(opp)) if s != null and s.teams.has(opp) else ""]


func _season_tile(row: HBoxContainer, tid: String, s: Standings) -> void:
	var v := _card(row, "SEASON", 1.0)
	if s == null or not s.teams.has(tid) or s.games_played(tid) == 0:
		v.add_child(_label("No games played yet this season.", 14, MUTED))
		return
	var r: Dictionary = s.teams[tid]
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", UiTheme.sp(16))
	g.add_theme_constant_override("v_separation", UiTheme.sp(8))
	v.add_child(g)
	var dv: Dictionary = _division(tid)
	_fact(g, "Record", s.record_text(tid), GOLD)
	_fact(g, "Division", "%s of %d" % [ordinal(s.order(dv["teams"]).find(tid) + 1), (dv["teams"] as Array).size()])
	_fact(g, "Points for", str(int(r["pf"])))
	_fact(g, "Points against", str(int(r["pa"])))
	_fact(g, "Home / away", "%d-%d / %d-%d" % [int(r["home_w"]), int(r["home_l"]), int(r["away_w"]), int(r["away_l"])])
	_fact(g, "Division games", "%d-%d" % [int(r["dw"]), int(r["dl"])])
	var stk: int = int(r["streak"])
	_fact(g, "Streak", ("Won %d" % stk) if stk > 0 else (("Lost %d" % -stk) if stk < 0 else "-"), "good" if stk > 0 else ("bad" if stk < 0 else "text"))
	# the last game
	var last: Dictionary = {}
	for gm in s.games:
		if String(gm["home"]) == tid or String(gm["away"]) == tid:
			last = gm
	if not last.is_empty():
		var home: bool = String(last["home"]) == tid
		var us: int = int(last["home_score"] if home else last["away_score"])
		var them: int = int(last["away_score"] if home else last["home_score"])
		var res: String = "W" if us > them else ("L" if us < them else "T")
		_fact(g, "Last game", "%s %d-%d %s %s" % [res, us, them, "vs" if home else "at", String(last["away"] if home else last["home"])], "good" if res == "W" else ("bad" if res == "L" else "text"))


## A caption, a bar and its number.
func _bar_row(parent: Control, caption: String, value: float, text: String) -> void:
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", UiTheme.sp(8))
	var ml := _label(caption, 13, MUTED)
	ml.custom_minimum_size = Vector2(120, 0)
	mh.add_child(ml)
	var bar := ProgressBar.new()
	bar.max_value = 100
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(70, 10)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mh.add_child(bar)
	mh.add_child(_label(text, 13))
	parent.add_child(mh)


func _office_tile(row: HBoxContainer, tid: String, ros: TeamRoster) -> void:
	var v := _card(row, "FRONT OFFICE", 1.15)
	var g: Dictionary = GeneralManager.of(state, tid)
	v.add_child(_label("GM %s%s%s" % [String(g.get("name", "?")), (", %d" % int(g["age"])) if g.has("age") else "", " (the owner)" if GeneralManager.is_owner(g, tid) else ""], 16, GOLD))
	var wm: String = GeneralManager.mode(g)
	var ws: Dictionary = GeneralManager.window_seasons(g)
	v.add_child(_label("Window: %s (%d season%s in it)" % [String(GeneralManager.MODE_LABEL.get(wm, wm)).capitalize(), maxi(GeneralManager.window_run(g), 1), "" if maxi(GeneralManager.window_run(g), 1) == 1 else "s"], 14, GOLD if wm == "win_now" else MUTED))
	v.add_child(_wrapped("%s by nature%s  ·  %d win-now, %d balanced, %d rebuilding" % [String(g.get("philosophy", "balanced")).replace("_", " ").capitalize(), (", in charge since %d" % int(g["since"])) if g.has("since") else "",
			int(ws["win_now"]), int(ws["balanced"]), int(ws["rebuild"])], 12, MUTED))
	var gstand: Dictionary = PerformanceReview.gm_standing(g)
	var hc: Dictionary = CoachingStaff.in_slot(state, tid, "hc")
	var hstand: Dictionary = PerformanceReview.coach_standing(hc) if not hc.is_empty() else {}
	v.add_child(_wrapped("Owner's view: GM %s%s · HC %s %s%s" % ["is the owner" if GeneralManager.is_owner(g, tid) else PerformanceReview.security(gstand), (" (%+.2f)" % float(gstand["score"])) if int(gstand["seasons"]) > 0 else "",
			String(hc.get("name", "?")), PerformanceReview.security(hstand), (" (%+.2f)" % float(hstand["score"])) if int(hstand.get("seasons", 0)) > 0 else ""], 12, MUTED))
	for kv in [["Scouting", "scouting"], ["Negotiation", "negotiation"], ["Cap management", "cap"], ["Aggression", "aggression"]]:
		var n: int = int(g.get(String(kv[1]), 0))
		_bar_row(v, String(kv[0]), float(n), str(n))
	var cap: int = Contracts.cap_k(state.calendar.year())
	var pay: int = Contracts.payroll_k(state, tid)
	_bar_row(v, "Payroll", 100.0 * float(pay) / float(maxi(1, cap)), "%s of %s" % [Contracts.money(pay), Contracts.money(cap)])
	v.add_child(_wrapped("Play calls: offense %s, defense %s (the staff is below)" % [CoachReport.caller_text(state, tid, "offense"), CoachReport.caller_text(state, tid, "defense")], 12, MUTED))


## The coaching staff: each man's rating (play calling / adaptability), potential letter, leadership, time in the job, contract, how the
## owner (or head coach) sees his work, and the sides he calls; the staff's pay against the owner's budget, and what is still owed.
func _staff_card(root: VBoxContainer, tid: String) -> void:
	var v := _card(root, "COACHING STAFF")
	var mny: Dictionary = CoachReport.money(state, tid)
	var owed_txt: String = ""
	if int(mny["owed_total"]) > 0:
		var who: Array = (mny["owed"] as Array).map(func(e): return "%s %s for %d more season%s" % [String(e["name"]), Contracts.money(int(e["salary"])), int(e["years"]), "" if int(e["years"]) == 1 else "s"])
		owed_txt = "  ·  Still owed to coaches the team fired: %s (%s)" % [Contracts.money(int(mny["owed_total"])), ", ".join(who)]
	v.add_child(_wrapped("Staff pay %s of the owner's %s budget (outside the cap)%s" % [Contracts.money(int(mny["payroll"])), Contracts.money(int(mny["budget"])), owed_txt], 12, MUTED))
	var g := GridContainer.new()
	g.columns = 11
	g.add_theme_constant_override("h_separation", UiTheme.sp(14))
	g.add_theme_constant_override("v_separation", 4)
	# the table scrolls sideways on its own if the window is too narrow for it, instead of widening the page
	var gs := ScrollContainer.new()
	gs.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	gs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(gs)
	gs.add_child(g)
	for h in ["JOB", "COACH", "AGE", "RATING (CALL / ADAPT)", "POT", "LEAD", "IN JOB", "CONTRACT", "SEAT", "FAVOURED LINEUP", "CALLS"]:
		g.add_child(_label(h, 11, MUTED))
	for r in CoachReport.staff_rows(state, tid):
		g.add_child(_label(String(r["title"]), 13, MUTED))
		if bool(r.get("empty", false)):
			g.add_child(_label("(vacant)", 13, MUTED))
			for i in 9:
				g.add_child(_label("", 13))
			continue
		var nm: String = String(r["name"]) + ((" (%s)" % String(r["note"])) if String(r["note"]) != "" else "")
		g.add_child(_label(nm, 13, GOLD if String(r["slot"]) == "hc" else "text"))
		if bool(r["same_as_hc"]):
			for i2 in 8:
				g.add_child(_label("", 13))
		else:
			g.add_child(_label(str(int(r["age"])), 13))
			g.add_child(_label("%.0f (%.0f / %.0f)" % [float(r["rating"]), float(r["play_calling"]), float(r["adaptability"])], 13))
			g.add_child(_label(String(r["letter"]), 13))
			g.add_child(_label("%.0f" % float(r["leadership"]), 13, "text" if String(r["slot"]) == "hc" else MUTED))
			g.add_child(_label("%d season%s" % [int(r["tenure"]), "" if int(r["tenure"]) == 1 else "s"], 13))
			g.add_child(_label("%s, %d yr%s" % [Contracts.money(int(r["salary"])), int(r["years"]), "" if int(r["years"]) == 1 else "s"], 13))
			var sec: String = String(r["security"])
			var std_txt: String = sec + ((" (%+.2f)" % float(r["standing"])) if r["standing"] != null else "")
			g.add_child(_label(std_txt, 13, "bad" if sec == "hot seat" else (GOLD if sec == "warm seat" else ("good" if sec == "secure" else MUTED))))
			g.add_child(_label(String(r.get("lineup", "")) if String(r.get("lineup", "")) != "" else "-", 13, "text" if String(r.get("lineup", "")) != "" else MUTED))
		g.add_child(_label(", ".join(r["calls"]) if not (r["calls"] as Array).is_empty() else "-", 13))
	v.add_child(_wrapped("Favoured lineup (defensive coaches): how much nickel and dime he plays against base, before his roster has its say (a poor nickel corner keeps him in base more, a poor third linebacker in the nickel). A head coach calls his own side when his play calling beats his coordinator's, until he hands the calls off. Seat: the head coach as his owner sees him, a coordinator as his head coach does (the last seasons over or under what the roster should do).", 12, MUTED))


## Every team's starting units: {team id: [average overall of the starters, one per UNITS entry (-1 when nobody)]}.
func _unit_scores() -> Dictionary:
	var out: Dictionary = {}
	for t in state.rosters:
		var r2: TeamRoster = state.rosters[t]
		var ids: Array = r2.depth.values()
		for job in ["K", "P"]:
			if r2.specials.has(job) and not ids.has(r2.specials[job]):
				ids.append(r2.specials[job])
		var vals: Array = []
		for u in UNITS:
			var tot: float = 0.0
			var n: int = 0
			for id in ids:
				var p: PlayerRecord = state.players.get(String(id))
				if p != null and (u[1] as Array).has(p.position):
					tot += CareerProgression.overall(p)
					n += 1
			vals.append(tot / float(n) if n > 0 else -1.0)
		out[t] = vals
	return out


func _units_tile(row: HBoxContainer, tid: String) -> void:
	var v := _card(row, "STARTING UNITS", 1.3)
	var all: Dictionary = _unit_scores()
	var n_teams: int = all.size()
	v.add_child(_wrapped("The starters' average overall, ranked against all %d teams." % n_teams, 12, MUTED))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", UiTheme.sp(10))
	g.add_theme_constant_override("v_separation", 3)
	v.add_child(g)
	var mine: Array = all.get(tid, [])
	for i in UNITS.size():
		var val: float = float(mine[i]) if i < mine.size() else -1.0
		var rank: int = 1
		for t in all:
			if t != tid and float(all[t][i]) > val:
				rank += 1
		var quarter: int = maxi(1, n_teams / 4)
		var role: String = "good" if rank <= quarter else ("bad" if rank > n_teams - quarter else "muted")
		var p := _tinted(role, 0.22 if role != "muted" else 0.06)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := HBoxContainer.new()
		p.add_child(h)
		var nl := _label(String(UNITS[i][0]), 14)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nl)
		var vl := _label(str(roundi(val)) if val >= 0.0 else "-", 14, role if role != "muted" else "text")
		vl.custom_minimum_size = Vector2(30, 0)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(vl)
		var rl := _label(ordinal(rank) if val >= 0.0 else "", 12, MUTED)
		rl.custom_minimum_size = Vector2(40, 0)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(rl)
		g.add_child(p)
	v.add_child(_wrapped("Green: top quarter of the league.  Red: bottom quarter.", 11, MUTED))


# ------------------------------------------------------------------------------------------------------------ the squad table

## The position chips (All, QB, RB, ...) for the current category.
func _build_chips() -> void:
	for c in _chips:
		(c as Node).queue_free()
	_chips.clear()
	var grp := ButtonGroup.new()
	for i in _pos_values.size():
		var b := Button.new()
		b.text = "All" if i == 0 else String(_pos_values[i])
		b.toggle_mode = true
		b.button_group = grp
		b.button_pressed = i == 0
		b.custom_minimum_size = Vector2(48, 0)
		b.pressed.connect(func() -> void:
			pos_opt.select(i)
			_refresh())
		chip_row.add_child(b)
		_chips.append(b)
	pos_opt.select(0)


func _rebuild_roster() -> void:
	tree.clear()
	tree.columns = ROSTER_COLS.size()
	for i in ROSTER_COLS.size():
		tree.set_column_title(i, String(ROSTER_COLS[i][0]))
		tree.set_column_custom_minimum_width(i, int(ROSTER_COLS[i][1]))
		tree.set_column_expand(i, i == C_NAME)
		tree.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT if i == C_NAME or i == C_ROLE else HORIZONTAL_ALIGNMENT_CENTER)
	for c in group_row.get_children():
		c.queue_free()
	_refresh_roster()


func _pot_letter(p: PlayerRecord) -> String:
	if p.id == state.user_player_id:
		return String(p.potential.get("letter", ""))
	if p.age <= 24 and p.potential.has("scouted_letter"):
		return String(p.potential["scouted_letter"])
	return ""


## His place on the team, and an order for sorting (starters first).
func _role_of(p: PlayerRecord, ros: TeamRoster) -> Array:
	if ros == null:
		return ["-", 9]
	if ros.ir_ids.has(p.id):
		return ["Injured reserve", 5]
	if ros.practice_ids.has(p.id):
		return ["Practice squad", 4]
	if ros.is_starter(p):
		return [("Starter, %s" % Slots.label(p.slot)) if p.slot != "" else "Starter", 0]
	for job in ["K", "P", "LS"]:
		if String(ros.specials.get(job, "")) == p.id:
			return ["Specialist", 0]
	match p.squad_tier:
		"role":
			return ["Role player", 1]
		"backup":
			return ["Backup", 2]
	return ["Reserve", 3]


func _refresh_roster() -> void:
	var rows: Array = StatsBoard.rows(state, "overview", filters(), 1, true)
	var ros: TeamRoster = state.rosters.get(state.user_player().team_id)
	var data: Array = []
	for r in rows:
		var p: PlayerRecord = state.players.get(String(r["id"]))
		if p == null:
			continue
		var vals: Array = r["vals"]
		var letter: String = _pot_letter(p)
		var role: Array = _role_of(p, ros)
		var yrs: int = int(p.contract.get("years", 0))
		var pi: int = POS_ORDER.find(p.position)
		data.append({"id": p.id, "rec": p, "num": p.number, "name": p.name, "pos": DepthRules.detail_of(p), "pos_i": pi if pi >= 0 else 99, "age": p.age,
			"ovr": CareerProgression.overall(p), "pot": PlayerPageScreen.letter_stars(letter) if letter != "" else -1.0, "letter": letter,
			"role": String(role[0]), "role_i": int(role[1]), "salary": int(p.contract.get("salary_k", 0)) if yrs > 0 else 0, "yrs": yrs,
			"gp": float(vals[2]), "rtg": float(vals[3]), "snaps": float(vals[4]) + float(vals[5]), "user": bool(r["is_user"])})
	if sort_col < 0:
		data.sort_custom(func(a, b):
			if int(a["pos_i"]) != int(b["pos_i"]):
				return int(a["pos_i"]) < int(b["pos_i"])
			if int(a["role_i"]) != int(b["role_i"]):
				return int(a["role_i"]) < int(b["role_i"])
			return float(a["ovr"]) > float(b["ovr"]))
	else:
		var key: String = String(ROSTER_COLS[sort_col][2])
		var asc_first: bool = key in ["name", "pos", "role", "num"]
		var desc: bool = descending != asc_first
		var k2: String = String({"pos": "pos_i", "role": "role_i"}.get(key, key))
		data.sort_custom(func(a, b): return (a[k2] > b[k2]) if desc else (a[k2] < b[k2]))
	for i in ROSTER_COLS.size():
		tree.set_column_title(i, String(ROSTER_COLS[i][0]) + (((" v" if descending else " ^") if i == sort_col else "")))
	tree.clear()
	var root_item: TreeItem = tree.create_item()
	var shown: int = 0
	for d in data:
		if shown >= MAX_ROWS:
			break
		var p2: PlayerRecord = d["rec"]
		var it: TreeItem = tree.create_item(root_item)
		it.set_custom_minimum_height(ROW_H)
		it.set_metadata(0, String(d["id"]))
		var hurt: bool = not p2.injury.is_empty()
		if hurt or bool(d["user"]):
			it.set_cell_mode(0, TreeItem.CELL_MODE_CUSTOM)
			it.set_custom_draw_callback(0, _draw_pill.bind("INJ" if hurt else "YOU", "bad" if hurt else GOLD, true))
			if hurt:
				it.set_tooltip_text(0, "Injured: " + InjuryCare.describe(p2))
		it.set_text(1, str(int(d["num"])))
		it.set_text(2, String(d["name"]))
		if hurt:
			it.set_custom_color(2, UiTheme.col("bad"))
			it.set_tooltip_text(2, "Injured: " + InjuryCare.describe(p2))
		it.set_text(3, String(d["pos"]))
		it.set_text(4, str(int(d["age"])))
		it.set_cell_mode(5, TreeItem.CELL_MODE_CUSTOM)
		it.set_custom_draw_callback(5, _draw_stars.bind(PlayerPageScreen.ovr_stars(float(d["ovr"]))))
		it.set_tooltip_text(5, PlayerPageScreen.ability_word(float(d["ovr"])))
		it.set_text(6, str(roundi(float(d["ovr"]))))
		if float(d["pot"]) >= 0.0:
			it.set_cell_mode(7, TreeItem.CELL_MODE_CUSTOM)
			it.set_custom_draw_callback(7, _draw_stars.bind(float(d["pot"])))
			it.set_tooltip_text(7, "Potential %s%s" % [String(d["letter"]), "" if bool(d["user"]) else " (scouted)"])
		else:
			it.set_text(7, "-")
			it.set_tooltip_text(7, "The scouts only grade the potential of players 24 and under.")
		it.set_text(C_ROLE, String(d["role"]))
		it.set_tooltip_text(C_ROLE, String(d["role"]))
		if int(d["role_i"]) == 0:
			it.set_custom_color(C_ROLE, UiTheme.col("good"))
		it.set_text(9, Contracts.money(int(d["salary"])) if int(d["salary"]) > 0 else "-")
		it.set_text(10, str(int(d["yrs"])) if int(d["yrs"]) > 0 else "-")
		var gp: int = maxi(0, int(d["gp"]))
		it.set_text(11, str(gp) if gp > 0 else "-")
		if gp > 0 and float(d["rtg"]) > 0.0:
			var rt: float = float(d["rtg"])
			var rrole: String = "good" if rt >= 65.0 else ("bad" if rt < 50.0 else "muted")
			it.set_cell_mode(12, TreeItem.CELL_MODE_CUSTOM)
			it.set_custom_draw_callback(12, _draw_pill.bind("%.1f" % rt, rrole, rt >= 75.0))
		else:
			it.set_text(12, "-")
		var snaps: int = maxi(0, roundi(float(d["snaps"])))
		it.set_text(13, str(snaps) if snaps > 0 else "-")
		for c in ROSTER_COLS.size():
			if c != C_NAME and c != C_ROLE:
				it.set_text_alignment(c, HORIZONTAL_ALIGNMENT_CENTER)
			if bool(d["user"]):
				it.set_custom_bg_color(c, _soft(GOLD, 0.22))
				if c != 0 and c != C_ROLE:
					it.set_custom_color(c, UiTheme.col(GOLD))
		shown += 1
	info.text = "%d players. Ability: stars from the overall (95+ is five). Potential: the letter (yours, or the scouts' for players 24 and under). RTG: average game grade (green 65+, solid green 75+, red under 50). Click a column to sort; click a player to open his page." % shown
	_fit_tree(shown)


func _draw_stars(_item: TreeItem, rect: Rect2, value: float) -> void:
	PlayerPageScreen.Stars.paint(tree, Vector2(rect.position.x + 6.0, rect.get_center().y), value, 7.5)


## A rounded tag in a cell: `strong` fills it with the colour, else a soft tint with coloured text.
func _draw_pill(_item: TreeItem, rect: Rect2, text: String, role: String, strong: bool) -> void:
	var font: Font = tree.get_theme_font("font")
	var fsz: int = tree.get_theme_font_size("font_size")
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 14.0
	var hgt: float = float(fsz) + 8.0
	var r := Rect2(rect.get_center().x - w / 2.0, rect.get_center().y - hgt / 2.0, w, hgt)
	var sb := StyleBoxFlat.new()
	var base: Color = UiTheme.col(role)
	sb.bg_color = Color(base.r, base.g, base.b, 0.9 if strong else 0.25)
	sb.set_corner_radius_all(5)
	tree.draw_style_box(sb, r)
	var tc: Color = UiTheme.col("text") if role == MUTED else base
	if strong:
		tc = Color.WHITE if base.get_luminance() < 0.6 else Color(0.08, 0.08, 0.1)
	tree.draw_string(font, Vector2(r.position.x + 7.0, r.get_center().y + float(fsz) * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tc)
