class_name StatProgress
extends VBoxContainer
## Stats over time: pick a measure (overall rating, game rating, any counting stat he has) and see it season by season as a line or bars,
## or as a running career total. Fed with the season rows a player page already builds: [{"label": "2027", "row": {...}}].

var rows: Array = []
var _pick: OptionButton
var _total: CheckBox
var _chart: UiChart
var _measures: Array = []            # [{id, label, kind}]


func _init() -> void:
	add_theme_constant_override("separation", UiTheme.sp(8))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


## One season's value of a measure, or null when he did not play that season.
static func value_of(rw: Dictionary, key: String) -> Variant:
	if key == "ovr":
		return float(rw[key]) if rw.has(key) else null
	if key == "rating":
		return float(rw["rating"]) if rw.has("rating") else null
	if key == "games":
		return float(rw.get("games", 0.0))
	if not rw.has("games") or float(rw.get("games", 0.0)) <= 0.0:
		return null
	if key == "tackles":
		if rw.has("solo") or rw.has("ast"):
			return float(rw.get("solo", 0.0)) + float(rw.get("ast", 0.0))
		return float(rw.get("tackles", 0.0))
	return float(rw.get(key, 0.0))


## `season_rows` are in order. `key_labels` are the [key, label] pairs the player really has.
func setup(season_rows: Array, key_labels: Array) -> void:
	rows = season_rows
	_measures = [{"id": "ovr", "label": "Overall rating", "kind": "line"}, {"id": "rating", "label": "Average game rating", "kind": "line"}, {"id": "games", "label": "Games played", "kind": "bar"}]
	for kl in key_labels:
		_measures.append({"id": String(kl[0]), "label": String(kl[1]), "kind": "bar"})
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.sp(10))
	add_child(top)
	var lbl := UiTheme.label("Show", 14, "muted", false)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(lbl)
	_pick = OptionButton.new()
	for m in _measures:
		_pick.add_item(String(m["label"]))
	_pick.item_selected.connect(func(_i: int) -> void: _draw_chart())
	top.add_child(_pick)
	_total = CheckBox.new()
	_total.text = "Running career total"
	_total.toggled.connect(func(_b: bool) -> void: _draw_chart())
	top.add_child(_total)
	_chart = UiChart.new()
	_chart.custom_minimum_size = Vector2(420, 260)
	add_child(_chart)
	_draw_chart()


func _draw_chart() -> void:
	var m: Dictionary = _measures[_pick.selected]
	var id: String = String(m["id"])
	var counting: bool = String(m["kind"]) == "bar"
	var running: bool = _total.button_pressed and counting
	var labels: Array = []
	var vals: Array = []
	var acc: float = 0.0
	for r in rows:
		labels.append(String(r["label"]).replace(" (so far)", "*"))
		var v: Variant = value_of(r["row"], id)
		if v != null and running:
			acc += float(v)
			v = acc
		vals.append(v)
	_chart.kind = "line" if running else String(m["kind"])
	_chart.area = running
	_chart.value_format = "%.1f" if id == "rating" else "%d"
	_chart.set_data(labels, [{"name": String(m["label"]), "values": vals}])
	_total.visible = counting
