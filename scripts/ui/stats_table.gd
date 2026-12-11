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
	margin.add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.sp(10))
	root.add_child(top)
	top.add_child(_label("MY TEAM" if my_team else "PLAYER STATS", 24))
	if my_team:
		category = "overview"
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
	if my_team:
		var squad_row := HBoxContainer.new()
		squad_row.add_theme_constant_override("separation", UiTheme.sp(6))
		root.add_child(squad_row)
		var sq_group := ButtonGroup.new()
		var tid0: String = state.user_player().team_id
		var ros: TeamRoster = state.rosters.get(tid0)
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
			squad_row.add_child(sb)
	var tabrow := HBoxContainer.new()
	tabrow.add_theme_constant_override("separation", UiTheme.sp(6))
	root.add_child(tabrow)
	for c in (StatsBoard.ROSTER_CATEGORIES if my_team else StatsBoard.CATEGORIES):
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
	if not my_team:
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
	page.closed.connect(_close_page)
	add_child(page)


func _close_page() -> void:
	if page != null:
		page.queue_free()
		page = null


func _on_title(column: int, _button: int) -> void:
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
		if my_team and prec != null and not prec.injury.is_empty():
			tag = "INJURED: %s" % String(prec.injury.get("name", ""))
		it.set_text(1, "%s  %s" % [String(r["name"]), ("(" + tag + ")") if my_team else String(r["team"])])
		if my_team and prec != null and not prec.injury.is_empty():
			it.set_custom_color(1, Color(1.0, 0.55, 0.55))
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
		shown += 1
	info.text = "Showing %d of %d players. Click a column to sort by it; your player is highlighted." % [shown, rows.size()]
