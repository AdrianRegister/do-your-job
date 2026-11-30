class_name HallOfFameScreen
extends Control
## The Hall of Fame: the Hall of Famers (by class), the players on the ballot with their last vote, the retired players who will be eligible
## soon, and the result of every past vote. Click a row for the player's page; click a column title to sort. Set `state` before adding it to
## the tree. Signal `closed` goes back to the hub.

signal closed

const MUTED := Color(0.62, 0.68, 0.76)
const GOLD := Color(1.0, 0.84, 0.3)
const GREEN := Color(0.43, 0.87, 0.48)
const SORT_BG := Color(0.16, 0.24, 0.36)

## tab -> columns [title, key, width, kind]; kind: t text, n whole number, p percent, c centered text
const TABS: Array = ["inducted", "ballot", "coming", "votes"]
const TAB_NAMES: Dictionary = {"inducted": "Hall of Famers", "ballot": "On the ballot", "coming": "Coming up", "votes": "Past votes"}
const COLS: Dictionary = {
	"inducted": [["CLASS", "year", 70, "c"], ["NAME", "name", 210, "t"], ["POS", "position", 56, "c"], ["SEASONS", "seasons", 84, "n"], ["PEAK", "peak", 62, "n"], ["SCORE", "score", 70, "n1"],
			["VOTE", "share", 66, "p"], ["YEARS ON BALLOT", "years", 130, "c"], ["ACCOLADES", "accolades", 520, "t"]],
	"ballot": [["RK", "rk", 44, "c"], ["NAME", "name", 210, "t"], ["POS", "position", 56, "c"], ["YEARS ON BALLOT", "years", 130, "c"], ["LAST VOTE", "share", 90, "p"], ["SCORE", "score", 70, "n1"],
			["SEASONS", "seasons", 84, "n"], ["PEAK", "peak", 62, "n"], ["RETIRED", "retired", 80, "c"], ["ACCOLADES", "accolades", 460, "t"]],
	"coming": [["ELIGIBLE", "eligible", 84, "c"], ["NAME", "name", 210, "t"], ["POS", "position", 56, "c"], ["SCORE", "score", 70, "n1"], ["1ST-BALLOT VOTE", "share", 130, "p"], ["SEASONS", "seasons", 84, "n"],
			["PEAK", "peak", 62, "n"], ["RETIRED", "retired", 80, "c"], ["ACCOLADES", "accolades", 460, "t"]],
	"votes": [["RK", "rk", 44, "c"], ["NAME", "name", 210, "t"], ["POS", "position", 56, "c"], ["YEAR ON BALLOT", "years", 120, "c"], ["VOTE", "share", 70, "p"], ["SCORE", "score", 70, "n1"], ["RESULT", "result", 160, "t"]],
}
const EMPTY_TEXT: Dictionary = {
	"inducted": "Nobody has been inducted yet. The first vote is held five seasons after the first players retire.",
	"ballot": "Nobody is on the ballot yet.",
	"coming": "No retired player is waiting for the ballot.",
	"votes": "There has been no vote yet.",
}

var state: CareerState
var tab: String = "inducted"
var sort_key: String = ""
var descending: bool = true
var tree: Tree
var info: Label
var note: Label
var year_opt: OptionButton
var page: PlayerPageScreen
var _tab_buttons: Dictionary = {}
var _rows: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.09, 0.12)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	top.add_child(_label("HALL OF FAME", 24))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var close := Button.new()
	close.text = "Back to the hub"
	close.pressed.connect(func() -> void: closed.emit())
	top.add_child(close)
	var tabrow := HBoxContainer.new()
	tabrow.add_theme_constant_override("separation", 6)
	root.add_child(tabrow)
	for t in TABS:
		var b := Button.new()
		b.text = String(TAB_NAMES[t])
		b.toggle_mode = true
		b.button_pressed = t == tab
		b.pressed.connect(_pick_tab.bind(String(t)))
		tabrow.add_child(b)
		_tab_buttons[t] = b
	year_opt = OptionButton.new()
	year_opt.visible = false
	year_opt.item_selected.connect(func(_i: int) -> void: _refresh())
	tabrow.add_child(year_opt)
	note = _label("", 13, MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(note)
	tree = Tree.new()
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.select_mode = Tree.SELECT_ROW
	tree.add_theme_font_size_override("font_size", 14)
	tree.column_title_clicked.connect(_on_title)
	tree.item_selected.connect(_on_row)
	root.add_child(tree)
	info = _label("", 12, MUTED)
	root.add_child(info)
	var votes: Array = state.hall.get("votes", [])
	for v in votes:
		year_opt.add_item("%d vote" % int(v["year"]))
	if not votes.is_empty():
		year_opt.select(votes.size() - 1)
	_rebuild()


func _label(text: String, size: int = 14, color: Color = Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _pick_tab(t: String) -> void:
	tab = t
	sort_key = ""
	descending = true
	for k in _tab_buttons:
		(_tab_buttons[k] as Button).button_pressed = k == t
	year_opt.visible = t == "votes" and year_opt.item_count > 0
	_rebuild()


func _year_now() -> int:
	return int(state.season.get("year", state.calendar.year()))


func _load_rows() -> void:
	_rows = []
	var c: Dictionary = HallOfFame.cfg()
	match tab:
		"inducted":
			_rows = HallOfFame.inducted_rows(state)
			note.text = "Inducted when a player gets %d%% of the %d votes (at most %d a year). Click a player for his page." % [roundi(100.0 * float(c["elect_share"])), int(c["voters"]), int(c["max_class"])]
		"ballot":
			_rows = HallOfFame.ballot_rows(state)
			var n: int = 0
			for r in _rows:
				r["rk"] = n + 1
				n += 1
			note.text = "Players voted on at least once and not yet inducted. A player stays on the ballot for up to %d years; %d%% of the votes elects him." % [int(c["max_years"]), roundi(100.0 * float(c["elect_share"]))]
		"coming":
			_rows = HallOfFame.waiting_rows(state, _year_now())
			note.text = "Retired players who will be on the ballot %d seasons after they retire, with the vote their career projects on a first ballot." % int(c["ballot_after_seasons"])
		"votes":
			var votes: Array = state.hall.get("votes", [])
			if not votes.is_empty() and year_opt.selected >= 0 and year_opt.selected < votes.size():
				var v: Dictionary = votes[year_opt.selected]
				var k: int = 0
				for r2 in v["rows"]:
					k += 1
					var row: Dictionary = (r2 as Dictionary).duplicate()
					row["rk"] = k
					row["result"] = "ELECTED" if bool(row["elected"]) else ("fell off the ballot" if bool(row["fell_off"]) else "stays on the ballot")
					_rows.append(row)
				var cls: Array = v["class"]
				note.text = "%d vote: %d candidates. %s" % [int(v["year"]), int(v["candidates"]), ("Class: " + ", ".join(cls) + ".") if not cls.is_empty() else "Nobody reached %d%%." % roundi(100.0 * float(c["elect_share"]))]
			else:
				note.text = ""


func _rebuild() -> void:
	var cols: Array = COLS[tab]
	year_opt.visible = tab == "votes" and year_opt.item_count > 0
	tree.clear()
	tree.columns = cols.size()
	for i in cols.size():
		tree.set_column_title(i, String(cols[i][0]))
		tree.set_column_custom_minimum_width(i, int(cols[i][2]))
		tree.set_column_expand(i, String(cols[i][1]) == "accolades")
	_refresh()


func _on_title(column: int, _button: int) -> void:
	var cols: Array = COLS[tab]
	var key: String = String(cols[column][1])
	if key == "rk":
		return
	if sort_key == key:
		descending = not descending
	else:
		sort_key = key
		descending = not (String(cols[column][3]) == "t")
	_refresh()


func _fmt(r: Dictionary, col: Array) -> String:
	var key: String = String(col[1])
	if not r.has(key):
		return "-"
	match String(col[3]):
		"p":
			return "%d%%" % roundi(100.0 * float(r[key]))
		"n1":
			return "%.1f" % float(r[key])
		"n", "c":
			return str(r[key]) if typeof(r[key]) != TYPE_FLOAT else str(roundi(float(r[key])))
	return String(r[key])


func _refresh() -> void:
	_load_rows()
	var cols: Array = COLS[tab]
	if sort_key != "":
		var key: String = sort_key
		var desc: bool = descending
		_rows.sort_custom(func(a, b) -> bool:
			var va: Variant = a.get(key, "")
			var vb: Variant = b.get(key, "")
			if typeof(va) == TYPE_STRING or typeof(vb) == TYPE_STRING:
				return String(va) > String(vb) if desc else String(va) < String(vb)
			return float(va) > float(vb) if desc else float(va) < float(vb))
	var arrow: String = " v" if descending else " ^"
	var sort_col: int = -1
	for i in cols.size():
		if String(cols[i][1]) == sort_key:
			sort_col = i
		tree.set_column_title(i, String(cols[i][0]) + (arrow if i == sort_col else ""))
	tree.clear()
	var root_item: TreeItem = tree.create_item()
	for r in _rows:
		var it: TreeItem = tree.create_item(root_item)
		it.set_metadata(0, String(r.get("id", "")))
		for i2 in cols.size():
			it.set_text(i2, _fmt(r, cols[i2]))
			var kind: String = String(cols[i2][3])
			if kind == "c":
				it.set_text_alignment(i2, HORIZONTAL_ALIGNMENT_CENTER)
			elif kind != "t":
				it.set_text_alignment(i2, HORIZONTAL_ALIGNMENT_RIGHT)
			if i2 == sort_col:
				it.set_custom_bg_color(i2, SORT_BG)
		if state.all_user_ids().has(String(r.get("id", ""))):
			it.set_text(1, it.get_text(1) + "  (yours)")      # one of the players the user made
		if bool(r.get("elected", false)) or tab == "inducted":
			it.set_custom_color(1, GOLD)
		if bool(r.get("elected", false)):
			it.set_custom_color(cols.size() - 1, GREEN)
	info.text = ("%d players. Click a column to sort by it." % _rows.size()) if not _rows.is_empty() else String(EMPTY_TEXT[tab])


func _on_row() -> void:
	var it: TreeItem = tree.get_selected()
	if it == null or page != null:
		return
	var id: String = String(it.get_metadata(0))
	if id == "" or not state.players.has(id):
		return
	page = PlayerPageScreen.new()
	page.state = state
	page.player_id = id
	page.back_text = "Back to the Hall of Fame"
	page.closed.connect(func() -> void:
		if page != null:
			page.queue_free()
			page = null)
	add_child(page)
