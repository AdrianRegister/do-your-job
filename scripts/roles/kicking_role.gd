class_name KickingRole
extends PlayerRole
## What the kicker (K) and the punter (P) have in common. They are not field slots: the man is the team's special(job) and his
## "snaps" are his kicks (a field goal, an extra point and a kickoff for the kicker, a punt for the punter). The coordinator calls the
## kick; he chooses the execution (KickChoices): technique, trajectory and the aim into the wind.

const JOB: String = ""            # "K" or "P" (set by the subclasses)

var job: String = "K"


func _init(t: Team, s: String) -> void:
	super(t, s)
	_set_tally()


func _set_tally() -> void:
	tally = {"snaps": 0, "bench_snaps": 0, "choices": {}, "aim_n": 0, "aim_best": 0, "reads_n": 0, "reads_right": 0, "wind_sum": 0.0}


## Is this man the one who takes his team's kicks of this job? (the backup does not kick)
func kicks(j: String) -> bool:
	return j == job and team.special(job) == me


func on_bench() -> bool:
	return team.special(job) != me


func sync_slot() -> void:
	slot = job


func primary_matchup(_ctx: PlayContext) -> Matchup:
	return null


## Does a human kick this one? (the kicks of the other team, and every snap of a scrimmage, are not his)
func involved(ctx: PlayContext) -> bool:
	return ctx.kind != "scrimmage" and bool(ctx.kick.get("user", false)) and kicks(_job_of(ctx.kind))


func is_on_field(ctx: PlayContext) -> bool:
	return involved(ctx)


func _job_of(kind: String) -> String:
	return "P" if kind == "punt" else "K"


func choice_groups(ctx: PlayContext, _m: Matchup) -> Array:
	return KickChoices.groups(ctx.kind, ctx.kick) if involved(ctx) else []


func presnap_groups(ctx: PlayContext, m: Matchup) -> Array:
	return choice_groups(ctx, m)


func hides_play() -> bool:
	return false


func momentum_label() -> String:
	return "Your kicking"


# ----------------------------------------------------------------- the card

## The read of the wind and what the kick is, in the words of the card.
func card_text(ctx: PlayContext) -> String:
	return ""


## The odds the kicker would quote now from his READ of the wind and his current picks (not the truth).
func quoted_chance(_ctx: PlayContext) -> float:
	return -1.0


# --------------------------------------------------------------- recording

func _note_picks(ctx: PlayContext) -> void:
	var counts: Dictionary = tally["choices"]
	for gid in ctx.choices:
		var per: Dictionary = counts.get(String(gid), {})
		var k: String = String(ctx.choices[gid])
		per[k] = int(per.get(k, 0)) + 1
		counts[String(gid)] = per
	var wind: Dictionary = ctx.kick.get("wind", {})
	if not wind.is_empty():
		# did he aim the way that costs least against the REAL wind, and did the read point the right way?
		var best_key: String = "center"
		var best_pen: float = 1e9
		for a in KickChoices.AIM:
			var pen: float = KickChoices.cross_penalty(wind, String(a["key"]))
			if pen < best_pen - 0.01:
				best_pen = pen
				best_key = String(a["key"])
		tally["aim_n"] = int(tally["aim_n"]) + 1
		if KickChoices.cross_penalty(wind, String(ctx.choices.get("aim", "center"))) <= best_pen + 0.6:
			tally["aim_best"] = int(tally["aim_best"]) + 1
		var hint: Dictionary = ctx.kick.get("hint", {})
		if absf(float(wind.get("cross", 0.0))) >= 4.0:
			tally["reads_n"] = int(tally["reads_n"]) + 1
			if signf(float(hint.get("cross", 0.0))) == signf(float(wind["cross"])):
				tally["reads_right"] = int(tally["reads_right"]) + 1
		tally["wind_sum"] = float(tally["wind_sum"]) + sqrt(pow(float(wind.get("cross", 0.0)), 2.0) + pow(float(wind.get("along", 0.0)), 2.0))


func _choice_summary() -> String:
	var parts: Array = []
	for gid in tally["choices"]:
		var per: Dictionary = tally["choices"][gid]
		var bits: Array = []
		for k in per:
			bits.append("%s %d" % [String(k), int(per[k])])
		parts.append("%s: %s" % [String(gid), ", ".join(bits)])
	return "none" if parts.is_empty() else "; ".join(parts)


func _wind_rows() -> Array:
	var rows: Array = []
	var n: int = int(tally["aim_n"])
	rows.append(["Aim chosen well (against the real wind)", "n/a" if n == 0 else "%d of %d" % [int(tally["aim_best"]), n]])
	rows.append(["Wind reads that pointed the right way", "n/a" if int(tally["reads_n"]) == 0 else "%d of %d" % [int(tally["reads_right"]), int(tally["reads_n"])]])
	rows.append(["Average wind", "n/a" if n == 0 else "%d mph" % roundi(float(tally["wind_sum"]) / float(n))])
	rows.append(["Choices used", _choice_summary()])
	return rows
