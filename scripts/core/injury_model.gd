class_name InjuryModel
extends RefCounted
## In-game injuries. After a snap one injury event may happen on the field. Every player on it has a hazard for the snap:
## base_hazard x his position's exposure x his own fragility (a hidden trait: some players just cannot stay healthy) x his age
## x how tired he is x how involved he was in the play (a tackle, a carry, a sack, a lost rep) x the extra risk after a recent
## injury. One roll decides whether somebody is hurt; the victim is picked by hazard; the injury by its share and its position
## weights (data/career/injuries.json). The league rate is calibrated with tools/injury_check.gd.

static var _data: Dictionary = {}
static var scale: float = 1.0      # tests scale the whole rate with this


static func data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader.load_json("res://data/career/injuries.json")
	return _data


## A player's hazard for this snap, before involvement.
static func base_hazard(p: Player) -> float:
	var d: Dictionary = data()
	var age_cfg: Dictionary = d["age"]
	var age_f: float = 1.0
	if p.age > int(age_cfg["from"]):
		age_f = minf(1.0 + float(p.age - int(age_cfg["from"])) * float(age_cfg["per_year"]), float(age_cfg["max"]))
	var tired_f: float = 1.0 + maxf(0.0, 100.0 - p.energy) * float((d["tired"] as Dictionary)["per_point"])
	return float(d["base_hazard"]) * scale * float((d["pos_exposure"] as Dictionary).get(p.pos, 1.0)) * p.fragility * age_f * tired_f * p.reinjury_mult


## Rolls the snap. Returns {} or {player, injury (the entry), weeks, series}.
static func roll(ctx: PlayContext, res: PlayResult, rng: RandomNumberGenerator) -> Dictionary:
	var inv_cfg: Dictionary = data()["involvement"]
	var on_field: Array = []
	for s in ctx.active_off():
		var po: Player = ctx.off_team.player_at(String(s))
		if po != null:
			on_field.append(po)
	for s2 in ctx.active_def():
		var pd: Player = ctx.def_team.player_at(String(s2))
		if pd != null:
			on_field.append(pd)
	var inv: Dictionary = {}   # Player -> involvement multiplier
	var boost := func(p: Player, key: String) -> void:
		if p != null:
			inv[p] = maxf(float(inv.get(p, 1.0)), float(inv_cfg[key]))
	if res.tackler_slot != "":
		boost.call(ctx.def_team.player_at(res.tackler_slot), "tackler")
	for a in res.assist_slots:
		boost.call(ctx.def_team.player_at(String(a)), "assist")
	if res.carrier_slot != "":
		boost.call(ctx.off_team.player_at(res.carrier_slot), "carrier")
	if res.target_slot != "":
		boost.call(ctx.off_team.player_at(res.target_slot), "target")
	if res.outcome == "sack" or (res.outcome == "fumble_lost" and not res.rec_fumble):
		boost.call(ctx.off_team.player_at("QB"), "sacked")
		for k in res.sack_credits:
			boost.call(ctx.def_team.player_at(String(k)), "sacker")
	for m in ctx.matchups:
		if m.rolled and not m.won and (m.role == "block" or m.role == "rush"):
			boost.call(m.off_player, "lost_rep")
	var total: float = 0.0
	var haz: Array = []
	for p in on_field:
		var h: float = base_hazard(p) * float(inv.get(p, 1.0))
		haz.append(h)
		total += h
	if total <= 0.0 or rng.randf() >= total:
		return {}
	var pick: float = rng.randf() * total
	var victim: Player = on_field[0]
	for i in on_field.size():
		pick -= float(haz[i])
		if pick <= 0.0:
			victim = on_field[i]
			break
	var entry: Dictionary = _pick_injury(victim, rng)
	var out: Dictionary = {"player": victim, "injury": entry, "weeks": 0.0, "series": 0}
	if String(entry["type"]) == "stinger":
		var sr: Array = entry["series"]
		out["series"] = rng.randi_range(int(sr[0]), int(sr[1]))
	else:
		var wr: Array = entry["weeks"]
		out["weeks"] = float(rng.randi_range(int(wr[0]), int(wr[1])))
	return out


## The injury a hurt player gets: by share, weighted for his position.
static func _pick_injury(p: Player, rng: RandomNumberGenerator) -> Dictionary:
	var list: Array = data()["injuries"]
	var ws: Array = []
	var tot: float = 0.0
	for e in list:
		var w: float = float(e["share"]) * float((e.get("pos_w", {}) as Dictionary).get(p.pos, 1.0))
		ws.append(w)
		tot += w
	var r: float = rng.randf() * tot
	for i in list.size():
		r -= float(ws[i])
		if r <= 0.0:
			return list[i]
	return list[list.size() - 1]


## A fragility for a player: his own (hash-derived so it never changes, a lognormal around 1.0), or the seeded value for a known
## injury-prone (or durable) real player.
static func fragility_for(player_id: String, player_name: String) -> float:
	var d: Dictionary = data()
	var known: Dictionary = d.get("known_fragile", {})
	if known.has(player_name):
		return float(known[player_name])
	var cfg: Dictionary = d["fragility"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("fragile|" + player_id)
	var sigma: float = float(cfg["sigma"])
	var z: float = rng.randfn(0.0, 1.0)
	return clampf(exp(sigma * z - sigma * sigma / 2.0), float(cfg["min"]), float(cfg["max"]))
