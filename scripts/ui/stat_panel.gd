class_name StatPanel
extends PanelContainer
## Compact player card: name, subtitle and one bar per stat.
## Stats used by the current matchup are highlighted gold.


var _tag: Label
var _name: Label
var _sub: Label
var _grid: GridContainer


func _init(tag: String = "") -> void:
	custom_minimum_size = Vector2(340, 0)
	theme_type_variation = &"CardSoft"
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTheme.sp(8))
	add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UiTheme.sp(2))
	margin.add_child(vb)

	_tag = Label.new()
	_tag.text = tag
	_tag.add_theme_font_size_override("font_size", UiTheme.fs(11))
	UiTheme.role(_tag, "muted")
	vb.add_child(_tag)

	_name = Label.new()
	_name.add_theme_font_size_override("font_size", UiTheme.fs(18))
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.custom_minimum_size.x = 10.0
	vb.add_child(_name)

	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", UiTheme.fs(12))
	UiTheme.role(_sub, "muted")
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size.x = 10.0
	vb.add_child(_sub)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", UiTheme.sp(8))
	_grid.add_theme_constant_override("v_separation", UiTheme.sp(1))
	vb.add_child(_grid)


func _clear_rows() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()


func clear(message: String) -> void:
	_clear_rows()
	_name.text = message
	_sub.text = ""


func show_player(p: Player, subtitle: String, highlight: Array) -> void:
	_clear_rows()
	_name.text = "#%d  %s" % [p.number, p.full_name]
	_sub.text = subtitle
	_add_row("Stamina", p.energy, "accent", _stamina_role(p.energy))
	for key in p.stats:
		_add_row(String(key).capitalize(), float(p.stats[key]), "accent" if highlight.has(key) else "muted", "text", highlight.has(key))


func _stamina_role(e: float) -> String:
	if e >= 70.0:
		return "good"
	if e >= 40.0:
		return "warn"
	return "bad"


func _add_row(label_text: String, value: float, label_color: String, bar_color: String, hot: bool = false) -> void:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", UiTheme.fs(12))
	UiTheme.role(lbl, label_color)
	lbl.custom_minimum_size = Vector2(110, 0)
	_grid.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = 99
	bar.value = minf(value, 99.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(130, 10)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if label_text == "Stamina":
		bar.theme_type_variation = &"BarGood" if bar_color == "good" else (&"BarWarn" if bar_color == "warn" else &"BarBad")
	_grid.add_child(bar)

	var val := Label.new()
	val.text = str(int(value))
	val.add_theme_font_size_override("font_size", UiTheme.fs(12))
	UiTheme.role(val, "accent" if hot else (bar_color if label_text == "Stamina" else "text"))
	_grid.add_child(val)
