extends SceneTree
## For every rolled matchup in many games, tabulates what happened on the play against the defender's grade of the rep:
## DOM (defender dominant win), WIN, LOSS, BAD (defender beaten badly). Prints, per role and defensive group, how often the
## play still went badly for the defense after a dominant defender win, and well for the defense after a bad defender loss.
## godot --headless --path . --script res://tools/grade_outcome_audit.gd -- [games per team]

const ROLES: Array = ["block", "carry", "pursuit", "route", "route_rep", "help", "rush", "screen", "yac", "wr_block"]
var table: Dictionary = {}      # "role|grp|grade" -> counters


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var per_team: int = int(args[0]) if args.size() > 0 else 4
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for i in ids.size():
		for g in per_team:
			var oid: String = ids[(i + 1 + g) % ids.size()]
			if oid == ids[i]:
				oid = ids[(i + 2 + g) % ids.size()]
			var gs := GameState.new()
			gs.start(teams[ids[i]], teams[oid], pb)
			gs.role = RoleRegistry.create("S", teams[ids[i]], "S_F")
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				_tally(ctx, res)
				gs.apply_result(ctx, res)
	_print()
	quit()


func _grp(slot: String) -> String:
	if slot.begins_with("S_"):
		return "S"
	if slot.begins_with("CB"):
		return "CB"
	if slot.begins_with("LB"):
		return "LB"
	if slot.begins_with("DE") or slot.begins_with("DT"):
		return "DL"
	if slot.begins_with("WR"):
		return "WR"
	if slot.begins_with("TE"):
		return "TE"
	if slot == "RB" or slot == "FB" or slot == "QB":
		return slot
	return "OL"


func _tally(ctx: PlayContext, res: PlayResult) -> void:
	if res.matchups.is_empty() or ctx.off_call.get("type", "") == "":
		return
	var is_run: bool = String(ctx.off_call.get("type", "")) == "run"
	var o: String = res.outcome
	if o == "penalty" or o == "punt" or o == "field_goal_good" or o == "field_goal_miss":
		return
	var def_bad: bool = res.touchdown or res.explosive or (res.yards >= 12 and (o == "complete" or o == "run"))
	var def_good: bool
	if is_run:
		def_good = res.yards <= 1 or o == "fumble_lost"
	else:
		def_good = o == "incomplete" or o == "interception" or o == "sack" or o == "fumble_lost"
	for m in res.matchups:
		if not m.rolled or not ROLES.has(m.role):
			continue
		if not is_run and (m.role == "route" or m.role == "route_rep" or m.role == "help" or m.role == "yac") and m.off_slot != res.target_slot:
			continue      # the ball did not go to this receiver
		if is_run and (m.role == "route" or m.role == "route_rep" or m.role == "help" or m.role == "rush" or m.role == "screen"):
			continue
		# two entries: the offensive player's rep and the defender's rep, each graded from his own side
		var og: String = ("DOM" if m.grade == "DOMINANT WIN" else "WIN") if m.won else ("BAD" if m.grade == "BEATEN BADLY" else "LOSS")
		var dg: String = ("BAD" if m.grade == "DOMINANT WIN" else "LOSS") if m.won else ("DOM" if m.grade == "BEATEN BADLY" else "WIN")
		_add(_grp(String(m.off_slot)), "off", m.role, is_run, og, def_bad, def_good, res, o)
		_add(_grp(String(m.def_slot)), "def", m.role, is_run, dg, def_good, def_bad, res, o)


## `good` / `bad` are from the side of the player whose rep this is.
func _add(pos: String, side: String, role: String, is_run: bool, g: String, good: bool, bad: bool, res: PlayResult, o: String) -> void:
	var key: String = "%s|%s|%s|%s|%s" % [pos, side, role, "run" if is_run else "pass", g]
	var c: Dictionary = table.get(key, {"n": 0, "bad": 0, "good": 0, "td": 0, "yds": 0.0, "int": 0, "comp": 0, "sack": 0})
	c["n"] += 1
	c["bad"] += 1 if bad else 0
	c["good"] += 1 if good else 0
	c["td"] += 1 if res.touchdown else 0
	c["int"] += 1 if o == "interception" else 0
	c["comp"] += 1 if o == "complete" else 0
	c["sack"] += 1 if o == "sack" else 0
	c["yds"] += float(res.yards)
	table[key] = c


func _print() -> void:
	var keys: Array = table.keys()
	keys.sort()
	print("pos|side|role|play|grade (from that player's own side): n, % bad for his side, % good for his side, avg yards, %complete, %TD, %INT, %sack")
	for k in keys:
		var c: Dictionary = table[k]
		var n: float = float(c["n"])
		print("%-34s n=%5d bad %4.1f%% good %4.1f%% yds %5.2f comp %4.1f%% td %3.1f%% int %3.1f%% sack %3.1f%%" % [k, c["n"], 100.0 * c["bad"] / n, 100.0 * c["good"] / n, c["yds"] / n, 100.0 * c["comp"] / n, 100.0 * c["td"] / n, 100.0 * c["int"] / n, 100.0 * c["sack"] / n])
