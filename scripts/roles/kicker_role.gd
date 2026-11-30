class_name KickerRole
extends KickingRole
## The kicker: every field goal, extra point and kickoff of his team. The coordinator calls the kickoff (deep, directional, squib,
## onside); the head coach decides to kick; the kicker decides how.

const SLOTS: Array = ["K"]


func _init(t: Team, s: String) -> void:
	job = "K"
	super(t, s)
	me = t.special("K")
	group_label = "Kicker"
	tally.merge({"fga": 0, "fgm": 0, "fg_exp": 0.0, "fga_50": 0, "fgm_50": 0, "fg_long": 0, "fg_blocked": 0, "xpa": 0, "xpm": 0, "xp_exp": 0.0,
			"ko": 0, "ko_tb": 0, "ko_start_sum": 0.0, "ko_ret": 0, "ko_flight": 0.0, "ko_out": 0, "onside": 0, "onside_won": 0, "points": 0})


func card_stat_keys() -> Array:
	return ["kick_power", "kick_accuracy", "kickoff"]


func assignment_text(ctx: PlayContext) -> String:
	return card_text(ctx)


func card_text(ctx: PlayContext) -> String:
	var wind_line: String = "[b]The flag:[/b] %s" % String((ctx.kick.get("hint", {}) as Dictionary).get("text", "calm"))
	var site_text: String = String((ctx.kick.get("site", {}) as Dictionary).get("text", ""))
	if site_text != "":
		wind_line += "\n[color=#9aa7b8]%s[/color]" % site_text
	match ctx.kind:
		"field_goal":
			var chance: float = quoted_chance(ctx)
			return "[b]Field goal from %d yards.[/b] %s\n[color=#9aa7b8]Your read puts the kick at about %d%% with the picks below.[/color]" % [
					int(ctx.kick.get("dist", 0)), wind_line, roundi(chance * 100.0)]
		"xp":
			return "[b]Extra point (33 yards).[/b] %s\n[color=#9aa7b8]Your read puts it at about %d%%.[/color]" % [wind_line, roundi(quoted_chance(ctx) * 100.0)]
		"kickoff":
			var call: String = String(ctx.kick.get("call", "deep"))
			var what: Dictionary = {"deep": "a deep kick: reach the end zone for the touchback, or pin the returner.",
					"directional": "a directional kick to the sideline: a returner who cannot cut back, a shorter return.",
					"squib": "a squib: a low, short ball to keep it out of a dangerous returner's hands.",
					"onside": "an ONSIDE KICK: the ball must go ten yards and you have to get it back.",
					"surprise": "a SURPRISE ONSIDE KICK: the hands team is not set for it, so you have a real chance to get it back."}
			return "[b]Kickoff.[/b] %s calls %s\n%s" % [ctx.off_team.st_name, String(what.get(call, "a kickoff")), wind_line]
	return ""


func quoted_chance(ctx: PlayContext) -> float:
	var hint: Dictionary = ctx.kick.get("hint", {})
	var read: Dictionary = {"along": float(hint.get("along", 0.0)), "cross": float(hint.get("cross", 0.0))}
	var kind: String = ctx.kind
	var dist: int = int(ctx.kick.get("dist", 33))
	var fx: Dictionary = KickChoices.effects(kind, ctx.choices, read, dist)
	fx["dshift"] = float(fx.get("dshift", 0.0)) + float((ctx.kick.get("site", {}) as Dictionary).get("dshift", 0.0))
	var k: Player = KickChoices.adjusted(me, fx.get("stats", {}))
	if kind == "xp":
		return SpecialTeams.xp_chance(k, float(fx.get("dshift", 0.0)))
	var ls: Player = team.special("LS")
	return SpecialTeams.fg_chance(k, ls, float(dist) + float(fx.get("dshift", 0.0))) * (1.0 - 0.01 * float(fx.get("block", 1.0)))


func record(ctx: PlayContext, res: PlayResult) -> void:
	if res.outcome.begins_with("fake"):
		return        # a fake is not a kick: it is the coordinator's call and nobody's grade
	if ctx.kind == "scrimmage" or ctx.kind == "punt" or on_bench():
		return
	if ctx.off_team != team:
		return
	if not bool(ctx.kick.get("user", false)):
		return
	tally["snaps"] = int(tally["snaps"]) + 1
	_note_picks(ctx)
	var sp: Dictionary = res.special
	match ctx.kind:
		"field_goal":
			var dist: int = int(sp.get("dist", 0))
			tally["fga"] += 1
			tally["fg_exp"] += SpecialTeams.average_fg(dist)
			tally["fg_long"] = maxi(int(tally["fg_long"]), dist) if bool(sp.get("good", false)) else int(tally["fg_long"])
			if bool(sp.get("good", false)):
				tally["fgm"] += 1
				tally["points"] += 3
			if bool(sp.get("blocked", false)):
				tally["fg_blocked"] += 1
			if dist >= 50:
				tally["fga_50"] += 1
				if bool(sp.get("good", false)):
					tally["fgm_50"] += 1
		"xp":
			tally["xpa"] += 1
			tally["xp_exp"] += SpecialTeams.AVERAGE_XP
			if bool(sp.get("good", false)):
				tally["xpm"] += 1
				tally["points"] += 1
		"kickoff":
			var kind: String = String(sp.get("kind", ""))
			tally["ko"] += 1
			if kind == "onside_won" or kind == "onside_lost":
				tally["onside"] += 1
				if kind == "onside_won":
					tally["onside_won"] += 1
				return
			tally["ko_flight"] += float(sp.get("flight", 0))
			tally["ko_start_sum"] += float(sp.get("start", 30))
			if kind == "touchback":
				tally["ko_tb"] += 1
			elif kind == "out":
				tally["ko_out"] += 1
			elif kind == "return" or kind == "td":
				tally["ko_ret"] += 1


func _fg_part() -> float:
	var n: int = int(tally["fga"])
	if n == 0:
		return 0.0
	return 40.0 * (float(tally["fgm"]) - float(tally["fg_exp"])) / (float(n) + 2.0)


func _xp_part() -> float:
	var n: int = int(tally["xpa"])
	if n == 0:
		return 0.0
	return 40.0 * (float(tally["xpm"]) - float(tally["xp_exp"])) / (float(n) + 4.0)


func _ko_part() -> float:
	var n: int = int(tally["ko"]) - int(tally["onside"])
	if n <= 0:
		return 0.0
	return clampf((31.0 - float(tally["ko_start_sum"]) / float(n)) * 1.2, -10.0, 10.0)


func grade() -> float:
	if int(tally["snaps"]) <= 0:
		return -1.0
	return clampf(70.0 + _fg_part() + _xp_part() + _ko_part(), 20.0, 99.0)


func live_stat_lines() -> Array:
	var out: Array = []
	out.append("Field goals: %d/%d%s" % [int(tally["fgm"]), int(tally["fga"]), (" (long %d)" % int(tally["fg_long"])) if int(tally["fgm"]) > 0 else ""])
	out.append("Extra points: %d/%d" % [int(tally["xpm"]), int(tally["xpa"])])
	var n: int = int(tally["ko"]) - int(tally["onside"])
	out.append("Kickoffs: %d, %d touchbacks%s" % [int(tally["ko"]), int(tally["ko_tb"]), (", average start %d" % roundi(float(tally["ko_start_sum"]) / float(n))) if n > 0 else ""])
	return out


func recap_rows() -> Array:
	var rows: Array = []
	var g: float = grade()
	rows.append(["Kicking grade", "n/a" if g < 0.0 else "%d  (%s)" % [roundi(g), OffensiveLinemanRole.grade_word(g)]])
	rows.append(["Kicks taken", str(tally["snaps"])])
	var n: int = int(tally["fga"])
	rows.append(["Field goals", "n/a" if n == 0 else "%d / %d  (an average kicker from the same spots makes %.1f)" % [int(tally["fgm"]), n, float(tally["fg_exp"])]])
	rows.append(["Longest made", "n/a" if int(tally["fgm"]) == 0 else "%d yards" % int(tally["fg_long"])])
	rows.append(["From 50 or more", "%d / %d" % [int(tally["fgm_50"]), int(tally["fga_50"])]])
	rows.append(["Blocked", str(tally["fg_blocked"])])
	rows.append(["Extra points", "%d / %d" % [int(tally["xpm"]), int(tally["xpa"])]])
	var kn: int = int(tally["ko"]) - int(tally["onside"])
	rows.append(["Kickoffs (touchbacks)", "%d (%d)" % [int(tally["ko"]), int(tally["ko_tb"])]])
	rows.append(["Average kickoff start for them", "n/a" if kn <= 0 else "the %d  (NFL: about the 30)" % roundi(float(tally["ko_start_sum"]) / float(kn))])
	rows.append(["Kicked out of bounds", str(tally["ko_out"])])
	rows.append(["Onside kicks (recovered)", "%d (%d)" % [int(tally["onside"]), int(tally["onside_won"])]])
	rows.append(["Points scored by your leg", str(tally["points"])])
	rows.append_array(_wind_rows())
	return rows
