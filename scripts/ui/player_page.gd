class_name PlayerPageScreen
extends Control
## One player's page: who he is, his status and contract, his ratings, his accolades, his season-by-season stats (the current season
## live), his career totals, the Hall of Fame score and his history. Opened by clicking a row of the player stats table. Set `state`
## and `player_id` before adding it to the tree. Signal `closed` goes back to the table.

signal closed

const MUTED := "muted"
const GOLD := "accent"
const GREEN := "good"

## Stat keys in the order they are shown, with their column labels.
const KEY_LABELS: Array = [["pass_att", "ATT"], ["pass_cmp", "CMP"], ["pass_yds", "PASS YDS"], ["pass_td", "PASS TD"], ["ints", "INT"],
	["rush_att", "CAR"], ["rush_yds", "RUSH YDS"], ["rush_td", "RUSH TD"], ["scrambles", "SCR"], ["tgt", "TGT"], ["rec", "REC"], ["rec_yds", "REC YDS"], ["rec_td", "REC TD"], ["drops", "DROP"], ["fum", "FUM"], ["fum_lost", "FUM LOST"],
	["tackles", "TKL"], ["tfl", "TFL"], ["sacks", "SACK"], ["pd", "PD"], ["def_ints", "INT"], ["ff", "FF"], ["fr", "FR"], ["pressures", "PRESS"],
	["cov_tgt", "COV TGT"], ["cov_rec", "COV REC"], ["cov_yds", "COV YDS"], ["pressures_allowed", "PRESS ALLOWED"],
	["fgm", "FGM"], ["fga", "FGA"], ["fgm_50", "50+ M"], ["fga_50", "50+ A"], ["xpm", "XPM"], ["xpa", "XPA"], ["ko", "KO"], ["ko_tb", "KO TB"],
	["punts", "PUNTS"], ["punt_yds", "PUNT YDS"], ["punt_net", "NET YDS"], ["punt_in20", "IN 20"], ["punt_tb", "PUNT TB"], ["punt_blocked", "BLK"],
	["kr", "KR"], ["kr_yds", "KR YDS"], ["kr_td", "KR TD"], ["pr", "PR"], ["pr_yds", "PR YDS"], ["pr_fc", "FC"], ["fumbles", "RET FUM"],
	["gun_reps", "GUN REPS"], ["gun_wins", "GUN WINS"], ["downs", "DOWNED"], ["st_tackles", "ST TKL"],
	["pen", "PEN"], ["pen_yds", "PEN YDS"], ["dpi", "DPI"], ["opi", "OPI"]]

var state: CareerState
var player_id: String = ""
var back_text: String = "Back to the table"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiTheme.background())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTheme.sp(22))
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", UiTheme.sp(10))
	scroll.add_child(root)
	_build(root)


func _label(text: String, size: int = 14, color: String = "text", wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	UiTheme.role(l, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l


## Where he stands with the Hall of Fame voters.
func _hof_text(rec: PlayerRecord, inducted: bool, hof: Dictionary) -> String:
	var book: Dictionary = HallOfFame.ballot_book(state)
	if inducted:
		for e in (state.hall["inducted"] as Array):
			if String(e["id"]) == player_id:
				return "Inducted into the Hall of Fame in %d with %d%% of the vote (year %d on the ballot)." % [int(e["year"]), roundi(100.0 * float(e.get("share", 0.0))), int(e.get("years", 1))]
	var txt: String = "Score %s: %s (a first ballot would give about %d%% of the votes, %d%% elects)." % [str(hof["score"]), String(hof["verdict"]), roundi(100.0 * float(hof["share"])), roundi(100.0 * float(HallOfFame.cfg()["elect_share"]))]
	if rec.status == "retired" and book.has(player_id):
		var b: Dictionary = book[player_id]
		if bool(b.get("dropped", false)):
			return txt + "  He fell off the ballot after %d years (last vote %d%%)." % [int(b.get("years", 0)), roundi(100.0 * float(b.get("share", 0.0)))]
		return txt + "  On the ballot: year %d, last vote %d%%." % [int(b.get("years", 0)), roundi(100.0 * float(b.get("share", 0.0)))]
	if rec.status != "retired":
		return txt + "  Retired players are on the ballot from five seasons after they retire."
	if rec.id != state.user_player_id and rec.retired_season > 0:
		return txt + "  Eligible for the ballot in %d." % (rec.retired_season + int(HallOfFame.cfg()["ballot_after_seasons"]))
	return txt


func _head(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"LabelSection"
	return l


## A card with a small title; returns the box to fill.
func _card(parent: Control, title: String, kind: String = "card") -> VBoxContainer:
	var c := UiTheme.card(kind)
	parent.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiTheme.sp(6))
	c.add_child(v)
	if title != "":
		v.add_child(_head(title))
	return v


## A dashboard: a header strip (number badge, name, status), a row of tiles (key facts, the coaches' read, a ratings radar,
## overall by season), then overview / ratings / role columns, the season table and the honours.
func _build(root: VBoxContainer) -> void:
	var rec: PlayerRecord = state.players[player_id]
	var is_user: bool = player_id == state.user_player_id
	var roster: TeamRoster = state.rosters.get(rec.team_id) if rec.team_id != "" else null
	_header(root, rec, is_user, roster)
	# ---- the tile row
	var tiles := _row(root)
	_facts_tile(tiles, rec, is_user)
	_coach_tile(tiles, rec)
	var prog_v := _tile(tiles, "OVERALL BY SEASON", 1.1)
	var o_labels: Array = []
	var o_vals: Array = []
	var yrs: Array = rec.career_stats.keys()
	yrs.sort()
	for y in yrs:
		o_labels.append(String(y))
		o_vals.append(float((rec.career_stats[y] as Dictionary).get("ovr", 0)))
	if rec.status != "retired":
		o_labels.append("Now")
		o_vals.append(float(roundi(CareerProgression.overall(rec))))
	if o_vals.size() < 2:
		# one point is not a line yet
		prog_v.add_child(_label(str(roundi(CareerProgression.overall(rec))), 40, GOLD, false))
		prog_v.add_child(_label("The chart starts after his first full season.", 13, MUTED))
	else:
		var oc := UiChart.new()
		oc.custom_minimum_size = Vector2(220, 190)
		oc.area = true
		oc.set_data(o_labels, [{"name": "Overall", "values": o_vals}])
		prog_v.add_child(oc)
	# ---- overview, ratings, role
	var mid := _row(root)
	_overview_col(mid, rec, is_user)
	_ratings_col(mid, rec)
	_role_col(mid, rec, is_user, roster)
	# ---- the season table, then the stat-by-stat progression
	var sv := _card(root, "SEASON STATS")
	_seasons_table(sv, rec)
	var rows: Array = season_rows(rec)
	if rows.size() >= 2:
		var pv := _card(root, "PROGRESSION BY STAT")
		var sp2 := StatProgress.new()
		sp2.setup(rows, stat_keys(rows, rec.position))
		pv.add_child(sp2)
	# ---- honours and history
	var bottom := _row(root)
	_honours(bottom, rec)


# ------------------------------------------------------------------------------------------------------------ layout bits

func _row(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.sp(12))
	parent.add_child(h)
	return h


## A card in a row that shares the width by `ratio`; returns the box to fill.
func _tile(row: HBoxContainer, title: String, ratio: float) -> VBoxContainer:
	var v := _card(row, title)
	var c: Control = v.get_parent()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = ratio
	return v


## A small muted caption over a value (the facts tile).
func _fact(grid: GridContainer, caption: String, value: String, role: String = "text") -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_label(caption.to_upper(), 11, MUTED, false))
	v.add_child(_label(value, 15, role))
	grid.add_child(v)


func _stat_name(k: String) -> String:
	return k.replace("_", " ").capitalize()


## A panel with a flat tint (rating rows, the strengths / weaknesses boxes, the highlighted comparison row).
func _tinted(role: String, alpha: float, left_border: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	var c: Color = UiTheme.col(role)
	sb.bg_color = Color(c.r, c.g, c.b, alpha)
	if left_border:
		sb.border_color = c
		sb.border_width_left = 4
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	return p


## Stars for an overall: 95+ is five, each ten points less is one star less (halves in between).
static func ovr_stars(ovr: float) -> float:
	return clampf(snappedf((ovr - 45.0) / 10.0, 0.5), 0.5, 5.0)


## Stars for a potential letter: the best letter is five, each letter below half a star less.
static func letter_stars(letter: String) -> float:
	var i: int = CareerPotential.index_of(letter)
	return 0.0 if i < 0 else clampf(5.0 - 0.5 * float(i), 0.5, 5.0)


static func ability_word(ovr: float) -> String:
	if ovr >= 90.0:
		return "Elite"
	if ovr >= 80.0:
		return "Very good"
	if ovr >= 70.0:
		return "Solid starter"
	if ovr >= 60.0:
		return "Depth player"
	return "Developing"


# ------------------------------------------------------------------------------------------------------------ sections

func _header(root: VBoxContainer, rec: PlayerRecord, is_user: bool, roster: TeamRoster) -> void:
	var hero := UiTheme.card()
	root.add_child(hero)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.sp(18))
	hero.add_child(h)
	# the number badge in the team's colours
	var badge := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	var tcol: Color = Color(roster.color_hex) if roster != null else UiTheme.col("surface3")
	bsb.bg_color = tcol
	bsb.set_corner_radius_all(10)
	if roster != null:
		bsb.border_color = Color(roster.alt_hex)
		bsb.set_border_width_all(3)
	badge.add_theme_stylebox_override("panel", bsb)
	badge.custom_minimum_size = Vector2(118, 104)
	var num := Label.new()
	num.text = str(rec.number)
	num.add_theme_font_size_override("font_size", UiTheme.fs(52))
	num.add_theme_color_override("font_color", Color.WHITE if tcol.get_luminance() < 0.55 else Color(0.08, 0.08, 0.1))
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(num)
	h.add_child(badge)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", UiTheme.sp(2))
	h.add_child(info)
	var name_lbl := _label(rec.name.to_upper(), 28, GOLD if is_user else "text", false)
	name_lbl.theme_type_variation = &"LabelTitle"
	info.add_child(name_lbl)
	var team: String = roster.display_name() if roster != null else "No team"
	info.add_child(_label("%s  ·  %s  ·  age %d" % [DepthRules.detail_of(rec), team, rec.age], 16, MUTED))
	info.add_child(_label(_status_text(rec), 16, GREEN))
	if not rec.injury.is_empty():
		info.add_child(_label("INJURED: " + InjuryCare.describe(rec), 15, "bad"))
	elif rec.rust > 0:
		info.add_child(_label("Back from injury: rusty for %d more game%s." % [rec.rust, "" if rec.rust == 1 else "s"], 13, MUTED))
	if is_user and InjuryCare.durability_note(rec) != "":
		info.add_child(_label(InjuryCare.durability_note(rec), 13, MUTED))
	# the two headline numbers, then the way back
	var ovr: int = roundi(CareerProgression.overall(rec))
	var pot: String = _potential_letter(rec, is_user)
	for kv in [["OVERALL", str(ovr)], ["POTENTIAL", pot if pot != "" else "?"]]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var cap := _label(String(kv[0]), 11, MUTED, false)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(cap)
		var val := _label(String(kv[1]), 34, GOLD, false)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(val)
		box.custom_minimum_size = Vector2(110, 0)
		h.add_child(box)
	var back := UiTheme.button(back_text)
	back.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func() -> void: closed.emit())
	h.add_child(back)


## The letter shown for his potential: the user's own; a scout's for a young AI player; nothing otherwise.
func _potential_letter(rec: PlayerRecord, is_user: bool) -> String:
	if is_user:
		return String(rec.potential.get("letter", ""))
	if rec.status != "retired" and rec.age <= 24 and rec.potential.has("scouted_letter"):
		return String(rec.potential["scouted_letter"])
	return ""


func _facts_tile(row: HBoxContainer, rec: PlayerRecord, is_user: bool) -> void:
	var v := _tile(row, "", 1.25)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", UiTheme.sp(16))
	g.add_theme_constant_override("v_separation", UiTheme.sp(8))
	v.add_child(g)
	_fact(g, "Age", "%d years old" % rec.age)
	_fact(g, "Height / weight", ("%d' %d\", %d lb" % [rec.height_in / 12, rec.height_in % 12, rec.weight_lb]) if rec.height_in > 0 else "-")
	var c: Dictionary = rec.contract
	if String(c.get("level", "")) != "" and int(c.get("years", 0)) > 0:
		_fact(g, "Contract", "%s a year" % Contracts.money(int(c.get("salary_k", 0))) if int(c.get("salary_k", 0)) > 0 else String(c["level"]).capitalize(), GOLD)
		_fact(g, "Years left", "%d (%s deal)" % [int(c["years"]), String(c["level"])])
	else:
		_fact(g, "Contract", "None")
		_fact(g, "Years left", "-")
	var d: Dictionary = rec.draft
	_fact(g, "Drafted", "Undrafted" if bool(d.get("undrafted", false)) else (("%d, round %d, pick %d" % [int(d.get("season", 0)), int(d.get("round", 0)), int(d.get("pick", 0))]) if int(d.get("round", 0)) > 0 else "Before this career"))
	_fact(g, "College", rec.college if rec.college != "" else "-")
	if rec.position == "CB" and not rec.stats.is_empty():
		# a corner is rated two ways: outside (CB_L / CB_R) and in the slot (the nickel, CB3; graded like a safety who blitzes)
		_fact(g, "Outside / nickel", "%d / %d" % [roundi(DepthRules.overall_at(rec.stats, "CB")), roundi(DepthRules.overall_at(rec.stats, "NB"))])
	var rows: Array = season_rows(rec)
	var last: Dictionary = (rows[rows.size() - 1]["row"] as Dictionary) if not rows.is_empty() else {}
	_fact(g, "Avg grade (%s)" % (String(rows[rows.size() - 1]["label"]).replace(" (so far)", "") if not rows.is_empty() else "season"), ("%.1f" % float(last["rating"])) if last.has("rating") else "-", GREEN if float(last.get("rating", 0.0)) >= 70.0 else "text")
	if is_user:
		_fact(g, "Experience banked", "%d (%d from games)" % [roundi(rec.xp_bank), roundi(float(rec.prep.get("game_xp", 0.0)))])
	else:
		_fact(g, "Games (career)", str(_career_games(rec)))


func _career_games(rec: PlayerRecord) -> int:
	var n: int = 0
	for r in season_rows(rec):
		n += int((r["row"] as Dictionary).get("games", 0))
	return n


## The coaches' read: his best ratings and his weakest (below his own average).
func _coach_tile(row: HBoxContainer, rec: PlayerRecord) -> void:
	var v := _tile(row, "COACH SUMMARY", 1.1)
	var keys: Array = rec.stats.keys()
	keys.sort_custom(func(a, b): return float(rec.stats[a]) > float(rec.stats[b]))
	var avg: float = 0.0
	for k in keys:
		avg += float(rec.stats[k])
	avg /= float(maxi(1, keys.size()))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.sp(8))
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var lists: Array = [["STRENGTHS", "good", keys.slice(0, mini(3, keys.size()))], ["WEAKNESSES", "bad", []]]
	var rev: Array = keys.duplicate()
	rev.reverse()
	for k2 in rev.slice(0, mini(3, rev.size())):
		if float(rec.stats[k2]) < avg - 2.0:
			(lists[1][2] as Array).append(k2)
	for l in lists:
		var p := _tinted(String(l[1]), 0.16, true)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(p)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", UiTheme.sp(4))
		p.add_child(pv)
		pv.add_child(_label(String(l[0]), 11, String(l[1]), false))
		if (l[2] as Array).is_empty():
			pv.add_child(_label("None stand out", 13, MUTED))
		for k3 in l[2]:
			pv.add_child(_label("%s  %d" % [_stat_name(String(k3)), roundi(float(rec.stats[k3]))], 14))


func _overview_col(row: HBoxContainer, rec: PlayerRecord, is_user: bool) -> void:
	var v := _tile(row, "OVERVIEW", 1.05)
	var ovr: float = CareerProgression.overall(rec)
	var letter: String = _potential_letter(rec, is_user)
	v.add_child(_label(_verdict(rec, ovr, letter), 15, GOLD))
	v.add_child(_label("CURRENT ABILITY", 11, MUTED, false))
	v.add_child(_star_line(ovr_stars(ovr), "%s (%d)" % [ability_word(ovr), roundi(ovr)]))
	v.add_child(_label("POTENTIAL", 11, MUTED, false))
	if letter != "":
		v.add_child(_star_line(letter_stars(letter), "%s%s" % [letter, "" if is_user else " (scouted)"]))
	else:
		v.add_child(_label("Unknown", 14, MUTED))
	# recent form: his game grades
	v.add_child(_label("RECENT FORM", 11, MUTED, false))
	var labels: Array = []
	var vals: Array = []
	if is_user:
		for r in (state.season.get("results", []) as Array):
			if float(r.get("grade", 0.0)) > 0.0:
				labels.append(("W%d" % int(r["week"])) if int(r["week"]) < 100 else "PO")
				vals.append(float(r["grade"]))
	if vals.is_empty():
		for i in rec.recent_grades.size():
			labels.append("G%d" % (i + 1))
			vals.append(float(rec.recent_grades[i]))
	var fc := UiChart.new()
	fc.custom_minimum_size = Vector2(220, 190)
	fc.value_format = "%d"
	fc.empty_text = "No games yet"
	fc.set_data(labels.slice(maxi(0, labels.size() - 10)), [{"name": "Grade", "values": vals.slice(maxi(0, vals.size() - 10))}] if not vals.is_empty() else [])
	v.add_child(fc)
	# this season in three numbers
	var rows: Array = season_rows(rec)
	if not rows.is_empty():
		var last: Dictionary = rows[rows.size() - 1]["row"]
		var sbox := _tinted("accent", 0.10)
		v.add_child(sbox)
		var sl := VBoxContainer.new()
		sbox.add_child(sl)
		sl.add_child(_label(String(rows[rows.size() - 1]["label"]).to_upper(), 11, MUTED, false))
		sl.add_child(_label("%d games, %d snaps%s" % [int(last.get("games", 0)), int(last.get("snaps", 0)), (", grade %.1f" % float(last["rating"])) if last.has("rating") else ""], 14))
		var bits: Array = []
		for kl in stat_keys([rows[rows.size() - 1]], rec.position).slice(0, 4):
			var k: String = String(kl[0])
			var val: float = float(last.get(k, 0.0)) if k != "tackles" else float(last.get("solo", 0.0)) + float(last.get("ast", 0.0))
			bits.append("%s %s" % [StatsBoard.format_value(val, 1 if k in ["sacks", "tfl"] else 0), String(kl[1]).to_lower()])
		if not bits.is_empty():
			sl.add_child(_label(", ".join(bits), 14, MUTED))


## One line about where he is against his potential.
func _verdict(rec: PlayerRecord, ovr: float, letter: String) -> String:
	if rec.status == "retired":
		return "Retired after the %d season" % rec.retired_season
	if letter == "":
		return ability_word(ovr) + (" (veteran)" if rec.age >= 30 else "")
	var b: Array = CareerPotential.band(letter)
	var gap: float = float(b[0]) - ovr
	if gap <= 2.0:
		return "At or near his ceiling"
	if gap >= 12.0:
		return "A long way still to grow"
	return "Still improving"


func _star_line(stars: float, text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.sp(10))
	var s := Stars.new()
	s.value = stars
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	h.add_child(_label(text, 14, "text", false))
	return h


## His ratings in columns by the position's training groups (the practice clusters); each row tinted by how good it is.
func _ratings_col(row: HBoxContainer, rec: PlayerRecord) -> void:
	var v := _tile(row, "RATINGS", 1.55)
	var groups: Array = []      # [label, [keys]]
	var used: Dictionary = {}
	for cl in Practice.clusters(rec.position):
		var ks: Array = []
		for s in cl["stats"]:
			if rec.stats.has(s) and not used.has(s):
				ks.append(String(s))
				used[s] = true
		if not ks.is_empty():
			groups.append([String(cl["label"]), ks])
	var rest: Array = []
	for k in rec.stats:
		if not used.has(k):
			rest.append(String(k))
	if not rest.is_empty():
		groups.append(["General" if not groups.is_empty() else "Ratings", rest])
	var cols := HFlowContainer.new()
	cols.add_theme_constant_override("h_separation", UiTheme.sp(10))
	cols.add_theme_constant_override("v_separation", UiTheme.sp(10))
	v.add_child(cols)
	for gr in groups:
		var gv := VBoxContainer.new()
		gv.custom_minimum_size = Vector2(190, 0)
		gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gv.add_theme_constant_override("separation", 2)
		cols.add_child(gv)
		gv.add_child(_label(String(gr[0]).to_upper(), 11, MUTED, false))
		for k2 in gr[1]:
			gv.add_child(_rating_row(_stat_name(String(k2)), float(rec.stats[k2])))
	v.add_child(_label("Green: a strength (75+, darker 85+).  Red: a weakness (under 60).", 11, MUTED))
	# the shape of his game: one spoke per rating
	var radar := Radar.new()
	for k3 in rec.stats:
		radar.names.append(_stat_name(String(k3)))
		radar.values.append(float(rec.stats[k3]))
	v.add_child(radar)


func _rating_row(name: String, val: float) -> Control:
	var role: String = "good" if val >= 75.0 else ("bad" if val < 60.0 else "muted")
	var alpha: float = 0.30 if val >= 85.0 else (0.16 if val >= 75.0 or val < 60.0 else 0.06)
	var p := _tinted(role, alpha)
	var h := HBoxContainer.new()
	p.add_child(h)
	var n := _label(name, 14, "text", false)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	var vl := _label(str(roundi(val)), 14, "good" if val >= 75.0 else ("bad" if val < 60.0 else "text"), false)
	vl.custom_minimum_size = Vector2(30, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(vl)
	return p


## His place: depth chart, the coaches' view (for the user), and his position group on the roster.
func _role_col(row: HBoxContainer, rec: PlayerRecord, is_user: bool, roster: TeamRoster) -> void:
	var v := _tile(row, "ROLE AND DEPTH", 1.2)
	if is_user and rec.status != "retired":
		if roster != null:
			var ev: Dictionary = CoachEval.evaluate(rec, state.players, roster)
			v.add_child(_label("Coaches' evaluation: %d" % roundi(float(ev["score"])), 14))
			var ahead_txt: String = ("Man ahead of you: %s (%d)." % [String(ev["ahead_name"]), roundi(float(ev["gap"]) * -1.0 + CareerProgression.overall(rec))]) if String(ev["ahead_name"]) != "" else "Nobody at your position is rated above you."
			v.add_child(_label(ahead_txt, 13, MUTED))
		for m in [["Scheme mastery", rec.scheme_mastery], ["Coach trust", rec.coach_trust]]:
			var mh := HBoxContainer.new()
			mh.add_theme_constant_override("separation", UiTheme.sp(8))
			var ml := _label(String(m[0]), 13, MUTED, false)
			ml.custom_minimum_size = Vector2(120, 0)
			mh.add_child(ml)
			var bar := ProgressBar.new()
			bar.max_value = 100
			bar.value = float(m[1])
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(80, 10)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			mh.add_child(bar)
			mh.add_child(_label("%d" % roundi(float(m[1])), 13, "text", false))
			v.add_child(mh)
	if roster == null:
		v.add_child(_label(_status_text(rec), 15, MUTED))
		v.add_child(_label("Not on a roster.", 13, MUTED))
		return
	# the position group, best first; this player highlighted
	v.add_child(_label("%s ON THE ROSTER" % DepthRules.detail_of(rec).to_upper() if rec.detail != "" else "%s ON THE ROSTER" % rec.position, 11, MUTED, false))
	var mates: Array = []
	for pid in roster.active_ids + roster.practice_ids + roster.ir_ids:
		var p: PlayerRecord = state.players.get(pid)
		if p != null and p.position == rec.position and (rec.detail == "" or p.detail == rec.detail or p.id == rec.id):
			mates.append(p)
	mates.sort_custom(func(a, b): return CareerProgression.overall(a) > CareerProgression.overall(b))
	var shown: Array = mates.slice(0, 6)
	if not shown.has(rec) and mates.has(rec):
		shown.append(rec)
	var head := _cmp_row(["", "PLAYER", "ROLE", "OVR", "POT"], true, false)
	v.add_child(head)
	for p2 in shown:
		var pp: PlayerRecord = p2
		var role_txt: String = "PS" if roster.practice_ids.has(pp.id) else ("IR" if roster.ir_ids.has(pp.id) else ({"starter": "Starter", "role": "Role", "backup": "Backup"} as Dictionary).get(pp.squad_tier, "-"))
		var pl: String = _potential_letter(pp, pp.id == state.user_player_id)
		v.add_child(_cmp_row([str(mates.find(pp) + 1), pp.name, role_txt, str(roundi(CareerProgression.overall(pp))), pl if pl != "" else "-"], false, pp.id == rec.id))


func _cmp_row(vals: Array, head: bool, mine: bool) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var widths: Array = [22, 0, 62, 36, 34]
	for i in vals.size():
		var l := _label(String(vals[i]), 11 if head else 13, MUTED if head else (GOLD if mine else "text"), false)
		if int(widths[i]) == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else:
			l.custom_minimum_size = Vector2(int(widths[i]), 0)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if i >= 3 else HORIZONTAL_ALIGNMENT_LEFT
		h.add_child(l)
	if not mine:
		var m := MarginContainer.new()
		for side in ["left", "right"]:
			m.add_theme_constant_override("margin_" + side, 8)
		m.add_child(h)
		return m
	var p := _tinted("accent", 0.30, true)
	p.add_child(h)
	return p


func _honours(row: HBoxContainer, rec: PlayerRecord) -> void:
	var hof: Dictionary = HallOfFame.evaluate(rec)
	var inducted: bool = false
	for e in (state.hall["inducted"] as Array):
		if String(e["id"]) == player_id:
			inducted = true
	var fv := _tile(row, "HALL OF FAME AND DRAFT", 1.2)
	fv.add_child(_label(_hof_text(rec, inducted, hof), 14, GREEN if inducted else "text"))
	var d: Dictionary = rec.draft
	fv.add_child(_label("Undrafted." if bool(d.get("undrafted", false)) else ("Drafted in %d: round %d, pick %d, by %s." % [int(d.get("season", 0)), int(d.get("round", 0)), int(d.get("pick", 0)), String(d.get("team", ""))] if int(d.get("round", 0)) > 0 else "Not part of a draft class in this career (a player from the starting rosters)."), 14))
	if rec.combine.has("results"):
		var parts: Array = []
		for dr in Combine.drills():
			if rec.combine["results"].has(dr):
				var cv: float = float(rec.combine["results"][dr])
				parts.append("%s %s" % [Combine.label(String(dr)), ("%.2f" % cv) if String(dr) in ["forty", "cone", "shuttle"] else str(roundi(cv))])
		fv.add_child(_label("Combine: " + "; ".join(parts) + ". Athletic score %s, grade %s." % [str(rec.combine.get("athletic", "-")), str(roundi(float(rec.combine.get("grade", 0))))], 12, MUTED))
	var av := _tile(row, "ACCOLADES", 1.0)
	var counts: Dictionary = rec.accolade_counts()
	if counts.is_empty():
		av.add_child(_label("None yet.", 14, MUTED))
	else:
		var summary: Array = []
		for k2 in counts:
			summary.append("%s x%d" % [k2, int(counts[k2])])
		av.add_child(_label(", ".join(summary), 15, GOLD))
		var by_year: Dictionary = {}
		for a in rec.accolades:
			var y: int = int(a["season"])
			if not by_year.has(y):
				by_year[y] = []
			by_year[y].append(String(a["award"]) + ((" (" + String(a["detail"]) + ")") if String(a.get("detail", "")) != "" and not String(a["award"]).begins_with("All-Pro") and not String(a["award"]).begins_with("Pro Bowl") else ""))
		var years: Array = by_year.keys()
		years.sort()
		for y2 in years:
			av.add_child(_label("%d: %s" % [y2, ", ".join(by_year[y2])], 13, MUTED))
	var hv := _tile(row, "HISTORY", 1.2)
	if rec.history.is_empty():
		hv.add_child(_label("Nothing yet.", 14, MUTED))
	for h in rec.history.slice(maxi(0, rec.history.size() - 8)):
		hv.add_child(_label("%s: %s" % [str(h.get("season", "")), String(h.get("text", ""))], 13, MUTED))


func _status_text(rec: PlayerRecord) -> String:
	match rec.status:
		"retired":
			return "Retired after the %d season." % rec.retired_season
		"free_agent":
			return "Free agent."
		"prospect":
			return "A prospect."
		"practice_squad":
			return "Practice squad."
		"ir":
			return "Injured reserve."
	var tier: Dictionary = {"starter": "Starter", "role": "Role player", "backup": "Backup"}
	var t: String = String(tier.get(rec.squad_tier, "Active roster"))
	if rec.slot != "" and state.rosters.has(rec.team_id) and (state.rosters[rec.team_id] as TeamRoster).depth.values().has(rec.id):
		return "%s at %s." % [t, Slots.label(rec.slot)]
	return "%s." % t


## The season lines: one row per season on his record, plus the live current season.
func season_rows(rec: PlayerRecord) -> Array:
	var rows: Array = []
	var years: Array = rec.career_stats.keys()
	years.sort()
	for y in years:
		rows.append({"label": String(y), "row": rec.career_stats[y]})
	var cur: String = str(int(state.season.get("year", 0)))
	if state.ledger.has(rec.id) and not rec.career_stats.has(cur):
		var l: Dictionary = (state.ledger[rec.id] as Dictionary).duplicate()
		var live: Dictionary = {"team": rec.team_id, "age": rec.age, "ovr": roundi(CareerProgression.overall(rec)), "games": roundi(float(l.get("games", 0))), "snaps": roundi(float(l.get("snaps", 0)))}
		for k in l:
			live[k] = l[k]
		live["tackles"] = float(l.get("solo", 0.0)) + float(l.get("ast", 0.0))
		if float(l.get("rating_n", 0.0)) > 0.0:
			live["rating"] = float(l.get("rating_t", 0.0)) / 10.0 / float(l.get("rating_n", 1.0))
		rows.append({"label": cur + " (so far)", "row": live})
	return rows


## The columns every defender shows even at zero (a corner's sacks, tackles for loss and pressures are part of his line).
const DEFENDER_KEYS: Array = ["tackles", "tfl", "sacks", "pressures"]


## The stat columns he actually has, as [key, label] pairs; a defender (`position` DL / LB / CB / S) always has DEFENDER_KEYS.
static func stat_keys(rows: Array, position: String = "") -> Array:
	var keys: Array = []
	var always: Array = DEFENDER_KEYS if ["DL", "LB", "CB", "S"].has(position) else []
	for kl in KEY_LABELS:
		if always.has(kl[0]) and not rows.is_empty():
			keys.append(kl)
			continue
		for r in rows:
			var rw: Dictionary = r["row"]
			var v: float = float(rw.get(kl[0], 0.0)) if kl[0] != "tackles" else float(rw.get("solo", 0.0)) + float(rw.get("ast", 0.0)) + float(rw.get("tackles", 0.0))
			if v != 0.0 and not keys.has(kl):
				keys.append(kl)
	return keys


## The season table: one row per season, and a career total.
func _seasons_table(root: VBoxContainer, rec: PlayerRecord) -> void:
	var rows: Array = season_rows(rec)
	if rows.is_empty():
		root.add_child(_label("No games played yet.", 15, MUTED))
		return
	var keys: Array = stat_keys(rows, rec.position)
	var tree := Tree.new()
	tree.hide_root = true
	tree.columns = 7 + keys.size()
	tree.column_titles_visible = true
	tree.custom_minimum_size = Vector2(0, 48 + 34 * (rows.size() + 1))
	tree.add_theme_font_size_override("font_size", UiTheme.fs(13))
	var titles: Array = ["SEASON", "TEAM", "AGE", "OVR", "GP", "SNAPS", "RTG"]
	for i in titles.size():
		tree.set_column_title(i, titles[i])
		tree.set_column_expand(i, i == 0)
		tree.set_column_custom_minimum_width(i, 84 if i != 0 else 130)
	for j in keys.size():
		tree.set_column_title(7 + j, String(keys[j][1]))
		tree.set_column_expand(7 + j, false)
		tree.set_column_custom_minimum_width(7 + j, 78 + (30 if String(keys[j][1]).length() > 6 else 0))
	var root_item: TreeItem = tree.create_item()
	var totals: Dictionary = {}
	for r2 in rows:
		var rw2: Dictionary = r2["row"]
		var it: TreeItem = tree.create_item(root_item)
		it.set_text(0, String(r2["label"]))
		it.set_text(1, String(rw2.get("team", "")))
		it.set_text(2, str(int(rw2.get("age", 0))))
		it.set_text(3, str(int(rw2.get("ovr", 0))))
		it.set_text(4, str(int(rw2.get("games", 0))))
		it.set_text(5, str(int(rw2.get("snaps", 0))))
		it.set_text(6, ("%.1f" % float(rw2["rating"])) if rw2.has("rating") else "-")
		if rw2.has("rating"):
			totals["rating_w"] = float(totals.get("rating_w", 0.0)) + float(rw2["rating"]) * float(rw2.get("games", 0))
			totals["rating_g"] = float(totals.get("rating_g", 0.0)) + float(rw2.get("games", 0))
		totals["games"] = float(totals.get("games", 0.0)) + float(rw2.get("games", 0))
		totals["snaps"] = float(totals.get("snaps", 0.0)) + float(rw2.get("snaps", 0))
		for j2 in keys.size():
			var k2: String = String(keys[j2][0])
			var v2: float = float(rw2.get(k2, 0.0)) if k2 != "tackles" else float(rw2.get("solo", 0.0)) + float(rw2.get("ast", 0.0)) + float(rw2.get("tackles", 0.0))
			if k2 == "tackles" and rw2.has("tackles") and rw2.has("solo"):
				v2 = float(rw2.get("solo", 0.0)) + float(rw2.get("ast", 0.0))
			totals[k2] = float(totals.get(k2, 0.0)) + v2
			it.set_text(7 + j2, StatsBoard.format_value(v2, 1 if k2 in ["sacks", "tfl"] else 0) if v2 != 0.0 else "-")
		for c in tree.columns:
			it.set_text_alignment(c, HORIZONTAL_ALIGNMENT_CENTER)
	var tot: TreeItem = tree.create_item(root_item)
	tot.set_text(0, "CAREER")
	tot.set_text(4, str(roundi(float(totals.get("games", 0.0)))))
	tot.set_text(5, str(roundi(float(totals.get("snaps", 0.0)))))
	tot.set_text(6, ("%.1f" % (float(totals["rating_w"]) / float(totals["rating_g"]))) if float(totals.get("rating_g", 0.0)) > 0.0 else "-")
	for j3 in keys.size():
		var kk: String = String(keys[j3][0])
		tot.set_text(7 + j3, StatsBoard.format_value(float(totals.get(kk, 0.0)), 1 if kk in ["sacks", "tfl"] else 0))
	for c2 in tree.columns:
		tot.set_custom_color(c2, UiTheme.col(GOLD))
		tot.set_text_alignment(c2, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(tree)


# ------------------------------------------------------------------------------------------------------------ small widgets

## Five stars, filled to `value` (halves drawn as half stars).
class Stars extends Control:
	var value: float = 0.0
	const R: float = 9.0

	func _init() -> void:
		custom_minimum_size = Vector2(5 * (R * 2.0 + 4.0), R * 2.0 + 2.0)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED:
			queue_redraw()

	static func star_points(c: Vector2, r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 10:
			var a: float = -PI / 2.0 + float(i) * PI / 5.0
			var rr: float = r if i % 2 == 0 else r * 0.45
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		return pts

	## Five stars of radius `r` on `ci`, starting at `left` (its x is the left edge, its y the middle), filled to `value`.
	static func paint(ci: CanvasItem, left: Vector2, value: float, r: float) -> void:
		var on: Color = UiTheme.col("warn")
		var off: Color = UiTheme.col("surface3")
		for i in 5:
			var c := Vector2(left.x + r + 1.0 + float(i) * (r * 2.0 + 4.0), left.y)
			var pts: PackedVector2Array = star_points(c, r)
			ci.draw_colored_polygon(pts, off)
			var fill: float = clampf(value - float(i), 0.0, 1.0)
			if fill >= 0.99:
				ci.draw_colored_polygon(pts, on)
			elif fill > 0.0:
				var clip := PackedVector2Array([Vector2(c.x - r - 1.0, c.y - r - 1.0), Vector2(c.x - r - 1.0 + (r * 2.0 + 2.0) * fill, c.y - r - 1.0), Vector2(c.x - r - 1.0 + (r * 2.0 + 2.0) * fill, c.y + r + 1.0), Vector2(c.x - r - 1.0, c.y + r + 1.0)])
				for part in Geometry2D.intersect_polygons(pts, clip):
					ci.draw_colored_polygon(part, on)

	func _draw() -> void:
		paint(self, Vector2(0.0, size.y / 2.0), value, R)


## A radar of his ratings: one spoke per rating, rings at 40 / 60 / 80 / 99.
class Radar extends Control:
	var names: Array = []
	var values: Array = []
	const LO: float = 25.0
	const HI: float = 99.0

	func _init() -> void:
		custom_minimum_size = Vector2(240, 200)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL

	func _notification(what: int) -> void:
		if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _pt(i: int, t: float, c: Vector2, r: float) -> Vector2:
		var a: float = -PI / 2.0 + TAU * float(i) / float(names.size())
		return c + Vector2(cos(a), sin(a)) * r * t

	func _draw() -> void:
		var n: int = names.size()
		if n < 3:
			return
		var font: Font = get_theme_default_font()
		var fs: int = UiTheme.fs(11)
		var c: Vector2 = size / 2.0
		var r: float = minf(size.x / 2.0 - 70.0, size.y / 2.0 - 18.0)
		if r < 30.0:
			r = 30.0
		var line: Color = UiTheme.col("border")
		for ring in [40.0, 60.0, 80.0, HI]:
			var pts := PackedVector2Array()
			for i in n + 1:
				pts.append(_pt(i % n, (ring - LO) / (HI - LO), c, r))
			draw_polyline(pts, line, 1.0, true)
		for i2 in n:
			draw_line(c, _pt(i2, 1.0, c, r), line, 1.0, true)
		var poly := PackedVector2Array()
		for i3 in n:
			poly.append(_pt(i3, clampf((float(values[i3]) - LO) / (HI - LO), 0.02, 1.0), c, r))
		var acc: Color = UiTheme.col("accent")
		draw_colored_polygon(poly, Color(acc.r, acc.g, acc.b, 0.30))
		var closed := poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, acc, 2.0, true)
		var tc: Color = UiTheme.col("muted")
		for i4 in n:
			var p: Vector2 = _pt(i4, 1.0, c, r + 10.0)
			var txt: String = String(names[i4])
			var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var x: float = p.x - w / 2.0
			if p.x > c.x + 4.0:
				x = p.x
			elif p.x < c.x - 4.0:
				x = p.x - w
			draw_string(font, Vector2(x, p.y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)
