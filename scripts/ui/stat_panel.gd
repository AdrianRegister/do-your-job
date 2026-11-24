class_name StatPanel
extends PanelContainer
## Compact player card: name, subtitle and one bar per stat.
## Stats used by the current matchup are highlighted gold.

const HILITE := Color(1.0, 0.84, 0.3)
const DIM := Color(0.62, 0.68, 0.76)

var _tag: Label
var _name: Label
var _sub: Label
var _grid: GridContainer


func _init(tag: String = "") -> void:
	custom_minimum_size = Vector2(340, 0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	margin.add_child(vb)

	_tag = Label.new()
	_tag.text = tag
	_tag.add_theme_font_size_override("font_size", 11)
	_tag.add_theme_color_override("font_color", DIM)
	vb.add_child(_tag)

	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 18)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.custom_minimum_size.x = 10.0
	vb.add_child(_name)

	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", 12)
	_sub.add_theme_color_override("font_color", DIM)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size.x = 10.0
	vb.add_child(_sub)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 1)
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
	_add_row("Stamina", p.energy, Color(0.55, 0.8, 1.0), _stamina_color(p.energy))
	for key in p.stats:
		_add_row(String(key).capitalize(), float(p.stats[key]), HILITE if highlight.has(key) else DIM, Color.WHITE, highlight.has(key))


func _stamina_color(e: float) -> Color:
	if e >= 70.0:
		return Color(0.45, 0.9, 0.5)
	if e >= 40.0:
		return Color(0.95, 0.8, 0.3)
	return Color(1.0, 0.4, 0.4)


func _add_row(label_text: String, value: float, label_color: Color, bar_color: Color, hot: bool = false) -> void:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", label_color)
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
		bar.modulate = bar_color
	_grid.add_child(bar)

	var val := Label.new()
	val.text = str(int(value))
	val.add_theme_font_size_override("font_size", 12)
	val.add_theme_color_override("font_color", HILITE if hot else (bar_color if label_text == "Stamina" else Color.WHITE))
	_grid.add_child(val)
