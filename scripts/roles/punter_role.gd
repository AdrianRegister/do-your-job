class_name PunterRole
extends KickingRole
## The punter: every punt of his team. The head coach decides to punt, the special teams coordinator calls it (standard or
## directional) and the other coordinator calls the return; the punter chooses the technique and the aim into the wind.

const SLOTS: Array = ["P"]


func _init(t: Team, s: String) -> void:
	job = "P"
	super(t, s)
	me = t.special("P")
	group_label = "Punter"
	tally.merge({"punts": 0, "gross": 0.0, "net": 0.0, "in20": 0, "tb": 0, "fc": 0, "out": 0, "blocked": 0, "ret_yds": 0.0, "ret_n": 0, "long": 0, "val": 0.0})


func card_stat_keys() -> Array:
	return ["punt_power", "punt_accuracy", "hang_time"]


func assignment_text(ctx: PlayContext) -> String:
	return card_text(ctx)


func card_text(ctx: PlayContext) -> String:
	var call: String = String(ctx.kick.get("call", "standard"))
	var rcall: String = String(ctx.kick.get("rcall", "return"))
	var s: String = "[b]Punt from your %d.[/b] [b]%s[/b] calls a [color=#ffd54a]%s[/color] punt" % [ctx.ball_on, ctx.off_team.st_name, call]
	s += "; [b]%s[/b] answers with %s.\n" % [ctx.def_team.st_name, {"return": "a return", "safe": "a fair catch", "rush": "[color=#ff8a80]a rush (a block try)[/color]"}.get(rcall, "a return")]
	s += "[b]The flag:[/b] %s" % String((ctx.kick.get("hint", {}) as Dictionary).get("text", "calm"))
	var site_text: String = String((ctx.kick.get("site", {}) as Dictionary).get("text", ""))
	if site_text != "":
		s += "\n[color=#9aa7b8]%s[/color]" % site_text
	if ctx.ball_on >= 60:
		s += "\n[color=#9aa7b8]In their territory: a touchback costs you the yards, so pinning them matters more than distance.[/color]"
	return s


func record(ctx: PlayContext, res: PlayResult) -> void:
	if res.outcome.begins_with("fake"):
		return        # a fake is not a kick: it is the coordinator's call and nobody's grade
	if ctx.kind != "punt" or on_bench() or ctx.off_team != team or not bool(ctx.kick.get("user", false)):
		return
	tally["snaps"] = int(tally["snaps"]) + 1
	_note_picks(ctx)
	var sp: Dictionary = res.special
	var kind: String = String(sp.get("kind", ""))
	tally["punts"] += 1
	if kind == "blocked":
		tally["blocked"] += 1
		tally["val"] += -14.0
		return
	var net: float = float(sp.get("net", 0))
	tally["gross"] += float(sp.get("gross", 0))
	tally["net"] += net
	tally["long"] = maxi(int(tally["long"]), int(sp.get("gross", 0)))
	var v: float = net - 40.0
	if kind == "touchback":
		tally["tb"] += 1
		v -= 6.0
	elif int(sp.get("spot", 50)) <= 20:
		tally["in20"] += 1
		v += 6.0
	if kind == "fair_catch":
		tally["fc"] += 1
	elif kind == "out":
		tally["out"] += 1
	elif kind == "return":
		tally["ret_n"] += 1
		tally["ret_yds"] += float(sp.get("ret", 0))
	tally["val"] += v


func grade() -> float:
	var n: int = int(tally["punts"])
	if n <= 0:
		return -1.0
	return clampf(70.0 + 2.2 * float(tally["val"]) / float(n), 20.0, 99.0)


func live_stat_lines() -> Array:
	var out: Array = []
	var n: int = int(tally["punts"]) - int(tally["blocked"])
	out.append("Punts: %d%s" % [int(tally["punts"]), (", %.1f gross, %.1f net" % [float(tally["gross"]) / float(n), float(tally["net"]) / float(n)]) if n > 0 else ""])
	out.append("Inside the 20: %d, touchbacks: %d" % [int(tally["in20"]), int(tally["tb"])])
	return out


func recap_rows() -> Array:
	var rows: Array = []
	var g: float = grade()
	var n: int = int(tally["punts"]) - int(tally["blocked"])
	rows.append(["Punting grade", "n/a" if g < 0.0 else "%d  (%s)" % [roundi(g), OffensiveLinemanRole.grade_word(g)]])
	rows.append(["Punts", str(tally["punts"])])
	rows.append(["Gross average", "n/a" if n <= 0 else "%.1f  (NFL: about 46)" % (float(tally["gross"]) / float(n))])
	rows.append(["Net average", "n/a" if n <= 0 else "%.1f  (NFL: about 41)" % (float(tally["net"]) / float(n))])
	rows.append(["Longest", str(tally["long"])])
	rows.append(["Inside the 20", str(tally["in20"])])
	rows.append(["Touchbacks", str(tally["tb"])])
	rows.append(["Fair catches forced", str(tally["fc"])])
	rows.append(["Out of bounds", str(tally["out"])])
	rows.append(["Returned (average yards)", "%d (%s)" % [int(tally["ret_n"]), "n/a" if int(tally["ret_n"]) == 0 else "%.1f" % (float(tally["ret_yds"]) / float(tally["ret_n"]))]])
	rows.append(["Blocked", str(tally["blocked"])])
	rows.append_array(_wind_rows())
	return rows
