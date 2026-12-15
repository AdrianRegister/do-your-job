class_name LeadersPanel
extends VBoxContainer
## The league leaders of the season, in the style of the player and team pages: an offense card and a defense card, each a grid
## of categories. Every category lists its top ten: the leader on a larger row (team badge, big number), then two to ten. When
## the user is not in a top ten but has a number, his rank shows under it. A click on a player emits `open_player`.
## Set `state` before adding to the tree.

signal open_player(id: String)

const MUTED := "muted"
const GOLD := "accent"
const TOP_N: int = 10

## [section, [[ledger key, title, unit, decimals]]]
const SECTIONS: Array = [
	["OFFENSE", [["pass_yds", "Passing yards", "yds", 0], ["pass_td", "Passing touchdowns", "TD", 0], ["rush_yds", "Rushing yards", "yds", 0],
		["rush_td", "Rushing touchdowns", "TD", 0], ["rec_yds", "Receiving yards", "yds", 0], ["rec", "Receptions", "rec", 0]]],
	["DEFENSE", [["tackles", "Tackles", "tkl", 0], ["sacks", "Sacks", "sacks", 1], ["tfl", "Tackles for loss", "TFL", 1],
		["def_ints", "Interceptions", "INT", 0], ["pd", "Passes defensed", "PD", 0], ["ff", "Forced fumbles", "FF", 0]]],
]

var state: CareerState


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiTheme.sp(12))
	var title := _label("LEAGUE LEADERS", 22)
	title.theme_type_variation = &"LabelTitle"
	add_child(title)
	add_child(_label("%d season, the top %d in each category. Click a player to open his page; you are highlighted (with your rank when you are further down)." % [int(state.season.get("year", 0)), TOP_N], 13, MUTED))
	for sec in SECTIONS:
		var card := UiTheme.card()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", UiTheme.sp(8))
		card.add_child(cv)
		cv.add_child(_head(String(sec[0])))
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", UiTheme.sp(12))
		grid.add_theme_constant_override("v_separation", UiTheme.sp(12))
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_child(grid)
		for cat in sec[1]:
			grid.add_child(_category(cat))


func _label(text: String, size: int = 14, color: String = "text", wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	UiTheme.role(l, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l


func _head(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"LabelSection"
	return l


func _fmt(v: float, decimals: int) -> String:
	return ("%.1f" % v) if decimals > 0 else str(roundi(v))


## One category: its title, the leader, then two to ten (and the user's rank when he is further down).
func _category(cat: Array) -> Control:
	var card := UiTheme.card("soft")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	v.add_child(_label(String(cat[1]), 15, GOLD, false))
	var all: Array = CareerAwards.leaders(state, String(cat[0]), 100000)
	if all.is_empty():
		v.add_child(_label("No numbers yet.", 13, MUTED))
		return card
	for i in mini(TOP_N, all.size()):
		v.add_child(_row(i + 1, all[i], cat, i == 0))
	var mine: int = -1
	for j in all.size():
		if String(all[j]["id"]) == state.user_player_id:
			mine = j
	if mine >= TOP_N:
		var sep := HSeparator.new()
		v.add_child(sep)
		v.add_child(_row(mine + 1, all[mine], cat, false))
	return card


## A clickable player row. The leader's row is taller: a team badge, the name over the team, the number large.
func _row(rank: int, e: Dictionary, cat: Array, leader: bool) -> Control:
	var p: PlayerRecord = state.players.get(String(e["id"]))
	var mine: bool = String(e["id"]) == state.user_player_id
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = "Open %s's page" % (p.name if p != null else "his")
	var acc: Color = UiTheme.col(GOLD)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(acc.r, acc.g, acc.b, 0.30) if mine else Color(0, 0, 0, 0)
	if mine:
		normal.border_color = acc
		normal.border_width_left = 4
	normal.set_corner_radius_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	var s3: Color = UiTheme.col("surface3")
	hover.bg_color = Color(acc.r, acc.g, acc.b, 0.42) if mine else s3
	for st in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, normal)
	for st2 in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st2, hover)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.sp(8))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	b.add_child(h)
	var team: String = p.team_id if p != null else ""
	var ros: TeamRoster = state.rosters.get(team) if team != "" else null
	var name_txt: String = p.name if p != null else String(e["id"])
	var pos_txt: String = DepthRules.detail_of(p) if p != null else ""
	var txt_role: String = GOLD if mine else "text"
	var rk := _label(str(rank), 13 if not leader else 18, MUTED if not leader else GOLD, false)
	rk.custom_minimum_size = Vector2(26, 0)
	rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rk.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(rk)
	if leader:
		h.add_child(_badge(team, ros, Vector2(52, 44), 15))
		var nv := VBoxContainer.new()
		nv.add_theme_constant_override("separation", 0)
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl := _label(name_txt, 16, txt_role, false)
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nv.add_child(nl)
		nv.add_child(_label("%s  ·  %s" % [pos_txt, ros.display_name() if ros != null else (team if team != "" else "No team")], 12, MUTED, false))
		h.add_child(nv)
		var vv := VBoxContainer.new()
		vv.add_theme_constant_override("separation", 0)
		vv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var big := _label(_fmt(float(e["value"]), int(cat[3])), 26, GOLD, false)
		big.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vv.add_child(big)
		var unit := _label(String(cat[2]).to_upper(), 11, MUTED, false)
		unit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vv.add_child(unit)
		h.add_child(vv)
		b.custom_minimum_size = Vector2(0, 64)
	else:
		h.add_child(_badge(team, ros, Vector2(44, 22), 11))
		var nl2 := _label(name_txt, 14, txt_role, false)
		nl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl2.clip_text = true
		nl2.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nl2.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(nl2)
		var pl := _label(pos_txt, 12, MUTED, false)
		pl.custom_minimum_size = Vector2(34, 0)
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(pl)
		var vl := _label(_fmt(float(e["value"]), int(cat[3])), 14, txt_role, false)
		vl.custom_minimum_size = Vector2(52, 0)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(vl)
		b.custom_minimum_size = Vector2(0, 30)
	for c in h.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var id: String = String(e["id"])
	b.pressed.connect(func() -> void: open_player.emit(id))
	return b


## The team abbreviation on its colours (a plain chip for a player without a team).
func _badge(team: String, ros: TeamRoster, sz: Vector2, font: int) -> Control:
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	var tcol: Color = Color(ros.color_hex) if ros != null else UiTheme.col("surface3")
	sb.bg_color = tcol
	sb.set_corner_radius_all(5)
	if ros != null:
		sb.border_color = Color(ros.alt_hex)
		sb.set_border_width_all(2)
	badge.add_theme_stylebox_override("panel", sb)
	badge.custom_minimum_size = sz
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := Label.new()
	l.text = team if team != "" else "FA"
	l.add_theme_font_size_override("font_size", UiTheme.fs(font))
	l.add_theme_color_override("font_color", Color.WHITE if tcol.get_luminance() < 0.55 else Color(0.08, 0.08, 0.1))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(l)
	return badge
