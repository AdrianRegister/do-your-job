class_name StCoordinator
extends RefCounted
## The special teams coordinator: like the OC and DC, he chooses the calls and the humans execute them.
##
## Two ratings (see data/career/rosters/*.json "coordinators.st"):
##  - play_calling: picking the right kick for the situation (an onside kick when it is time, a directional punt away from a
##    dangerous returner, a fair catch to protect a lead). A poor coordinator misses the moment or boots the same ball every time.
##  - adaptability: reading the other team's look before the snap (a weak protection shield: send the rush).
## His rating also decides how well drilled the units are: Team.unit_edge() feeds the coverage, blocking and breakdown numbers in
## SpecialTeams. The calls are the coordinator's, never the player's (a fake or an onside kick is not the kicker's decision).
##
## Kickoff calls:     "deep" (the standard boomer), "directional" (placed and hung to a sideline: fewer touchbacks, shorter returns),
##                    "squib" (a low, short ball that takes the returner out of the game), "onside", "surprise" (an onside kick the
##                    hands team does not expect, early in a game).
## Punt calls:        "standard", "directional" (to the sideline or into the corner), "fake".
## Return calls:      "return", "safe" (fair catch everything), "rush" (go for the block).


## How sharp the coordinator is (0 = a neglected unit, 1 = elite) from his play calling.
static func sharp(st_calling: float) -> float:
	return clampf((st_calling - 50.0) / 45.0, 0.0, 1.0)


## How likely he is to read the other team's formation (0 to 0.7) from his adaptability.
static func read(st_adapt: float) -> float:
	return clampf((st_adapt - 40.0) / 80.0, 0.0, 0.7)


## The kicking team's kickoff call. sit = {quarter, clock, diff}: diff = the kicking team's score minus the receiving team's.
static func kickoff_call(kicking: Team, receiving: Team, sit: Dictionary, rng: RandomNumberGenerator) -> String:
	var sh: float = sharp(kicking.st_calling)
	var q: int = int(sit.get("quarter", 1))
	var clk: int = int(sit.get("clock", 900))
	var diff: int = int(sit.get("diff", 0))
	# the end of the game: a team within two scores needs the ball back. A sharp coordinator goes for it every time; a poor
	# one boots it deep, loses the clock and the game
	if q >= 4 and diff < 0 and diff >= -16 and clk <= 210:
		return "onside" if rng.randf() < 0.55 + 0.42 * sh else "deep"
	# the end of a half with the lead (or a tie): do not give a fast returner a running start
	if (q == 2 or q >= 4) and clk <= 45 and diff >= 0:
		return "squib" if rng.randf() < 0.15 + 0.6 * sh else "deep"
	# a surprise onside kick: a sharp coordinator springs one now and then in a game that is not out of reach
	if q <= 3 and absi(diff) <= 14 and rng.randf() < 0.003 + 0.012 * sh:
		return "surprise"
	# a weak leg cannot reach the end zone: a sharp coordinator places it; a dangerous returner is avoided the same way
	var k: Player = kicking.special("K")
	var rr: float = SpecialTeams.return_skill(receiving.special("KR"))
	var want_dir: float = 0.0
	if k.stat("kick_power") < 68.0:
		want_dir += 0.55
	if rr >= 78.0:
		want_dir += 0.04 * (rr - 78.0) + 0.1
	if want_dir > 0.0 and k.stat("kick_accuracy") >= 62.0 and rng.randf() < clampf(want_dir * (0.25 + 0.75 * sh), 0.0, 0.85):
		return "directional"
	return "deep"


## The punting team's call: in the other team's half a sharp coordinator pins them with a directional kick; in his own half he places
## it away from a dangerous returner.
static func punt_call(punting: Team, receiving: Team, ball_on: int, rng: RandomNumberGenerator, to_go: int = 10) -> String:
	var sh: float = sharp(punting.st_calling)
	# a fake: the coordinator calls it on a fourth and short in the middle of the field, a sharp one more often and at the right look
	if to_go <= 5 and ball_on >= 30 and ball_on <= 75 and rng.randf() < 0.012 + 0.05 * sh:
		return "fake"
	var p_dir: float
	if ball_on >= 45:
		p_dir = 0.12 + 0.62 * sh              # in their half the punter should pin them, not boom it into the end zone
	else:
		var rr: float = SpecialTeams.return_skill(receiving.special("PR"))
		p_dir = 0.03 + 0.2 * sh * clampf((rr - 70.0) / 15.0, 0.0, 1.4)       # away from a dangerous returner
	return "directional" if rng.randf() < p_dir else "standard"


## A fake field goal: a fourth and short in range, called by the coordinator now and then.
static func fg_fake(offense: Team, dist: int, to_go: int, rng: RandomNumberGenerator) -> bool:
	if to_go > 6 or dist > 48:
		return false
	return rng.randf() < 0.004 + 0.02 * sharp(offense.st_calling)


## Does the fake work? The play, the look the other side shows (a rush leaves the middle open for a pass but not a run) and
## the other coordinator reading it (his adaptability).
static func fake_success(punting: Team, receiving: Team, rcall: String, rng: RandomNumberGenerator, field_goal: bool) -> bool:
	var p: float = (0.42 if field_goal else 0.5) + 0.2 * (sharp(punting.st_calling) - 0.5) - 0.35 * read(receiving.st_adapt)
	if rcall == "rush":
		p -= 0.15
	return rng.randf() < clampf(p, 0.1, 0.75)


## The receiving team's call against a punt. sit = {quarter, clock, diff} for the RECEIVING team.
static func return_call(receiving: Team, punting: Team, sit: Dictionary, rng: RandomNumberGenerator) -> String:
	var sh: float = sharp(receiving.st_calling)
	var q: int = int(sit.get("quarter", 1))
	var clk: int = int(sit.get("clock", 900))
	var diff: int = int(sit.get("diff", 0))
	var rr: float = SpecialTeams.return_skill(receiving.special("PR"))
	# the other side of the ball is weak: he reads the shield (adaptability) and sends the rush
	var ls: Player = punting.special("LS")
	var weak: bool = punting.unit_edge() < -0.25 or ls.stat("blocking") < 64.0
	var p_rush: float = 0.02 + read(receiving.st_adapt) * (0.22 if weak else 0.04)
	if rng.randf() < p_rush:
		return "rush"
	# protect a lead late: no return is worth a fumble
	if q >= 4 and diff > 0 and diff <= 10 and clk <= 240 and rng.randf() < 0.3 + 0.5 * sh:
		return "safe"
	if rr < 64.0 and rng.randf() < 0.3 + 0.5 * sh:
		return "safe"
	return "return"
