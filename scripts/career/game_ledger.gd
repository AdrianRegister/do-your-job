class_name GameLedger
extends RefCounted
## The league's all-player ledger. One instance watches ONE game (GameState.observer) and counts, for every player on the
## field, what the engine already decides play by play: snaps, rep results by role, coverage targets, pressures, plus the
## box score that StatTracker keeps. Season totals are plain dictionaries (uid -> counters) merged with merge_into().
##
## Counter names (all numbers):
##   snaps, snaps_off, snaps_def, games
##   o_<role> / o_<role>_w     reps and wins as the OFFENSE player of a rep (roles: block, rush, screen, route, carry, yac)
##   d_<role> / d_<role>_w     reps and wins as the DEFENSE player (a defender wins when the offense does not)
##   pressures, pressures_allowed     a pass-rush rep the defender won / the blocker lost
##   cov_tgt, cov_rec, cov_yds, cov_int, cov_pd     as the defender covering the target
##   the box-score keys of StatTracker (pass_att, rush_yds, rec, sacks, solo, ast, ...)

var lines: Dictionary = {}          # uid -> Dictionary of counters
var plays: int = 0


func add(uid: String, key: String, v: float = 1.0) -> void:
	if uid == "":
		return
	if not lines.has(uid):
		lines[uid] = {}
	var d: Dictionary = lines[uid]
	d[key] = float(d.get(key, 0.0)) + v


## The observer for GameState: call with (ctx, res) at the start of apply_result.
func observe(ctx: PlayContext, res: PlayResult) -> void:
	if ctx.kind != "scrimmage":
		return
	plays += 1
	for s in ctx.active_off():
		var op: Player = ctx.off_team.players.get(s)
		if op != null:
			add(op.uid, "snaps")
			add(op.uid, "snaps_off")
	for s2 in ctx.active_def():
		var dp: Player = ctx.def_team.players.get(s2)
		if dp != null:
			add(dp.uid, "snaps")
			add(dp.uid, "snaps_def")
	for m in res.matchups:
		var mm: Matchup = m
		if not mm.rolled or mm.off_player == null or mm.def_player == null:
			continue
		var role: String = mm.role
		add(mm.off_player.uid, "o_" + role)
		add(mm.def_player.uid, "d_" + role)
		if mm.won:
			add(mm.off_player.uid, "o_%s_w" % role)
		else:
			add(mm.def_player.uid, "d_%s_w" % role)
		if role == "rush":
			if mm.won:
				add(mm.off_player.uid, "o_rush_clean")
			else:
				add(mm.def_player.uid, "pressures")
				add(mm.off_player.uid, "pressures_allowed")
		elif role == "route" and res.target_slot != "" and mm.off_slot == res.target_slot:
			add(mm.def_player.uid, "cov_tgt")
			match res.outcome:
				"complete":
					add(mm.def_player.uid, "cov_rec")
					add(mm.def_player.uid, "cov_yds", float(res.yards))
				"interception":
					add(mm.def_player.uid, "cov_int")
				"incomplete":
					add(mm.def_player.uid, "cov_pd")


## At the end of the game: copies the tracker's box-score lines onto the players' ledger lines and counts the game for
## everyone who was on the field.
func absorb_box(gs: GameState) -> void:
	var by_name: Dictionary = {}
	for t in [gs.user_team, gs.opp_team]:
		for p in (t as Team).all_players():
			by_name["%s:%s" % [(t as Team).id, (p as Player).full_name]] = (p as Player).uid
	for k in gs.tracker.players:
		var uid: String = String(by_name.get(k, ""))
		if uid == "":
			continue
		var box: Dictionary = gs.tracker.players[k]
		for key in box:
			if typeof(box[key]) == TYPE_INT or typeof(box[key]) == TYPE_FLOAT:
				add(uid, String(key), float(box[key]))
	for uid2 in lines:
		if float((lines[uid2] as Dictionary).get("snaps", 0.0)) > 0.0:
			add(String(uid2), "games")


## Adds this game's lines into a season ledger.
func merge_into(season: Dictionary) -> void:
	merge_lines(season, lines)


static func merge_lines(season: Dictionary, other: Dictionary) -> void:
	for uid in other:
		if not season.has(uid):
			season[uid] = {}
		var d: Dictionary = season[uid]
		var src: Dictionary = other[uid]
		for k in src:
			d[k] = float(d.get(k, 0.0)) + float(src[k])
