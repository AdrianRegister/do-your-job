class_name PlayerRole
extends RefCounted
## Base class for "the position the human plays". A role never rolls dice itself;
## it only answers questions about a PlayContext from its player's point of view:
## what is my assignment, who is my matchup, how did I do.
##
## To add a new position (e.g. cornerback): subclass this, set `side`, list its
## slots, override record()/recap_rows()/outcome_text(), and register it in
## RoleRegistry. Matchups already carry both slot ids, so most work is data.

var team: Team
var slot: String = ""
var me: Player                        # the human's player (may be benched by the coach)
var side: String = "offense"          # side of the ball this role plays on
var group_label: String = "Player"
var tally: Dictionary = {}            # per-game counters filled by record()
var cv_outcome: String = ""          # what the last snap did (for the coverage text to agree with the play)
var cv_yards: int = 0
var cv_target: String = ""
var cv_td: bool = false
var cv_defended: String = ""
var cv_fumble: bool = false          # the ball came out on the last snap ...
var cv_lost: bool = false            # ... and the defense has it
var cv_forced: String = ""           # who forced it
var light: bool = false               # a shadow role grading an AI player: skips the choice / read bookkeeping (it never reaches the grade)
var strict_snaps: bool = false        # career: a snap only counts when his slot is in the personnel / package on the field


func _init(t: Team, s: String) -> void:
	team = t
	slot = s
	me = t.player_at(s)


func player() -> Player:
	return me


func on_bench() -> bool:
	return team.player_at(slot) != me


## Follows the player: the coaches may have swapped him into another slot (or out). Keeps the old slot while he is on the bench.
func sync_slot() -> void:
	for s in team.players:
		if team.players[s] == me:
			slot = String(s)
			return


func is_on_field(ctx: PlayContext) -> bool:
	if ctx.kind != "scrimmage":
		return false
	if on_bench():
		return false
	if not (ctx.active_off() if side == "offense" else ctx.active_def()).has(slot):
		return false   # the personnel / package on the field this snap does not include his slot
	return (ctx.off_team == team) == (side == "offense")


func _my_slot(m: Matchup) -> String:
	return m.off_slot if side == "offense" else m.def_slot


## Did this defender take the interception from the window (a zone man waiting where the ball went) rather than as the man on the target?
func _window_int(res: PlayResult) -> bool:
	if res.outcome != "interception" or res.int_by != slot:
		return false
	for m in res.matchups:
		if m.role == "route" and m.off_slot == res.target_slot and m.def_slot == slot:
			return false
	return true


## Did the target's own man (the one on his route) lay this big hit? (then the pass defensed is already counted for him)
func _hit_by_route_owner(res: PlayResult) -> bool:
	for m in res.matchups:
		if m.role == "route" and m.off_slot == res.target_slot and m.def_slot == slot:
			return true
	return false


## Is the interception on this play his, given his matchup on the target (the covering man unless a window defender took it)?
func _int_is_his(res: PlayResult) -> bool:
	return res.int_by == "" or res.int_by == slot


## Is he part of this play (a snap with a rep for him, or a kick a human kicker or punter takes)?
func involved(ctx: PlayContext) -> bool:
	if ctx.kind != "scrimmage":
		return bool(ctx.kick.get("user_ret", false)) or bool(ctx.kick.get("user_gun", false))      # the human returner or gunner (a role player or backup on the special teams)
	return primary_matchup(ctx) != null


## The card of a kick the human is in (a return; the kicker and punter write their own).
func card_text(ctx: PlayContext) -> String:
	if bool(ctx.kick.get("user_gun", false)):
		return "[b]You are a gunner on the punt team.[/b] [b]%s[/b] calls a %s punt from your %d; %s's unit will jam you at the line.\n[b]The jammer:[/b] %s" % [
				ctx.off_team.st_name, String(ctx.kick.get("call", "standard")), ctx.ball_on, ctx.def_team.nickname, String((ctx.kick.get("jam_hint", {}) as Dictionary).get("text", "no read"))]
	var lane: String = String((ctx.kick.get("lane_hint", {}) as Dictionary).get("text", "no read"))
	if ctx.kind == "kickoff":
		return "[b]You are back to return the kick.[/b] [b]%s[/b] kicks (a %s kick); your coordinator %s has the return set up.\n[b]The look:[/b] %s" % [
				ctx.off_team.nickname, String(ctx.kick.get("call", "deep")), ctx.def_team.st_name, lane]
	var rcall: String = {"return": "a return", "safe": "a fair catch", "rush": "a rush (a block try)"}.get(String(ctx.kick.get("rcall", "return")), "a return")
	return "[b]You are back to field the punt.[/b] [b]%s[/b] punts (a %s punt); your coordinator %s called %s.\n[b]The look:[/b] %s" % [
			ctx.off_team.nickname, String(ctx.kick.get("call", "standard")), ctx.def_team.st_name, rcall, lane]


func card_stat_keys() -> Array:
	return ["speed", "elusiveness", "vision", "hands"]


## The kicker's read of his kick (-1 = none).
func quoted_chance(_ctx: PlayContext) -> float:
	return -1.0


func primary_matchup(ctx: PlayContext) -> Matchup:
	if not is_on_field(ctx):
		return null
	for m in ctx.matchups:
		if _my_slot(m) == slot:
			return m
	return null


## The rep the result line should show once the snap is over. A zone defender can own the routes of two receivers; the card
## shows the first before the snap, but when the ball went to the other one, that rep decided the play (and is the one that
## counts as his target), so the line must be about it.
func decisive_matchup(ctx: PlayContext, res: PlayResult, shown: Matchup) -> Matchup:
	if side != "defense" or shown == null or res.target_slot == "" or shown.off_slot == res.target_slot:
		return shown
	for x in ctx.matchups:
		if x.def_slot == slot and x.rolled and x.off_slot == res.target_slot and (x.role == "route" or x.role == "route_rep"):
			return x
	return shown


func your_player(m: Matchup) -> Player:
	return m.off_player if side == "offense" else m.def_player


func their_player(m: Matchup) -> Player:
	return m.def_player if side == "offense" else m.off_player


func their_slot(m: Matchup) -> String:
	return m.def_slot if side == "offense" else m.off_slot


func your_rating(m: Matchup) -> float:
	return m.off_rating() if side == "offense" else m.def_rating()


func their_rating(m: Matchup) -> float:
	return m.def_rating() if side == "offense" else m.off_rating()


func your_win_prob(m: Matchup) -> float:
	var p: float = m.win_prob()
	return p if side == "offense" else 1.0 - p


## Rating points you gain (+) or lose (-) from stamina in this matchup.
func your_stamina_adj(m: Matchup) -> float:
	var a: float = m.stamina_adj()
	return a if side == "offense" else -a


func you_won(m: Matchup) -> bool:
	return m.won if side == "offense" else not m.won


func your_stat_keys(m: Matchup) -> Array:
	return (m.off_weights if side == "offense" else m.def_weights).keys()


func their_stat_keys(m: Matchup) -> Array:
	return (m.def_weights if side == "offense" else m.off_weights).keys()


func assignment_text(ctx: PlayContext) -> String:
	var m: Matchup = primary_matchup(ctx)
	if m == null:
		return ""
	if m.text == "":
		var foe: String = their_player(m).full_name
		if m.role == "route" or m.role == "route_rep":
			return "Run your route against %s: win the rep and get open." % foe
		return "Win your rep against %s." % foe
	return m.text


## Flavour line for how the rep went. Subclasses override with position-specific wording.
func outcome_text(m: Matchup) -> String:
	if you_won(m):
		return "You won the rep."
	return "You lost the rep."


## Called by GameState for every resolved snap, BEFORE fatigue is applied.
func record(_ctx: PlayContext, _res: PlayResult) -> void:
	pass


## Did this rep actually affect the play? A screen block only matters if the screen was completed;
## losing one on a throw-away or incompletion must not hurt (or help) the player.
func rep_mattered(m: Matchup, res: PlayResult) -> bool:
	if m != null and m.role == "screen":
		return res.pass_outcome() == "complete"
	return true


## NFL-style tackle credit for THIS snap: {solo, ast, tfl, sack}. A shared tackle gives the tackler and his
## partner an assist each (no solo); a sack is a solo tackle (or an assist each when shared) and half sacks split.
func tackle_credit(ctx: PlayContext, res: PlayResult) -> Dictionary:
	var out: Dictionary = {"solo": 0, "ast": 0, "tfl": 0.0, "sack": 0.0}
	if ctx.kind != "scrimmage":
		return out
	var shared: bool = not res.assist_slots.is_empty()
	var tackled: bool = ["run", "fumble_lost", "complete"].has(res.outcome) and not res.touchdown
	if tackled and res.tackler_slot == slot:
		out["solo"] = 0 if shared else 1
		out["ast"] = 1 if shared else 0
		if res.yards < 0:
			out["tfl"] = 0.5 if shared else 1.0
	elif tackled and res.assist_slots.has(slot):
		out["ast"] = 1
		if res.yards < 0:
			out["tfl"] = 0.5
	if res.sack_credits.has(slot):
		var v: float = float(res.sack_credits[slot])
		out["sack"] = v
		if v >= 1.0:
			out["solo"] = int(out["solo"]) + 1
		else:
			out["ast"] = int(out["ast"]) + 1
	return out


## Adds this snap's tackle / sack / forced-fumble / recovery credit to the role's tally.
func apply_defense_credit(ctx: PlayContext, res: PlayResult) -> void:
	var c: Dictionary = tackle_credit(ctx, res)
	tally["solo"] = int(tally.get("solo", 0)) + int(c["solo"])
	tally["assists"] = int(tally.get("assists", 0)) + int(c["ast"])
	tally["tackles"] = int(tally.get("solo", 0)) + int(tally.get("assists", 0))
	tally["tfl"] = float(tally.get("tfl", 0.0)) + float(c["tfl"])
	tally["sacks"] = float(tally.get("sacks", 0.0)) + float(c["sack"])
	if res.forced_by == slot:
		tally["ff"] = int(tally.get("ff", 0)) + 1
	if res.recovered_by == slot:
		tally["fr"] = int(tally.get("fr", 0)) + 1


## "8 tackles (3 solo)" - the NFL way of writing a defender's total.
func tackle_line() -> String:
	var tot: int = int(tally.get("tackles", 0))
	return "%d tackle%s (%d solo, %d assist%s)" % [tot, "" if tot == 1 else "s", int(tally.get("solo", 0)),
			int(tally.get("assists", 0)), "" if int(tally.get("assists", 0)) == 1 else "s"]


## The grade word of a rep from the human's point of view (the matchup grade is the offense's).
func grade_text(m: Matchup) -> String:
	if side == "defense":
		return String({"DOMINANT WIN": "BEATEN BADLY", "WIN": "LOSS", "LOSS": "WIN", "BEATEN BADLY": "DOMINANT WIN"}.get(m.grade, m.grade))
	return m.grade


## A short caption for the human's own pre-snap choice, shown on the field (animation).
func choice_caption(_ctx: PlayContext) -> String:
	return ""


## Short lines for the live stats panel: only what matters for THIS position.
func live_stat_lines() -> Array:
	return []


## Rows of [label, value] for the recap screen.
func recap_rows() -> Array:
	return []


## 0-99 grade for the recap, or -1 if you never played.
func grade() -> float:
	return -1.0


## Coverage grade = how the targets went (yards, completions) blended with how every coverage snap went (the route rep he won or
## lost). Without the second half a defender beaten on every route but never thrown at would grade as elite: being open and
## missed by the quarterback is luck. `avg_win` is the league-average rep win rate of his position (measured with the shadow roles).
## The more he was targeted, the more the outcome counts (0 targets: 15%, 3 or more: 50%).
func coverage_blend(g_outcome: float, avg_win: float) -> float:
	var n: int = int(tally["cov_snaps"])
	if n <= 0:
		return g_outcome
	var g_reps: float = 65.0 + (float(tally["cov_wins"]) / float(n) - avg_win) * 80.0
	var wo: float = clampf(0.15 + 0.12 * float(tally["targets"]), 0.15, 0.5)
	return wo * clampf(g_outcome, 35.0, 95.0) + (1.0 - wo) * g_reps


# ---------------------------------------------------------------- pre-snap decisions

## Read ids (see data/choices.json) this player gets a hint of on this snap, e.g. ["defense_look"].
func read_ids(_ctx: PlayContext) -> Array:
	return []


## The choice groups available to the player on this snap. Each group is a Dictionary:
## {id, handler, head, default, read, selected, options: [{key, label, desc, bonus, hold, stamina}]}
## Built from data/choices.json via ChoiceBook; options carry their bonus against THIS opponent.
func choice_groups(_ctx: PlayContext, _m: Matchup) -> Array:
	return []


## Does this side not know the play before the snap (the defense)? Then the card shows the assignment from the call, no matchup,
## and every technique group that could apply (the one that matches the play is used).
func hides_play() -> bool:
	return side == "defense"


## What the call asks of this defender, from the defensive call alone: "rush", "cover" (a man or a zone) or "help" (a deep safety) /
## "drop" (a linebacker or lineman with no one to cover).
func call_job(ctx: PlayContext) -> String:
	var base: String = ctx.base_d(slot)
	var defc: Dictionary = ctx.def_call
	var pairs: Dictionary = defc.get("pass_pairs", {})
	for s in pairs:
		if String(pairs[s]["def"]) == base and float(pairs[s].get("mod", 0.0)) >= 0.0:
			return "rush"
	if (defc.get("extra_pairs", {}) as Dictionary).has(base):
		return "rush"
	if ctx.zone_set.has(base):
		return "cover"
	var cm: Dictionary = defc.get("cover_map", {})
	for r in cm:
		if String(cm[r]) == base:
			return "cover"
	return "help" if base.begins_with("S_") else "drop"


## The offensive player (real slot) the call ties this defender to: the man he covers (in a zone, the receiver lined up nearest his
## zone), the blocker across from him when the call sends him after the quarterback. "" when he has none (a deep safety): he does
## not know who he will face.
func call_foe_slot(ctx: PlayContext) -> String:
	var base: String = ctx.base_d(slot)
	var defc: Dictionary = ctx.def_call
	match call_job(ctx):
		"rush":
			var pairs: Dictionary = defc.get("pass_pairs", {})
			for s in pairs:
				if String(pairs[s]["def"]) == base and float(pairs[s].get("mod", 0.0)) >= 0.0:
					return String(s)
			var ex: Dictionary = defc.get("extra_pairs", {})
			if ex.has(base) and String(ex[base]) != "QB":
				return ctx.real_o(String(ex[base]))
		"cover":
			# In a zone: the receiver lined up nearest his zone (from the alignment, so it does not depend on the play).
			if ctx.zone_set.has(base):
				var zl: Vector4 = ctx.zone_set[base]
				var spots: Dictionary = {"WR1": -21.0, "WR2": 21.0, "WR3": 12.0, "TE": 6.75, "RB": 0.0}
				var best: String = ""
				var best_d: float = 1e9
				for b in ["WR1", "WR2", "WR3", "TE", "RB"]:
					var real: String = ctx.real_o(b)
					if real == "FB" or ctx.off_team.player_at(real) == null:
						continue
					var y: float = float((ctx.off_align.get(real, Vector2(0.0, float(spots[b]))) as Vector2).y)
					var d: float = absf(y - zl.y) + 0.15 * absf(zl.x - 8.0)
					if d < best_d:
						best_d = d
						best = real
				return best
			# a man: the receiver the call gives him
			var cm: Dictionary = defc.get("cover_map", {})
			for r in cm:
				if String(cm[r]) == base and ctx.real_o(String(r)) != "FB":
					return ctx.real_o(String(r))
	return ""


func call_foe(ctx: PlayContext) -> Player:
	var s: String = call_foe_slot(ctx)
	return ctx.off_team.player_at(s) if s != "" else null


## The style of the opponent for a group's technique bonuses (speed / power, or fast / tech for a receiver).
func style_for(_gid: String, foe: Player) -> String:
	return ChoiceBook.shared().style_of(foe)


## The style the choice applies against: the man the call ties him to. With no known man the technique has no style edge (balanced), so
## nothing hidden decides it.
func apply_style(ctx: PlayContext, gid: String) -> String:
	var f: Player = call_foe(ctx)
	return style_for(gid, f) if f != null else "balanced"


## The style the card shows for a group ("" = unknown opponent).
func presnap_style(ctx: PlayContext, gid: String) -> String:
	var f: Player = call_foe(ctx)
	return style_for(gid, f) if f != null else ""


## The stat names of the man the call ties him to, for his card.
func call_foe_keys(ctx: PlayContext) -> Array:
	var kind: String = "pass_block" if call_job(ctx) == "rush" else ("route_zone" if String(ctx.def_call.get("coverage", "")) == "zone" else "route_man")
	return (ChoiceBook.shared().playbook().matchup_kinds.get(kind, {}).get("off", {}) as Dictionary).keys()


## The assignment text before the snap for a role that does not know the play.
func presnap_text(ctx: PlayContext) -> String:
	var zone: bool = String(ctx.def_call.get("coverage", "")) == "zone"
	match call_job(ctx):
		"rush":
			return "The call has you attacking: if it is a pass you rush the quarterback, if it is a run you fight through your gap."
		"cover":
			if zone:
				return "The call has you in a zone: on a pass, carry whoever comes through it and break on the ball; on a run, fill and tackle."
			return "The call has you on a man: on a pass, stay in his hip pocket; on a run, help fit it and chase."
		"help":
			return "The call has you deep: on a pass, stay over the top and break on the ball; on a run, be the last line of defense."
	return "The call has you in the box: on a run, shed and fill; on a pass, read the quarterback and drop to your spot."


## The groups the card shows before the snap. A role that does not know the play overrides this with every group that could apply.
func presnap_groups(ctx: PlayContext, m: Matchup) -> Array:
	return choice_groups(ctx, m)


## A group with a read: the hint is attached to the group (the bonuses behind it stay hidden).
func read_group(gid: String, read_id: String, ctx: PlayContext, who: String, when: String = "") -> Dictionary:
	var book: ChoiceBook = ChoiceBook.shared()
	var g: Dictionary = book.build_group(gid, "", book.truth_key(read_id, ctx))
	var rd: Dictionary = ctx.reads.get(read_id, {})
	if not rd.is_empty():
		g["read_text"] = "[b]%s:[/b] %s  [color=#9aa7b8](reads can be wrong; %s read it right more often)[/color]" % [
				String(rd.get("intro", "Your read")), String(rd.get("hint", "")), who]
	g["when"] = when
	return g


## A plain group for the card (no read), tagged with the kind of play it applies to ("run", "pass" or "" = either).
func plain_group(gid: String, when: String, ctx: PlayContext = null) -> Dictionary:
	var style: String = presnap_style(ctx, gid) if ctx != null else ""
	var g: Dictionary = ChoiceBook.shared().build_group(gid, style, "")
	g["when"] = when
	g["style_known"] = style != ""
	return g


func find_group(ctx: PlayContext, m: Matchup, group_id: String) -> Dictionary:
	for g in choice_groups(ctx, m):
		if String(g["id"]) == group_id:
			return g
	return {}


## The option the player currently has selected in a group (the default until he picks).
func selected_option(ctx: PlayContext, group: Dictionary) -> String:
	return String(ctx.choices.get(String(group["id"]), group["default"]))


## How this snap moved the unit's momentum: {"delta": float, "note": String}.
func momentum_delta(_ctx: PlayContext, _res: PlayResult) -> Dictionary:
	return {"delta": 0.0, "note": ""}


## Title of the matchup on the pre-snap card (a role can hide what the player is not supposed to know yet).
func matchup_label(m: Matchup) -> String:
	return m.label


func momentum_label() -> String:
	return "Offense momentum from your play"


## Name of the role's flavored momentum channel ("" = none), and the hook GameState calls with its value.
func flavor_label() -> String:
	return ""


func note_flavor(_delta: float, _level: float) -> void:
	pass


## How much faster the opposing unit tires because of this role's flavored channel (1.0 = no effect).
func defense_drain_mult(_flavor: float) -> float:
	return 1.0


## Called by GameState with the delta and the resulting momentum level (for stat tracking).
func note_momentum(_delta: float, _level: float) -> void:
	pass


## Remembers how the snap ended so the rep text can agree with it.
func note_cover_result(res: PlayResult) -> void:
	cv_outcome = res.pass_outcome()      # (a catch fumbled away is still a catch: the coverage text agrees with that)
	cv_fumble = res.lines.has("FUMBLE!")
	cv_lost = res.outcome == "fumble_lost"
	cv_forced = res.forced_by
	cv_yards = res.yards
	cv_target = res.target_slot
	cv_td = res.touchdown
	cv_defended = res.defended_by


func _yards_text(y: int) -> String:
	if y < 0:
		return "a loss of %d" % -y
	if y == 0:
		return "no gain"
	return "%d yard%s" % [y, "" if y == 1 else "s"]


## The line for a coverage rep the defender won (WIN or DOMINANT WIN). It must not claim "nowhere to throw" when the ball
## was completed to his man (a screen, a checkdown thrown before he could matter) or when it went to somebody else.
func cover_win_text(m: Matchup, foe: String, dominant: bool) -> String:
	var mine: bool = cv_target != "" and cv_target == their_slot(m)
	if cv_outcome == "complete" and mine:
		if dominant:
			return "You are all over %s and hold the catch to %s." % [foe, _yards_text(cv_yards)]
		return "You stay with %s, but he makes the catch for %s." % [foe, _yards_text(cv_yards)]
	if cv_outcome == "complete":
		return "You take %s away, so the quarterback goes elsewhere for %s." % [foe, _yards_text(cv_yards)]
	if cv_outcome == "interception":
		return "You stay with %s and the pass is picked off." % foe
	if cv_outcome == "sack":
		return "You blanket %s and the quarterback is brought down before he can throw." % foe
	if dominant:
		return "You blanket %s: there is nowhere to throw." % foe
	return "You stay with %s." % foe


## The line for a tackle rep the defender won against the ball carrier. It has to agree with what the play did: a touchdown or
## a long gain is not "stopped cold in the backfield".
func carry_win_text(foe: String, dominant: bool) -> String:
	if cv_td:
		return "You get a hand on %s, but he breaks free and scores." % foe if dominant else "You get to %s, but he is already in the end zone." % foe
	if cv_fumble and cv_forced == slot:
		return ("You jar the ball loose from %s, and the defense has it!" if cv_lost else "You jar the ball loose from %s, but the offense falls on it.") % foe
	if cv_lost:
		return "You are in on %s, and the ball comes out: the defense has it!" % foe
	if cv_yards >= 4:
		return "You are in on %s, but he drags you for %s." % [foe, _yards_text(cv_yards)]
	if cv_yards >= 1:
		return "You come up and stop %s after %s." % [foe, _yards_text(cv_yards)]
	if dominant:
		return "You stop %s cold in the backfield!" % foe
	return "You bring %s down for %s." % [foe, _yards_text(cv_yards)]
