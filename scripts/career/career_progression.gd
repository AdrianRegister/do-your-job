class_name CareerProgression
extends RefCounted
## How players change from season to season (data/career/progression.json). The same functions age the user's player and every
## AI player. Each offseason a player's overall moves toward his hidden ceiling by a share of the remaining gap while he is
## young (faster for better letters and early bloomers, scaled by the experience he banked), then declines from a position's
## decline age, physical stats first. Everything random draws from the rng you pass in, so a league replays exactly.

const DATA_PATH: String = "res://data/career/progression.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader.load_json(DATA_PATH)
	return _data


static func overall(rec: PlayerRecord) -> float:
	return DepthRules.natural_overall(rec)


static func _pos_cfg(position: String) -> Dictionary:
	return (data()["positions"] as Dictionary).get(position, {"decline_start": 29, "decline_rate": 1.5, "retire_shift": 0})


static func stat_class(stat: String) -> String:
	var sc: Dictionary = data()["stat_class"]
	if (sc["physical"] as Array).has(stat):
		return "physical"
	if (sc["mental"] as Array).has(stat):
		return "mental"
	return "technique"


## Share of the gap to the ceiling closed in a season at this (possibly shifted) age.
static func growth_close(age_eff: float) -> float:
	var table: Dictionary = data()["growth_close"]
	var lo: int = int(floor(age_eff))
	var hi: int = lo + 1
	var f_lo: float = _close_at(table, lo)
	var f_hi: float = _close_at(table, hi)
	return lerpf(f_lo, f_hi, age_eff - float(lo))


static func _close_at(table: Dictionary, age: int) -> float:
	if age < 21:
		return float(table["21"])
	if age > 33:
		return 0.0
	return float(table.get(str(age), 0.0))


## experience bank -> growth multiplier (a starter's season with typical practice fills `full`; nothing banked is a little slower).
static func xp_factor(bank: float) -> float:
	var x: Dictionary = data()["xp"]
	var t: float = clampf(bank / float(x["full"]), 0.0, 1.5)
	return lerpf(float(x["low_factor"]), float(x["high_factor"]), t / 1.5)


## The share of this year's growth lost to injury (0..max): the weeks he was hurt in the season plus the rehab still to come (it eats
## his offseason work), as a share of a season. A season-ending injury takes most of it; a missed week or two takes almost nothing.
static func injury_loss(rec: PlayerRecord) -> float:
	var c: Dictionary = data()["injury"]
	var lost: float = rec.weeks_out
	if not rec.injury.is_empty():
		lost += minf(float(rec.injury.get("weeks_left", 0.0)), float(c["offseason_weeks"]))
	return clampf(lost / float(c["season_weeks"]), 0.0, 1.0) * float(c["growth_loss"])


## What an AI player banks in a season, by his place on the depth chart, with some luck.
static func auto_xp(tier: String, rng: RandomNumberGenerator) -> float:
	var tiers: Dictionary = data()["auto_xp_by_tier"]
	var base: float = float(tiers.get(tier, tiers["backup"]))
	return maxf(0.0, base * (1.0 + rng.randfn(0.0, 0.12)))


## Gives a player who has no potential yet (the real players of the starting rosters) a hidden ceiling and growth profile:
## the younger he is, the more room he may still have.
static func assign_potential(rec: PlayerRecord, rng: RandomNumberGenerator) -> void:
	var o: float = overall(rec)
	var room: float = maxf(0.0, 8.0 - float(rec.age - 21)) * rng.randf_range(0.4, 1.4) + rng.randf_range(0.0, 1.0)
	var ceiling: int = clampi(roundi(o + room), 55, 99)
	var letter: String = CareerPotential.letter_for_ceiling(ceiling)
	rec.potential = {"letter": letter, "ceiling": ceiling, "growth": CareerPotential.pick_growth(rng), "scouted_letter": letter}


## One offseason for one player: progression or decline, then he is a year older. Returns {before, after, change}.
## `xp_bank_used` is the experience he banked this season (already counted into his xp_bank by the caller or the weekly loop).
static func offseason(rec: PlayerRecord, xp_bank_used: float, rng: RandomNumberGenerator, focus: Dictionary = {}) -> Dictionary:
	var before: float = overall(rec)
	var cfg: Dictionary = _pos_cfg(rec.position)
	var letter: String = String(rec.potential.get("letter", "C"))
	var prof: Dictionary = CareerPotential.profile(String(rec.potential.get("growth", "steady")))
	var ceiling: float = float(rec.potential.get("ceiling", before))
	var decline_start: float = float(cfg["decline_start"]) + float(prof.get("decline_shift", 0.0))
	var noise: float = float(data()["noise"])
	var total: float = 0.0
	var declining: bool = float(rec.age) >= decline_start
	if declining:
		var years: float = float(rec.age) - decline_start
		total = -float(cfg["decline_rate"]) * (1.0 + 0.3 * years)
		total += rng.randfn(0.0, noise * 0.6)
		total = minf(total, 0.5)
	else:
		var age_eff: float = float(rec.age) - float(prof.get("peak_shift", 0.0))
		var close: float = growth_close(age_eff) * CareerPotential.growth_rate(letter) * float(prof.get("growth_mult", 1.0)) * xp_factor(xp_bank_used)
		close = clampf(close, 0.0, 0.6) * (1.0 - injury_loss(rec))      # time lost to injury: no practice, no games, so little growth
		total = maxf(0.0, ceiling - before) * close
		total += rng.randfn(0.0, noise)
		total = maxf(total, -1.0)
	var mults: Dictionary = data()["decline_mult"] if total < 0.0 else data()["growth_mult_by_class"]
	for k in rec.stats.keys():
		var m: float = float(mults.get(stat_class(String(k)), 1.0))
		var d: float = total * m * (1.0 + rng.randfn(0.0, 0.25))
		if total > 0.0 and focus.has(k):
			d *= 1.0 + float(Practice.data()["focus_gain"]) * float(focus[k])    # the stats he trained gain more
		rec.stats[k] = CareerJson.q(clampf(float(rec.stats[k]) + d, 25.0, 99.0), 2)
	rec.age += 1
	rec.xp_bank = 0.0
	if not rec.prep.is_empty():
		rec.prep["game_xp"] = 0.0
	rec.weeks_out = 0.0
	var after: float = overall(rec)
	return {"before": before, "after": after, "change": after - before}


## Chance (0-1) that this player's career ends this offseason. `ref_overall` is what a starter at his position is worth in
## the league (a weak player retires sooner).
static func retire_chance(rec: PlayerRecord, ref_overall: float, rng_unused: Variant = null) -> float:
	var rd: Dictionary = data()["retire"]
	var cfg: Dictionary = _pos_cfg(rec.position)
	var age_key: int = rec.age - int(cfg.get("retire_shift", 0))
	var table: Dictionary = rd["by_age"]
	var p: float = 0.002
	if age_key >= 40:
		p = 1.0
	elif age_key >= 30:
		p = float(table.get(str(age_key), 0.0))
	var o: float = overall(rec)
	if o < ref_overall - float(rd["weak_gap"]):
		p = minf(1.0, p * float(rd["weak_mult"]))
	if rec.age >= int(rd["washout_age"]) and o < float(rd["washout_overall"]):
		p = maxf(p, float(rd["washout_chance"]))
	return p
