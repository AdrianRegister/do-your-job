class_name PlayerPageScreen
extends Control
## One player's page: who he is, his status and contract, his ratings, his accolades, his season-by-season stats (the current season
## live), his career totals, the Hall of Fame score and his history. Opened by clicking a row of the player stats table. Set `state`
## and `player_id` before adding it to the tree. Signal `closed` goes back to the table.

signal closed

const MUTED := Color(0.62, 0.68, 0.76)
const GOLD := Color(1.0, 0.84, 0.3)
const GREEN := Color(0.43, 0.87, 0.48)

## Stat keys in the order they are shown, with their column labels.
const KEY_LABELS: Array = [["pass_att", "ATT"], ["pass_cmp", "CMP"], ["pass_yds", "PASS YDS"], ["pass_td", "PASS TD"], ["ints", "INT"],
	["rush_att", "CAR"], ["rush_yds", "RUSH YDS"], ["rush_td", "RUSH TD"], ["tgt", "TGT"], ["rec", "REC"], ["rec_yds", "REC YDS"], ["rec_td", "REC TD"], ["drops", "DROP"],
	["tackles", "TKL"], ["tfl", "TFL"], ["sacks", "SACK"], ["pd", "PD"], ["def_ints", "INT"], ["ff", "FF"], ["fr", "FR"], ["pressures", "PRESS"],
	["cov_tgt", "COV TGT"], ["cov_rec", "COV REC"], ["cov_yds", "COV YDS"], ["pressures_allowed", "PRESS ALLOWED"],
	["fgm", "FGM"], ["fga", "FGA"], ["fgm_50", "50+ M"], ["fga_50", "50+ A"], ["xpm", "XPM"], ["xpa", "XPA"], ["ko", "KO"], ["ko_tb", "KO TB"],
	["punts", "PUNTS"], ["punt_yds", "PUNT YDS"], ["punt_net", "NET YDS"], ["punt_in20", "IN 20"], ["punt_tb", "PUNT TB"], ["punt_blocked", "BLK"],
	["kr", "KR"], ["kr_yds", "KR YDS"], ["kr_td", "KR TD"], ["pr", "PR"], ["pr_yds", "PR YDS"], ["pr_fc", "FC"], ["fumbles", "FUM"],
	["gun_reps", "GUN REPS"], ["gun_wins", "GUN WINS"], ["downs", "DOWNED"], ["st_tackles", "ST TKL"]]

var state: CareerState
var player_id: String = ""
var back_text: String = "Back to the table"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.09, 0.12)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	scroll.add_child(root)
	_build(root)


func _label(text: String, size: int = 14, color: Color = Color(1, 1, 1), wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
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
	return _label(text, 16, GOLD, false)


func _build(root: VBoxContainer) -> void:
	var rec: PlayerRecord = state.players[player_id]
	var is_user: bool = player_id == state.user_player_id
	var top := HBoxContainer.new()
	root.add_child(top)
	top.add_child(_label(rec.name, 30, GOLD if is_user else Color(1, 1, 1), false))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var back := Button.new()
	back.text = back_text
	back.pressed.connect(func() -> void: closed.emit())
	top.add_child(back)
	var team: String = (state.rosters[rec.team_id] as TeamRoster).display_name() if rec.team_id != "" and state.rosters.has(rec.team_id) else "no team"
	var bits: Array = ["#%d" % rec.number, DepthRules.detail_of(rec), team, "age %d" % rec.age]
	if rec.height_in > 0 and rec.weight_lb > 0:
		bits.append("%d in, %d lb" % [rec.height_in, rec.weight_lb])
	if rec.college != "":
		bits.append(rec.college)
	root.add_child(_label("  ·  ".join(bits), 15, MUTED))
	root.add_child(_label(_status_text(rec), 15, GREEN))
	if not rec.injury.is_empty():
		root.add_child(_label("INJURED: " + InjuryCare.describe(rec), 15, Color(1.0, 0.5, 0.5)))
	elif rec.rust > 0:
		root.add_child(_label("Back from injury: rusty for %d more game%s." % [rec.rust, "" if rec.rust == 1 else "s"], 13, MUTED))
	if is_user and InjuryCare.durability_note(rec) != "":
		root.add_child(_label(InjuryCare.durability_note(rec), 13, MUTED))
	# ratings
	var ovr: int = roundi(CareerProgression.overall(rec))
	var pot_text: String = ""
	if is_user:
		pot_text = "Maximum potential %s." % String(rec.potential.get("letter", "?"))
	elif rec.status != "retired" and rec.age <= 24 and rec.potential.has("scouted_letter"):
		pot_text = "Scouting report: potential %s (scouts can be wrong)." % String(rec.potential["scouted_letter"])
	root.add_child(_head("RATINGS"))
	root.add_child(_label("Overall %d.  %s" % [ovr, pot_text], 15))
	var grid := GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	root.add_child(grid)
	for k in rec.stats:
		grid.add_child(_label(String(k).replace("_", " ").capitalize(), 13, MUTED, false))
		var bar := ProgressBar.new()
		bar.min_value = 25
		bar.max_value = 99
		bar.value = float(rec.stats[k])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(120, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(bar)
		grid.add_child(_label(str(roundi(float(rec.stats[k]))), 13, Color(1, 1, 1), false))
	# accolades
	root.add_child(_head("ACCOLADES"))
	var counts: Dictionary = rec.accolade_counts()
	if counts.is_empty():
		root.add_child(_label("None yet.", 14, MUTED))
	else:
		var summary: Array = []
		for k2 in counts:
			summary.append("%s x%d" % [k2, int(counts[k2])])
		root.add_child(_label(", ".join(summary), 15, GOLD))
		var by_year: Dictionary = {}
		for a in rec.accolades:
			var y: int = int(a["season"])
			if not by_year.has(y):
				by_year[y] = []
			by_year[y].append(String(a["award"]) + ((" (" + String(a["detail"]) + ")") if String(a.get("detail", "")) != "" and not String(a["award"]).begins_with("All-Pro") and not String(a["award"]).begins_with("Pro Bowl") else ""))
		var years: Array = by_year.keys()
		years.sort()
		for y2 in years:
			root.add_child(_label("%d: %s" % [y2, ", ".join(by_year[y2])], 13, MUTED))
	# seasons
	root.add_child(_head("SEASON BY SEASON"))
	_seasons_table(root, rec)
	# hall of fame
	var hof: Dictionary = HallOfFame.evaluate(rec)
	root.add_child(_head("HALL OF FAME"))
	var inducted: bool = false
	for e in (state.hall["inducted"] as Array):
		if String(e["id"]) == player_id:
			inducted = true
	root.add_child(_label(_hof_text(rec, inducted, hof), 14, GREEN if inducted else Color(1, 1, 1)))
	# draft, contract, combine, history
	root.add_child(_head("DRAFT AND CONTRACT"))
	var d: Dictionary = rec.draft
	var dtext: String = "Undrafted." if bool(d.get("undrafted", false)) else ("Drafted in %d: round %d, pick %d, by %s." % [int(d.get("season", 0)), int(d.get("round", 0)), int(d.get("pick", 0)), String(d.get("team", ""))] if int(d.get("round", 0)) > 0 else "Not part of a draft class in this career (a player from the starting rosters).")
	root.add_child(_label(dtext, 14))
	if String(rec.contract.get("level", "")) != "":
		root.add_child(_label("Contract: %s, %d years left, %s." % [String(rec.contract["level"]), int(rec.contract.get("years", 0)), String(rec.contract.get("team", ""))], 14))
	if rec.combine.has("results"):
		var parts: Array = []
		for dr in Combine.drills():
			if rec.combine["results"].has(dr):
				var v: float = float(rec.combine["results"][dr])
				parts.append("%s %s" % [Combine.label(String(dr)), ("%.2f" % v) if String(dr) in ["forty", "cone", "shuttle"] else str(roundi(v))])
		root.add_child(_label("Combine: " + "; ".join(parts) + ". Athletic score %s, grade %s." % [str(rec.combine.get("athletic", "-")), str(roundi(float(rec.combine.get("grade", 0))))], 13, MUTED))
	if not rec.history.is_empty():
		root.add_child(_head("HISTORY"))
		for h in rec.history.slice(maxi(0, rec.history.size() - 8)):
			root.add_child(_label("%s: %s" % [str(h.get("season", "")), String(h.get("text", ""))], 13, MUTED))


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


## The season lines: one row per season on his record, plus the live current season, and a career total.
func _seasons_table(root: VBoxContainer, rec: PlayerRecord) -> void:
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
	if rows.is_empty():
		root.add_child(_label("No games played yet.", 14, MUTED))
		return
	# the stat columns he actually has
	var keys: Array = []
	for kl in KEY_LABELS:
		for r in rows:
			var rw: Dictionary = r["row"]
			var v: float = float(rw.get(kl[0], 0.0)) if kl[0] != "tackles" else float(rw.get("solo", 0.0)) + float(rw.get("ast", 0.0)) + float(rw.get("tackles", 0.0))
			if v != 0.0 and not keys.has(kl):
				keys.append(kl)
	var tree := Tree.new()
	tree.hide_root = true
	tree.columns = 7 + keys.size()
	tree.column_titles_visible = true
	tree.custom_minimum_size = Vector2(0, 34 + 24 * (rows.size() + 1))
	tree.add_theme_font_size_override("font_size", 13)
	var titles: Array = ["SEASON", "TEAM", "AGE", "OVR", "GP", "SNAPS", "RTG"]
	for i in titles.size():
		tree.set_column_title(i, titles[i])
		tree.set_column_expand(i, i == 0)
		tree.set_column_custom_minimum_width(i, 70 if i != 0 else 120)
	for j in keys.size():
		tree.set_column_title(7 + j, String(keys[j][1]))
		tree.set_column_expand(7 + j, false)
		tree.set_column_custom_minimum_width(7 + j, 64 + (28 if String(keys[j][1]).length() > 6 else 0))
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
		tot.set_custom_color(c2, GOLD)
		tot.set_text_alignment(c2, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(tree)
