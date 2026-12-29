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
##   pp_snaps, pp_press        an offensive lineman's pass-protection snaps (a man dropping into coverage included) and pressures allowed: the NFL's
##                             pressure rate allowed = pp_press / pp_snaps (see StatTracker.is_pass_pro)
##   cov_tgt, cov_rec, cov_yds, cov_int, cov_pd     as the defender covering the target
##   rsnaps_CB, rsnaps_NB      a corner's snaps graded as an outside corner / as the nickel or dime corner (the awards' NB group)
##   the box-score keys of StatTracker (pass_att, rush_yds, rec, sacks, solo, ast, ...)

var lines: Dictionary = {}          # uid -> Dictionary of counters
var plays: int = 0
var last_ratings: Dictionary = {}   # uid -> the game rating each player earned in THIS game (see GameRating)
var _roles: Dictionary = {}         # "uid|group" -> the PlayerRole grading him in that position (the same grade the human gets)
const GRADE_MIN_SNAPS: int = 8
var slot_seen: Dictionary = {}       # pid -> the slot he first lined up in


## The key a player is counted under: his career record id, or team + name in a Quick Game (which has no records).
static func pid(p: Player) -> String:
	return p.uid if p.uid != "" else "%s:%s" % [p.team_id, p.full_name]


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
	_grade_play(ctx, res)
	for s in ctx.active_off():
		var op: Player = ctx.off_team.players.get(s)
		if op != null:
			add(pid(op), "snaps")
			add(pid(op), "snaps_off")
			if not slot_seen.has(pid(op)):
				slot_seen[pid(op)] = String(s)
	for s2 in ctx.active_def():
		var dp: Player = ctx.def_team.players.get(s2)
		if dp != null:
			add(pid(dp), "snaps")
			add(pid(dp), "snaps_def")
			if not slot_seen.has(pid(dp)):
				slot_seen[pid(dp)] = String(s2)
	if res.outcome == "incomplete" and res.miss_reason != "" and res.target_slot != "":
		var qbp: Player = ctx.off_team.players.get("QB")
		if qbp != null:
			add(pid(qbp), "miss_" + res.miss_reason)
		var tp: Player = ctx.off_team.players.get(res.target_slot)
		if tp != null and res.miss_reason == "dropped":
			add(pid(tp), "drops")
	for m0 in res.matchups:
		if StatTracker.is_pass_pro(m0):
			add(pid(m0.off_player), "pp_snaps")
			if StatTracker.pp_pressure(m0):
				add(pid(m0.off_player), "pp_press")
	for m in res.matchups:
		var mm: Matchup = m
		if not mm.rolled or mm.off_player == null or mm.def_player == null:
			continue
		var role: String = mm.role
		add(pid(mm.off_player), "o_" + role)
		add(pid(mm.def_player), "d_" + role)
		if mm.won:
			add(pid(mm.off_player), "o_%s_w" % role)
		else:
			add(pid(mm.def_player), "d_%s_w" % role)
		if role == "rush":
			if mm.won:
				add(pid(mm.off_player), "o_rush_clean")
			else:
				add(pid(mm.def_player), "pressures")
				add(pid(mm.off_player), "pressures_allowed")
		elif role == "route" and res.target_slot != "" and mm.off_slot == res.target_slot:
			add(pid(mm.def_player), "cov_tgt")
			match res.pass_outcome():      # (a catch fumbled away is still a catch allowed)
				"complete":
					add(pid(mm.def_player), "cov_rec")
					add(pid(mm.def_player), "cov_yds", float(res.yards))
				"interception":
					add(pid(mm.def_player), "cov_int")
				"incomplete":
					if res.defended_by == mm.def_slot:
						add(pid(mm.def_player), "cov_pd")
					else:
						add(pid(mm.def_player), "cov_missed_by_qb")


## The role group (RoleRegistry) a field slot belongs to ("" = quarterbacks and the rest have no role).
static func slot_group(slot: String) -> String:
	if slot in ["LT", "LG", "C", "RG", "RT"]:
		return "OL"
	if slot.begins_with("WR"):
		return "WR"
	if slot == "TE" or slot == "RB":
		return slot
	if slot.begins_with("DE") or slot.begins_with("DT"):
		return "DL"
	if slot.begins_with("LB"):
		return "LB"
	if slot == "CB3" or slot == "CB4":
		return "NB"      # the nickel and dime corners (NickelRole)
	if slot.begins_with("CB"):
		return "CB"
	if slot.begins_with("S_"):
		return "S"
	return ""


## Every player who takes the field gets a shadow role per position he plays, fed with each snap exactly as the human's role is.
func _grade_play(ctx: PlayContext, res: PlayResult) -> void:
	for t in [ctx.off_team, ctx.def_team]:
		for s in (t as Team).players:
			var p: Player = (t as Team).players[s]
			var g: String = slot_group(String(s))
			if p == null or g == "" or _roles.has(pid(p) + "|" + g):
				continue
			var r: PlayerRole = RoleRegistry.create(g, t, String(s))
			r.strict_snaps = true
			r.light = true
			_roles[pid(p) + "|" + g] = r
	for key in _roles:
		var role: PlayerRole = _roles[key]
		var grp: String = String(key).get_slice("|", 1)
		for s2 in role.team.players:          # follows him to his slot; a slot of another position is a different role
			if role.team.players[s2] == role.me:
				if slot_group(String(s2)) == grp:
					role.slot = String(s2)
				break
		role.record(ctx, res)


## His game grade: the snap-weighted average of his role grades (-1 = no role / too few snaps).
func _role_grade(uid: String) -> float:
	var tot: float = 0.0
	var wsum: float = 0.0
	for key in _roles:
		if not String(key).begins_with(uid + "|"):
			continue
		var role: PlayerRole = _roles[key]
		var n: float = float(role.tally.get("snaps", 0))
		if n < float(GRADE_MIN_SNAPS):
			continue
		var gr: float = role.grade()
		if gr >= 0.0:
			tot += gr * n
			wsum += n
	return tot / wsum if wsum > 0.0 else -1.0


func _roles_cover(uid: String) -> bool:
	for key in _roles:
		if String(key).begins_with(uid + "|"):
			return true
	return false


## At the end of the game: copies the tracker's box-score lines onto the players' ledger lines and counts the game for
## everyone who was on the field.
func absorb_box(gs: GameState) -> void:
	var by_name: Dictionary = {}
	for t in [gs.user_team, gs.opp_team]:
		for p in (t as Team).all_players():
			by_name["%s:%s" % [(t as Team).id, (p as Player).full_name]] = pid((p as Player))
	for k in gs.tracker.players:
		var uid: String = String(by_name.get(k, ""))
		if uid == "":
			continue
		var box: Dictionary = gs.tracker.players[k]
		for key in box:
			if typeof(box[key]) == TYPE_INT or typeof(box[key]) == TYPE_FLOAT:
				add(uid, String(key), float(box[key]))
	for uid_st in gs.st_lines:         # kickers, punters and returners: their counters join the ledger (they have no snaps and no role grade)
		for key_st in gs.st_lines[uid_st]:
			add(String(uid_st), String(key_st), float(gs.st_lines[uid_st][key_st]))
		add(String(uid_st), "games")
	for uid2 in lines:
		if float((lines[uid2] as Dictionary).get("snaps", 0.0)) > 0.0:
			add(String(uid2), "games")
	# every player's game rating: the season average is rating_t / 10 / rating_n (rating_t = the ratings in tenths, so whole numbers add up exactly)
	var pos_of: Dictionary = {}
	for t2 in [gs.user_team, gs.opp_team]:
		for p2 in (t2 as Team).all_players():
			pos_of[pid((p2 as Player))] = (p2 as Player).pos
	for key in _roles:
		var grp: String = String(key).get_slice("|", 1)
		if grp == "CB" or grp == "NB":
			var n: float = float((_roles[key] as PlayerRole).tally.get("snaps", 0))
			if n > 0.0:
				add(String(key).get_slice("|", 0), "rsnaps_" + grp, n)
	last_ratings = {}
	for uid3 in lines.keys():
		var gr: float = _role_grade(String(uid3))      # the human's grading, for everyone with a role
		if gr < 0.0 and not _roles_cover(String(uid3)):
			gr = GameRating.rate(String(pos_of.get(uid3, "")), lines[uid3])      # quarterbacks (no role): the box-score estimate
		if gr >= 0.0:
			gr = roundf(gr * 10.0) / 10.0
			last_ratings[uid3] = gr
			add(String(uid3), "rating_t", roundf(gr * 10.0))      # (in tenths: whole numbers add up exactly, so saves reload identically)
			add(String(uid3), "rating_n", 1.0)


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


## Everyone's game line and rating as things stand (no counters are changed, so it can be shown at the recap before the career merges the
## game): {pid: {name, team, number, pos, slot, snaps, rating (-1 = none), d (box score + rep counters)}}.
func preview(gs: GameState) -> Dictionary:
	var out: Dictionary = {}
	var box_of: Dictionary = {}
	for k in gs.tracker.players:
		box_of[String(k)] = gs.tracker.players[k]
	for t in [gs.user_team, gs.opp_team]:
		for pl in (t as Team).all_players():
			var p: Player = pl
			var id: String = pid(p)
			if not lines.has(id) or float((lines[id] as Dictionary).get("snaps", 0.0)) <= 0.0:
				continue
			var d: Dictionary = (lines[id] as Dictionary).duplicate()
			var box: Dictionary = box_of.get("%s:%s" % [p.team_id, p.full_name], {})
			for key in box:
				if typeof(box[key]) == TYPE_INT or typeof(box[key]) == TYPE_FLOAT:
					d[key] = float(d.get(key, 0.0)) + float(box[key])
			var gr: float = _role_grade(id)
			if gr < 0.0 and not _roles_cover(id):
				gr = GameRating.rate(p.pos, d)
			out[id] = {"name": p.full_name, "team": p.team_id, "number": p.number, "pos": p.pos, "slot": String(slot_seen.get(id, "")),
					"snaps": int(d.get("snaps", 0.0)), "rating": roundf(gr * 10.0) / 10.0 if gr >= 0.0 else -1.0, "d": d}
	return out
