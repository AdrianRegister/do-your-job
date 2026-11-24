class_name GameState
extends RefCounted
## Simplified NFL rules: 4 quarters, 4 downs for 10, TD/PAT/FG/safety scoring,
## punts, turnovers, 10-yard holding penalties. No overtime unless start() is given options.overtime (the playoffs):
## then a tie after regulation goes to sudden-death overtime periods (the first score wins); otherwise ties stand.
## start() options: quarter_seconds (game length: 810 normal, 405 = a half-length game), overtime (bool), seed (int).
## `ball_on` is measured in yards from the OFFENSE's own goal line (1-99).

const QUARTER_SECONDS: int = 810
const REST_PER_SNAP: float = 2.5      # energy regained per snap while off the field
const MAX_OT_PERIODS: int = 4         # after this many scoreless overtime periods a coin flip decides it

var playbook: Playbook
var rng: RandomNumberGenerator
var resolver: PlayResolver
var user_team: Team
var opp_team: Team
var offense: Team
var second_half_receiver: Team
var ball_on: int = 25
var down: int = 1
var to_go: int = 10
var quarter: int = 1
var clock: int = QUARTER_SECONDS
var quarter_seconds: int = QUARTER_SECONDS   # the length of a quarter (and of each overtime period)
var overtime_enabled: bool = false           # playoff rules: a tie after four quarters goes to sudden-death overtime
var ot_periods: int = 0                      # overtime periods started so far
var ot_receiver: Team                        # who received the kickoff in the current overtime period
var ended_in_ot: bool = false
var observer: Callable = Callable()   # called with (ctx, res) at the start of apply_result
var game_seed: int = 0                       # the seed this game was started with (0 = random)
var score: Dictionary = {}
var game_over: bool = false
var plays_run: int = 0
var tracker: StatTracker
var role: PlayerRole              # the human's role (optional; records recap stats)
var sub_log: Array = []           # substitutions made before the current snap
var momentum: float = 0.0         # offense momentum earned by the HUMAN lineman's play (user team only)
var flavor: float = 0.0           # the role's own flavored channel (e.g. a WR's QB trust); user team only
var timeouts: Dictionary = {}     # team id -> timeouts left this half
var clock_running: bool = false   # the last play left the clock running (matters for spikes)
var momentum_events: Array = []   # lines about momentum swings, shown after the snap

const MOMENTUM_CAP: float = 3.0   # rating points
const MOMENTUM_DECAY: float = 0.85  # per snap


func start(user: Team, opp: Team, pb: Playbook, options: Dictionary = {}) -> void:
	playbook = pb
	rng = RandomNumberGenerator.new()
	game_seed = int(options.get("seed", 0))
	if game_seed != 0:
		rng.seed = game_seed   # a seeded game replays exactly (same plays, same score)
	else:
		rng.randomize()
	quarter_seconds = int(options.get("quarter_seconds", QUARTER_SECONDS))
	overtime_enabled = bool(options.get("overtime", false))
	ot_periods = 0
	ot_receiver = null
	ended_in_ot = false
	resolver = PlayResolver.new(pb, rng)
	user_team = user
	opp_team = opp
	user.reset()
	opp.reset()
	# two teams in near-identical colors (e.g. Jets vs Eagles): the opponent wears its alternate
	user.color = user.base_color
	opp.color = opp.base_color
	var gap: Vector3 = Vector3(user.color.r - opp.color.r, user.color.g - opp.color.g, user.color.b - opp.color.b)
	if gap.length() < 0.4:
		opp.color = opp.alt_color
	tracker = StatTracker.new([user.id, opp.id])
	sub_log = []
	momentum = 0.0
	flavor = 0.0
	timeouts = {user.id: 3, opp.id: 3}
	clock_running = false
	momentum_events = []
	offense = user
	second_half_receiver = opp
	score = {user.id: 0, opp.id: 0}
	ball_on = 25
	down = 1
	to_go = 10
	quarter = 1
	clock = quarter_seconds
	game_over = false
	plays_run = 0


## Applies one of the human's pre-snap choices (a button press). Safe to call again to change it.
func choose(role_: PlayerRole, ctx: PlayContext, m: Matchup, group_id: String, key: String) -> void:
	var grp: Dictionary = role_.find_group(ctx, m, group_id)
	if grp.is_empty():
		return
	match String(grp["handler"]):
		"matchup", "read_matchup":
			# remove what this group applied before, then apply the new option
			var prev: Dictionary = ctx.choice_fx.get(group_id, {})
			var prev_bonus: float = float(prev.get("bonus", 0.0))
			if role_.side == "offense":
				m.off_bonus -= prev_bonus
			else:
				m.def_bonus -= prev_bonus
			ctx.run_fx.erase(group_id)
			var prev_help: Matchup = prev.get("help_m", null)
			if prev_help != null:
				prev_help.off_bonus -= float(prev.get("help_bonus", 0.0))
			ctx.choice_fx.erase(group_id)
			for o in grp["options"]:
				if String(o["key"]) == key:
					var fx: Dictionary = {"bonus": float(o["bonus"]), "hold": float(o["hold"]), "stamina": float(o["stamina"]),
							"hidden": String(grp["handler"]) == "read_matchup"}
					if role_.side == "offense":
						m.off_bonus += float(o["bonus"])
					else:
						m.def_bonus += float(o["bonus"])
					# a "help" option (e.g. a TE chip) lifts a teammate's pass-block rep
					var help: Dictionary = o.get("help", {})
					if not help.is_empty():
						for om in ctx.matchups:
							if om.role == "rush" and om.off_slot == String(help["slot"]):
								om.off_bonus += float(help["bonus"])
								fx["help_m"] = om
								fx["help_bonus"] = float(help["bonus"])
					ctx.choice_fx[group_id] = fx
					if not (o.get("fx", {}) as Dictionary).is_empty():
						ctx.run_fx[group_id] = o["fx"]
			m.hold_mult = ctx.hold_mult()
		"protection_call":
			resolver.apply_protection(ctx, key)
		"catch_style":
			ctx.choice_fx.erase(group_id)
			ctx.catch_fx = {}
			for o in grp["options"]:
				if String(o["key"]) == key:
					ctx.choice_fx[group_id] = {"bonus": 0.0, "hold": 1.0, "stamina": float(o["stamina"]), "hidden": true}
					var fx: Dictionary = (o.get("fx", {}) as Dictionary).duplicate()
					fx["slot"] = role_.slot
					ctx.catch_fx = fx
	ctx.choices[group_id] = key
	ctx.choices["_def_slot"] = role_.slot if role_.side == "defense" else ""


func defense() -> Team:
	return opp_team if offense == user_team else user_team


func other(team: Team) -> Team:
	return opp_team if team == user_team else user_team


# ------------------------------------------------------------------ text

func ordinal(n: int) -> String:
	return ["1st", "2nd", "3rd", "4th"][clampi(n - 1, 0, 3)]


func clock_text() -> String:
	return "%d:%02d" % [floori(clock / 60.0), clock % 60]


func spot_text() -> String:
	if ball_on == 50:
		return "midfield"
	if ball_on < 50:
		return "%s %d" % [offense.id, ball_on]
	return "%s %d" % [defense().id, 100 - ball_on]


func down_text() -> String:
	var dist: String = "Goal" if ball_on + to_go >= 100 else str(to_go)
	return "%s & %s" % [ordinal(down), dist]


func period_text() -> String:
	return "OT" if quarter >= 5 else "Q%d" % quarter


func is_overtime() -> bool:
	return quarter >= 5


func status_text() -> String:
	return "%s %s  |  %s at %s  |  %s ball" % [period_text(), clock_text(), down_text(), spot_text(), offense.id]


func scoreboard_text() -> String:
	return "%s %d   -   %s %d      %s  %s      %s at %s      TO %d-%d" % [
		user_team.id, score[user_team.id], opp_team.id, score[opp_team.id],
		period_text(), clock_text(), down_text(), spot_text(), int(timeouts[user_team.id]), int(timeouts[opp_team.id])]


# -------------------------------------------------------------- flow

func score_diff() -> int:
	return int(score[offense.id]) - int(score[defense().id])


## End-of-half / end-of-game situations the coach handles himself: kneel, spike, last-second kick,
## Hail Mary. Returns the play kind or "".
func _clock_special() -> String:
	if quarter != 2 and quarter != 4:
		return ""
	var diff: int = score_diff()
	var fg_dist: int = 100 - ball_on + 17
	# running out the clock with the lead
	if quarter == 4 and diff > 0 and down < 4:
		var limit: int = 40 * (4 - down) - 36 * int(timeouts[defense().id])
		if clock <= limit:
			return "kneel"
	if quarter == 2 and diff >= 0 and down < 4 and clock <= 30 and fg_dist > 57:
		return "kneel"
	if clock <= 10:
		if fg_dist <= 57 and (quarter == 2 or (diff <= 0 and diff >= -3)):
			return "field_goal"
		if quarter == 4 and diff <= -4 and diff >= -8 and ball_on >= 35:
			return "hail_mary"
		if quarter == 2 and ball_on >= 30:
			return "hail_mary"
	# stop the clock: spike it when the last play left it running and there are no timeouts
	if clock_running and clock >= 3 and clock <= 45 and int(timeouts[offense.id]) == 0 and down < 4 \
			and (quarter == 2 or (quarter == 4 and diff <= 0)):
		return "spike"
	return ""


func _fourth_down_choice() -> String:
	var fg_dist: int = 100 - ball_on + 17
	if quarter == 4 and clock <= 360 and score_diff() <= -4 and (ball_on >= 35 or clock <= 150):
		return "go"
	if fg_dist <= 53:
		return "field_goal"
	if ball_on >= 50 and to_go <= 2:
		return "go"
	if ball_on >= 40 and to_go <= 1:
		return "go"
	return "punt"


## The game situation the coordinators call against (down, distance, field position, score, clock).
func situation() -> Dictionary:
	return {"down": down, "to_go": to_go, "ball_on": ball_on, "quarter": mini(quarter, 4), "clock": clock, "diff": score_diff()}   # overtime reads as a late, close fourth quarter


func prepare_play() -> PlayContext:
	var def_team: Team = defense()
	sub_log = []
	for t in [user_team, opp_team]:
		var lead: int = int(score[t.id]) - int(score[other(t).id])
		t.garbage_time = quarter == 4 and clock <= 300 and lead > 17
	var ctx: PlayContext
	var choice: String = "go"
	var special: String = _clock_special()
	if special != "":
		choice = special
	elif down == 4:
		choice = _fourth_down_choice()
	var calls: Dictionary = {}
	if choice == "go":
		calls = Coordinator.call_pair(playbook, offense, def_team, to_go, rng, situation())
	# the coaches send the right bodies out for the personnel / package, then rest or rotate the tired ones
	var pd: Dictionary = playbook.personnel.get(String(calls.get("personnel", "11")), {})
	var kd: Dictionary = playbook.packages.get(String(calls.get("package", "base")), {})
	var off_active: Array = []
	for s in Team.BASE_OFF:
		off_active.append(String((pd.get("map", {}) as Dictionary).get(s, s)))
	var def_active: Array = []
	for s in Team.BASE_DEF:
		def_active.append(String((kd.get("map", {}) as Dictionary).get(s, s)))
	sub_log.append_array(offense.rotate_unit("offense", off_active))
	sub_log.append_array(def_team.rotate_unit("defense", def_active))
	if choice == "go":
		var pk: Array = _package_lines(offense, def_team, pd, kd, String(calls["personnel"]), String(calls["package"]))
		sub_log.append_array(pk)
		var off_role: bool = role != null and role.side == "offense" and offense == user_team
		var def_role: bool = role != null and role.side == "defense" and def_team == user_team
		var mom: float = momentum if off_role else 0.0
		ctx = resolver.build_context(offense, def_team, calls["play"], calls["call"], mom, String(calls["personnel"]), String(calls["package"]),
				momentum if def_role else 0.0, String(calls.get("formation", "")), String(calls.get("front", "")),
				String(calls.get("motion", "")), String(calls.get("shifted_from", "")), bool(calls.get("shift_caught", false)))
		if off_role:
			ctx.trust = flavor
			ctx.trust_slot = role.slot
		if def_role or off_role:
			ctx.human_slot = role.slot
		if def_role:
			if role.flavor_label() == "QB hesitation":
				ctx.hesitate = flavor
			elif role.flavor_label() == "Target avoidance":
				ctx.avoid = flavor
			elif role.flavor_label() == "QB rattled":
				ctx.rattle = flavor
			else:
				ctx.stuff = flavor
				if String(ctx.off_call["type"]) == "run":
					# the whole front plays better when the linebacker has the run stuffed
					for sm in ctx.matchups:
						if sm.role == "block":
							sm.def_bonus += flavor * 0.5
		var mm: Dictionary = calls.get("mismatch", {})
		if not mm.is_empty():
			ctx.mismatch = mm
			# the scheme is worth a little on top of the raw rating gap
			for rm in ctx.matchups:
				if (rm.role == "route" or rm.role == "route_rep") and rm.off_slot == String(mm["recv"]):
					if String(mm["by"]) == "OC":
						rm.off_bonus += 2.0
					else:
						rm.def_bonus += 2.0
		ctx.dc_read = bool(calls["dc_read"])
		ctx.audible = bool(calls["audible"])
		# The center makes the pass-protection call. A human center sees the (possibly misread)
		# defense and chooses; every other center is an AI who acts on his own read.
		if String(ctx.off_call["type"]) == "pass":
			ctx.prot_best = resolver.best_protection(ctx)
			ctx.prot_best_bonus = resolver.protection_value(ctx, ctx.prot_best)
			var center: Player = offense.player_at("C")
			if offense == user_team and role != null and role.read_ids(ctx).has("defense_look") and not role.on_bench():
				resolver.read_defense(ctx, center)
				resolver.apply_protection(ctx, "slide")   # the base call until he picks another
			else:
				resolver.apply_protection(ctx, resolver.ai_protection(ctx, center))
		# Any other read the human's role offers (e.g. a tight end's read of the coverage).
		var user_on_field: bool = (role != null and not role.on_bench()
				and ((role.side == "offense" and offense == user_team) or (role.side == "defense" and def_team == user_team)))
		if user_on_field:
			var book: ChoiceBook = ChoiceBook.shared()
			for rid in role.read_ids(ctx):
				if String(rid) != "defense_look":
					ctx.reads[rid] = book.make_look(String(rid), ctx, role.me, resolver.rng)
	else:
		ctx = PlayContext.new()
		ctx.kind = choice
		ctx.off_team = offense
		ctx.def_team = def_team
	ctx.down = down
	ctx.to_go = to_go
	ctx.ball_on = ball_on
	return ctx


## One log line per side when the grouping / package is not the base one.
func _package_lines(off: Team, def_team: Team, pd: Dictionary, kd: Dictionary, personnel: String, package: String) -> Array:
	var out: Array = []
	var ins: Array = []
	for base in pd.get("map", {}):
		var who: Player = off.player_at(String(pd["map"][base]))
		var gone: Player = off.player_at(String(base))
		ins.append("%s (%s) for %s" % [who.full_name, who.pos, gone.full_name])
	if not ins.is_empty():
		out.append("%s go %s: %s" % [off.nickname, String(pd.get("label", personnel)), ", ".join(ins)])
	var dins: Array = []
	for base in kd.get("map", {}):
		var who2: Player = def_team.player_at(String(kd["map"][base]))
		var gone2: Player = def_team.player_at(String(base))
		dins.append("%s for %s" % [who2.full_name, gone2.full_name])
	if not dins.is_empty():
		out.append("%s go %s: %s" % [def_team.nickname, String(kd.get("label", package)), ", ".join(dins)])
	return out


func execute(ctx: PlayContext) -> PlayResult:
	var res: PlayResult
	if ctx.kind == "kneel":
		res = _do_kneel()
	elif ctx.kind == "spike":
		res = _do_spike()
	elif ctx.kind == "hail_mary":
		res = _do_hail_mary()
	elif ctx.kind == "punt":
		res = _do_punt()
	elif ctx.kind == "field_goal":
		res = _do_field_goal()
	else:
		res = resolver.resolve(ctx)
		if res.outcome == "run" or res.outcome == "complete":
			if ball_on + res.yards >= 100:
				var raw: int = res.yards
				res.yards = 100 - ball_on
				# keep the narration in step with the clipped distance
				for i in res.lines.size():
					res.lines[i] = String(res.lines[i]).replace("for %d yard" % raw, "for %d yard" % res.yards)
				if res.outcome == "complete":
					res.air_yards = mini(res.air_yards, res.yards)
					res.yac_yards = res.yards - res.air_yards
				res.touchdown = true
				res.lines.append("TOUCHDOWN!")
	return res


func _do_kneel() -> PlayResult:
	var res := PlayResult.new()
	res.outcome = "run"
	res.yards = -1
	res.seconds = 40
	res.lines.append("%s take a knee and run the clock." % offense.nickname)
	return res


func _do_spike() -> PlayResult:
	var res := PlayResult.new()
	res.outcome = "incomplete"
	res.seconds = 2
	res.lines.append("%s spike the ball to stop the clock." % offense.nickname)
	return res


## A desperation heave into a crowd. Roughly 5-9% of them are caught for a touchdown.
func _do_hail_mary() -> PlayResult:
	var res := PlayResult.new()
	res.seconds = 6
	res.lines.append("HAIL MARY! %s launch it into the end zone..." % offense.nickname)
	var p: float = 0.085 if ball_on >= 55 else 0.045
	var r: float = rng.randf()
	if r < p:
		res.outcome = "complete"
		res.yards = 100 - ball_on
		res.air_yards = res.yards
		res.touchdown = true
		res.explosive = true
		res.lines.append("CAUGHT! A miracle touchdown!")
	elif r < p + 0.30:
		res.outcome = "interception"
		res.yards = 100 - ball_on
		res.lines.append("Intercepted in the end zone.")
	else:
		res.outcome = "incomplete"
		res.lines.append("Knocked down. No good.")
	return res


func _do_punt() -> PlayResult:
	var res := PlayResult.new()
	res.outcome = "punt"
	res.yards = clampi(roundi(rng.randfn(44.0, 5.0)), 30, 60)
	res.seconds = 12
	res.lines.append("%s punt it away %d yards." % [offense.nickname, res.yards])
	return res


func _do_field_goal() -> PlayResult:
	var res := PlayResult.new()
	var dist: int = 100 - ball_on + 17
	var p: float = 0.62
	if dist <= 30:
		p = 0.97
	elif dist <= 40:
		p = 0.92
	elif dist <= 50:
		p = 0.80
	res.seconds = 8
	res.lines.append("%s attempt a %d-yard field goal." % [offense.nickname, dist])
	res.outcome = "field_goal_good" if rng.randf() < p else "field_goal_miss"
	return res


## Mutates game state from a result. Returns extra event lines for the log.
func apply_result(ctx: PlayContext, res: PlayResult) -> Array:
	var ev: Array = []
	momentum_events = []
	var pre_off: Team = offense
	var pre_diff: int = score_diff()
	var pre_clock: int = clock
	plays_run += 1
	if observer.is_valid():
		observer.call(ctx, res)   # career mode: the league ledger watches every play (empty in Quick Game)
	tracker.record(offense.id, ctx, res)
	tracker.record_players(offense, defense(), ctx, res)
	if role != null:
		role.record(ctx, res)
		var mres: Dictionary = role.momentum_delta(ctx, res)
		var md: float = float(mres.get("delta", 0.0))
		momentum = clampf(momentum * MOMENTUM_DECAY + md, -MOMENTUM_CAP, MOMENTUM_CAP)
		role.note_momentum(md, momentum)
		var fd: float = float(mres.get("flavor", 0.0))
		flavor = clampf(flavor * MOMENTUM_DECAY + fd, -MOMENTUM_CAP, MOMENTUM_CAP)
		role.note_flavor(fd, flavor)
		if absf(md) >= 0.45 and String(mres.get("note", "")) != "":
			momentum_events.append(String(mres["note"]))
	else:
		momentum = momentum * MOMENTUM_DECAY
	_tick_fatigue(ctx)
	var off_team: Team = offense
	var def_team: Team = defense()

	match res.outcome:
		"punt":
			var land: int = ball_on + res.yards
			if land >= 100:
				ev.append("Touchback.")
				_change_possession(20)
			else:
				_change_possession(100 - land)
		"field_goal_good":
			_add_score(off_team, 3)
			ev.append("The kick is GOOD! %s +3." % off_team.nickname)
			if game_over:
				ev.append("--- FINAL (overtime) ---")
			_kickoff_to(def_team)
		"field_goal_miss":
			ev.append("No good! %s take over." % def_team.nickname)
			_change_possession(maxi(20, 107 - ball_on))
		"penalty":
			var new_ball: int = mini(ball_on + res.yards, 99)
			if new_ball < 1:
				new_ball = maxi(1, ball_on / 2)
			to_go += ball_on - new_ball
			ball_on = new_ball
			if res.penalty_kind == "pi":
				to_go = mini(to_go, 0)   # pass interference is an automatic first down
			if to_go <= 0:   # a defensive penalty can give the offense a first down
				down = 1
				to_go = mini(10, 100 - ball_on)
				ev.append("Automatic first down.")
		"interception", "fumble_lost":
			var spot: int = clampi(ball_on + res.yards, 1, 100)
			var opp_start: int = 100 - spot
			if spot >= 100:
				opp_start = 20
				ev.append("Touchback.")
			opp_start += res.return_yards
			if opp_start >= 100:
				ev.append("%s return it all the way!" % def_team.nickname)
				_touchdown(def_team, ev)
			else:
				_change_possession(maxi(opp_start, 1))
				ev.append("%s ball at %s." % [def_team.nickname, spot_text()])
		_:
			_apply_scrimmage(res, ev)

	ev.append_array(momentum_events)
	res.seconds = _clock_seconds(pre_off, pre_diff, pre_clock, ctx, res, ev)
	clock -= res.seconds
	if clock <= 0 and not game_over:
		_end_quarter(ev)
	return ev


## Hurry-up, timeouts and clock-killing: the seconds a snap really takes near the end of a half.
func _clock_seconds(off: Team, diff: int, c: int, ctx: PlayContext, res: PlayResult, ev: Array) -> int:
	var s: int = res.seconds
	clock_running = false
	if ctx.kind != "scrimmage" or not ["run", "complete", "sack", "fumble_lost"].has(res.outcome) or res.touchdown:
		return s
	var def_t: Team = other(off)
	var hurry: bool = (quarter == 2 and c <= 120 and diff <= 0) or (quarter == 4 and diff < 0 and c <= 240)
	if hurry:
		if int(timeouts[off.id]) > 0 and c <= 120 and s > 12 and rng.randf() < 0.7:
			timeouts[off.id] = int(timeouts[off.id]) - 1
			ev.append("%s call a timeout (%d left)." % [off.nickname, int(timeouts[off.id])])
			return 5
		clock_running = res.outcome == "run" or res.outcome == "complete"
		return mini(s, rng.randi_range(11, 16))
	if quarter == 4 and diff > 0 and c <= 240:
		# the leader grinds it out; the trailing defense burns timeouts to save time
		if int(timeouts[def_t.id]) > 0 and c <= 150 and rng.randf() < 0.8:
			timeouts[def_t.id] = int(timeouts[def_t.id]) - 1
			ev.append("%s call a timeout (%d left)." % [def_t.nickname, int(timeouts[def_t.id])])
			return 5
		return maxi(s, 38)
	return s


func _apply_scrimmage(res: PlayResult, ev: Array) -> void:
	if res.touchdown:
		_touchdown(offense, ev)
		return
	var new_spot: int = ball_on + res.yards
	if new_spot <= 0:
		var scorer: Team = defense()
		_add_score(scorer, 2)
		ev.append("SAFETY! %s +2." % scorer.nickname)
		if game_over:
			ev.append("--- FINAL (overtime) ---")
		offense = scorer
		ball_on = 35
		down = 1
		to_go = 10
		return
	ball_on = new_spot
	if res.yards >= to_go:
		down = 1
		to_go = mini(10, 100 - ball_on)
		ev.append("First down!")
		tracker.bump(offense.id, "first_downs")
	else:
		down += 1
		to_go -= res.yards
		if down > 4:
			ev.append("Turnover on downs.")
			_change_possession(100 - ball_on)


func _touchdown(team: Team, ev: Array) -> void:
	_add_score(team, 6)
	if game_over:   # a touchdown in overtime is sudden death: no extra point
		ev.append("TOUCHDOWN %s! They win it in overtime." % team.nickname)
		ev.append("--- FINAL (overtime) ---")
		return
	if rng.randf() < 0.94:
		_add_score(team, 1)
		ev.append("TOUCHDOWN %s! Extra point is good. (+7)" % team.nickname)
	else:
		ev.append("TOUCHDOWN %s! The extra point is missed. (+6)" % team.nickname)
	_kickoff_to(other(team))


func _add_score(team: Team, pts: int) -> void:
	score[team.id] = int(score[team.id]) + pts
	if quarter >= 5 and overtime_enabled:
		game_over = true   # sudden death: the first score in overtime wins
		ended_in_ot = true


func _kickoff_to(team: Team) -> void:
	offense = team
	ball_on = 25
	down = 1
	to_go = 10


func _change_possession(new_ball_on: int) -> void:
	offense = defense()
	ball_on = clampi(new_ball_on, 1, 99)
	down = 1
	to_go = mini(10, 100 - ball_on)


func _tick_fatigue(ctx: PlayContext) -> void:
	# an aggressive (or economical) technique costs the human lineman extra (or less) energy
	if role != null and ctx.stamina_mult() != 1.0 and not role.on_bench() and role.is_on_field(ctx):
		role.me.drain_mult = ctx.stamina_mult()
	var mult: float = 1.0 if ctx.kind == "scrimmage" else 0.3
	var wear: float = 1.0
	if role != null and role.side == "offense" and ctx.off_team == user_team and not role.on_bench():
		wear = role.defense_drain_mult(flavor)   # e.g. a back who punishes tacklers wears the defense down
	ctx.off_team.tick("offense", REST_PER_SNAP, mult, ctx.active_off())
	ctx.def_team.tick("defense", REST_PER_SNAP, mult * wear, ctx.active_def())


## Starts a (sudden-death) overtime period: a coin toss picks the first receiver, later periods alternate.
func _start_overtime(ev: Array) -> void:
	ot_periods += 1
	quarter = 5
	clock = quarter_seconds
	timeouts = {user_team.id: 2, opp_team.id: 2}
	clock_running = false
	if ot_receiver == null:
		ot_receiver = user_team if rng.randf() < 0.5 else opp_team
	else:
		ot_receiver = other(ot_receiver)
	ev.append("--- Overtime ---" if ot_periods == 1 else "--- Overtime, period %d ---" % ot_periods)
	ev.append("%s receive the kickoff." % ot_receiver.nickname)
	_kickoff_to(ot_receiver)


func _end_quarter(ev: Array) -> void:
	var rest: float = 35.0 if quarter == 2 else 8.0
	user_team.recover_all(rest)
	opp_team.recover_all(rest)
	if quarter == 2:
		ev.append("--- Halftime ---")
		quarter = 3
		clock = quarter_seconds
		timeouts = {user_team.id: 3, opp_team.id: 3}
		clock_running = false
		_kickoff_to(second_half_receiver)
	elif quarter == 4:
		if overtime_enabled and int(score[user_team.id]) == int(score[opp_team.id]):
			_start_overtime(ev)
		else:
			clock = 0
			game_over = true
			ev.append("--- FINAL ---")
	elif quarter >= 5:
		clock = 0
		if ot_periods < MAX_OT_PERIODS:
			_start_overtime(ev)
		else:
			# a scoreless marathon: the coin flip decides it (one point, which ends the game)
			var winner: Team = user_team if rng.randf() < 0.5 else opp_team
			ev.append("Still tied after %d overtime periods: a coin flip decides it for %s." % [ot_periods, winner.nickname])
			_add_score(winner, 1)
			ev.append("--- FINAL (overtime) ---")
	else:
		ev.append("--- End of quarter %d ---" % quarter)
		quarter += 1
		clock = quarter_seconds
