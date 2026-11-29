class_name Combine
extends RefCounted
## The mini combine (data/career/combine.json). A prospect's body and drill results come from his stats, his build and luck;
## each result is compared with his position's table to give a percentile. Percentiles make an athletic score (0-10) and a
## combine grade (0-100) that move his draft stock. The user may skip drills (a red flag to scouts), do interviews
## (coaches like him) or run a pro-day workout (one drill is re-run and the better result counts).
##
## rec.combine holds: {body{height_in, weight_lb}, results{drill: value}, pct{drill: percentile 0-100}, skipped[], extra,
##   athletic, grade, scout_noise, stock_before, stock}

const DATA_PATH: String = "res://data/career/combine.json"
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader.load_json(DATA_PATH)
	return _data


static func drills() -> Array:
	return data()["drills"]


static func label(drill: String) -> String:
	return String(data()["labels"][drill])


static func _table_key(rec: PlayerRecord) -> String:
	return String(data()["table_of"].get(DepthRules.detail_of(rec), "WR"))


static func _group_key(rec: PlayerRecord) -> String:
	var g: String = rec.engine_group()
	return g


static func normal_cdf(z: float) -> float:
	# Abramowitz-Stegun approximation of the standard normal CDF
	var t: float = 1.0 / (1.0 + 0.2316419 * absf(z))
	var d: float = 0.3989423 * exp(-z * z / 2.0)
	var p: float = d * t * (0.3193815 + t * (-0.3565638 + t * (1.781478 + t * (-1.821256 + t * 1.330274))))
	return 1.0 - p if z > 0.0 else p


## The mean of the stats that make up a trait for this player's group.
static func trait_value(rec: PlayerRecord, trait_name: String) -> float:
	var traits: Dictionary = data()["traits"].get(_group_key(rec), data()["traits"]["WR"])
	var stats: Array = traits[trait_name]
	var s: float = 0.0
	for k in stats:
		s += float(rec.stats.get(k, 50.0))
	return s / float(stats.size())


## A body for a prospect (height and weight from the position's table, with a few drawn from the rng).
static func make_body(rec: PlayerRecord, rng: RandomNumberGenerator) -> Dictionary:
	var tb: Dictionary = data()["tables"][_table_key(rec)]
	return {"height_in": roundi(float(tb["height"][0]) + rng.randfn(0.0, float(tb["height"][1]))),
			"weight_lb": roundi(float(tb["weight"][0]) + rng.randfn(0.0, float(tb["weight"][1])))}


## One drill's value and percentile. `body` is {height_in, weight_lb}.
static func run_drill(rec: PlayerRecord, drill: String, body: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var d: Dictionary = data()
	var tb: Dictionary = d["tables"][_table_key(rec)]
	var tr: String = String(d["drill_trait"][drill])
	var z: float = (trait_value(rec, tr) - float(d["trait_mean"])) / float(d["trait_sd"]) * float(d["trait_weight"])
	if drill != "position":
		var wz: float = (float(body["weight_lb"]) - float(tb["weight"][0])) / float(tb["weight"][1])
		z += float(d["body_z"][drill]) * wz
	z = clampf(z + rng.randfn(0.0, float(d["noise"])), -3.0, 3.0)
	var pct: float = normal_cdf(z) * 100.0
	if drill == "position":
		return {"value": CareerJson.q(pct, 1), "pct": CareerJson.q(pct, 1), "z": z}
	var mean: float = float(tb[drill][0])
	var sd: float = float(tb[drill][1])
	var lower: bool = (d["lower_is_better"] as Array).has(drill)
	var value: float = mean - sd * z if lower else mean + sd * z
	if drill == "bench":
		value = maxf(0.0, roundf(value))
	return {"value": CareerJson.q(value, 2), "pct": CareerJson.q(pct, 1), "z": z}


## Runs the whole combine. `choices` = {skip: [drills], extra: "none" | "interviews" | "pro_day", pro_day_drill: drill}.
## Stores the result in rec.combine and returns it. The body is kept if already set (the user chose it).
static func run(rec: PlayerRecord, choices: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var d: Dictionary = data()
	var c: Dictionary = rec.combine.duplicate(true)
	var body: Dictionary = {"height_in": rec.height_in, "weight_lb": rec.weight_lb}
	if rec.height_in <= 0 or rec.weight_lb <= 0:
		body = make_body(rec, rng)
	c["body"] = body
	var skipped: Array = choices.get("skip", [])
	var results: Dictionary = {}
	var pcts: Dictionary = {}
	for dr in drills():
		if skipped.has(dr):
			continue
		var r: Dictionary = run_drill(rec, String(dr), body, rng)
		results[dr] = r["value"]
		pcts[dr] = r["pct"]
	var extra: String = String(choices.get("extra", "none"))
	if extra == "pro_day":
		var pd: String = String(choices.get("pro_day_drill", "forty"))
		if results.has(pd) or skipped.has(pd):
			var again: Dictionary = run_drill(rec, pd, body, rng)
			if not pcts.has(pd) or float(again["pct"]) > float(pcts[pd]):
				results[pd] = again["value"]
				pcts[pd] = again["pct"]
	elif extra == "interviews":
		rec.coach_trust = minf(100.0, rec.coach_trust + float(d["interview"]["coach_trust"]))
		rec.scheme_mastery = minf(100.0, rec.scheme_mastery + float(d["interview"]["scheme_mastery"]))
	c["results"] = results
	c["pct"] = pcts
	c["skipped"] = skipped
	c["extra"] = extra
	var ath: float = 0.0
	var n: int = 0
	for dr2 in pcts:
		if dr2 != "position":
			ath += float(pcts[dr2])
			n += 1
	c["athletic"] = CareerJson.q(ath / float(maxi(n, 1)) / 10.0, 1) if n > 0 else 5.0
	var posd: float = float(pcts.get("position", float(c["athletic"]) * 10.0))
	var grade: float = 0.6 * float(c["athletic"]) * 10.0 + 0.4 * posd - float(d["skip_penalty"]) * float(skipped.size())
	c["grade"] = CareerJson.q(clampf(grade, 0.0, 100.0), 1)
	c["ran"] = true
	rec.combine = c
	return c


## The number scouts see for his current ability: his overall plus a fixed scouting error (the user's player is read fairly).
static func scouted_overall(rec: PlayerRecord) -> float:
	return CareerProgression.overall(rec) + float(rec.combine.get("scout_noise", 0.0))


## Draft stock in points (higher goes earlier): what scouts think he is, what they think he can be, how he tested, and the
## value of his position.
static func stock(rec: PlayerRecord) -> float:
	var s: Dictionary = data()["stock"]
	var ceil_mid: float = float(CareerPotential.band(String(rec.potential.get("scouted_letter", rec.potential.get("letter", "C"))))[0] + CareerPotential.band(String(rec.potential.get("scouted_letter", rec.potential.get("letter", "C"))))[1]) / 2.0
	var grade: float = float(rec.combine.get("grade", 50.0))
	var pv: float = float(data()["position_value"].get(rec.position, 0))
	return CareerJson.q(float(s["overall"]) * scouted_overall(rec) + float(s["ceiling"]) * ceil_mid + float(s["combine"]) * (grade - 50.0) + pv, 2)


## A combine for an AI prospect: a body, every drill, no choices.
static func run_ai(rec: PlayerRecord, rng: RandomNumberGenerator) -> void:
	var body: Dictionary = make_body(rec, rng)
	rec.height_in = int(body["height_in"])
	rec.weight_lb = int(body["weight_lb"])
	rec.combine = {"scout_noise": CareerJson.q(rng.randfn(0.0, float(data()["stock"]["scout_noise"])), 1)}
	run(rec, {"skip": [], "extra": "none"}, rng)
