class_name GameState
extends RefCounted
## Simplified NFL rules: 4 quarters, 4 downs for 10, TD/PAT/FG/safety scoring,
## punts, turnovers, 10-yard holding penalties. No overtime unless start() is given options.overtime: true (the playoffs)
## sends a tie after regulation to sudden-death overtime periods (the first score wins) until someone scores; "regular" (the
## NFL regular season) plays one sudden-death period of 10 minutes (2/3 of a quarter) and a game still tied after it is a tie.
## start() options: quarter_seconds (game length: 810 normal, 405 = a half-length game), overtime (bool or "regular"), seed (int).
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
var overtime_enabled: bool = false           # a tie after four quarters goes to sudden-death overtime
var ot_regular: bool = false                 # regular-season overtime: one 10-minute period, then a tie stands
var ot_periods: int = 0                      # overtime periods started so far
var ot_receiver: Team                        # who received the kickoff in the current overtime period
var ended_in_ot: bool = false
var user_bonus: float = 0.0               # career: rating points on the user's own reps (scheme mastery, film study, readiness)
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
var injuries_on: bool = false     # career games: players can get hurt (Quick Game: no injuries)
var injury_events: Array = []     # every injury of this game: {uid, name, team_id, pos, injury, type, weeks, series, snap, user}

var record_kicks: bool = false     # the UI wants the kickoffs the computer takes (for their animation)
var kick_log: Array = []          # those kickoffs, oldest first: {team (the receiving team), ko (the roll), call}
var opening_pending: bool = false  # the opening kickoff has not been played yet (it is played by the first prepare_play, once the role and the site are set)
var conv_team: Team = null        # the team that just scored and is going for two: the next snap is its try from the 2-yard line
var kick_queue: Array = []        # kicks a HUMAN kicker takes, in order ({kind: "xp" | "kickoff", team}); empty in every game without a human kicker
var wind_base: float = -1.0       # the game's wind speed in mph (a stadium's typical wind, or a random one for a human kicker); -1 = not drawn yet
var site: Dictionary = {}         # where the game is played (Stadiums.effects): the wind, the cold and the altitude; {} = a neutral, calm site
var st_lines: Dictionary = {}     # special teams counters of this game: GameLedger.pid -> {fga, fgm, punts, ko, kr, ...} (absorbed into the ledger at the end)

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
	injuries_on = bool(options.get("injuries", false))
	injury_events = []
	quarter_seconds = int(options.get("quarter_seconds", QUARTER_SECONDS))
	var ot_opt: Variant = options.get("overtime", false)
	ot_regular = ot_opt is String and String(ot_opt) == "regular"
	overtime_enabled = ot_regular or (ot_opt is bool and bool(ot_opt))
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
	st_lines = {}
	kick_queue = []
	kick_log = []
	wind_base = -1.0
	site = {}
	opening_pending = bool(options.get("opening_kickoff", true))   # the user's team receives (the coin toss), so the drive starts from a real kickoff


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
	if conv_team != null:
		return "Two-point try"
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


## The farthest the ball can be (yards from the offense's own goal line) for a Hail Mary: closer than the opponent's 25 the offense runs a real play.
const HAIL_MARY_MAX: int = 75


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
	if quarter == 2 and diff >= 0 and down < 4 and clock <= 30 and _fg_p(fg_dist) < FG_FAR:
		return "kneel"
	# setting up a game-winning (or tying) kick: tied or down by a field goal late in the fourth quarter and in range. Run the
	# clock down with kneels so the opponent gets as little time as possible, then kick; short kicks (about 45 yards or less)
	# are the dependable ones, 54 to 57 yards is a coin flip (see below)
	if quarter == 4 and diff <= 0 and diff >= -3 and down < 4 and _fg_p(fg_dist) >= FG_DEPENDABLE:
		var burn: int = 40 * (4 - down)       # a kneel always costs 40 seconds, whatever the defense's timeouts
		if clock - burn >= 6 and clock - burn <= 25 and clock <= 150:
			return "kneel"
		if _fg_p(fg_dist) >= FG_SURE and clock <= 25 and clock - burn < 6:
			return "field_goal"      # no time left to drain: take the sure points now
	if clock <= 10:
		if _fg_p(fg_dist) >= FG_LAST and (quarter == 2 or (diff <= 0 and diff >= -3)):
			return "field_goal"
		if _fg_p(fg_dist) >= FG_LONG and (quarter == 2 or (diff <= 0 and diff >= -3)) and (quarter == 2 or _long_try()):
			return "field_goal"
		# (inside the opponent's 25 a real play at the end zone beats a heave: a Hail Mary is for when the ball is far away)
		if quarter == 4 and diff <= -4 and diff >= -8 and ball_on >= 35 and ball_on <= HAIL_MARY_MAX:
			return "hail_mary"
		if quarter == 2 and ball_on >= 30 and ball_on <= HAIL_MARY_MAX:
			return "hail_mary"
	# stop the clock: spike it when the last play left it running and there are no timeouts
	if clock_running and clock >= 3 and clock <= 45 and int(timeouts[offense.id]) == 0 and down < 4 \
			and (quarter == 2 or (quarter == 4 and diff <= 0)):
		return "spike"
	return ""


## A very long kick (54 to 57 yards) when it would win or tie the game: a coin flip, decided once per drive so it stays stable.
func _long_try() -> bool:
	if _long_try_ball != ball_on or _long_try_q != quarter:
		_long_try_ball = ball_on
		_long_try_q = quarter
		_long_try_yes = rng.randf() < 0.5
	return _long_try_yes


var _long_try_ball: int = -1
var _long_try_q: int = -1
var _long_try_yes: bool = false


## How far a coach will send his kicker is a matter of what HIS kicker makes, in this stadium (the stadium's cold and altitude, not the
## wind of the day, which nobody knows before the kick): the chance he makes a kick of `dist` yards.
const FG_NORMAL: float = 0.57       # fourth down: he kicks when his kicker makes it this often (about 57 yards for an average kicker)
const FG_LAST: float = 0.55         # the last seconds of a half, or to win or tie the game
const FG_LONG: float = 0.38         # a very long try that would win or tie it: a coin flip (about 59 yards for an average kicker)
const FG_DEPENDABLE: float = 0.72   # worth running the clock down for with kneels (about 51 yards)
const FG_SURE: float = 0.80         # take the points now, no time to drain (about 47 yards)
const FG_FAR: float = 0.45          # out of range at the end of the half: kneel it


func _fg_p(dist: int) -> float:
	if dist > 75:
		return 0.0
	return SpecialTeams.fg_chance(offense.special("K"), offense.special("LS"), float(dist) + float(site.get("dshift", 0.0)))


func _fourth_down_choice() -> String:
	var fg_dist: int = 100 - ball_on + 17
	if quarter == 4 and clock <= 60 and score_diff() <= 0 and score_diff() >= -3 and _fg_p(fg_dist) >= FG_LONG and _fg_p(fg_dist) < FG_NORMAL and _long_try():
		return "field_goal"
	if quarter == 4 and clock <= 360 and score_diff() <= -4 and (ball_on >= 35 or clock <= 150):
		return "go"
	if _fg_p(fg_dist) >= FG_NORMAL:
		return "field_goal"
	if ball_on >= 50 and to_go <= 2:
		return "go"
	if ball_on >= 40 and to_go <= 1:
		return "go"
	return "punt"


## The game situation the coordinators call against (down, distance, field position, score, clock).
func situation() -> Dictionary:
	return {"down": down, "to_go": to_go, "ball_on": ball_on, "quarter": mini(quarter, 4), "clock": clock, "diff": score_diff()}   # overtime reads as a late, close fourth quarter


## Does the human kicker (job "K": field goals, extra points, kickoffs) or punter (job "P") take this team's kick?
func _human_kicks(team: Team, job: String) -> bool:
	return role != null and team == user_team and role.has_method("kicks") and bool(role.call("kicks", job))


## Does the human take his team's returns (job "KR" or "PR")? A role player or backup at running back, receiver or defensive back
## who is the team's returner (never a kicker or punter, and never in a quick game: the stand-in has no career id).
func _human_returns(team: Team, job: String) -> bool:
	if role == null or team != user_team or role.me == null or role.me.uid == "" or role.has_method("kicks"):
		return false
	var sp: Player = team.special(job)
	return sp != null and sp.uid == role.me.uid


## Does the human snap for his team (the long snapper)?
func _human_snaps(team: Team) -> bool:
	return role != null and team == user_team and role.has_method("kicks") and bool(role.call("kicks", "LS"))


## Is the human one of his team's two gunners (a role player or backup, never a specialist)?
func _human_gunner(team: Team) -> bool:
	if role == null or team != user_team or role.me == null or role.me.uid == "" or role.has_method("kicks"):
		return false
	for g in team.gunners:
		if (g as Player).uid == role.me.uid:
			return true
	return false


## A game with a human kicker or punter has wind (the others have none, so the league's numbers stay as calibrated).
func _wind_on() -> bool:
	return (role != null and role.has_method("kicks")) or float(site.get("wind", 0.0)) > 0.0


## Sets where the game is played (a team id: its home stadium; "" = a neutral, calm site such as the Super Bowl). Call it after start().
func set_stadium(home_id: String, snow: bool = false) -> void:
	site = Stadiums.effects(Stadiums.profile(home_id), snow)


func _next_wind() -> Dictionary:
	if not _wind_on():
		return {}
	if wind_base < 0.0:
		wind_base = float(site["wind"]) * rng.randf_range(0.6, 1.4) if not site.is_empty() else pow(rng.randf(), 1.4) * 18.0
	return KickChoices.make_wind(wind_base, rng)


## What a kick's ctx carries: its wind, the human's read of it, and the coordinators' calls.
func _kick_info(kind: String, kicking: Team, receiving: Team, human: bool) -> Dictionary:
	var kick: Dictionary = {"kind": kind, "user": human, "wind": _next_wind(), "site": site}
	var kp: Player = kicking.special("P" if kind == "punt" else "K")
	var acc: float = kp.stat("punt_accuracy" if kind == "punt" else "kick_accuracy")
	if human and not (kick["wind"] as Dictionary).is_empty():
		kick["hint"] = KickChoices.read_wind(kick["wind"], acc, rng)
	elif human:
		kick["hint"] = {"text": "calm", "along": 0.0, "cross": 0.0}
	if kind == "field_goal" or kind == "xp" or kind == "punt":
		if _human_snaps(kicking):
			kick["user_ls"] = true
	if kind == "punt" and _human_gunner(kicking):
		kick["user_gun"] = true
		kick["jam"] = KickChoices.make_jam(rng)
		kick["jam_hint"] = KickChoices.jam_hint(int(kick["jam"]), role.me.stat("awareness"), rng)
	if (kind == "punt" and _human_returns(receiving, "PR")) or (kind == "kickoff" and _human_returns(receiving, "KR")):
		kick["user_ret"] = true            # the human returns it: the lane is hidden from him, he reads the coverage
		kick["lane"] = KickChoices.make_lane(rng)
		kick["lane_hint"] = KickChoices.lane_hint(int(kick["lane"]), SpecialTeams.return_skill(role.me), rng)
	match kind:
		"field_goal":
			kick["dist"] = 100 - ball_on + 17
		"xp":
			kick["dist"] = 33
		"punt":
			kick["call"] = StCoordinator.punt_call(kicking, receiving, ball_on, rng, to_go if down == 4 else 10)
			var rsit: Dictionary = situation()
			rsit["diff"] = -int(rsit["diff"])
			kick["rcall"] = StCoordinator.return_call(receiving, kicking, rsit, rng)
		"kickoff":
			kick["call"] = StCoordinator.kickoff_call(kicking, receiving, _kick_sit(kicking, receiving), rng)
	return kick


func _kick_sit(kicking: Team, receiving: Team) -> Dictionary:
	return {"quarter": mini(quarter, 4), "clock": clock, "diff": int(score[kicking.id]) - int(score[receiving.id])}


## The effects of a kick's picks and wind (the human's picks, or the standard technique and an AI's aim). {} in a game without wind.
func _kick_fx(kind: String, ctx: PlayContext, dist: int) -> Dictionary:
	if not _wind_on():
		return {}
	var kick: Dictionary = ctx.kick if ctx != null else {}
	var wind: Dictionary = kick.get("wind", {})
	if wind.is_empty():
		wind = _next_wind()
	var picks: Dictionary = ctx.choices if (ctx != null and bool(kick.get("user", false))) else {"aim": KickChoices.ai_aim(wind, rng)}
	var fx: Dictionary = KickChoices.effects(kind, picks, wind, dist)
	fx["dshift"] = float(fx.get("dshift", 0.0)) + float(site.get("dshift", 0.0))        # the stadium's cold and altitude
	fx["gshift"] = float(fx.get("gshift", 0.0)) + float(site.get("gshift", 0.0))
	fx["fshift"] = float(fx.get("fshift", 0.0)) + float(site.get("fshift", 0.0))
	return fx


## The next kick the human kicker takes (an extra point or a kickoff), as a play context.
func _queued_ctx() -> PlayContext:
	var item: Dictionary = kick_queue[0]
	var t: Team = item["team"]
	var c := PlayContext.new()
	c.kind = String(item["kind"])
	if c.kind == "xp":
		c.off_team = t
		c.def_team = other(t)
		c.ball_on = 85
	else:
		c.off_team = other(t)       # the kicking team
		c.def_team = t
		c.ball_on = 35
	c.down = down
	c.to_go = to_go
	c.kick = _kick_info(c.kind, c.off_team, c.def_team, _human_kicks(c.off_team, "K"))
	c.choices = KickChoices.return_defaults() if bool(c.kick.get("user_ret", false)) else (KickChoices.snap_defaults() if bool(c.kick.get("user_ls", false)) else KickChoices.default_picks(c.kind))
	return c


## The human's pick for a kick group (the UI calls this; the picks are read when the kick is resolved).
func choose_kick(ctx: PlayContext, group_id: String, key: String) -> void:
	ctx.choices[group_id] = key


func prepare_play() -> PlayContext:
	var def_team: Team = defense()
	sub_log = []
	if opening_pending:
		opening_pending = false
		var opening: Array = []
		_kickoff_to(user_team, opening)
		sub_log.append_array(opening)
		def_team = defense()
	if not kick_queue.is_empty():
		return _queued_ctx()
	for t0 in [user_team, opp_team]:
		(t0 as Team).dime_swap(false)      # (the depth chart as it is: the calls read it)
	for t in [user_team, opp_team]:
		var lead: int = int(score[t.id]) - int(score[other(t).id])
		t.garbage_time = quarter == 4 and clock <= 300 and lead > 17
	var ctx: PlayContext
	var choice: String = "go"
	var special: String = "" if conv_team != null else _clock_special()
	if special != "":
		choice = special
	elif down == 4 and conv_team == null:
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
	if choice == "go" and String(calls.get("package", "")) == "dime" and PackageRules.dime_lb(playbook, def_team):
		def_team.dime_swap(true)      # the third linebacker plays the dime spot
	for rt in [user_team, opp_team]:
		# the blowout flag follows the score alone (a punt, kneel or field goal must not send the backups back in as "close");
		# backups only ENTER on a scrimmage play
		(rt as Team).blowout = _blowout(rt)
		(rt as Team).low_leverage = 0.0 if choice != "go" else REST_CHANCE_BIG if ((rt as Team).blowout and down != 1 and absf(float(int(score[rt.id]) - int(score[other(rt).id]))) >= 17.0) else (REST_CHANCE if ((rt as Team).blowout and down != 1) else 0.0)
		(rt as Team).sub_rng = rng
		(rt as Team).plan_open = choice == "go" and down != 1 and _plan_ok(rt)
	sub_log.append_array(offense.rotate_unit("offense", off_active))
	sub_log.append_array(def_team.rotate_unit("defense", def_active))
	if role != null:
		role.sync_slot()   # a career player may have been swapped into another slot or out
	if choice == "go":
		var pk: Array = _package_lines(offense, def_team, pd, kd, String(calls["personnel"]), String(calls["package"]))
		sub_log.append_array(pk)
		var off_role: bool = role != null and role.side == "offense" and offense == user_team
		var def_role: bool = role != null and role.side == "defense" and def_team == user_team
		var mom: float = momentum if off_role else 0.0
		ctx = resolver.build_context(offense, def_team, calls["play"], calls["call"], mom, String(calls["personnel"]), String(calls["package"]),
				momentum if def_role else 0.0, String(calls.get("formation", "")), String(calls.get("front", "")),
				String(calls.get("motion", "")), String(calls.get("shifted_from", "")), bool(calls.get("shift_caught", false)))
		ctx.conversion = conv_team != null
		if ctx.conversion:
			# a try from the 2 is the defense's best case (the whole field is shortened): a flat edge on every rep, tuned to the NFL's ~48% conversion rate
			var conv_edge: float = float(playbook.rules.get("conversion_def_bonus", 0.0))
			for cm in ctx.matchups:
				cm.def_bonus += conv_edge
		else:
			# the money downs: the defense plays to the sticks (rules.third_down_def_bonus, a flat edge on every rep by distance class);
			# inside the 20 the short field helps it too (rules.red_zone_def_bonus). Both add up on a 3rd down in the red zone.
			var td_edge: float = 0.0
			if down >= 3:
				td_edge += float((playbook.rules.get("third_down_def_bonus", {}) as Dictionary).get(Coordinator.distance_class(to_go), 0.0))
			if ball_on >= 80:
				td_edge += float(playbook.rules.get("red_zone_def_bonus", 0.0))
			if td_edge != 0.0:
				for tm in ctx.matchups:
					tm.def_bonus += td_edge
		ctx.down = down   # (the reads below are built from what is on the field, including the down and distance)
		ctx.to_go = to_go
		ctx.ball_on = ball_on
		if off_role:
			ctx.trust = flavor
			ctx.trust_slot = role.slot
		if (def_role or off_role) and not role.on_bench():
			ctx.human_slot = role.slot
		if user_bonus != 0.0 and role != null and not role.on_bench():
			_apply_user_bonus(ctx)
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
				resolver.read_defense(ctx, center, true)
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
					ctx.reads[rid] = book.make_look(String(rid), ctx, role.me, resolver.rng, true)
	else:
		ctx = PlayContext.new()
		ctx.kind = choice
		ctx.off_team = offense
		ctx.def_team = def_team
		if _wind_on() and (choice == "punt" or choice == "field_goal"):
			ctx.kick = _kick_info(choice, offense, def_team, _human_kicks(offense, "P" if choice == "punt" else "K"))
			ctx.choices = KickChoices.snap_defaults() if bool(ctx.kick.get("user_ls", false)) else KickChoices.default_picks(choice)
		elif choice == "punt" and _human_returns(def_team, "PR"):
			ctx.kick = _kick_info(choice, offense, def_team, false)
			ctx.choices = KickChoices.return_defaults()
		elif choice == "punt" and _human_gunner(offense):
			ctx.kick = _kick_info(choice, offense, def_team, false)
			ctx.choices = KickChoices.gunner_defaults()
	ctx.down = down
	ctx.to_go = to_go
	ctx.ball_on = ball_on
	return ctx


## Is the game lopsided enough for this career team to rest people? Never in a close game (a score or less), never in the
## closing two minutes of a half of a game that is not yet decided, only in the fourth quarter (never in the first half, the third quarter or overtime), and only the
## team that is ahead (two scores) rests, unless the game is gone for the team that is behind (three scores, second half).
## Backups only ENTER on 2nd, 3rd and 4th down (see low_leverage); once they are in they stay until the game tightens.
func _blowout(t: Team) -> bool:
	if not t.rest_in_blowouts or quarter != 4:
		return false
	var lead: int = int(score[t.id]) - int(score[other(t).id])
	if absf(float(lead)) < 9.0:
		return false
	if (quarter == 4 or quarter == 2) and clock <= 120 and absf(float(lead)) < 17.0:
		return false
	if lead <= -9 and not (lead <= -17 and quarter >= 3):
		return false
	return true


## A planned rotation snap is allowed: past the first quarter, not on a 1st down, never in the 2-minute drill of a half, not in a
## tight game (a field goal in it at any time, or a score or less in the fourth quarter) and not in overtime.
func _plan_ok(t: Team) -> bool:
	if not t.rest_in_blowouts or quarter < 2 or quarter > 4:
		return false
	if (quarter == 2 or quarter == 4) and clock <= 120:
		return false
	var lead: float = absf(float(int(score[t.id]) - int(score[other(t).id])))
	if lead <= 3.0 or (quarter == 4 and lead <= 8.0):
		return false
	return true


const REST_CHANCE: float = 0.7
const REST_CHANCE_BIG: float = 0.95


## The user's own rep ratings move by `user_bonus` (positive helps him), on whichever side he plays.
func _apply_user_bonus(ctx: PlayContext) -> void:
	for m in ctx.matchups:
		if m.off_player == role.me:
			m.off_bonus += user_bonus
		elif m.def_player == role.me:
			m.def_bonus += user_bonus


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
		res = _do_punt(ctx)
	elif ctx.kind == "field_goal":
		res = _do_field_goal(ctx)
	elif ctx.kind == "xp":
		res = _do_extra_point(ctx)
	elif ctx.kind == "kickoff":
		res = _do_kickoff(ctx)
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
				res.lines.append("TOUCHDOWN!" if conv_team == null else "It's in!")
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


func _do_punt(ctx: PlayContext = null) -> PlayResult:
	var res := PlayResult.new()
	res.outcome = "punt"
	var rec: Team = defense()
	# both special teams coordinators call it: the punting team's kick, the receiving team's answer
	var pcall: String
	var rcall: String
	if ctx != null and ctx.kick.has("call"):
		pcall = String(ctx.kick["call"])         # (called before the snap, so a human punter can see it)
		rcall = String(ctx.kick["rcall"])
	else:
		pcall = StCoordinator.punt_call(offense, rec, ball_on, rng, to_go if down == 4 else 10)
		var rsit: Dictionary = situation()
		rsit["diff"] = -int(rsit["diff"])
		rcall = StCoordinator.return_call(rec, offense, rsit, rng)
	if pcall == "fake":
		return _do_fake(false, rec, rcall)
	var fx: Dictionary = _kick_fx("punt", ctx, 0)
	var punter: Player = KickChoices.adjusted(offense.special("P"), fx.get("stats", {}))
	if pcall == "directional" and ctx != null and bool(ctx.kick.get("user", false)) and String(ctx.choices.get("tech", "")) == "pin":
		punter = KickChoices.adjusted(punter, {"punt_accuracy": 4.0})       # the technique fits the call
	var lsx: Dictionary = _snap_fx(ctx, "punt")
	var ls_p: Player = KickChoices.adjusted(offense.special("LS"), lsx.get("stats", {}))
	var popts: Dictionary = {"call": pcall, "rcall": rcall, "cov": offense.unit_edge() + float(lsx.get("cov", 0.0)), "ret": rec.unit_edge(),
			"gshift": float(fx.get("gshift", 0.0)), "block": float(lsx.get("block", 1.0))}
	var gun_won: int = 0
	if ctx != null and bool(ctx.kick.get("user_gun", false)):
		var gp: float = KickChoices.gunner_win_chance(KickChoices.player_gunner_rating(role.me), rec.unit_edge(), ctx.choices, int(ctx.kick.get("jam", 0)))
		gun_won = 1 if rng.randf() < gp else -1
		popts["gun"] = gun_won
	if ctx != null and bool(ctx.kick.get("user_ret", false)):
		popts.merge(_return_opts(ctx))
	res.special = SpecialTeams.punt(punter, ls_p, rec.special("PR"), ball_on, rng, popts)
	if gun_won != 0:
		res.special["gun_won"] = gun_won > 0
	res.special["call"] = pcall
	res.special["rcall"] = rcall
	res.yards = int(res.special["gross"])
	res.seconds = 12
	if rcall == "rush":
		res.lines.append("%s send the rush." % rec.nickname)
	if String(res.special["kind"]) == "blocked":
		res.lines.append("%s punt: the kick is BLOCKED!" % offense.nickname)
	else:
		res.lines.append("%s punt it away %d yards." % [offense.nickname, res.yards])
	return res


## A fake punt or fake field goal, called by the coordinator: a run or a pass for the first down.
func _do_fake(field_goal: bool, rec: Team, rcall: String) -> PlayResult:
	var res := PlayResult.new()
	var good: bool = StCoordinator.fake_success(offense, rec, rcall, rng, field_goal)
	var gain: int = to_go + rng.randi_range(0, 9) if good else rng.randi_range(0, maxi(to_go - 1, 0))
	gain = mini(gain, 100 - ball_on)
	res.outcome = ("fake_fg_" if field_goal else "fake_punt_") + ("good" if good else "fail")
	res.yards = gain
	res.seconds = 8 if field_goal else 10
	res.special = {"kind": "fake", "good": good, "gain": gain, "fg": field_goal}
	res.lines.append("%s line up for a %s... and it is a FAKE!" % [offense.nickname, "field goal" if field_goal else "punt"])
	return res


func _do_field_goal(ctx: PlayContext = null) -> PlayResult:
	var res := PlayResult.new()
	var dist: int = 100 - ball_on + 17
	if down == 4 and StCoordinator.fg_fake(offense, dist, to_go, rng):
		return _do_fake(true, defense(), "return")
	var fx: Dictionary = _kick_fx("field_goal", ctx, dist)
	var kicker: Player = KickChoices.adjusted(offense.special("K"), fx.get("stats", {}))
	var lsx: Dictionary = _snap_fx(ctx, "field_goal")
	var ls_p: Player = KickChoices.adjusted(offense.special("LS"), lsx.get("stats", {}))
	res.special = SpecialTeams.field_goal(kicker, ls_p, dist, rng,
			{"cov": offense.unit_edge(), "ret": defense().unit_edge(), "dshift": float(fx.get("dshift", 0.0)), "block": float(fx.get("block", 1.0)) * float(lsx.get("block", 1.0))})
	res.special["dist"] = dist
	res.seconds = 8
	res.lines.append("%s attempt a %d-yard field goal." % [offense.nickname, dist])
	res.outcome = "field_goal_good" if bool(res.special["good"]) else "field_goal_miss"
	return res


## A human snapper's snap and block (see KickChoices.snap_effects); {} when none snaps.
func _snap_fx(ctx: PlayContext, kind: String) -> Dictionary:
	if ctx == null or not bool(ctx.kick.get("user_ls", false)):
		return {}
	return KickChoices.snap_effects(ctx.choices, kind)


## What a human returner's picks do to the return (see KickChoices.return_effects).
func _return_opts(ctx: PlayContext) -> Dictionary:
	var fx: Dictionary = KickChoices.return_effects(ctx.choices, int(ctx.kick.get("lane", 1)))
	fx.erase("lane_hit")
	return fx


## A human kicker's extra point (the AI's is rolled inside _touchdown).
func _do_extra_point(ctx: PlayContext) -> PlayResult:
	var res := PlayResult.new()
	var fx: Dictionary = _kick_fx("xp", ctx, 33)
	var k: Player = KickChoices.adjusted(ctx.off_team.special("K"), fx.get("stats", {}))
	var p: float = SpecialTeams.xp_chance(k, float(fx.get("dshift", 0.0)))
	var lsx: Dictionary = _snap_fx(ctx, "xp")
	if not lsx.is_empty():
		var ls0: Player = ctx.off_team.special("LS")
		p = clampf(p + (SpecialTeams.snap_skill(KickChoices.adjusted(ls0, lsx.get("stats", {}))) - SpecialTeams.snap_skill(ls0)) * 0.0006, 0.5, 0.999)
	var good: bool = rng.randf() < p
	res.special = {"good": good, "chance": p, "dist": 33}
	res.outcome = "xp_good" if good else "xp_miss"
	res.seconds = 0
	res.lines.append("%s line up for the extra point." % ctx.off_team.nickname)
	return res


## A human kicker's kickoff: the coordinator's call (made before the snap) executed with his picks.
func _do_kickoff(ctx: PlayContext) -> PlayResult:
	var res := PlayResult.new()
	res.outcome = "kickoff"
	res.seconds = 0
	res.special = _roll_kickoff(ctx.def_team, String(ctx.kick.get("call", "deep")), ctx)
	res.special["call"] = String(ctx.kick.get("call", "deep"))
	res.lines.append("%s kick off." % ctx.off_team.nickname)
	return res


## Mutates game state from a result. Returns extra event lines for the log.
func apply_result(ctx: PlayContext, res: PlayResult) -> Array:
	var ev: Array = []
	momentum_events = []
	var pre_off: Team = offense
	var pre_diff: int = score_diff()
	var pre_clock: int = clock
	var pre_down: int = down
	var pre_to_go: int = to_go
	var pre_ball: int = ball_on
	var pre_sc_off: int = int(score[offense.id])
	var pre_sc_def: int = int(score[defense().id])
	if conv_team != null and ctx.kind == "scrimmage":
		# a two-point try: the human's reps still count, but it is not a play for the stats, the clock or the drive
		if role != null:
			role.record(ctx, res)
		_tick_fatigue(ctx)
		return _apply_conversion(ctx, res)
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
		# a corner's target avoidance only ever helps him: the quarterback never singles out the human corner, so it has no negative side
		var flavor_floor: float = 0.0 if role.flavor_label() == "Target avoidance" else -MOMENTUM_CAP
		flavor = clampf(flavor * MOMENTUM_DECAY + fd, flavor_floor, MOMENTUM_CAP)
		role.note_flavor(fd, flavor)
		if absf(md) >= 0.45 and String(mres.get("note", "")) != "":
			momentum_events.append(String(mres["note"]))
	else:
		momentum = momentum * MOMENTUM_DECAY
	_tick_fatigue(ctx)
	var off_team: Team = offense
	var def_team: Team = defense()

	match res.outcome:
		"fake_punt_good", "fake_fg_good", "fake_punt_fail", "fake_fg_fail":
			_st_add(off_team.special("K" if bool(res.special["fg"]) else "P"), "fakes")
			if bool(res.special["good"]):
				_st_add(off_team.special("K" if bool(res.special["fg"]) else "P"), "fakes_good")
				ev.append("The fake works: %d yards and a first down!" % int(res.special["gain"]))
				if ball_on + int(res.special["gain"]) >= 100:
					_touchdown(off_team, ev)
				else:
					ball_on += int(res.special["gain"])
					down = 1
					to_go = mini(10, 100 - ball_on)
					tracker.bump(off_team.id, "first_downs")
			else:
				ev.append("The fake is stopped short! %s take over." % def_team.nickname)
				_change_possession(100 - (ball_on + int(res.special["gain"])))
		"xp_good", "xp_miss":
			kick_queue.pop_front()
			var kt: Team = ctx.off_team
			var xk: Player = kt.special("K")
			_st_add(xk, "xpa")
			if res.outcome == "xp_good":
				_add_score(kt, 1)
				_st_add(xk, "xpm")
				ev.append("The extra point is good. %s +1. (+7)" % kt.nickname)
			else:
				ev.append("The extra point is missed. (+6)")
			_kickoff_to(other(kt), ev)
		"kickoff":
			kick_queue.pop_front()
			var ktm: Team = ctx.def_team       # the receiving team
			_apply_kickoff(ktm, res.special, String(res.special.get("call", "deep")), ev)
		"punt":
			_apply_punt(res, ev, off_team, def_team)
		"field_goal_good":
			_add_score(off_team, 3)
			_note_field_goal(res, off_team, true)
			ev.append("The %d-yard kick is GOOD! %s +3." % [int(res.special.get("dist", 0)), off_team.nickname])
			if game_over:
				ev.append("--- FINAL (overtime) ---")
			_kickoff_to(def_team, ev)
		"field_goal_miss":
			_note_field_goal(res, off_team, false)
			if bool(res.special.get("blocked", false)):
				ev.append("BLOCKED! %s take over." % def_team.nickname)
			else:
				ev.append("No good! %s take over." % def_team.nickname)
			_change_possession(maxi(20, 107 - ball_on))
		"penalty":
			var new_ball: int = penalty_spot(ball_on, res.yards, res.penalty_kind == "pi")
			if res.penalty_kind != "pi" and absi(new_ball - ball_on) < absi(res.yards):
				ev.append("Half the distance to the goal line.")
			to_go += ball_on - new_ball
			ball_on = new_ball
			if res.penalty_kind == "pi":
				to_go = mini(to_go, 0)   # pass interference is an automatic first down
			if to_go <= 0:   # a defensive penalty can give the offense a first down
				down = 1
				to_go = mini(10, 100 - ball_on)
				ev.append("Automatic first down.")
				tracker.bump(off_team.id, "first_downs")      # (the NFL counts first downs by penalty in the total)
				tracker.bump(off_team.id, "first_downs_pen")
		"interception", "fumble_lost":
			var spot: int = clampi(ball_on + res.yards, 1, 100)
			var opp_start: int = 100 - spot
			if spot >= 100:
				opp_start = 20
				ev.append("Touchback.")
			opp_start += res.return_yards
			if opp_start >= 100:
				ev.append("%s  all the way!" % def_team.nickname)
				_touchdown(def_team, ev)
			else:
				_change_possession(maxi(opp_start, 1))
				ev.append("%s ball at %s." % [def_team.nickname, spot_text()])
		_:
			_apply_scrimmage(res, ev)

	if pre_down >= 3 and res.outcome != "penalty" and (ctx.kind == "scrimmage" or String(res.outcome).begins_with("fake_")):
		# converted: the same offense has a fresh set of downs, or it scored a touchdown (a turnover, a safety or a stop is not)
		var scored_td: bool = int(score[pre_off.id]) - pre_sc_off >= 6
		tracker.record_down_conversion(pre_off.id, pre_down, scored_td or (offense == pre_off and down == 1))
	ev.append_array(momentum_events)
	if injuries_on and ctx.kind == "scrimmage" and not game_over:
		var inj: Dictionary = InjuryModel.roll(ctx, res, rng)
		if not inj.is_empty():
			ev.append_array(_injure(inj))
	res.seconds = _clock_seconds(pre_off, pre_diff, pre_clock, ctx, res, ev)
	clock -= res.seconds
	if ctx.kind == "scrimmage" or ctx.kind == "punt" or ctx.kind == "field_goal":
		res.epa = _play_epa(pre_off, pre_down, pre_to_go, pre_ball, pre_sc_off, pre_sc_def)
		tracker.record_epa(pre_off.id, ctx, res, pre_down)
	if clock <= 0 and not game_over and kick_queue.is_empty() and conv_team == null:
		_end_quarter(ev)       # (a human kicker's extra point and kickoff come first, and so does a two-point try)
	return ev


## Expected points added by the play that was just applied (scrimmage plays, punts and field goals) (the state is already updated; the clock has been run).
## A touchdown is worth 7 and a safety 2 (not the kickoff that follows); a possession change flips the sign of the value after;
## a play that ends the half or the game leaves nothing more to be scored.
func _play_epa(pre_off: Team, pre_down: int, pre_to_go: int, pre_ball: int, pre_sc_off: int, pre_sc_def: int) -> float:
	var ep0: float = EpModel.ep(pre_down, pre_to_go, pre_ball)
	var d_off: int = int(score[pre_off.id]) - pre_sc_off
	var d_def: int = int(score[other(pre_off).id]) - pre_sc_def
	if d_def > 0:
		return -(EpModel.SAFETY_VALUE if d_def == 2 else EpModel.TD_VALUE) - ep0
	if d_off > 0:
		return (EpModel.TD_VALUE if d_off >= 6 else float(d_off)) - ep0      # (a field goal is 3)
	if clock <= 0 and (quarter == 2 or quarter >= 4):
		return -ep0
	var ep1: float = EpModel.ep(down, to_go, ball_on)
	return (ep1 if offense == pre_off else -ep1) - ep0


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
		_series_started()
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
	if _go_for_two(team):
		# the coach goes for two: a real snap from the 2-yard line (the next play), then the kickoff
		conv_team = team
		offense = team
		ball_on = 98
		down = 1
		to_go = 2
		ev.append("TOUCHDOWN %s! They are going for two." % team.nickname)
		return
	if (_human_kicks(team, "K") or _human_snaps(team)) and clock > 0:
		kick_queue.append({"kind": "xp", "team": team})      # the human kicks it: the extra point is the next play
		return
	var kick: Player = team.special("K")
	_st_add(kick, "xpa")
	if rng.randf() < SpecialTeams.xp_chance(kick):
		_add_score(team, 1)
		_st_add(kick, "xpm")
		ev.append("TOUCHDOWN %s! Extra point is good. (+7)" % team.nickname)
	else:
		ev.append("TOUCHDOWN %s! The extra point is missed. (+6)" % team.nickname)
	_kickoff_to(other(team), ev)


## The coach's call after a touchdown (the scoring team has just been given its 6): go for two when the chart says two points
## are worth more than one, i.e. when they tie it or make it a one-score game that the extra point would not. Late in the fourth quarter only.
func _go_for_two(team: Team) -> bool:
	if quarter != 4:
		return false
	var d: int = int(score[team.id]) - int(score[other(team).id])     # after the touchdown, before the try
	if clock <= 0:
		return d == -2                                                  # no time left: only a two that ties it
	if clock > 600:
		return d == -2 or d == -5                                       # early in the fourth: down 2 (tie it) or 5 (a field goal ties it)
	return d == -2 or d == -5 or d == -8 or d == -10 or d == -13 or d == -16


## Where the ball goes after a scrimmage penalty of `yards` (+ for the offense) from `from`. The NFL's half-the-distance rule: a foul
## that would carry the ball more than half way to the goal line moves it only half way (pass interference is a spot foul instead:
## the spot, never past the 1). StatTracker books the real yards from it.
static func penalty_spot(from: int, yards: int, spot_foul: bool = false) -> int:
	if spot_foul:
		return clampi(from + yards, 1, 99)
	if yards < 0 and -yards > from / 2:
		return maxi(1, from - from / 2)
	if yards > 0 and yards > (100 - from) / 2:
		return mini(99, from + (100 - from) / 2)
	return clampi(from + yards, 1, 99)


## The result of a two-point try (the snap was played like any scrimmage play, from the 2): good if it reached the end zone.
## Nothing of it counts as a play for the statistics, and it takes no time. A turnover or a sack ends it.
func _apply_conversion(ctx: PlayContext, res: PlayResult) -> Array:
	var ev: Array = []
	var team: Team = conv_team
	if res.outcome == "penalty":
		ev.append("Flag on the try: replay it from the 2.")
		res.seconds = 0
		return ev
	conv_team = null
	if res.touchdown and ["run", "complete"].has(res.outcome):
		_add_score(team, 2)
		ev.append("The two-point try is GOOD! %s +2. (+8)" % team.nickname)
	else:
		ev.append("The two-point try fails. (+6)")
	res.seconds = 0
	_kickoff_to(other(team), ev)
	if clock <= 0 and not game_over and kick_queue.is_empty():
		_end_quarter(ev)
	return ev


func _add_score(team: Team, pts: int) -> void:
	score[team.id] = int(score[team.id]) + pts
	if quarter >= 5 and overtime_enabled:
		game_over = true   # sudden death: the first score in overtime wins
		ended_in_ot = true


## A kickoff: the other team kicks deep to `team` (SpecialTeams.kickoff decides where the drive starts). Lines go to `ev`.
func _kickoff_to(team: Team, ev: Array = []) -> void:
	var kicking: Team = other(team)
	if (_human_kicks(kicking, "K") or _human_returns(team, "KR")) and clock > 0 and not game_over:
		kick_queue.append({"kind": "kickoff", "team": team})      # the human kicks or returns it: the kickoff is the next play
		return
	var kcall: String = StCoordinator.kickoff_call(kicking, team, _kick_sit(kicking, team), rng)
	var ko: Dictionary = _roll_kickoff(team, kcall, null)
	if record_kicks:
		kick_log.append({"team": team, "ko": ko.duplicate(), "call": kcall})
	_apply_kickoff(team, ko, kcall, ev)


## Rolls a kickoff to `team` (with a human kicker's picks and the wind when there are any).
func _roll_kickoff(team: Team, kcall: String, ctx: PlayContext) -> Dictionary:
	var kicking: Team = other(team)
	var fx: Dictionary = _kick_fx("kickoff", ctx, 0)
	var k: Player = KickChoices.adjusted(kicking.special("K"), fx.get("stats", {}))
	var kopts: Dictionary = {"call": kcall, "cov": kicking.unit_edge() + float(fx.get("cov", 0.0)), "ret": team.unit_edge(), "fshift": float(fx.get("fshift", 0.0))}
	if ctx != null and bool(ctx.kick.get("user_ret", false)):
		kopts.merge(_return_opts(ctx))
	return SpecialTeams.kickoff(k, team.special("KR"), rng, kopts)


## Puts a kickoff's result into the game: the counters, the log and the receiving team's drive.
func _apply_kickoff(team: Team, ko: Dictionary, kcall: String, ev: Array) -> void:
	var kicking: Team = other(team)
	var k: Player = kicking.special("K")
	var rt: Player = team.special("KR")
	var kind: String = String(ko["kind"])
	_st_add(k, "ko")
	if kind != "onside_won" and kind != "onside_lost":
		_st_add(k, "ko_yds", float(ko["flight"]))
		_st_add(k, "ko_start", float(ko["start"]))
	if kind == "onside_won" or kind == "onside_lost":
		_st_add(k, "onside")
		if kind == "onside_won":
			_st_add(k, "onside_won")
			ev.append(("%s spring a SURPRISE onside kick... and RECOVER it!" if kcall == "surprise" else "%s try an onside kick... and RECOVER it!") % kicking.nickname)
			offense = kicking
		else:
			ev.append(("%s try a surprise onside kick, but %s come up with it." if kcall == "surprise" else "%s try an onside kick, but %s come up with it.") % [kicking.nickname, team.nickname])
			offense = team
		ball_on = clampi(int(ko["start"]), 1, 99)
		down = 1
		to_go = mini(10, 100 - ball_on)
		_series_started()
		ev.append("%s start at %s." % [offense.nickname, spot_text()])
		return
	if kind == "fumble":
		_st_add(rt, "kr")
		_st_add(rt, "kr_yds", float(ko["ret"]))
		_st_add(rt, "fumbles")
		ev.append("%s FUMBLES the return! %s recover it." % [rt.full_name, kicking.nickname])
		offense = kicking
		ball_on = clampi(100 - int(ko["start"]), 1, 99)
		down = 1
		to_go = mini(10, 100 - ball_on)
		_series_started()
		ev.append("%s start at %s." % [offense.nickname, spot_text()])
		return
	if kcall == "squib":
		ev.append("%s squib it." % kicking.nickname)
	match kind:
		"touchback":
			_st_add(k, "ko_tb")
			ev.append("%s kick it deep: touchback." % kicking.nickname)
		"out":
			ev.append("%s kick it out of bounds: the ball comes out at the 40." % kicking.nickname)
		"short":
			ev.append("%s kick it short of the landing zone: the ball is spotted at the 40." % kicking.nickname)
		"td":
			_st_add(rt, "kr")
			_st_add(rt, "kr_yds", float(ko["ret"]))
			_st_add(rt, "kr_td")
			ev.append("%s catch it and take it ALL the way back!" % rt.full_name)
		_:
			_st_add(rt, "kr")
			_st_add(rt, "kr_yds", float(ko["ret"]))
			if String(ko.get("pen", "")) == "holding":
				ev.append("%s returns it, but there is HOLDING on the return team: ten yards back." % rt.full_name)
			else:
				ev.append("%s returns it %d yards." % [rt.full_name, int(ko["ret"])])
	offense = team
	ball_on = clampi(int(ko["start"]), 1, 99)
	down = 1
	to_go = mini(10, 100 - ball_on)
	_series_started()
	if kind == "td":
		_touchdown(team, ev)
		return
	ev.append("%s start at %s." % [team.nickname, spot_text()])


## Counts a punt for the punter and the returner and puts the ball where it came down.
func _apply_punt(res: PlayResult, ev: Array, off_team: Team, def_team: Team) -> void:
	var k: Dictionary = res.special
	var p: Player = off_team.special("P")
	var rp: Player = def_team.special("PR")
	var kind: String = String(k["kind"])
	_st_add(p, "punts")
	if k.has("gun_won") and role != null and role.me != null:
		_st_add(role.me, "gun_reps")
		if bool(k["gun_won"]):
			_st_add(role.me, "gun_wins")
			if kind == "downed":
				_st_add(role.me, "downs")
			elif kind == "return" and rng.randf() < 0.4:
				_st_add(role.me, "st_tackles")
	if kind == "blocked":
		_st_add(p, "punt_blocked")
		ev.append("The punt is blocked! %s take over." % def_team.nickname)
	else:
		_st_add(p, "punt_yds", float(k["gross"]))
		_st_add(p, "punt_net", float(k["net"]))
		match kind:
			"touchback":
				_st_add(p, "punt_tb")
				ev.append("Touchback.")
			"fair_catch":
				_st_add(rp, "pr_fc")
				ev.append("%s signal for a fair catch." % rp.full_name)
			"out":
				ev.append("The punt goes out of bounds.")
			"downed":
				ev.append("The punt is downed.")
			"rough":
				_st_add(p, "punt_rough")
				ev.append("ROUGHING THE KICKER on the rush! 15 yards and a first down for %s." % off_team.nickname)
				ball_on = mini(ball_on + 15, 99)
				down = 1
				to_go = mini(10, 100 - ball_on)
				return
			"td":
				_st_add(rp, "pr")
				_st_add(rp, "pr_yds", float(k["ret"]))
				_st_add(rp, "pr_td")
				ev.append("%s fields it and takes it ALL the way back for a touchdown!" % rp.full_name)
				_touchdown(def_team, ev)
				return
			"fumble":
				_st_add(rp, "pr")
				_st_add(rp, "pr_yds", float(k["ret"]))
				_st_add(rp, "fumbles")
				ev.append(("%s MUFFS the punt! %s recover it." if bool(k.get("muff", false)) else "%s FUMBLES the return! %s recover it.") % [rp.full_name, off_team.nickname])
				ball_on = clampi(100 - int(k["spot"]), 1, 99)
				down = 1
				to_go = mini(10, 100 - ball_on)
				_series_started()
				ev.append("%s ball at %s." % [offense.nickname, spot_text()])
				return
			_:
				_st_add(rp, "pr")
				_st_add(rp, "pr_yds", float(k["ret"]))
				if String(k.get("pen", "")) == "holding":
					ev.append("%s returns it, but there is HOLDING on the return team: ten yards back." % rp.full_name)
				else:
					ev.append("%s returns it %d yards." % [rp.full_name, int(k["ret"])])
		if kind != "touchback" and int(k["spot"]) <= 20:
			_st_add(p, "punt_in20")
	_change_possession(int(k["spot"]))


func _note_field_goal(res: PlayResult, off_team: Team, good: bool) -> void:
	var k: Player = off_team.special("K")
	var dist: int = int(res.special.get("dist", 0))
	_st_add(k, "fga")
	if good:
		_st_add(k, "fgm")
	if dist >= 60:
		_st_add(k, "fga_60")
		if good:
			_st_add(k, "fgm_60")
	if dist >= 50:
		_st_add(k, "fga_50")
		if good:
			_st_add(k, "fgm_50")
	if bool(res.special.get("blocked", false)):
		_st_add(k, "fg_blocked")


func _st_add(p: Player, key: String, v: float = 1.0) -> void:
	if p == null:
		return
	var id: String = GameLedger.pid(p)
	if not st_lines.has(id):
		st_lines[id] = {}
	var d: Dictionary = st_lines[id]
	d[key] = float(d.get(key, 0.0)) + v


func _change_possession(new_ball_on: int) -> void:
	offense = defense()
	ball_on = clampi(new_ball_on, 1, 99)
	down = 1
	to_go = mini(10, 100 - ball_on)
	_series_started()


## A new possession starts: the injured stingers of the two units come back when their time is up.
func _series_started() -> void:
	if injuries_on:
		offense.series_tick("offense")
		defense().series_tick("defense")


## Applies an injury rolled by InjuryModel: the player leaves the game (a stinger for a few series). Returns the lines for the play-by-play.
func _injure(inj: Dictionary) -> Array:
	var p: Player = inj["player"]
	var entry: Dictionary = inj["injury"]
	var team: Team = user_team if p.team_id == user_team.id else opp_team
	var stinger: bool = String(entry["type"]) == "stinger"
	var sub_line: String = team.injure(p, (int(inj["series"]) - 1) if stinger else -1, String(entry["name"]))
	var mine: bool = role != null and role.me == p
	injury_events.append({"uid": p.uid, "name": p.full_name, "team_id": p.team_id, "pos": p.pos, "injury": String(entry["id"]), "type": String(entry["type"]),
			"weeks": float(inj["weeks"]), "series": int(inj["series"]), "snap": plays_run, "user": mine})
	var lines: Array = []
	if stinger:
		lines.append("%s%s (%s) is shaken up: %s. He heads to the locker room for %s." % ["YOU: " if mine else "", p.full_name, team.nickname, String(entry["label"]).to_lower(),
				"a series" if int(inj["series"]) <= 1 else "a couple of series"])
	else:
		lines.append("INJURY: %s%s (%s) goes down with a %s. He is out for the game." % ["YOU: " if mine else "", p.full_name, team.nickname, String(entry["name"])])
	if sub_line != "":
		lines.append(sub_line)
	return lines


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
	clock = roundi(quarter_seconds * 2.0 / 3.0) if ot_regular else quarter_seconds      # (the NFL's 10-minute regular-season period)
	timeouts = {user_team.id: 2, opp_team.id: 2}
	clock_running = false
	if ot_receiver == null:
		ot_receiver = user_team if rng.randf() < 0.5 else opp_team
	else:
		ot_receiver = other(ot_receiver)
	ev.append("--- Overtime ---" if ot_periods == 1 else "--- Overtime, period %d ---" % ot_periods)
	ev.append("%s receive the kickoff." % ot_receiver.nickname)
	_kickoff_to(ot_receiver, ev)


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
		_kickoff_to(second_half_receiver, ev)
	elif quarter == 4:
		if overtime_enabled and int(score[user_team.id]) == int(score[opp_team.id]):
			_start_overtime(ev)
		else:
			clock = 0
			game_over = true
			ev.append("--- FINAL ---")
	elif quarter >= 5:
		clock = 0
		if ot_regular:
			game_over = true      # the regular season: still tied after the one overtime period, the tie stands
			ended_in_ot = true
			ev.append("--- FINAL (tie after overtime) ---")
		elif ot_periods < MAX_OT_PERIODS:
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
