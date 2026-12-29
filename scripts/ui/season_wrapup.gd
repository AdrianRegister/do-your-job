class_name SeasonWrapupScreen
extends Control
## The season wrap-up: for any finished season of the career, who won the Super Bowl (and how the playoffs went), the awards
## (MVP, OPOY, DPOY and the rookie awards with the runners-up), the All-Pro first and second teams, the Pro Bowl rosters by
## conference, the final standings and your own season. Open it from the career hub (the awards screen or the footer button).
## Set `state` (and optionally `year`) before adding to the tree. Signal `closed` goes back to the hub.

signal closed

const MUTED := "#9aa7b8"
const GOLD := "#ffd54a"
const GROUPS: Array = ["QB", "RB", "WR", "TE", "OL", "DL", "LB", "CB", "NB", "S"]
const AWARD_NAMES: Array = [["MVP", "Most Valuable Player"], ["OPOY", "Offensive Player of the Year"], ["DPOY", "Defensive Player of the Year"],
		["OROY", "Offensive Rookie of the Year"], ["DROY", "Defensive Rookie of the Year"]]

var state: CareerState
var year: int = 0
var season_opt: OptionButton
var tabs: TabContainer
var _years: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UiTheme.background())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTheme.sp(18))
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UiTheme.sp(8))
	margin.add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiTheme.sp(12))
	root.add_child(top)
	var title := Label.new()
	title.text = "SEASON WRAP-UP"
	title.add_theme_font_size_override("font_size", UiTheme.fs(24))
	top.add_child(title)
	for row in state.history:
		_years.append(int(row["year"]))
	_years.reverse()
	season_opt = OptionButton.new()
	for y in _years:
		season_opt.add_item("%d season" % int(y))
	if year == 0 and not _years.is_empty():
		year = int(_years[0])
	var sel: int = _years.find(year)
	season_opt.select(maxi(sel, 0))
	season_opt.item_selected.connect(func(i: int) -> void:
		year = int(_years[i])
		_build())
	top.add_child(season_opt)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func() -> void: closed.emit())
	top.add_child(back)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	_build()


# ------------------------------------------------------------------ pieces

func _row_of(y: int) -> Dictionary:
	for r in state.history:
		if int(r["year"]) == y:
			return r
	return {}


func _name(id: Variant, with_team: bool = true) -> String:
	var p: PlayerRecord = state.players.get(String(id))
	if p == null:
		return String(state.person(String(id))["name"])      # (long retired and wiped from memory: the history still names him)
	var team: String = ""
	if with_team:
		var tid: String = p.team_id
		# the team he played for that season (his accolade carries it), not where he is now
		for a in p.accolades:
			if int(a["season"]) == year and String(a["team"]) != "":
				tid = String(a["team"])
				break
		team = " (%s)" % tid if tid != "" else ""
	return "%s%s" % [p.name, team]


func _rich(text: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = true
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", UiTheme.fs(15))
	r.add_theme_font_size_override("bold_font_size", UiTheme.fs(15))
	r.text = UiTheme.bb(text)
	return r


func _tab(title: String, content: Control) -> void:
	content.name = title
	tabs.add_child(content)


func _build() -> void:
	var keep: int = tabs.current_tab
	for c in tabs.get_children():
		tabs.remove_child(c)
		c.queue_free()
	var row: Dictionary = _row_of(year)
	if row.is_empty():
		_tab("Overview", _rich("No finished season to show yet."))
		return
	_tab("Overview", _rich(_overview(row)))
	_tab("All-Pro and Pro Bowl", _teams_tab(row))
	_tab("Playoffs and standings", _standings_tab(row))
	tabs.current_tab = clampi(keep, 0, tabs.get_tab_count() - 1)


# ------------------------------------------------------------------ overview

func _overview(row: Dictionary) -> String:
	var t: String = ""
	var champ: String = String(row.get("champion", ""))
	if champ != "":
		t += "[color=%s][b]%d champions: %s[/b][/color]\n" % [GOLD, year, state.rosters[champ].display_name()]
		var sb: Dictionary = _super_bowl(row)
		if not sb.is_empty():
			t += "Super Bowl: %s %d, %s %d%s\n" % [state.rosters[String(sb["winner"])].display_name(), _score_of(sb, String(sb["winner"])), state.rosters[_other(sb, String(sb["winner"]))].display_name(), _score_of(sb, _other(sb, String(sb["winner"]))), " (overtime)" if bool(sb.get("ot", false)) else ""]
	var aw: Dictionary = row.get("awards", {})
	var winners: Dictionary = aw.get("winners", {})
	var cands: Dictionary = aw.get("candidates", {})
	t += "\n[color=%s][b]AWARDS[/b][/color]\n" % GOLD
	for pair in AWARD_NAMES:
		var key: String = String(pair[0])
		if not winners.has(key):
			t += "%s: [color=%s]not awarded this season (the award did not exist yet, or nobody qualified)[/color]\n" % [pair[1], MUTED]
			continue
		t += "[b]%s:[/b] %s, %s\n" % [pair[1], _name(winners[key]), String(state.person(String(winners[key]))["position"])]
		var others: Array = []
		var list: Array = cands.get(key, [])
		for i in range(1, mini(list.size(), 4)):
			others.append("%s %d%%" % [_name(list[i]["id"], false), roundi(float(list[i]["share"]) * 100.0)])
		if not others.is_empty():
			t += "    [color=%s]runners-up: %s[/color]\n" % [MUTED, ", ".join(others)]
	var user: PlayerRecord = state.user_player()
	t += "\n[color=%s][b]YOUR SEASON[/b][/color]\n" % GOLD
	var mine: Array = []
	for a in user.accolades:
		if int(a["season"]) == year:
			mine.append(String(a["award"]))
	t += ("Accolades: " + ", ".join(mine) if not mine.is_empty() else "Accolades: none") + "\n"
	var line: Dictionary = user.career_stats.get(str(year), {})
	if not line.is_empty():
		var parts: Array = []
		for k in line:
			if not ["team", "age"].has(k):
				parts.append("%s %s" % [String(k).replace("_", " "), str(line[k])])
		t += "Team %s, age %s: %s\n" % [String(line.get("team", "")), str(line.get("age", "")), ", ".join(parts)]
	return t


func _super_bowl(row: Dictionary) -> Dictionary:
	var po: Dictionary = row.get("playoffs", {})
	var rounds: Array = po.get("rounds", [])
	if rounds.is_empty():
		return {}
	var last: Dictionary = rounds[rounds.size() - 1]
	var games: Array = last.get("games", [])
	return games[0] if not games.is_empty() else {}


func _score_of(g: Dictionary, team: String) -> int:
	return int(g["home_score"]) if String(g["home"]) == team else int(g["away_score"])


func _other(g: Dictionary, team: String) -> String:
	return String(g["away"]) if String(g["home"]) == team else String(g["home"])


# ------------------------------------------------------------------ All-Pro and Pro Bowl

func _teams_tab(row: Dictionary) -> Control:
	var aw: Dictionary = row.get("awards", {})
	var box := VBoxContainer.new()
	var top := HBoxContainer.new()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.add_theme_constant_override("separation", UiTheme.sp(16))
	box.add_child(top)
	top.add_child(_rich(_team_text("ALL-PRO FIRST TEAM", aw.get("all_pro_1", {}))))
	top.add_child(_rich(_team_text("ALL-PRO SECOND TEAM", aw.get("all_pro_2", {}))))
	var pb: Dictionary = aw.get("pro_bowl", {})
	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom.add_theme_constant_override("separation", UiTheme.sp(16))
	box.add_child(bottom)
	if pb.is_empty():
		bottom.add_child(_rich("No Pro Bowl was recorded for this season."))
	for conf in pb:
		bottom.add_child(_rich(_team_text("PRO BOWL: %s" % conf, pb[conf])))
	return box


func _team_text(title: String, by_group: Dictionary) -> String:
	var t: String = "[color=%s][b]%s[/b][/color]\n" % [GOLD, title]
	if by_group.is_empty():
		return t + "not recorded"
	for g in GROUPS:
		var ids: Array = by_group.get(g, [])
		if ids.is_empty():
			continue
		var names: Array = []
		for id in ids:
			names.append(_name(id) + ((" (%s)" % CareerAwards.kind_of(state, String(g), String(id))) if ["OL", "DL", "LB", "S"].has(String(g)) else ""))
		t += "[b]%s[/b]  %s\n" % [g, ", ".join(names)]
	return t


# ------------------------------------------------------------------ playoffs and standings

func _standings_tab(row: Dictionary) -> Control:
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", UiTheme.sp(16))
	split.add_child(_rich(_playoff_text(row)))
	split.add_child(_rich(_standings_text(row)))
	return split


func _playoff_text(row: Dictionary) -> String:
	var po: Dictionary = row.get("playoffs", {})
	var t: String = "[color=%s][b]PLAYOFFS[/b][/color]\n" % GOLD
	if po.is_empty():
		return t + "The bracket was not recorded for this season."
	var seeds: Dictionary = po.get("seeds", {})
	for conf in seeds:
		var names: Array = []
		var i: int = 1
		for tid in seeds[conf]:
			names.append("%d %s" % [i, tid])
			i += 1
		t += "%s seeds: %s\n" % [conf, ", ".join(names)]
	for rd in po.get("rounds", []):
		t += "\n[b]%s[/b]\n" % String(rd["label"])
		for g in rd["games"]:
			var w: String = String(g["winner"])
			var l: String = _other(g, w)
			t += "%s %d, %s %d%s\n" % [w, _score_of(g, w), l, _score_of(g, l), " (OT)" if bool(g.get("ot", false)) else ""]
	return t


func _standings_text(row: Dictionary) -> String:
	var t: String = "[color=%s][b]FINAL STANDINGS[/b][/color]\n" % GOLD
	if not state.standings.has(str(year)):
		return t + "not recorded"
	var s: Standings = Standings.from_dict(state.standings[str(year)])
	var seeds: Dictionary = (row.get("playoffs", {}) as Dictionary).get("seeds", {})
	for conf in state.league.conferences:
		for div in conf["divisions"]:
			t += "\n[b]%s[/b]\n" % String(div["id"])
			for tid in s.order(div["teams"]):
				var r: Dictionary = s.teams[tid]
				var seed_no: int = (seeds.get(String(conf["id"]), []) as Array).find(tid) + 1
				t += "%-4s %2d-%2d%s   PF %d  PA %d%s\n" % [tid, int(r["w"]), int(r["l"]), ("-%d" % int(r["t"])) if int(r["t"]) > 0 else "", int(r["pf"]), int(r["pa"]), ("   seed %d" % seed_no) if seed_no > 0 else ""]
	return t
