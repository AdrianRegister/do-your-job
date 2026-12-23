class_name RecapTable
extends VBoxContainer
## The recap's player stats table (same look as the hub's player stats): every player who took a snap in this game, both teams, by
## category (overview, passing, rushing, receiving, defense, blocking), filtered by team and position, sorted by any column.
## Set `prev` (GameLedger.preview(), with your own rating already in), `team_ids` / `team_names` and `me_id`, then add it to the tree.

const MUTED := "muted"
const GOLD := "accent"
const GREEN := "good"
const RED := "bad"

## category -> columns [title, key, decimals]. Keys are counters in a player's game line, or computed (see _val).
const CATEGORIES: Dictionary = {
	"overview": [["SNAPS", "snaps", 0], ["PASS YDS", "pass_yds", 0], ["RUSH YDS", "rush_yds", 0], ["REC YDS", "rec_yds", 0], ["TKL", "tkl", 0], ["SACKS", "sacks", 1],
			["PRESS", "pressures", 0], ["INT", "def_ints", 0], ["PD", "pd", 0]],
	"passing": [["SNAPS", "snaps", 0], ["CMP", "pass_cmp", 0], ["ATT", "pass_att", 0], ["YDS", "pass_yds", 0], ["TD", "pass_td", 0], ["INT", "ints", 0], ["SACKED", "sacked", 0],
			["CAR", "rush_att", 0], ["RUSH YDS", "rush_yds", 0]],
	"rushing": [["SNAPS", "snaps", 0], ["CAR", "rush_att", 0], ["YDS", "rush_yds", 0], ["YPC", "ypc", 1], ["TD", "rush_td", 0], ["SCR", "scrambles", 0], ["SCR YDS", "scr_yds", 0], ["FUM", "fum", 0], ["LOST", "fum_lost", 0]],
	"receiving": [["SNAPS", "snaps", 0], ["TGT", "tgt", 0], ["REC", "rec", 0], ["YDS", "rec_yds", 0], ["YPR", "ypr", 1], ["TD", "rec_td", 0], ["DROPS", "drops", 0], ["FUM", "fum", 0], ["LOST", "fum_lost", 0], ["OPI", "opi", 0], ["PEN", "pen", 0]],
	"defense": [["SNAPS", "snaps", 0], ["TKL", "tkl", 0], ["SOLO", "solo", 0], ["AST", "ast", 0], ["TFL", "tfl", 1], ["SACKS", "sacks", 1], ["PRESS", "pressures", 0],
			["INT", "def_ints", 0], ["PD", "pd", 0], ["FF", "ff", 0], ["FR", "fr", 0], ["TGT", "cov_tgt", 0], ["REC ALW", "cov_rec", 0], ["YDS ALW", "cov_yds", 0], ["DPI", "dpi", 0], ["PEN", "pen", 0]],
	"blocking": [["SNAPS", "snaps", 0], ["PASS SNAPS", "o_rush", 0], ["PRESS ALW", "pressures_allowed", 0], ["REPS/PRESS", "pp_per", 1], ["PRESS%", "pp_pct", 1], ["RUN REPS", "o_block", 0], ["RUN WINS", "o_block_w", 0], ["RUN WIN%", "runwin", 0], ["PEN", "pen", 0]],
}
const CATEGORY_ORDER: Array = ["overview", "passing", "rushing", "receiving", "defense", "blocking"]
const DEFAULT_SORT: Dictionary = {"overview": "rating", "passing": "pass_yds", "rushing": "rush_yds", "receiving": "rec_yds", "defense": "tkl", "blocking": "o_block"}
## position filter -> the display positions it takes
const POS_FILTERS: Array = [["All", []], ["Offense", ["QB", "RB", "FB", "WR", "TE", "LT", "LG", "C", "RG", "RT"]], ["Defense", ["DE", "DT", "OLB", "MLB", "CB", "FS", "SS"]],
		["QB", ["QB"]], ["RB", ["RB", "FB"]], ["WR", ["WR"]], ["TE", ["TE"]], ["OL", ["LT", "LG", "C", "RG", "RT"]], ["DL", ["DE", "DT"]], ["LB", ["OLB", "MLB"]],
		["DB", ["CB", "FS", "SS"]]]

var prev: Dictionary = {}
var team_ids: Array = []
var team_names: Array = []
var me_id: String = ""
var category: String = "overview"
var sort_key: String = ""
var descending: bool = true
var team_opt: OptionButton
var pos_opt: OptionButton
var tree: Tree
var info: Label
var _tabs: Dictionary = {}
var _rows: Array = []


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiTheme.sp(8))
	for id in prev:
		var e: Dictionary = prev[id]
		var label: String = RecapPlayers.pos_label(String(e["slot"]), String(e["pos"]))
		_rows.append({"id": id, "name": String(e["name"]), "number": int(e["number"]), "team": String(e["team"]), "label": label, "order": RecapPlayers.order_of(label),
				"rating": float(e["rating"]), "d": e["d"], "snaps": int(e["snaps"])})
	var tabrow := HBoxContainer.new()
	tabrow.add_theme_constant_override("separation", UiTheme.sp(6))
	add_child(tabrow)
	for c in CATEGORY_ORDER:
		var b := Button.new()
		b.text = String(c).capitalize()
		b.toggle_mode = true
		b.button_pressed = c == category
		b.pressed.connect(_pick_category.bind(String(c)))
		tabrow.add_child(b)
		_tabs[c] = b
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", UiTheme.sp(8))
	add_child(filters)
	filters.add_child(_label("Team", 13, MUTED))
	team_opt = OptionButton.new()
	team_opt.add_item("Both teams")
	for n in team_names:
		team_opt.add_item(String(n))
	team_opt.item_selected.connect(func(_i: int) -> void: _refresh())
	filters.add_child(team_opt)
	filters.add_child(_label("Position", 13, MUTED))
	pos_opt = OptionButton.new()
	for pf in POS_FILTERS:
		pos_opt.add_item(String(pf[0]))
	pos_opt.item_selected.connect(func(_i: int) -> void: _refresh())
	filters.add_child(pos_opt)
	tree = Tree.new()
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.select_mode = Tree.SELECT_ROW
	tree.add_theme_font_size_override("font_size", UiTheme.fs(14))
	tree.column_title_clicked.connect(_on_title)
	add_child(tree)
	info = _label("", 12, MUTED)
	add_child(info)
	_rebuild()


func _label(text: String, size: int = 14, color: String = "text") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	UiTheme.role(l, color)
	return l


func _pick_category(c: String) -> void:
	category = c
	sort_key = ""
	descending = true
	for k in _tabs:
		(_tabs[k] as Button).button_pressed = k == c
	_rebuild()


## Columns: 0 RK, 1 NAME, 2 TEAM, 3 POS, then the category's columns, then RATING.
func _rebuild() -> void:
	var cols: Array = CATEGORIES[category]
	tree.clear()
	tree.columns = 4 + cols.size() + 1
	var fixed: Array = [["RK", 64], ["NAME", 270], ["TEAM", 76], ["POS", 70]]
	for i in 4:
		tree.set_column_title(i, String(fixed[i][0]))
		tree.set_column_custom_minimum_width(i, int(fixed[i][1]))
		tree.set_column_expand(i, false)
	for j in cols.size():
		tree.set_column_custom_minimum_width(4 + j, 78 + (34 if String(cols[j][0]).length() > 6 else 0))
		tree.set_column_expand(4 + j, false)
	tree.set_column_custom_minimum_width(4 + cols.size(), 110)
	tree.set_column_expand(4 + cols.size(), false)
	_refresh()


func _val(r: Dictionary, key: String) -> float:
	var d: Dictionary = r["d"]
	match key:
		"rating":
			return float(r["rating"])
		"snaps":
			return float(r["snaps"])
		"tkl":
			return float(d.get("solo", 0.0)) + float(d.get("ast", 0.0))
		"ypc":
			return float(d.get("rush_yds", 0.0)) / float(d.get("rush_att", 0.0)) if float(d.get("rush_att", 0.0)) > 0.0 else 0.0
		"ypr":
			return float(d.get("rec_yds", 0.0)) / float(d.get("rec", 0.0)) if float(d.get("rec", 0.0)) > 0.0 else 0.0
		"runwin":
			return 100.0 * float(d.get("o_block_w", 0.0)) / float(d.get("o_block", 0.0)) if float(d.get("o_block", 0.0)) > 0.0 else 0.0
		"pos":
			return float(r["order"])
		"pp_per", "pp_pct":      # OL only (the NFL's pressure rate allowed); -1 = not shown. No pressure: his snaps (a lower bound)
			var reps: float = float(d.get("pp_snaps", 0.0))
			if not RecapTable.is_ol(String(r["label"])) or reps <= 0.0:
				return -1.0
			var pr: float = float(d.get("pp_press", 0.0))
			return reps / maxf(pr, 1.0) if key == "pp_per" else 100.0 * pr / reps
	return float(d.get(key, 0.0))


static func is_ol(label: String) -> bool:
	return label in ["LT", "LG", "C", "RG", "RT"]


## A category lists the players it is about (passers, ball carriers, targets, defenders, blockers); the overview lists everyone.
func _in_category(r: Dictionary) -> bool:
	var d: Dictionary = r["d"]
	match category:
		"passing":
			return float(d.get("pass_att", 0.0)) > 0.0 or float(d.get("sacked", 0.0)) > 0.0
		"rushing":
			return float(d.get("rush_att", 0.0)) > 0.0
		"receiving":
			return float(d.get("tgt", 0.0)) > 0.0
		"defense":
			return ["DE", "DT", "OLB", "MLB", "CB", "FS", "SS"].has(String(r["label"]))
		"blocking":
			return ["LT", "LG", "C", "RG", "RT", "TE", "RB", "FB"].has(String(r["label"])) and (float(d.get("o_block", 0.0)) > 0.0 or float(d.get("o_rush", 0.0)) > 0.0)
	return true


func _fmt(v: float, decimals: int, zero_dash: bool = true) -> String:
	if zero_dash and absf(v) < 0.001:
		return "-"
	if decimals > 0:
		return "%.1f" % v
	return str(roundi(v))


func _on_title(column: int, _button: int) -> void:
	var cols: Array = CATEGORIES[category]
	var key: String = ""
	if column == 1:
		key = "name"
	elif column == 2:
		key = "team"
	elif column == 3:
		key = "pos"
	elif column == 4 + cols.size():
		key = "rating"
	elif column >= 4:
		key = String(cols[column - 4][1])
	if key == "":
		return
	if sort_key == key:
		descending = not descending
	else:
		sort_key = key
		descending = not (key == "name" or key == "team" or key == "pos")      # text and position sort ascending first
	_refresh()


func _refresh() -> void:
	var cols: Array = CATEGORIES[category]
	var key: String = sort_key if sort_key != "" else String(DEFAULT_SORT[category])
	var desc: bool = descending if sort_key != "" else true
	var team_sel: int = team_opt.selected
	var allowed: Array = POS_FILTERS[maxi(pos_opt.selected, 0)][1]
	var rows: Array = []
	for r in _rows:
		if team_sel > 0 and String(r["team"]) != String(team_ids[team_sel - 1]):
			continue
		if not allowed.is_empty() and not allowed.has(String(r["label"])):
			continue
		if not _in_category(r):
			continue
		rows.append(r)
	rows.sort_custom(func(a, b) -> bool:
		var c: int = 0
		if key == "name" or key == "team":
			var sa: String = String(a[key])
			var sb: String = String(b[key])
			c = -1 if sa < sb else (1 if sa > sb else 0)
		else:
			var va: float = _val(a, key)
			var vb: float = _val(b, key)
			if key == "rating":
				va = va if va >= 0.0 else -1e9      # no rating sorts last
				vb = vb if vb >= 0.0 else -1e9
			c = -1 if va < vb else (1 if va > vb else 0)
		if c == 0:      # ties: position order, then the more snaps
			if int(a["order"]) != int(b["order"]):
				return int(a["order"]) < int(b["order"])
			return int(a["snaps"]) > int(b["snaps"])
		return c > 0 if desc else c < 0)
	var sort_col: int = -1
	if key == "name":
		sort_col = 1
	elif key == "team":
		sort_col = 2
	elif key == "pos":
		sort_col = 3
	elif key == "rating":
		sort_col = 4 + cols.size()
	else:
		for j in cols.size():
			if String(cols[j][1]) == key:
				sort_col = 4 + j
	var arrow: String = " v" if desc else " ^"
	for j in cols.size():
		tree.set_column_title(4 + j, String(cols[j][0]) + (arrow if sort_col == 4 + j else ""))
	tree.set_column_title(4 + cols.size(), "RATING" + (arrow if sort_col == 4 + cols.size() else ""))
	tree.set_column_title(1, "NAME" + (arrow if sort_col == 1 else ""))
	tree.set_column_title(2, "TEAM" + (arrow if sort_col == 2 else ""))
	tree.set_column_title(3, "POS" + (arrow if sort_col == 3 else ""))
	tree.clear()
	var root_item: TreeItem = tree.create_item()
	var rk: int = 0
	for r2 in rows:
		rk += 1
		var it: TreeItem = tree.create_item(root_item)
		it.set_text(0, str(rk))
		it.set_text(1, "#%d  %s" % [int(r2["number"]), String(r2["name"])])
		it.set_text(2, String(r2["team"]))
		it.set_text(3, String(r2["label"]))
		it.set_text_alignment(0, HORIZONTAL_ALIGNMENT_CENTER)
		it.set_text_alignment(2, HORIZONTAL_ALIGNMENT_CENTER)
		it.set_text_alignment(3, HORIZONTAL_ALIGNMENT_CENTER)
		for j2 in cols.size():
			var ck: String = String(cols[j2][1])
			var cv: float = _val(r2, ck)
			if ck == "pp_per" or ck == "pp_pct":
				var clean: bool = cv >= 0.0 and float((r2["d"] as Dictionary).get("pp_press", 0.0)) <= 0.0
				it.set_text(4 + j2, "-" if cv < 0.0 else ("%d+" % roundi(cv) if clean and ck == "pp_per" else "%.1f" % cv))
			else:
				it.set_text(4 + j2, _fmt(cv, int(cols[j2][2]), ck != "snaps"))
			it.set_text_alignment(4 + j2, HORIZONTAL_ALIGNMENT_RIGHT)
			if 4 + j2 == sort_col:
				it.set_custom_bg_color(4 + j2, UiTheme.col("primary_soft"))
		var rt: float = float(r2["rating"])
		var rc: int = 4 + cols.size()
		it.set_text(rc, "-" if rt < 0.0 else "%.1f" % rt)
		it.set_text_alignment(rc, HORIZONTAL_ALIGNMENT_RIGHT)
		if rc == sort_col:
			it.set_custom_bg_color(rc, UiTheme.col("primary_soft"))
		if rt >= 80.0:
			it.set_custom_color(rc, UiTheme.col(GREEN))
		elif rt >= 0.0 and rt < 55.0:
			it.set_custom_color(rc, UiTheme.col(RED))
		if String(r2["id"]) == me_id:
			for c in 4 + cols.size():
				it.set_custom_color(c, UiTheme.col(GOLD))
			it.set_custom_color(rc, UiTheme.col(GOLD))
	info.text = "Showing %d of %d players. Click a column to sort by it; your player is highlighted." % [rows.size(), _rows.size()]
