class_name PlayerFactory
extends RefCounted
## Makes players: the user's created player (archetype + a few points + a chosen maximum potential) and the fictional
## prospects of the AI draft classes. Both start from an archetype's stat template (data/career/archetypes.json).

const NUMBER_RANGES: Dictionary = {"QB": [1, 19], "RB": [20, 39], "FB": [40, 49], "WR": [80, 89], "TE": [80, 89], "OL": [60, 79],
		"DL": [90, 99], "LB": [40, 59], "CB": [20, 39], "S": [20, 39], "K": [1, 19], "P": [1, 19], "LS": [40, 59]}

static var _arch: Dictionary = {}
static var _names: Dictionary = {}
static var _colleges: Array = []


static func archetypes() -> Dictionary:
	if _arch.is_empty():
		_arch = DataLoader.load_json("res://data/career/archetypes.json")
	return _arch


static func names() -> Dictionary:
	if _names.is_empty():
		_names = DataLoader.load_json("res://data/career/names.json")
	return _names


## The fifty colleges (data/career/colleges.json) every player's college comes from.
static func colleges() -> Array:
	if _colleges.is_empty():
		_colleges = DataLoader.load_json("res://data/career/colleges.json")["colleges"]
	return _colleges


static func random_college(rng: RandomNumberGenerator) -> String:
	var list: Array = colleges()
	return String(list[rng.randi_range(0, list.size() - 1)])


## A generated prospect's college: picked from his name, so it takes nothing from the random stream (a draft class is made the same as before).
static func college_for(name: String) -> String:
	var list: Array = colleges()
	return String(list[absi(name.hash()) % list.size()])


## The typical body of a position, slot and archetype: {height_in, weight_lb}. It starts from the combine's table for the finer position
## (so the combine reads him as an average body) and adds the offsets in archetypes.json ("body").
static func typical_body(position: String, slot: String, arch_id: String) -> Dictionary:
	var detail: String = detail_for_slot(position, slot)
	var table_key: String = String(Combine.data()["table_of"].get(detail, Combine.data()["table_of"].get(position, "WR")))
	var tb: Dictionary = Combine.data()["tables"][table_key]
	var body: Dictionary = archetypes().get("body", {})
	var d_off: Array = (body.get("detail", {}) as Dictionary).get(detail, [0, 0])
	var a_off: Array = ((body.get("archetype", {}) as Dictionary).get(position, {}) as Dictionary).get(arch_id, [0, 0])
	return {"height_in": roundi(float(tb["height"][0]) + float(d_off[0]) + float(a_off[0])), "weight_lb": roundi(float(tb["weight"][0]) + float(d_off[1]) + float(a_off[1]))}


## The playable positions in menu order.
static func playable_positions() -> Array:
	return PlayerRecord.PLAYABLE.duplicate()


static func archetype_list(position: String) -> Array:
	return ((archetypes()["positions"] as Dictionary).get(position, {}) as Dictionary).get("archetypes", [])


static func archetype(position: String, arch_id: String) -> Dictionary:
	for a in archetype_list(position):
		if String(a["id"]) == arch_id:
			return a
	return {}


## The finer position a slot belongs to ("LT" -> "T"), or "" for a slot the position does not have.
static func detail_for_slot(position: String, slot: String) -> String:
	var pos: Dictionary = (archetypes()["positions"] as Dictionary).get(position, {})
	return String((pos.get("slots", {}) as Dictionary).get(slot, ""))


static func slots_for(position: String) -> Array:
	return ((archetypes()["positions"] as Dictionary).get(position, {}).get("slots", {}) as Dictionary).keys()


## The stat group of a playable or AI position ("CB" -> "DB").
static func group_of(position: String) -> String:
	return String(PlayerRecord.ENGINE_GROUP.get(position, position))


## The archetype's stat block: base + the position's profile (the shape of a real player there, when it has one) + the
## archetype's shape, each stat 25..99.
static func template_stats(position: String, arch_id: String) -> Dictionary:
	var pos: Dictionary = (archetypes()["positions"] as Dictionary).get(position, {})
	var a: Dictionary = archetype(position, arch_id)
	var profile: Dictionary = pos.get("profile", {})
	var shape: Dictionary = a.get("shape", {})
	var out: Dictionary = {}
	for k in PlayerRecord.schema_for(group_of(position)):
		out[String(k)] = clampf(float(pos.get("base", 60)) + float(profile.get(k, 0)) + float(shape.get(k, 0)), 25.0, 99.0)
	return out


## Raises or lowers every stat by the same amount so the block's overall (at the given detail position) is `target`.
static func shift_to_overall(stats: Dictionary, detail: String, target: float) -> Dictionary:
	var kind: String = DepthRules.kind_for_detail(detail)
	var out: Dictionary = stats.duplicate()
	for i in 6:
		var diff: float = target - DepthRules.overall_at(out, kind)
		if absf(diff) < 0.05:
			break
		for k in out:
			out[k] = CareerJson.q(clampf(float(out[k]) + diff, 25.0, 99.0), 2)
	return out


# ----------------------------------------------------------------- the user's player

## Checks a creation request. Returns "" when fine, else the problem. `points` is {stat: extra points}.
static func validate_creation(req: Dictionary) -> String:
	var position: String = String(req.get("position", ""))
	if not PlayerRecord.PLAYABLE.has(position):
		return "Choose one of the playable positions."
	if detail_for_slot(position, String(req.get("slot", ""))) == "":
		return "That slot does not exist for this position."
	if archetype(position, String(req.get("archetype", ""))).is_empty():
		return "Choose an archetype."
	if CareerPotential.index_of(String(req.get("letter", ""))) < 0:
		return "Choose a maximum potential."
	var pts: Dictionary = req.get("points", {})
	var total: int = 0
	var schema: Array = PlayerRecord.schema_for(group_of(position))
	for k in pts:
		if not schema.has(String(k)):
			return "Unknown stat %s." % k
		if int(pts[k]) < 0 or int(pts[k]) > int(archetypes()["max_per_stat"]):
			return "At most %d points in one stat." % int(archetypes()["max_per_stat"])
		total += int(pts[k])
	if total > int(archetypes()["pool_points"]):
		return "You have %d points to spend." % int(archetypes()["pool_points"])
	if String(req.get("name", "")).strip_edges() == "":
		return "Enter a name."
	var num: int = int(req.get("number", 0))
	if num < 1 or num > 99:
		return "A jersey number is 1 to 99."
	return ""


## The stats a request would start with (template + points), before the potential cap is applied.
static func creation_stats(req: Dictionary) -> Dictionary:
	var position: String = String(req["position"])
	var stats: Dictionary = template_stats(position, String(req["archetype"]))
	var pts: Dictionary = req.get("points", {})
	for k in pts:
		stats[k] = minf(99.0, float(stats[k]) + float(pts[k]))
	return stats


## Builds the user's player record (age 21, no team yet). Returns {ok, error, record}. The letter is both his true and his
## scouted letter; his start is capped under his (hidden) ceiling so there is always room to grow.
static func create_user_player(rec_id: String, req: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var err: String = validate_creation(req)
	if err != "":
		return {"ok": false, "error": err, "record": null}
	var position: String = String(req["position"])
	var slot: String = String(req["slot"])
	var detail: String = detail_for_slot(position, slot)
	var stats: Dictionary = creation_stats(req)
	var rec: PlayerRecord = PlayerRecord.new_prospect(rec_id, String(req["name"]).strip_edges(), position, slot, String(req["archetype"]), stats, String(req["letter"]), rng)
	rec.potential["scouted_letter"] = String(req["letter"])
	rec.detail = detail
	rec.home_slot = slot
	rec.number = int(req["number"])
	rec.college = String(req.get("college", ""))
	rec.height_in = int(req.get("height_in", 74))
	rec.weight_lb = int(req.get("weight_lb", 220))
	var kind: String = DepthRules.kind_for_detail(detail)
	var tmpl_o: float = DepthRules.overall_at(template_stats(position, String(req["archetype"])), kind)
	var gain: float = maxf(0.0, DepthRules.overall_at(stats, kind) - tmpl_o)       # what the free points added
	var target: float = minf(creation_start(String(req["letter"]), tmpl_o, gain), float(rec.potential["ceiling"]) - float(data_gap_min()))
	rec.stats = shift_to_overall(rec.stats, detail, target)
	rec.status = "prospect"
	return {"ok": true, "error": "", "record": rec}


static func data_gap_min() -> int:
	return int(((CareerProgression.data()["prospects"]) as Dictionary)["gap_to_ceiling_min"])


# ------------------------------------------------------------------ AI prospects

## A fictional prospect. `position` is a position id (QB, RB, FB, WR, TE, OL, DL, LB, CB, S) and `detail` its finer position.
## Quality: the letter is drawn from the class weights, the start sits below the ceiling by about the same amount for
## everyone, so a better letter is both a better player now and a better player later.
static func generate_prospect(rec_id: String, position: String, detail: String, year: int, rng: RandomNumberGenerator,
		used_names: Dictionary) -> PlayerRecord:
	var pr: Dictionary = (CareerProgression.data()["prospects"] as Dictionary)
	var letter: String = _pick_letter(pr["letter_weights"], rng)
	var ceiling: int = CareerPotential.pick_ceiling(letter, rng)
	var age: int = 21 if rng.randf() < 0.7 else 22
	var start: float = _start_for_letter(letter, rng) + (float(pr["age22_bonus"]) if age == 22 else 0.0)
	start = minf(start, float(ceiling) - float(pr["gap_to_ceiling_min"]))
	var stats: Dictionary
	var arch_id: String = ""
	var list: Array = archetype_list(position)
	if not list.is_empty():
		var candidates: Array = []
		for a in list:
			if not a.has("default_detail") or String(a["default_detail"]) == detail or rng.randf() < 0.25:
				candidates.append(a)
		var picked: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
		arch_id = String(picked["id"])
		stats = template_stats(position, arch_id)
	else:
		stats = {}
		for k in PlayerRecord.schema_for(group_of(position)):
			stats[String(k)] = 60.0 + rng.randfn(0.0, 4.0)
	for k2 in stats:   # every prospect is a little different from his template
		stats[k2] = clampf(float(stats[k2]) + rng.randfn(0.0, 2.5), 25.0, 99.0)
	stats = shift_to_overall(stats, detail, start)
	for k3 in stats:
		stats[k3] = CareerJson.q(float(stats[k3]), 2)
	var rec := PlayerRecord.new()
	rec.id = rec_id
	rec.name = random_name(rng, used_names)
	rec.college = college_for(rec.name)
	rec.position = position
	rec.detail = detail
	rec.archetype = arch_id
	rec.age = age
	rec.stats = stats
	rec.potential = {"letter": letter, "ceiling": ceiling, "growth": CareerPotential.pick_growth(rng), "scouted_letter": CareerPotential.scouted_letter(letter, rng)}
	rec.status = "prospect"
	rec.draft = {"season": year, "round": 0, "pick": 0, "team": "", "undrafted": false}
	rec.add_history(year, "created", "%s, %s, prospect" % [rec.name, position])
	return rec


## A starting overall for a rookie of this letter: the middle of the letter's range with a little spread, kept inside the range.
static func _start_for_letter(letter: String, rng: RandomNumberGenerator) -> float:
	var pr: Dictionary = (CareerProgression.data()["prospects"] as Dictionary)
	var rg: Array = (pr["start_by_letter"] as Dictionary).get(letter, [55, 61])
	var mid: float = (float(rg[0]) + float(rg[1])) / 2.0
	return clampf(mid + rng.randfn(0.0, float(pr["start_noise"])), float(rg[0]), float(rg[1]))


## What a created player starts at: the middle of his letter's range, nudged by how good his archetype's template is and by the
## points he spent, never above his ceiling minus the minimum gap.
static func creation_start(letter: String, template_overall: float, points_gain: float) -> float:
	var pr: Dictionary = (CareerProgression.data()["prospects"] as Dictionary)
	var rg: Array = (pr["start_by_letter"] as Dictionary).get(letter, [55, 61])
	var mid: float = (float(rg[0]) + float(rg[1])) / 2.0
	return clampf(mid + 0.5 * (template_overall - 62.0) + points_gain, float(rg[0]), float(rg[1]) + 3.0)


static func _pick_letter(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total: float = 0.0
	for k in weights:
		total += float(weights[k])
	var r: float = rng.randf() * total
	for k2 in weights:
		r -= float(weights[k2])
		if r <= 0.0:
			return String(k2)
	return "C"


static func random_name(rng: RandomNumberGenerator, used: Dictionary) -> String:
	var n: Dictionary = names()
	var first: Array = n["first"]
	var last: Array = n["last"]
	for i in 200:
		var nm: String = "%s %s" % [first[rng.randi_range(0, first.size() - 1)], last[rng.randi_range(0, last.size() - 1)]]
		if not used.has(nm):
			used[nm] = true
			return nm
	return "Player %d" % rng.randi_range(1000, 9999)


## A free jersey number for a position, trying the position's usual range first. `used` is {number: true} of the team.
static func free_number(position: String, used: Dictionary, rng: RandomNumberGenerator) -> int:
	var rg: Array = NUMBER_RANGES.get(position, [1, 99])
	var pool: Array = []
	for x in range(int(rg[0]), int(rg[1]) + 1):
		if not used.has(x):
			pool.append(x)
	if pool.is_empty():
		for x2 in range(1, 100):
			if not used.has(x2):
				pool.append(x2)
	return int(pool[rng.randi_range(0, pool.size() - 1)])
