class_name RecapSummary
extends VBoxContainer
## The game recap's summary, in the style of the player and team pages: the final score between the two team badges, then your
## game (the overall grade, the part grades, and your numbers grouped by what they are about) beside the team stats (grouped, each
## a two-sided comparison). Set the fields before adding to the tree. The rows come from the role (recap_rows), the returner's
## numbers and StatTracker.team_rows, unchanged: this only arranges them.

const MUTED := "muted"
const GOLD := "accent"

var user_team: Team
var opp_team: Team
var score: Dictionary = {}
var role: PlayerRole
var head: String = ""                 # "Middle Linebacker  #13 Name"
var grade: float = -1.0
var grade_word: String = ""
var no_grade_note: String = "You did not take a snap."   # shown under "-" when there is no grade
var role_rows: Array = []             # [label, value]
var st_rows: Array = []               # the returner / gunner rows ([] when none)
var team_rows: Array = []             # [label, user value, opp value]

## The order the player's groups are shown in (groups with no rows are left out).
const PLAYER_ORDER: Array = ["PLAYING TIME", "PASS RUSH", "COVERAGE", "RUN DEFENSE AND TACKLING", "RUSHING", "RECEIVING", "BLOCKING",
	"KICKING", "PUNTING", "SNAPPING", "SPECIAL TEAMS", "DISCIPLINE", "DECISIONS", "TEAM WHILE YOU PLAYED", "IMPACT ON THE GAME", "OTHER"]
const TEAM_GROUPS: Array = [["SCORING AND VOLUME", ["Points", "Total yards", "Plays", "First downs", "3rd down conversions", "4th down conversions", "Explosive plays (run 10+, pass 20+)"]],
	["MOVING THE BALL", ["Rushing", "QB scrambles", "Passing", "EPA per play (pass / rush / all)", "Success rate (pass / rush / all)"]],
	["PROTECTION", ["OL pass protection", "Sacks taken"]],
	["TURNOVERS AND MISTAKES", ["Interceptions thrown", "Fumbles lost", "Penalties", "Pass interference (DPI / OPI)"]]]
const LOWER_BETTER: Array = ["Sacks taken", "Interceptions thrown", "Fumbles lost", "Penalties", "Pass interference (DPI / OPI)"]


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiTheme.sp(12))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiTheme.sp(14))
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(cols)
	_player_card(cols)
	_team_card(cols)


# ------------------------------------------------------------------------------------------------------------ small parts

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


func _card(parent: Control, title: String, ratio: float, kind: String = "card") -> VBoxContainer:
	var c := UiTheme.card(kind)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	c.size_flags_stretch_ratio = ratio
	parent.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiTheme.sp(8))
	c.add_child(v)
	if title != "":
		v.add_child(_head(title))
	return v


func _tinted(role_name: String, alpha: float, left_border: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	var c: Color = UiTheme.col(role_name)
	sb.bg_color = Color(c.r, c.g, c.b, alpha)
	if left_border:
		sb.border_color = c
		sb.border_width_left = 4
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	return p


static func grade_role(g: float) -> String:
	if g < 0.0:
		return MUTED
	return "good" if g >= 70.0 else ("bad" if g < 50.0 else GOLD)


## The team's abbreviation on its colours for this game.
static func badge(t: Team, sz: Vector2, font: int) -> Control:
	var b := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = t.color
	sb.set_corner_radius_all(10)
	sb.border_color = t.alt_color if t.alt_color != t.color else t.color.darkened(0.3)
	sb.set_border_width_all(3)
	b.add_theme_stylebox_override("panel", sb)
	b.custom_minimum_size = sz
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := Label.new()
	l.text = t.id
	l.add_theme_font_size_override("font_size", UiTheme.fs(font))
	l.add_theme_color_override("font_color", Color.WHITE if t.color.get_luminance() < 0.55 else Color(0.08, 0.08, 0.1))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l)
	return b


## The header strip of the recap: the two badges, the names, the final score and the result.
static func header(user: Team, opp: Team, sc: Dictionary) -> Control:
	var u: int = int(sc[user.id])
	var o: int = int(sc[opp.id])
	var verdict: String = "WIN" if u > o else ("LOSS" if o > u else "TIE")
	var vrole: String = "good" if u > o else ("bad" if o > u else GOLD)
	var hero := UiTheme.card()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.sp(18))
	hero.add_child(h)
	for side in [[user, true], [opp, false]]:
		var t: Team = side[0]
		var left: bool = side[1]
		var names := VBoxContainer.new()
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		names.add_theme_constant_override("separation", 0)
		var nm := Label.new()
		nm.text = t.nickname.to_upper()
		nm.theme_type_variation = &"LabelTitle"
		nm.add_theme_font_size_override("font_size", UiTheme.fs(26))
		var city := Label.new()
		city.text = t.city + ("  ·  you" if left else "")
		city.add_theme_font_size_override("font_size", UiTheme.fs(14))
		UiTheme.role(city, MUTED)
		for l in [nm, city]:
			(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if left else HORIZONTAL_ALIGNMENT_LEFT
			names.add_child(l)
		if left:
			h.add_child(names)
			h.add_child(badge(t, Vector2(104, 92), 32))
			# the score in the middle
			var mid := VBoxContainer.new()
			mid.add_theme_constant_override("separation", UiTheme.sp(2))
			mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var cap := Label.new()
			cap.text = "FINAL"
			cap.add_theme_font_size_override("font_size", UiTheme.fs(12))
			UiTheme.role(cap, MUTED)
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			mid.add_child(cap)
			var s := Label.new()
			s.text = "%d  –  %d" % [u, o]
			s.add_theme_font_size_override("font_size", UiTheme.fs(44))
			UiTheme.role(s, "text")
			s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			mid.add_child(s)
			var pill := PanelContainer.new()
			var psb := StyleBoxFlat.new()
			var pc: Color = UiTheme.col(vrole)
			psb.bg_color = Color(pc.r, pc.g, pc.b, 0.25)
			psb.border_color = pc
			psb.set_border_width_all(1)
			psb.set_corner_radius_all(6)
			psb.content_margin_left = 14
			psb.content_margin_right = 14
			psb.content_margin_top = 2
			psb.content_margin_bottom = 2
			pill.add_theme_stylebox_override("panel", psb)
			pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			var pl := Label.new()
			pl.text = verdict
			pl.add_theme_font_size_override("font_size", UiTheme.fs(15))
			UiTheme.role(pl, vrole)
			pill.add_child(pl)
			mid.add_child(pill)
			h.add_child(mid)
		else:
			h.add_child(badge(t, Vector2(104, 92), 32))
			h.add_child(names)
	return hero


# ------------------------------------------------------------------------------------------------------------ your game

func _side() -> String:
	if role is DefensiveLinemanRole or role is LinebackerRole or role is CornerbackRole or role is NickelRole or role is SafetyRole:
		return "defense"
	if role is OffensiveLinemanRole or role is RunningBackRole or role is WideReceiverRole or role is TightEndRole:
		return "offense"
	if role is PunterRole:
		return "PUNTING"
	if role is LongSnapperRole:
		return "SNAPPING"
	return "KICKING"


## The group a row of your numbers belongs to, from its label (the same labels every role writes).
func group_of(label: String, side: String) -> String:
	var l: String = label.to_lower()
	if l.contains("grade"):
		return "GRADES"
	if l.begins_with("snaps played") or l.begins_with("snaps on the bench") or l.contains("stamina") or l == "snaps" or l == "kicks taken":
		return "PLAYING TIME"
	if l.contains("while on field"):
		return "TEAM WHILE YOU PLAYED"
	if l.contains("momentum") or l.contains("from your") or l.contains("rattled"):
		return "IMPACT ON THE GAME"
	if l.contains("choices used") or l.contains("read") or l.contains("calls") or l.contains("best chosen") or l.contains("best route"):
		return "DECISIONS"
	if l.contains("penalt") or l.contains("flags"):
		return "DISCIPLINE"
	if side == "defense":
		if l.contains("pressure") or l.contains("sack") or l.contains("dominant") or l.contains("free chase") or l.contains("blitz"):
			return "PASS RUSH"
		if l.contains("coverage") or l.contains("completion") or l.contains("allowed") or l.contains("passes defended") or l.contains("incomplete") \
				or l.contains("deep-help") or l.contains("interference"):
			return "COVERAGE"
		return "RUN DEFENSE AND TACKLING"
	if side == "offense":
		if l.contains("block") or l.contains("pancake") or l.contains("pickup") or l.contains("allowed") or l.contains("kept in"):
			return "BLOCKING"
		if l.contains("after the catch") or l.contains("target") or l.contains("catch") or l.contains("route"):
			return "RECEIVING"
		if l.contains("carr") or l.contains("rush") or l.contains("tackler") or l.contains("second-level") or l.contains("runs") \
				or l.contains("broken tackles") or l.contains("tackles for loss") or l.contains("fumble") or l.contains("first downs"):
			return "RUSHING"
		if l.contains("receiving"):
			return "RECEIVING"
		return "OTHER"
	return side


func _player_card(parent: HBoxContainer) -> void:
	var v := _card(parent, "YOUR GAME", 1.4)
	v.add_child(_label(head, 22, "text"))
	# the overall grade, then the part grades beside it
	var gr := HBoxContainer.new()
	gr.add_theme_constant_override("separation", UiTheme.sp(10))
	v.add_child(gr)
	var big := _tinted(grade_role(grade), 0.20, true)
	big.custom_minimum_size = Vector2(150, 0)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 0)
	big.add_child(bv)
	bv.add_child(_label("OVERALL GRADE", 11, MUTED, false))
	bv.add_child(_label(str(roundi(grade)) if grade >= 0.0 else "-", 36, grade_role(grade), false))
	bv.add_child(_label(grade_word if grade >= 0.0 else no_grade_note, 13, MUTED))
	gr.add_child(big)
	var groups: Dictionary = {}
	var side: String = _side()
	for r in role_rows:
		var g: String = group_of(String(r[0]), side)
		if not groups.has(g):
			groups[g] = []
		(groups[g] as Array).append(r)
	if groups.has("GRADES"):
		var gg := GridContainer.new()
		gg.columns = 3
		gg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gg.add_theme_constant_override("h_separation", UiTheme.sp(8))
		gg.add_theme_constant_override("v_separation", UiTheme.sp(8))
		gr.add_child(gg)
		for r2 in groups["GRADES"]:
			var txt: String = String(r2[1])
			var num: float = float(txt.split(" ")[0]) if txt != "n/a" else -1.0
			var p := _tinted(grade_role(num), 0.14)
			p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var pv := VBoxContainer.new()
			pv.add_theme_constant_override("separation", 0)
			p.add_child(pv)
			pv.add_child(_label(String(r2[0]).to_upper(), 11, MUTED, false))
			var word: String = txt.substr(txt.find("(")).trim_prefix("(").trim_suffix(")") if txt.contains("(") else ""
			pv.add_child(_label(("%d" % roundi(num)) if num >= 0.0 else "n/a", 24, grade_role(num), false))
			if word != "":
				pv.add_child(_label(word, 12, MUTED, false))
			gg.add_child(p)
	if not st_rows.is_empty():
		groups["SPECIAL TEAMS"] = st_rows
	# the groups, two to a row
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", UiTheme.sp(10))
	grid.add_theme_constant_override("v_separation", UiTheme.sp(10))
	v.add_child(grid)
	for gname in PLAYER_ORDER:
		if groups.has(gname):
			grid.add_child(_group_box(String(gname), groups[gname]))
	for gname2 in groups:
		if gname2 != "GRADES" and not PLAYER_ORDER.has(gname2):
			grid.add_child(_group_box(String(gname2), groups[gname2]))


## One group of your numbers: a small card, label on the left, value on the right (both wrap).
func _group_box(title: String, rows: Array) -> Control:
	var card := UiTheme.card("soft")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiTheme.sp(4))
	card.add_child(v)
	v.add_child(_label(title, 13, GOLD, false))
	for r in rows:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", UiTheme.sp(10))
		var k := _label(String(r[0]), 14, MUTED)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		k.size_flags_stretch_ratio = 1.1
		k.custom_minimum_size = Vector2(120, 0)
		h.add_child(k)
		# a value with a note in brackets ("0   (NFL: best 1-2 a game)"): the number, and the note small under it
		var txt: String = String(r[1])
		var note: String = ""
		var cut: int = txt.find("  (")
		if cut > 0 and txt.ends_with(")"):
			note = txt.substr(cut).strip_edges().trim_prefix("(").trim_suffix(")")
			txt = txt.substr(0, cut).strip_edges()
		var vv := VBoxContainer.new()
		vv.add_theme_constant_override("separation", 0)
		vv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vv.custom_minimum_size = Vector2(90, 0)
		var val := _label(txt, 14, "text")
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vv.add_child(val)
		if note != "":
			var nl := _label(note, 11, MUTED)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			vv.add_child(nl)
		h.add_child(vv)
		v.add_child(h)
	return card


# ------------------------------------------------------------------------------------------------------------ team stats

func _team_card(parent: HBoxContainer) -> void:
	var v := _card(parent, "TEAM STATS", 1.0)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", UiTheme.sp(8))
	v.add_child(hh)
	hh.add_child(badge(user_team, Vector2(54, 34), 14))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(sp)
	hh.add_child(badge(opp_team, Vector2(54, 34), 14))
	var by_label: Dictionary = {}
	for r in team_rows:
		by_label[String(r[0])] = r
	var used: Dictionary = {}
	for grp in TEAM_GROUPS:
		var rows: Array = []
		for lbl in grp[1]:
			if by_label.has(lbl):
				rows.append(by_label[lbl])
				used[lbl] = true
		if not rows.is_empty():
			_team_group(v, String(grp[0]), rows)
	var rest: Array = []
	for r2 in team_rows:
		if not used.has(String(r2[0])):
			rest.append(r2)
	if not rest.is_empty():
		_team_group(v, "OTHER", rest)


func _team_group(v: VBoxContainer, title: String, rows: Array) -> void:
	v.add_child(_label(title, 13, GOLD, false))
	for r in rows:
		v.add_child(_compare_row(String(r[0]), String(r[1]), String(r[2])))


## The number a team row is compared on (yards for rushing, scrambles and passing, the first number otherwise; EPA: the all-plays value).
static func compare_value(label: String, text: String) -> float:
	if label.begins_with("EPA"):
		var parts: PackedStringArray = text.split("/")
		return float(parts[parts.size() - 1].strip_edges()) if parts.size() > 0 else 0.0
	if label.begins_with("Success rate"):      # compared on the overall rate (the last part, "45%"), -1 = no plays
		var last: String = text.get_slice("/", text.get_slice_count("/") - 1).strip_edges()
		return -1.0 if last == "-" or last.is_empty() else last.trim_suffix("%").to_float()
	if label.ends_with("pass protection") or label.ends_with("down conversions") or label.begins_with("Explosive plays"):      # compared on the rate (the % in brackets; lower is better for pressure), -1 = no snaps / attempts
		var pm := RegEx.new()
		pm.compile("\\((\\d+(\\.\\d+)?)%\\)")
		var hit: RegExMatch = pm.search(text)
		return float(hit.get_string(1)) if hit != null else -1.0
	var re := RegEx.new()
	re.compile("(?<!\\d)-?\\d+(\\.\\d+)?")      # a minus after a digit is a separator ("12-80"), otherwise a sign ("-3")
	var nums: Array = []
	for m in re.search_all(text):
		nums.append(float(m.get_string()))
	if nums.is_empty():
		return 0.0
	if (label == "Rushing" or label == "QB scrambles") and nums.size() > 1:      # (scrambles: "3 for 24 yds", on the yards)
		return float(nums[1])
	if label.begins_with("Pass interference") and nums.size() > 2:      # "2 for 37 yds / 1": every flag, DPI and OPI
		return float(nums[0]) + float(nums[2])
	if label == "Passing" and nums.size() > 2:
		return float(nums[2])
	return float(nums[0])


## One team stat: the label over the two values, a bar between them showing each side's share (not for EPA, which can be
## negative). The better side's value is green.
func _compare_row(label: String, a: String, b: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	var top := HBoxContainer.new()
	box.add_child(top)
	var va: float = compare_value(label, a)
	var vb: float = compare_value(label, b)
	var lower: bool = LOWER_BETTER.has(label) or label.ends_with("pass protection")
	var a_wins: bool = (va < vb) if lower else (va > vb)
	var b_wins: bool = (vb < va) if lower else (vb > va)
	if va < 0.0 or vb < 0.0:      # a side with no value ("-": no pass-pro snaps) is not compared
		a_wins = false
		b_wins = false
	var al := _label(a, 15, "good" if a_wins else "text", false)
	al.custom_minimum_size = Vector2(120, 0)
	top.add_child(al)
	var cl := _label(label, 12, MUTED, true)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(cl)
	var bl := _label(b, 15, "good" if b_wins else "text", false)
	bl.custom_minimum_size = Vector2(120, 0)
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(bl)
	if not label.begins_with("EPA") and not label.ends_with("pass protection"):
		var bar := ShareBar.new()
		bar.left = maxf(va, 0.0)
		bar.right = maxf(vb, 0.0)
		box.add_child(bar)
	return box


## Two shares of one bar: yours from the left in the accent colour, theirs from the right in grey.
class ShareBar extends Control:
	var left: float = 0.0
	var right: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 8)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var tot: float = left + right
		var share: float = 0.5 if tot <= 0.0 else left / tot
		var w: float = size.x
		var h: float = 6.0
		var y: float = (size.y - h) / 2.0
		var gap: float = 3.0
		var lw: float = maxf(0.0, w * share - gap / 2.0)
		draw_rect(Rect2(0, y, lw, h), UiTheme.col("accent") if tot > 0.0 else UiTheme.col("surface3"))
		draw_rect(Rect2(lw + gap, y, maxf(0.0, w - lw - gap), h), UiTheme.col("faint") if tot > 0.0 else UiTheme.col("surface3"))
