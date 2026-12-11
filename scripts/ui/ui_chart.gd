class_name UiChart
extends Control
## A small themed chart for stats over time: lines (with dots and an optional soft area), grouped bars, and a hover read-out.
## Drawn by hand so it follows the light/dark theme and the game's fonts, with nothing to install.
##   var c := UiChart.new(); c.kind = "line"; c.set_data(["2026", "2027"], [{"name": "Overall", "values": [61, 64]}])
## Values may hold null (a season he did not play): the line breaks there. `labels` are the x categories (seasons).

const PAD_L := 56.0
const PAD_R := 20.0
const PAD_T := 18.0
const PAD_B := 40.0

var kind: String = "line"            # "line" | "bar"
var area: bool = false               # a soft fill under the first line
var zero_based: bool = false         # bars always start at 0; lines may start higher
var value_format: String = "%d"      # the format of tick labels and the read-out
var labels: Array = []
var series: Array = []               # [{name, values: Array of float|null, color: int (optional)}]
var empty_text: String = "No data yet"
var _hover: int = -1
var _y_lo: float = 0.0
var _y_hi: float = 1.0


func _init() -> void:
	custom_minimum_size = Vector2(320, 240)
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func set_data(new_labels: Array, new_series: Array) -> void:
	labels = new_labels
	series = new_series
	_hover = -1
	_scale()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover = -1
		queue_redraw()


## Nice axis: about five ticks on round numbers.
static func nice_range(lo: float, hi: float, ticks: int = 5) -> Array:
	if hi - lo < 0.0001:
		hi = lo + 1.0
	var span: float = hi - lo
	var raw: float = span / float(maxi(1, ticks - 1))
	var mag: float = pow(10.0, floor(log(raw) / log(10.0)))
	var norm: float = raw / mag
	var step: float = (1.0 if norm <= 1.0 else (2.0 if norm <= 2.0 else (5.0 if norm <= 5.0 else 10.0))) * mag
	return [floor(lo / step) * step, ceil(hi / step) * step, step]


func _scale() -> void:
	var lo: float = INF
	var hi: float = -INF
	for s in series:
		for v in s["values"]:
			if v != null:
				lo = minf(lo, float(v))
				hi = maxf(hi, float(v))
	if lo == INF:
		_y_lo = 0.0
		_y_hi = 1.0
		return
	if zero_based or kind == "bar":
		lo = minf(lo, 0.0)
	else:
		var pad: float = maxf((hi - lo) * 0.12, 1.0)
		lo -= pad
		hi += pad
	var r: Array = nice_range(lo, hi)
	_y_lo = float(r[0])
	_y_hi = float(r[1])


func _plot() -> Rect2:
	return Rect2(PAD_L, PAD_T, maxf(10.0, size.x - PAD_L - PAD_R), maxf(10.0, size.y - PAD_T - PAD_B))


func _x_at(i: int, plot: Rect2) -> float:
	var n: int = labels.size()
	if kind == "bar":
		return plot.position.x + plot.size.x * (float(i) + 0.5) / float(maxi(1, n))
	if n <= 1:
		return plot.position.x + plot.size.x * 0.5
	return plot.position.x + plot.size.x * float(i) / float(n - 1)


func _y_at(v: float, plot: Rect2) -> float:
	return plot.position.y + plot.size.y * (1.0 - (v - _y_lo) / maxf(0.0001, _y_hi - _y_lo))


func _font() -> Font:
	return get_theme_default_font()


func _draw() -> void:
	var plot: Rect2 = _plot()
	var font: Font = _font()
	var txt: Color = UiTheme.col("muted")
	var grid: Color = UiTheme.col("border")
	if series.is_empty() or labels.is_empty():
		draw_string(font, Vector2(0, size.y * 0.5), empty_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, UiTheme.col("faint"))
		return
	# ---- grid and y ticks
	var step: float = nice_range(_y_lo, _y_hi)[2]
	var v: float = _y_lo
	var guard: int = 0
	while v <= _y_hi + step * 0.001 and guard < 20:
		guard += 1
		var y: float = _y_at(v, plot)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), grid, 1.0)
		draw_string(font, Vector2(0, y + 6.0), value_format % v, HORIZONTAL_ALIGNMENT_RIGHT, PAD_L - 12.0, 14, txt)
		v += step
	# ---- x labels (thinned when there are many)
	var every: int = maxi(1, int(ceil(float(labels.size()) / maxf(1.0, plot.size.x / 64.0))))
	for i in labels.size():
		if i % every == 0 or i == labels.size() - 1:
			var x: float = _x_at(i, plot)
			draw_string(font, Vector2(x - 40.0, size.y - 12.0), String(labels[i]), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 14, txt)
	# ---- hover guide
	if _hover >= 0 and _hover < labels.size():
		var hx: float = _x_at(_hover, plot)
		if kind == "bar":
			var bw: float = plot.size.x / float(maxi(1, labels.size()))
			draw_rect(Rect2(hx - bw / 2.0, plot.position.y, bw, plot.size.y), UiTheme.col("primary_soft"), true)
		else:
			draw_line(Vector2(hx, plot.position.y), Vector2(hx, plot.end.y), UiTheme.col("line"), 1.5)
	# ---- the data
	if kind == "bar":
		_draw_bars(plot)
	else:
		_draw_lines(plot)
	_draw_legend_and_tip(plot, font)


func _draw_lines(plot: Rect2) -> void:
	for si in series.size():
		var s: Dictionary = series[si]
		var color: Color = UiTheme.series(int(s.get("color", si)))
		var run: PackedVector2Array = PackedVector2Array()
		var runs: Array = []
		for i in (s["values"] as Array).size():
			var val: Variant = s["values"][i]
			if val == null:
				if run.size() > 0:
					runs.append(run)
					run = PackedVector2Array()
				continue
			run.append(Vector2(_x_at(i, plot), _y_at(float(val), plot)))
		if run.size() > 0:
			runs.append(run)
		for r in runs:
			var pts: PackedVector2Array = r
			if area and si == 0 and pts.size() > 1:
				var poly: PackedVector2Array = pts.duplicate()
				poly.append(Vector2(pts[pts.size() - 1].x, plot.end.y))
				poly.append(Vector2(pts[0].x, plot.end.y))
				var fill: Color = color
				fill.a = 0.14
				draw_colored_polygon(poly, fill)
			if pts.size() > 1:
				draw_polyline(pts, color, 3.0, true)
			for p in pts:
				draw_circle(p, 5.0, UiTheme.col("surface"))
				draw_circle(p, 3.6, color)


func _draw_bars(plot: Rect2) -> void:
	var n: int = labels.size()
	var groups: int = series.size()
	var slot: float = plot.size.x / float(maxi(1, n))
	var bw: float = minf(46.0, slot * 0.78 / float(maxi(1, groups)))
	var zero_y: float = _y_at(clampf(0.0, _y_lo, _y_hi), plot)
	for si in groups:
		var s: Dictionary = series[si]
		var color: Color = UiTheme.series(int(s.get("color", si)))
		for i in n:
			var val: Variant = s["values"][i] if i < (s["values"] as Array).size() else null
			if val == null:
				continue
			var cx: float = _x_at(i, plot) + (float(si) - float(groups - 1) / 2.0) * (bw + 3.0)
			var y: float = _y_at(float(val), plot)
			var top: float = minf(y, zero_y)
			var h: float = maxf(2.0, absf(zero_y - y))
			var sb := StyleBoxFlat.new()
			sb.bg_color = color
			sb.corner_radius_top_left = 6
			sb.corner_radius_top_right = 6
			sb.anti_aliasing = true
			draw_style_box(sb, Rect2(cx - bw / 2.0, top, bw, h))


func _draw_legend_and_tip(plot: Rect2, font: Font) -> void:
	# legend, top right of the plot
	if series.size() > 1:
		var x: float = plot.end.x
		for si in range(series.size() - 1, -1, -1):
			var name: String = String(series[si]["name"])
			var w: float = font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			x -= w
			draw_string(font, Vector2(x, plot.position.y + 14.0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.col("text"))
			x -= 16.0
			draw_circle(Vector2(x + 5.0, plot.position.y + 9.0), 5.0, UiTheme.series(int(series[si].get("color", si))))
			x -= 18.0
	# read-out for the hovered category
	if _hover < 0 or _hover >= labels.size():
		return
	var lines: Array = [String(labels[_hover])]
	var colors: Array = [UiTheme.col("muted")]
	for si in series.size():
		var vals: Array = series[si]["values"]
		var val: Variant = vals[_hover] if _hover < vals.size() else null
		var shown: String = "-" if val == null else (value_format % float(val))
		lines.append(("%s  %s" % [String(series[si]["name"]), shown]) if series.size() > 1 else shown)
		colors.append(UiTheme.series(int(series[si].get("color", si))))
	var w2: float = 0.0
	for ln in lines:
		w2 = maxf(w2, font.get_string_size(String(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x)
	var box := Rect2(0, 0, w2 + 28.0, 14.0 + 24.0 * lines.size())
	var hx: float = _x_at(_hover, plot)
	box.position = Vector2(hx + 14.0, plot.position.y + 24.0)
	if box.end.x > size.x - 4.0:
		box.position.x = hx - 14.0 - box.size.x
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTheme.col("surface")
	sb.border_color = UiTheme.col("border")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.shadow_color = UiTheme.col("shadow")
	sb.shadow_size = 6
	draw_style_box(sb, box)
	for i in lines.size():
		draw_string(font, box.position + Vector2(14.0, 25.0 + 24.0 * i), String(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, colors[i])


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not labels.is_empty():
		var plot: Rect2 = _plot()
		var best: int = -1
		var best_d: float = INF
		for i in labels.size():
			var d: float = absf(_x_at(i, plot) - (event as InputEventMouseMotion).position.x)
			if d < best_d:
				best_d = d
				best = i
		if best != _hover:
			_hover = best
			queue_redraw()


