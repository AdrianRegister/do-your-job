class_name Contracts
extends RefCounted
## The salary cap and player contracts (data/career/cap.json, docs/trades_contracts_proposal.md). A contract is years + one flat
## salary a year ($ thousands): no bonuses, no guarantees, no dead money, and a cut player's contract is void.
## contract = {years (left, this season included), salary_k, level (rookie|veteran), team, signed (season), length}
## A player's price comes from his MARKET RATING (his overall nudged by his last 10 game grades), his rank among his position
## (so the market re-calibrates itself as ratings drift), his age and the cap.

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = DataLoader.load_json("res://data/career/cap.json")
	return _cfg


# ------------------------------------------------------------------------------------------------------------ the cap

static func cap_factor(year: int) -> float:
	var c: Dictionary = cfg()
	return pow(1.0 + float(c["cap_growth"]), float(year - int(c["cap_base_year"])))


## The salary cap of a season, in $ thousands.
static func cap_k(year: int) -> int:
	return int(roundf(float(cfg()["cap_base_k"]) * cap_factor(year) / 100.0)) * 100


static func min_salary_k(year: int) -> int:
	return int(roundf(float(cfg()["min_salary_k"]) * cap_factor(year)))


## What a player counts against his team's cap this season.
static func cap_hit_k(rec: PlayerRecord) -> int:
	var s: int = int(rec.contract.get("salary_k", 0))
	if rec.status == "practice_squad":
		return mini(s, int(cfg()["practice_squad_hit_k"]))
	return s


static func payroll_k(st: CareerState, tid: String) -> int:
	var r: TeamRoster = st.rosters.get(tid, null)
	if r == null:
		return 0
	var total: int = 0
	for id in r.active_ids + r.practice_ids + r.ir_ids:
		total += cap_hit_k(st.players[id])
	return total


static func cap_space_k(st: CareerState, tid: String) -> int:
	return cap_k(st.calendar.year()) - payroll_k(st, tid)


static func money(k: int) -> String:
	if absi(k) >= 1000:
		return "$%.1fM" % (float(k) / 1000.0)
	return "$%dK" % k


## "$12.4M a year for 4 years ($49.6M)"
static func describe(c: Dictionary) -> String:
	var k: int = int(c.get("salary_k", 0))
	var y: int = int(c.get("years", 0))
	if k <= 0 or y <= 0:
		return "no contract"
	return "%s a year for %d year%s (%s total)" % [money(k), y, "" if y == 1 else "s", money(k * y)]


# ------------------------------------------------------------------------------------------------------ market rating

## Records one game's grades (a season ledger's `lines` for a single game): the last 10 grades are kept on each player.
static func note_grades(st: CareerState, lines: Dictionary) -> void:
	var keep: int = int(cfg()["grade_games"])
	for uid in lines:
		var line: Dictionary = lines[uid]
		var n: float = float(line.get("rating_n", 0.0))
		if n <= 0.0 or not st.players.has(uid):
			continue
		var rec: PlayerRecord = st.players[uid]
		rec.recent_grades.append(float(line.get("rating_t", 0.0)) / 10.0 / n)
		if rec.recent_grades.size() > keep:
			rec.recent_grades = rec.recent_grades.slice(rec.recent_grades.size() - keep)


## His overall (what he is) nudged by how he has actually played over his last games (what he does).
static func market_rating(rec: PlayerRecord) -> float:
	var ov: float = CareerProgression.overall(rec)
	var n: int = rec.recent_grades.size()
	if n == 0:
		return ov
	var avg: float = 0.0
	for g in rec.recent_grades:
		avg += float(g)
	avg /= float(n)
	var c: Dictionary = cfg()
	var w: float = float(c["grade_weight"]) * float(mini(n, int(c["grade_games"]))) / float(c["grade_games"])
	return ov + w * (avg - float(c["grade_center"]))


## The market a player is priced in: his position, except that a nickel corner (finer position NB) has his own market, below the
## outside corners' (the best nickels sign for about 45% of the best corners' money: Taron Johnson, Bills 2024, $10.25M a year,
## when the top corners were at $21-24M).
static func market_pos(rec: PlayerRecord) -> String:
	return "NB" if DepthRules.detail_of(rec) == "NB" else rec.position


## Every rostered player's market rating by position, sorted (the yardstick for a price).
static func build_market(st: CareerState) -> Dictionary:
	var out: Dictionary = {}
	for tid in st.rosters:
		var r: TeamRoster = st.rosters[tid]
		for id in r.active_ids + r.practice_ids + r.ir_ids:
			var rec: PlayerRecord = st.players[id]
			var mp: String = market_pos(rec)
			if not out.has(mp):
				out[mp] = []
			(out[mp] as Array).append(market_rating(rec))
	for pos in out:
		(out[pos] as Array).sort()
	return out


## 0..1: where a market rating ranks among the position's players.
static func percentile(market: Dictionary, pos: String, m: float) -> float:
	var arr: Array = market.get(pos, [])
	if arr.is_empty():
		return 0.5
	var lo: int = 0
	var hi: int = arr.size()
	while lo < hi:
		var mid: int = (lo + hi) / 2
		if float(arr[mid]) < m:
			lo = mid + 1
		else:
			hi = mid
	return clampf(float(lo) / float(arr.size()), 0.0, 1.0)


static func age_factor(age: int) -> float:
	var af: Dictionary = cfg()["age_factor"]
	if age <= 29:
		return 1.0
	return float(af.get(str(mini(age, 33)), 0.68))


## What the market pays a player a year ($ thousands), before the league's scale.
static func raw_salary_k(market: Dictionary, rec: PlayerRecord, year: int) -> float:
	var c: Dictionary = cfg()
	var top: float = float((c["top_k"] as Dictionary).get(market_pos(rec), 8000)) * cap_factor(year)
	var lo: float = float(min_salary_k(year))
	var p: float = percentile(market, market_pos(rec), market_rating(rec))
	var shape: float = float(c["w_lo"]) * pow(p, float(c["curve_lo"])) + (1.0 - float(c["w_lo"])) * pow(p, float(c["curve"]))      # a wide middle class and a steep top
	return (lo + (top - lo) * shape) * age_factor(rec.age)


## How long a deal the market offers him: young stars sign long, veterans short.
static func years_for(p: float, age: int, rng: RandomNumberGenerator) -> int:
	var base: int = 5 if p >= 0.9 else (4 if p >= 0.7 else (3 if p >= 0.45 else 2))
	if age >= 31:
		base = mini(base, 2)
	elif age == 30:
		base = mini(base, 3)
	elif age >= 28:
		base = mini(base, 4)
	return clampi(base - (1 if rng.randf() < 0.4 else 0), 1, 5)


## A veteran deal at the market price (`scale` is the league's salary level, see ensure()).
static func market_deal(st: CareerState, market: Dictionary, rec: PlayerRecord, team: String, rng: RandomNumberGenerator, scale: float = -1.0) -> Dictionary:
	var year: int = st.calendar.year()
	if scale < 0.0:
		scale = float(st.settings.get("salary_scale", 100)) / 100.0
	var s: int = maxi(int(roundf(raw_salary_k(market, rec, year) * scale)), min_salary_k(year))
	var p: float = percentile(market, market_pos(rec), market_rating(rec))
	var yrs: int = years_for(p, rec.age, rng)
	return {"years": yrs, "salary_k": s, "level": "veteran", "team": team, "signed": year, "length": yrs}


# --------------------------------------------------------------------------------------------------------- the rookie scale

static func rookie_salary_k(overall_pick: int, year: int) -> int:
	var c: Dictionary = cfg()
	var lo: float = float(min_salary_k(year))
	if overall_pick <= 0:
		return int(lo)
	var top: float = float(c["rookie_top_k"]) * cap_factor(year)
	return int(roundf(lo + (top - lo) * exp(-float(c["rookie_decay"]) * float(overall_pick - 1))))


## A drafted player's deal (pick 0 = undrafted).
static func rookie_deal(overall_pick: int, year: int, team: String) -> Dictionary:
	var c: Dictionary = cfg()
	var yrs: int = int(c["rookie_years"]) if overall_pick > 0 else int(c["undrafted_years"])
	return {"years": yrs, "salary_k": rookie_salary_k(overall_pick, year), "level": "rookie", "team": team, "signed": year, "length": yrs}


## A season has passed: every contract has one year less. (Interim, until free agency: an AI player whose deal runs out is re-signed by his team at the market price.)
static func tick(st: CareerState, skip_id: String = "") -> int:
	var market: Dictionary = build_market(st)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("tick|%d|%d" % [st.seed_value, st.calendar.year()])
	var n: int = 0
	var tids: Array = st.rosters.keys()
	tids.sort()
	for tid in tids:
		var r: TeamRoster = st.rosters[tid]
		for id in r.active_ids + r.practice_ids + r.ir_ids:
			if id == skip_id:
				continue
			var rec: PlayerRecord = st.players[id]
			if not has_deal(rec):
				continue
			rec.contract["years"] = int(rec.contract.get("years", 1)) - 1
			if int(rec.contract["years"]) <= 0:
				rec.contract = market_deal(st, market, rec, String(tid), rng)
				n += 1
	return n


# ------------------------------------------------------------------------------------------------- generating the league

static func has_deal(rec: PlayerRecord) -> bool:
	return int(rec.contract.get("salary_k", 0)) > 0


## Gives every rostered player without a salary a contract (a new league, or an old save). Rookie-age players get the rookie
## scale of their draft slot; the rest are paid by the market, scaled so the average team spends about start_payroll_share of the
## cap and none is over max_payroll_share. Returns true when anything was generated.
static func ensure(st: CareerState) -> bool:
	var need: bool = false
	for tid in st.rosters:
		var r0: TeamRoster = st.rosters[tid]
		for id0 in r0.active_ids + r0.practice_ids + r0.ir_ids:
			if not has_deal(st.players[id0]):
				need = true
				break
		if need:
			break
	if not need:
		return false
	var c: Dictionary = cfg()
	var year: int = st.calendar.year()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("contracts|%d|%d" % [st.seed_value, year])
	var market: Dictionary = build_market(st)
	var tids: Array = st.rosters.keys()
	tids.sort()
	var vets: Dictionary = {}       # team -> [[rec, raw salary, years]]
	for tid in tids:
		vets[tid] = []
		var r: TeamRoster = st.rosters[tid]
		for id in r.active_ids + r.practice_ids + r.ir_ids:
			var rec: PlayerRecord = st.players[id]
			if has_deal(rec):
				continue
			var ds: int = int(rec.draft.get("season", 0))
			var rd: int = int(rec.draft.get("round", 0))
			var len_r: int = int(c["rookie_years"]) if rd > 0 else int(c["undrafted_years"])
			if ds > 0 and year - ds < len_r:
				var pick: int = int(rec.draft.get("pick", 0))
				if pick <= 0 and rd > 0:
					pick = (rd - 1) * 32 + 16
				var deal: Dictionary = rookie_deal(pick, ds, tid)
				deal["years"] = len_r - (year - ds)
				rec.contract = deal
			else:
				var p: float = percentile(market, market_pos(rec), market_rating(rec))
				(vets[tid] as Array).append([rec, raw_salary_k(market, rec, year), years_for(p, rec.age, rng), tid])
	var rookie_total: float = 0.0
	var raw_total: float = 0.0
	for tid2 in tids:
		for id2 in (st.rosters[tid2] as TeamRoster).active_ids + (st.rosters[tid2] as TeamRoster).practice_ids + (st.rosters[tid2] as TeamRoster).ir_ids:
			var rc: PlayerRecord = st.players[id2]
			if has_deal(rc):
				rookie_total += float(cap_hit_k(rc))
		for v in vets[tid2]:
			raw_total += float(v[1])
	var want: float = float(c["start_payroll_share"]) * float(cap_k(year)) * float(tids.size()) - rookie_total
	var scale: float = want / maxf(raw_total, 1.0)
	st.settings["salary_scale"] = int(roundf(scale * 100.0))
	for tid3 in tids:
		var vs: Array = vets[tid3]
		var base: float = 0.0
		for v2 in vs:
			base += float(v2[1])
		var mine: float = 0.0
		var r3: TeamRoster = st.rosters[tid3]
		for id3 in r3.active_ids + r3.practice_ids + r3.ir_ids:
			if has_deal(st.players[id3]):
				mine += float(cap_hit_k(st.players[id3]))
		var room: float = float(c["max_payroll_share"]) * float(cap_k(year)) - mine
		var f: float = minf(scale, room / maxf(base, 1.0))
		for v3 in vs:
			var rec3: PlayerRecord = v3[0]
			var sal: int = maxi(int(roundf(float(v3[1]) * f)), min_salary_k(year))
			rec3.contract = {"years": int(v3[2]), "salary_k": sal, "level": "veteran", "team": tid3, "signed": year - rng.randi_range(0, 2), "length": int(v3[2]) + rng.randi_range(0, 2)}
	return true
