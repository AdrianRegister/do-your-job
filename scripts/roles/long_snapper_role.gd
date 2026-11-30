class_name LongSnapperRole
extends KickingRole
## The long snapper: he snaps on every field goal, extra point and punt of his team. The kicker and the punter choose their kicks; he
## chooses the snap (quick or placed) and, on a punt, whether to block first or release downfield.

const SLOTS: Array = ["LS"]


func _init(t: Team, s: String) -> void:
	job = "LS"
	super(t, s)
	me = t.special("LS")
	group_label = "Long snapper"
	tally.merge({"snaps_fg": 0, "fga": 0, "fgm": 0, "fg_exp": 0.0, "xpa": 0, "xpm": 0, "punts": 0, "blocked": 0, "fg_blocked": 0, "val": 0.0})


func card_stat_keys() -> Array:
	return ["snap_accuracy", "snap_speed", "blocking"]


func involved(ctx: PlayContext) -> bool:
	return ctx.kind != "scrimmage" and bool(ctx.kick.get("user_ls", false)) and kicks("LS")


func choice_groups(ctx: PlayContext, _m: Matchup) -> Array:
	return KickChoices.snap_groups(ctx.kind) if involved(ctx) else []


func assignment_text(ctx: PlayContext) -> String:
	return card_text(ctx)


func card_text(ctx: PlayContext) -> String:
	match ctx.kind:
		"field_goal":
			return "[b]Snap for a %d-yard field goal.[/b] %s kicks. The rush comes from a unit coached by %s.\n[color=#9aa7b8]A quick snap beats the rush; a placed one gives the kick its best chance.[/color]" % [
					int(ctx.kick.get("dist", 0)), ctx.off_team.special("K").full_name, ctx.def_team.st_name]
		"xp":
			return "[b]Snap for the extra point.[/b] %s kicks." % ctx.off_team.special("K").full_name
		"punt":
			return "[b]Snap for the punt from your %d.[/b] [b]%s[/b] calls a %s punt; %s punts. The rush: %s.\n[color=#9aa7b8]You can block first or release with the gunners.[/color]" % [
					ctx.ball_on, ctx.off_team.st_name, String(ctx.kick.get("call", "standard")), ctx.off_team.special("P").full_name,
					"a block try is called" if String(ctx.kick.get("rcall", "return")) == "rush" else "a normal rush"]
	return ""


func record(ctx: PlayContext, res: PlayResult) -> void:
	if res.outcome.begins_with("fake"):
		return        # a fake is not a kick: it is the coordinator's call and nobody's grade
	if ctx.kind == "scrimmage" or on_bench() or ctx.off_team != team or not bool(ctx.kick.get("user_ls", false)):
		return
	tally["snaps"] = int(tally["snaps"]) + 1
	_note_picks_ls(ctx)
	var sp: Dictionary = res.special
	match ctx.kind:
		"field_goal":
			var dist: int = int(sp.get("dist", 0))
			tally["fga"] += 1
			tally["fg_exp"] += SpecialTeams.average_fg(dist)
			if bool(sp.get("good", false)):
				tally["fgm"] += 1
			if bool(sp.get("blocked", false)):
				tally["fg_blocked"] += 1
		"xp":
			tally["xpa"] += 1
			if bool(sp.get("good", false)):
				tally["xpm"] += 1
		"punt":
			tally["punts"] += 1
			if String(sp.get("kind", "")) == "blocked":
				tally["blocked"] += 1
				tally["val"] += -12.0
			else:
				tally["val"] += float(sp.get("net", 40)) - 40.0


func _note_picks_ls(ctx: PlayContext) -> void:
	var counts: Dictionary = tally["choices"]
	for gid in ctx.choices:
		var per: Dictionary = counts.get(String(gid), {})
		var k: String = String(ctx.choices[gid])
		per[k] = int(per.get(k, 0)) + 1
		counts[String(gid)] = per


func grade() -> float:
	if int(tally["snaps"]) <= 0:
		return -1.0
	var n_fg: int = int(tally["fga"])
	var fg_part: float = 25.0 * (float(tally["fgm"]) - float(tally["fg_exp"])) / (float(n_fg) + 3.0) if n_fg > 0 else 0.0
	var xp_part: float = 20.0 * (float(tally["xpm"]) - 0.9475 * float(tally["xpa"])) / (float(tally["xpa"]) + 5.0) if int(tally["xpa"]) > 0 else 0.0
	var pn: int = int(tally["punts"])
	var p_part: float = clampf(1.6 * float(tally["val"]) / float(pn), -14.0, 14.0) if pn > 0 else 0.0
	return clampf(70.0 + fg_part + xp_part + p_part, 20.0, 99.0)


func live_stat_lines() -> Array:
	return ["Snaps: %d (%d field goals, %d extra points, %d punts)" % [int(tally["snaps"]), int(tally["fga"]), int(tally["xpa"]), int(tally["punts"])],
			"Kicks made on your snaps: %d of %d field goals, %d of %d extra points" % [int(tally["fgm"]), int(tally["fga"]), int(tally["xpm"]), int(tally["xpa"])]]


func recap_rows() -> Array:
	var rows: Array = []
	var g: float = grade()
	rows.append(["Snapping grade", "n/a" if g < 0.0 else "%d  (%s)" % [roundi(g), OffensiveLinemanRole.grade_word(g)]])
	rows.append(["Snaps", str(tally["snaps"])])
	rows.append(["Field goals on your snaps", "%d / %d  (an average snapper and kicker make %.1f)" % [int(tally["fgm"]), int(tally["fga"]), float(tally["fg_exp"])]])
	rows.append(["Field goals blocked", str(tally["fg_blocked"])])
	rows.append(["Extra points on your snaps", "%d / %d" % [int(tally["xpm"]), int(tally["xpa"])]])
	rows.append(["Punts snapped (blocked)", "%d (%d)" % [int(tally["punts"]), int(tally["blocked"])]])
	rows.append(["Choices used", _choice_summary()])
	return rows
