class_name CareerOverScreen
extends Control
## A career that has ended: the summary of the whole of it (who he was, the seasons with every stat, the honours, where the Hall of Fame
## stands) and the way on: the world goes on, and the user creates a new player who is drafted at the start of the next season.
## Set `state` (whose current user player is retired) before adding it to the tree.

signal new_player
signal closed

const MUTED := "muted"
const GOLD := "accent"
const GREEN := "good"

var state: CareerState
var summary: Dictionary = {}
var tabs: TabContainer
var new_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiTheme.background())
	var rec: PlayerRecord = state.user_player()
	summary = CareerRetire.summary(state, rec)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTheme.sp(28))
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UiTheme.sp(10))
	margin.add_child(root)
	var hero := UiTheme.card()
	root.add_child(hero)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", UiTheme.sp(2))
	hero.add_child(hv)
	var kick := Label.new()
	kick.text = "CAREER OVER"
	kick.theme_type_variation = &"LabelSection"
	hv.add_child(kick)
	var nm := _label(String(summary["name"]), 34, GOLD, false)
	nm.theme_type_variation = &"LabelTitle"
	hv.add_child(nm)
	var span_txt: String = "%d to %d" % [int(summary["first_season"]), int(summary["last_season"])] if int(summary["first_season"]) > 0 else "never played a game"
	hv.add_child(_label("%s  ·  #%d  ·  %s  ·  %s  ·  retired at %d" % [String(summary["detail"]), int(summary["number"]), ", ".join(summary["teams"]) if not (summary["teams"] as Array).is_empty() else "no team", span_txt, int(summary["age"])], 16, MUTED))
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	_tab("Summary", _summary_tab())
	_tab("Progression", _progress_tab())
	_tab("Season by season", _seasons_tab())
	_tab("Honours", _honours_tab())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiTheme.sp(12))
	root.add_child(foot)
	new_btn = UiTheme.button("Create a new player (he is drafted at the start of the next season)", "primary")
	new_btn.pressed.connect(func() -> void: new_player.emit())
	foot.add_child(new_btn)
	var back := UiTheme.button("Back to the menu")
	back.pressed.connect(func() -> void: closed.emit())
	foot.add_child(back)


func _label(text: String, size: int = 14, color: String = "text", wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.fs(size))
	UiTheme.role(l, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l


func _tab(title: String, content: Control) -> void:
	content.name = title
	tabs.add_child(content)


func _scroll(box: VBoxContainer) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	return sc


# ---------------------------------------------------------------- the summary

func _tile(value: String, caption: String) -> Control:
	var c := UiTheme.card("soft")
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	c.add_child(v)
	var big := _label(value, 28, "text", false)
	big.theme_type_variation = &"LabelHeading"
	v.add_child(big)
	v.add_child(_label(caption, 13, MUTED, false))
	return c


func _progress_tab() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.sp(8))
	var rows: Array = []
	for e in (summary["seasons"] as Array):
		rows.append({"label": str(int(e["year"])), "row": e["row"]})
	if rows.is_empty():
		box.add_child(_label("He never played a game.", 16, MUTED))
		return box
	var keys: Array = []
	for kl in (summary["keys"] as Array):
		keys.append(kl)
	var sp := StatProgress.new()
	sp.setup(rows, keys)
	var card := UiTheme.card()
	card.add_child(sp)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp._chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(card)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return box


func _summary_tab() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.sp(8))
	var s: Dictionary = summary
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", UiTheme.sp(10))
	box.add_child(tiles)
	var n_seasons: int = (s["seasons"] as Array).size()
	var n_honours: int = 0
	for hk in (s["counts"] as Dictionary):
		n_honours += int(s["counts"][hk])
	tiles.add_child(_tile(str(n_seasons), "seasons"))
	tiles.add_child(_tile(str(int(s["games"])), "games"))
	tiles.add_child(_tile(str(int(s["peak"])) if int(s["peak"]) > 0 else "-", "peak overall"))
	tiles.add_child(_tile(("%.1f" % float(s["avg_rating"])) if float(s["avg_rating"]) >= 0.0 else "-", "average game rating"))
	tiles.add_child(_tile(str(n_honours), "honours"))
	var d: Dictionary = s["draft"]
	var draft_text: String = "Not part of a draft class in this career (a player from the starting rosters)."
	if bool(d.get("undrafted", false)):
		draft_text = "Undrafted in %d." % int(d.get("season", 0))
	elif int(d.get("round", 0)) > 0:
		draft_text = "Drafted in %d: round %d, pick %d (#%d overall), by %s." % [int(d.get("season", 0)), int(d.get("round", 0)), int(d.get("pick", 0)), int(d.get("pick", 0)), String(d.get("team", ""))]
	box.add_child(_label(draft_text, 15))
	var played: int = (s["seasons"] as Array).size()
	var lines: Array = ["%d season%s, %d games, %d teams." % [played, "" if played == 1 else "s", int(s["games"]), (s["teams"] as Array).size()]]
	if int(s["peak"]) > 0:
		lines.append("Peak overall %d (%d), %d at the end. Maximum potential %s." % [int(s["peak"]), int(s["peak_year"]), int(s["final_overall"]), String(s["potential"])])
	if float(s["avg_rating"]) >= 0.0:
		lines.append("Average game rating %.1f over his career." % float(s["avg_rating"]))
	box.add_child(_label("  ".join(lines), 15))
	box.add_child(_label("CAREER TOTALS", 14, MUTED, false))
	var t: Dictionary = s["totals"]
	var bits: Array = []
	for kl in (s["keys"] as Array):
		var k: String = String(kl[0])
		var v: float = float(t.get(k, 0.0)) if k != "tackles" else float(t.get("solo", 0.0)) + float(t.get("ast", 0.0))
		if v != 0.0 or (PlayerPageScreen.DEFENDER_KEYS.has(k) and ["DL", "LB", "CB", "S"].has(String(s["position"]))):
			bits.append("%s %s" % [String(kl[1]), StatsBoard.format_value(v, 1 if k in ["sacks", "tfl"] else 0)])
	box.add_child(_label(", ".join(bits) if not bits.is_empty() else "No counting stats.", 15))
	box.add_child(_label("HONOURS", 14, MUTED, false))
	var counts: Dictionary = s["counts"]
	var acc: Array = []
	for k2 in counts:
		acc.append("%s x%d" % [k2, int(counts[k2])])
	box.add_child(_label(", ".join(acc) if not acc.is_empty() else "None.", 15, GOLD if not acc.is_empty() else MUTED))
	box.add_child(_label("HALL OF FAME", 14, MUTED, false))
	var hof: Dictionary = s["hof"]
	box.add_child(_label("Score %s: %s (a first ballot would give about %d%% of the votes; %d%% elects)." % [str(hof["score"]), String(hof["verdict"]), roundi(100.0 * float(hof["share"])), roundi(100.0 * float(HallOfFame.cfg()["elect_share"]))], 15, GREEN if String(hof["verdict"]) == "Hall of Famer" else "text"))
	if String(s["hof_status"]) != "":
		box.add_child(_label(String(s["hof_status"]), 14, MUTED))
	box.add_child(_label("The league goes on without him. A new player starts at the next draft; this one stays in the league's history, and in the Hall of Fame vote when his time comes.", 13, MUTED))
	return _scroll(box)


# ------------------------------------------------------------ season by season

func _seasons_tab() -> Control:
	var s: Dictionary = summary
	var keys: Array = s["keys"]
	var tree := Tree.new()
	tree.hide_root = true
	tree.columns = 7 + keys.size()
	tree.column_titles_visible = true
	tree.add_theme_font_size_override("font_size", UiTheme.fs(13))
	var titles: Array = ["SEASON", "TEAM", "AGE", "OVR", "GP", "SNAPS", "RTG"]
	for i in titles.size():
		tree.set_column_title(i, titles[i])
		tree.set_column_expand(i, i == 0)
		tree.set_column_custom_minimum_width(i, 84 if i != 0 else 110)
	for j in keys.size():
		tree.set_column_title(7 + j, String(keys[j][1]))
		tree.set_column_expand(7 + j, false)
		tree.set_column_custom_minimum_width(7 + j, 78 + (30 if String(keys[j][1]).length() > 6 else 0))
	var root_item: TreeItem = tree.create_item()
	var totals: Dictionary = {}
	var rating_w: float = 0.0
	var rating_g: float = 0.0
	for e in (s["seasons"] as Array):
		var row: Dictionary = e["row"]
		var it: TreeItem = tree.create_item(root_item)
		it.set_text(0, str(int(e["year"])))
		it.set_text(1, String(row.get("team", "")))
		it.set_text(2, str(int(row.get("age", 0))))
		it.set_text(3, str(int(row.get("ovr", 0))))
		it.set_text(4, str(int(row.get("games", 0))))
		it.set_text(5, str(int(row.get("snaps", 0))))
		it.set_text(6, ("%.1f" % float(row["rating"])) if row.has("rating") else "-")
		if row.has("rating"):
			rating_w += float(row["rating"]) * float(row.get("games", 0))
			rating_g += float(row.get("games", 0))
		totals["games"] = float(totals.get("games", 0.0)) + float(row.get("games", 0))
		totals["snaps"] = float(totals.get("snaps", 0.0)) + float(row.get("snaps", 0))
		for j2 in keys.size():
			var k: String = String(keys[j2][0])
			var v: float = float(row.get(k, 0.0)) if k != "tackles" else float(row.get("solo", 0.0)) + float(row.get("ast", 0.0))
			totals[k] = float(totals.get(k, 0.0)) + v
			it.set_text(7 + j2, StatsBoard.format_value(v, 1 if k in ["sacks", "tfl"] else 0) if v != 0.0 else "-")
		for c in tree.columns:
			it.set_text_alignment(c, HORIZONTAL_ALIGNMENT_CENTER)
	var tot: TreeItem = tree.create_item(root_item)
	tot.set_text(0, "CAREER")
	tot.set_text(4, str(roundi(float(totals.get("games", 0.0)))))
	tot.set_text(5, str(roundi(float(totals.get("snaps", 0.0)))))
	tot.set_text(6, ("%.1f" % (rating_w / rating_g)) if rating_g > 0.0 else "-")
	for j3 in keys.size():
		var kk: String = String(keys[j3][0])
		tot.set_text(7 + j3, StatsBoard.format_value(float(totals.get(kk, 0.0)), 1 if kk in ["sacks", "tfl"] else 0))
	for c2 in tree.columns:
		tot.set_custom_color(c2, UiTheme.col(GOLD))
		tot.set_text_alignment(c2, HORIZONTAL_ALIGNMENT_CENTER)
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return tree


# -------------------------------------------------------------------- honours

func _honours_tab() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.sp(4))
	var honours: Array = summary["honours"]
	if honours.is_empty():
		box.add_child(_label("No honours: no awards, no selections.", 15, MUTED))
		return _scroll(box)
	var by_year: Dictionary = {}
	for a in honours:
		var y: int = int(a["season"])
		if not by_year.has(y):
			by_year[y] = []
		var txt: String = String(a["award"])
		if String(a["detail"]) != "" and not txt.begins_with("All-Pro") and not txt.begins_with("Pro Bowl"):
			txt += " (%s)" % String(a["detail"])
		by_year[y].append(txt)
	var years: Array = by_year.keys()
	years.sort()
	for y2 in years:
		var team: String = ""
		for a2 in honours:
			if int(a2["season"]) == int(y2) and String(a2["team"]) != "":
				team = String(a2["team"])
				break
		box.add_child(_label("%d%s: %s" % [y2, ("  (%s)" % team) if team != "" else "", ", ".join(by_year[y2])], 15, GOLD))
	return _scroll(box)
