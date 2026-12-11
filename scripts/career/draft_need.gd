class_name DraftNeed
extends RefCounted
## Positional need and value for the AI drafts (TalentFlow's yearly draft and DraftEngine's intro draft).
## A team does not just take the best name on the board: it takes a man at a position it needs (its starter there is below what a good
## starter at the position is, or about to leave) and it values positions differently (a quarterback is overdrafted, a back or a tight end
## is not). The board score is  prospect value + PREMIUM[position] + NEED_WEIGHT[position] * need(team, position)  + luck.

## Added to a prospect's value for the position he plays (finer position).
const PREMIUM: Dictionary = {"QB": -3.0, "T": 2.0, "DE": 0.0, "CB": 1.0, "DT": -2.0, "WR": -2.0, "G": -5.0, "C": -5.0, "S": -8.0, "MLB": -9.0, "OLB": -8.0,
		"TE": -11.0, "RB": -11.0, "FB": -16.0, "K": 0.0, "P": 0.0, "LS": 0.0}
## How many points of board score a team at full need adds at the position.
const NEED_WEIGHT: Dictionary = {"QB": 7.0, "T": 6.0, "DE": 6.0, "CB": 6.0, "DT": 4.0, "WR": 4.0, "G": 3.0, "C": 3.0, "S": 2.0, "MLB": 2.0, "OLB": 2.0,
		"TE": 2.0, "RB": 2.0, "FB": 1.0, "K": 0.0, "P": 0.0, "LS": 0.0}
const BAR_PERCENTILE: float = 0.7        # a "good starter" at a position: the league's 70th percentile starter
const BAR_SPREAD: float = 14.0           # rating points below the bar for a need of 1.0
const NEED_MAX: float = 1.2
const REPEAT_FACTOR: float = 0.35        # a team that has already drafted at the position this year needs another much less


## detail -> the rating of a good starter there (the league's BAR_PERCENTILE starter among the base slots).
static func bars(book: Dictionary, rosters: Dictionary) -> Dictionary:
	var by: Dictionary = {}
	for tid in rosters:
		var r: TeamRoster = rosters[tid]
		for slot in DepthRules.BASE_SLOTS:
			if not r.depth.has(slot):
				continue
			var rec: PlayerRecord = book[r.depth[slot]]
			var d: String = DepthRules.detail_of(rec)
			if not by.has(d):
				by[d] = []
			(by[d] as Array).append(DepthRules.fit(rec, String(slot)))
	var out: Dictionary = {}
	for d2 in by:
		var arr: Array = by[d2]
		arr.sort()
		out[d2] = float(arr[clampi(int(float(arr.size()) * BAR_PERCENTILE), 0, arr.size() - 1)])
	return out


## 0..NEED_MAX: how badly the team needs a man at the position (finer position `det`).
static func need(roster: TeamRoster, book: Dictionary, det: String, bar: float, count: int, drafted_here: int = 0) -> float:
	if DepthRules.SPECIALISTS.has(det):
		return 0.0
	var weakest: PlayerRecord = null
	var low: float = 1e9
	for slot in DepthRules.BASE_SLOTS:
		if not roster.depth.has(slot) or int(DepthRules.SLOTS[slot]["prefer"].get(det, 1)) != 0:
			continue
		var rec: PlayerRecord = book[roster.depth[slot]]
		var f: float = DepthRules.fit(rec, String(slot))
		if f < low:
			low = f
			weakest = rec
	var n: float = 0.0
	if weakest == null:
		n = 1.0          # nobody starts there
	else:
		n = clampf((bar - low) / BAR_SPREAD, 0.0, 1.0)
		if int(weakest.contract.get("years", 9)) <= 1:
			n += 0.15          # his deal is up
		if weakest.age >= 31:
			n += 0.15          # and he is getting old
	if count < int(TalentFlow.TARGETS.get(det, 0)) - 1:
		n += 0.1          # too few bodies
	n = minf(n, NEED_MAX)
	return n * pow(REPEAT_FACTOR, float(drafted_here))


## The board adjustment for taking a prospect at `det` for this team.
static func adjust(roster: TeamRoster, book: Dictionary, det: String, bar: float, count: int, drafted_here: int = 0) -> float:
	return float(PREMIUM.get(det, 0.0)) + float(NEED_WEIGHT.get(det, 0.0)) * need(roster, book, det, bar, count, drafted_here)
