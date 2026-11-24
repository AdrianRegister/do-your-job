class_name TeamRoster
extends RefCounted
## One team's roster: every PlayerRecord on it (active and practice squad), the depth chart (engine slot -> player id), and the
## builder that turns the depth chart into an engine `Team`. The records themselves live in CareerState.players; a roster holds
## their ids so a player's record is the one source of truth.

const DATA_DIR: String = "res://data/career/rosters"

var team_id: String = ""
var city: String = ""
var nickname: String = ""
var color_hex: String = "#FFFFFF"
var alt_hex: String = "#F2F2F2"
var coordinators: Dictionary = {}     # {head_coach, oc{name,play_calling,adaptability}, dc{...}}
var style: String = ""
var active_ids: Array = []            # player ids on the 53-man roster
var practice_ids: Array = []          # player ids on the practice squad
var depth: Dictionary = {}            # engine slot -> player id (the 27 starters)


# --------------------------------------------------------------------- loading

## Reads data/career/rosters/<TEAM>.json. Fills `into` (id -> PlayerRecord) with the team's records. Returns the roster, or
## null when the file is missing or damaged.
static func load_team(tid: String, into: Dictionary, city_name: String = "", nick: String = "", path_dir: String = DATA_DIR) -> TeamRoster:
	var raw: Dictionary = DataLoader.load_json("%s/%s.json" % [path_dir, tid])
	if raw.is_empty():
		return null
	var schema: Dictionary = DataLoader.load_json("res://data/teams.json").get("stat_schema", {})
	var r := TeamRoster.new()
	r.team_id = tid
	r.city = city_name
	r.nickname = nick
	var colors: Dictionary = raw.get("colors", {})
	r.color_hex = String(colors.get("color", "#FFFFFF"))
	r.alt_hex = String(colors.get("alt", "#F2F2F2"))
	r.coordinators = (raw.get("coordinators", {}) as Dictionary).duplicate(true)
	r.style = String(raw.get("style", ""))
	for row in raw.get("players", []):
		var rec: PlayerRecord = _record_from_row(row, tid, schema)
		into[rec.id] = rec
		if rec.status == "active":
			r.active_ids.append(rec.id)
		else:
			r.practice_ids.append(rec.id)
	return r


static func _record_from_row(row: Dictionary, tid: String, schema: Dictionary) -> PlayerRecord:
	var rec := PlayerRecord.new()
	rec.id = String(row["id"])
	rec.name = String(row["name"])
	rec.number = int(row["number"])
	rec.age = int(row.get("age", 25))
	var group: String = String(row["group"])
	var det: String = String(row.get("position", group))
	rec.detail = det
	rec.position = det if group == "DB" else group
	rec.team_id = tid
	rec.status = String(row.get("status", "active"))
	rec.squad_tier = "none"
	var keys: Array = schema[group]
	var vals: Array = row["stats"]
	for i in keys.size():
		rec.stats[String(keys[i])] = float(vals[i])
	rec.history = []
	return rec


# --------------------------------------------------------------------- queries

func records(book: Dictionary, which: String = "active") -> Array:
	var out: Array = []
	for id in (active_ids if which == "active" else practice_ids):
		out.append(book[id])
	return out


func display_name() -> String:
	return "%s %s" % [city, nickname]


# ------------------------------------------------------------------ depth chart

## Fills the 27 engine slots from the active players: best fit first, in FILL_ORDER, nobody twice. Sets each starter's slot
## and squad tier on the records (starter / role / backup).
func auto_depth(book: Dictionary) -> void:
	depth = {}
	var taken: Dictionary = {}
	var pool: Array = records(book, "active")
	# two passes: every slot first goes to the best man who plays that position naturally; only the slots that are still
	# empty (a team short of centers, say) take the best out-of-position fit
	for natural_only in [true, false]:
		for slot in DepthRules.FILL_ORDER:
			if depth.has(slot):
				continue
			var best: PlayerRecord = null
			var best_fit: float = -999.0
			for rec in pool:
				if taken.has(rec.id):
					continue
				if natural_only and int(DepthRules.SLOTS[slot]["prefer"].get(DepthRules.detail_of(rec), 1)) != 0:
					continue
				var f: float = DepthRules.fit(rec, String(slot))
				if f > best_fit:
					best_fit = f
					best = rec
			if best != null:
				depth[slot] = best.id
				taken[best.id] = true
	for rec in pool:
		rec.slot = ""
		rec.squad_tier = "backup"
	for slot in depth:
		var rec2: PlayerRecord = book[depth[slot]]
		rec2.slot = String(slot)
		rec2.squad_tier = "starter" if DepthRules.BASE_SLOTS.has(slot) else "role"
	for id in practice_ids:
		(book[id] as PlayerRecord).slot = ""
		(book[id] as PlayerRecord).squad_tier = "practice_squad"


## Problems with the depth chart (empty list = fine).
func validate_depth(book: Dictionary) -> Array:
	var problems: Array = []
	var seen: Dictionary = {}
	for slot in DepthRules.FILL_ORDER:
		if not depth.has(slot):
			problems.append("%s: slot %s is empty" % [team_id, slot])
			continue
		var id: String = String(depth[slot])
		if seen.has(id):
			problems.append("%s: %s is listed twice" % [team_id, id])
		seen[id] = true
		if not book.has(id) or not active_ids.has(id):
			problems.append("%s: slot %s holds %s who is not active" % [team_id, slot, id])
	return problems


## Starters' mean natural overall by position group, for reports.
func group_means(book: Dictionary) -> Dictionary:
	var sums: Dictionary = {}
	var counts: Dictionary = {}
	for slot in depth:
		var rec: PlayerRecord = book[depth[slot]]
		var g: String = rec.engine_group()
		sums[g] = float(sums.get(g, 0.0)) + DepthRules.fit(rec, String(slot))
		counts[g] = int(counts.get(g, 0)) + 1
	var out: Dictionary = {}
	for g in sums:
		out[g] = snappedf(float(sums[g]) / float(counts[g]), 0.1)
	return out


# ------------------------------------------------------------------ engine team

## The engine Team for this roster's depth chart. Bench = the rest of the active roster (practice squad does not dress).
func build_engine_team(book: Dictionary) -> Team:
	var t := Team.new()
	t.id = team_id
	t.city = city
	t.nickname = nickname
	t.color = Color.html(color_hex)
	t.base_color = t.color
	t.alt_color = Color.html(alt_hex)
	var oc: Dictionary = coordinators.get("oc", {})
	t.oc_name = String(oc.get("name", "Offensive Coordinator"))
	t.oc_calling = float(oc.get("play_calling", 70))
	t.oc_adapt = float(oc.get("adaptability", 70))
	var dc: Dictionary = coordinators.get("dc", {})
	t.dc_name = String(dc.get("name", "Defensive Coordinator"))
	t.dc_calling = float(dc.get("play_calling", 70))
	t.dc_adapt = float(dc.get("adaptability", 70))
	var used: Dictionary = {}
	for side in [["offense", DepthRules.OFFENSE_SLOTS], ["defense", DepthRules.DEFENSE_SLOTS]]:
		for slot in side[1]:
			var rec: PlayerRecord = book[depth[slot]]
			var p: Player = rec.to_engine_player()
			p.slot = String(slot)
			t.players[p.slot] = p
			t.starters[p.slot] = p
			used[rec.id] = true
			if String(side[0]) == "offense":
				t.off_slots.append(p.slot)
			else:
				t.def_slots.append(p.slot)
	for id in active_ids:
		if not used.has(id):
			var bp: Player = (book[id] as PlayerRecord).to_engine_player()
			bp.slot = ""
			t.bench_all.append(bp)
	t.bench = t.bench_all.duplicate()
	return t


# --------------------------------------------------------------------- cut-down

## Trims a set of records to `active_n` active and `ps_n` practice-squad players, keeping every position's minimum
## (DepthRules.MIN_ACTIVE) and otherwise the best players. Returns {active: [], practice: [], released: []}.
static func cut_down(recs: Array, active_n: int = 53, ps_n: int = 16) -> Dictionary:
	var sorted: Array = recs.duplicate()
	sorted.sort_custom(func(a, b): return DepthRules.natural_overall(a) > DepthRules.natural_overall(b))
	var active: Array = []
	var rest: Array = []
	var counts: Dictionary = {}
	for rec in sorted:
		var g: String = DepthRules.cut_group(rec)
		if int(counts.get(g, 0)) < int(DepthRules.MIN_ACTIVE.get(g, 0)) and active.size() < active_n:
			active.append(rec)
			counts[g] = int(counts.get(g, 0)) + 1
		else:
			rest.append(rec)
	while active.size() < active_n and not rest.is_empty():
		active.append(rest.pop_front())
	var practice: Array = []
	while practice.size() < ps_n and not rest.is_empty():
		practice.append(rest.pop_front())
	return {"active": active, "practice": practice, "released": rest}
