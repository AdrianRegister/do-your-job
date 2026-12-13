class_name DvoaModel
extends RefCounted
## A DVOA-style rating (value over average, in percent). Every pass and rush play is worth success points: 1 for a successful play
## (45% of the yards to go on 1st down, 60% on 2nd, all of them on 3rd and 4th, or a touchdown) plus a small bonus for yards past the
## sticks, 0 for an unsuccessful one, and a turnover costs about 4.5 points. The play is compared with the league's average value for
## the same kind of play, down and distance (data/dvoa_model.json, calibrated on this engine by tools/dvoa_calibrate.gd). A team's raw
## rating is (what it earned - what an average team earns from those same situations) / the average, over its plays; table() then adjusts
## it for the opponents it faced. It is the idea of Football Outsiders' DVOA, simplified (no preseason projection, penalties or special teams),
## not its exact formula, which is not published. Recalibrate after engine rule changes, as with the EP table.

const SUCCESS_SHARE: Array = [0.45, 0.60, 1.0, 1.0]      # of the yards to go, by down
const BONUS_PER_YARD: float = 0.02                       # a successful play: per yard past the yards to go (up to BONUS_CAP_YARDS)
const BONUS_CAP_YARDS: int = 40
const INTERCEPTION: float = -4.5
const FUMBLE_LOST: float = -5.0
const DIST_EDGES: Array = [2, 4, 7, 10, 15]              # distance buckets: 1-2, 3-4, 5-7, 8-10, 11-15, 16+
const ITERATIONS: int = 4

static var _model: Dictionary = {}
static var _lock: Mutex = Mutex.new()


static func model() -> Dictionary:
	if _model.is_empty():
		_lock.lock()
		if _model.is_empty():
			var raw: Dictionary = DataLoader.load_json("res://data/dvoa_model.json")
			_model = raw if not raw.is_empty() else {"version": 0, "base": {}}
		_lock.unlock()
	return _model


static func version() -> int:
	return int(model().get("version", 0))


static func bucket(to_go: int) -> int:
	for i in DIST_EDGES.size():
		if to_go <= int(DIST_EDGES[i]):
			return i
	return DIST_EDGES.size()


## Success points of a pass or rush play (not a penalty), from the situation before the snap and what happened.
static func play_value(down: int, to_go: int, outcome: String, yards: int, touchdown: bool) -> float:
	if outcome == "interception":
		return INTERCEPTION
	if outcome == "fumble_lost":
		return FUMBLE_LOST
	var need: float = float(maxi(to_go, 1)) * float(SUCCESS_SHARE[clampi(down, 1, 4) - 1])
	if touchdown or float(yards) >= need:
		return 1.0 + BONUS_PER_YARD * float(clampi(yards - to_go, 0, BONUS_CAP_YARDS))
	return 0.0


## What an average team earns from this kind of play ("pass" or "rush"), down and distance.
static func expected(kind: String, down: int, to_go: int) -> float:
	var b: Dictionary = model().get("base", {})
	var arr: Array = (b.get(kind, {}) as Dictionary).get(str(clampi(down, 1, 4)), [])
	if arr.is_empty():
		return 0.0
	return float(arr[mini(bucket(to_go), arr.size() - 1)])


## Rows = what CareerSeason stores per team per game ({team, opp, sp_pass, e_pass, sp_rush, e_rush, ...}). Returns team id ->
## {games, off_raw, off, def_raw, def, total, off_pass, off_rush}: ratings in percent. off: the offense's value over average after the
## opponent adjustment (higher is better); def: what offenses earned against it (lower is better); total = off - def.
static func table(rows: Array) -> Dictionary:
	var t: Dictionary = {}
	for r in rows:
		var d: Dictionary = t.get(String(r["team"]), {"sp": 0.0, "e": 0.0, "dsp": 0.0, "de": 0.0, "spp": 0.0, "ep": 0.0, "spr": 0.0, "er": 0.0, "games": 0, "opps": []})
		d["sp"] += float(r["sp_pass"]) + float(r["sp_rush"])
		d["e"] += float(r["e_pass"]) + float(r["e_rush"])
		d["spp"] += float(r["sp_pass"])
		d["ep"] += float(r["e_pass"])
		d["spr"] += float(r["sp_rush"])
		d["er"] += float(r["e_rush"])
		d["games"] += 1
		(d["opps"] as Array).append(String(r["opp"]))
		t[String(r["team"])] = d
	for r2 in rows:      # the defense: the opponent's offense in the same game
		var o: Dictionary = t.get(String(r2["opp"]), {})
		if not o.is_empty():
			o["dsp"] += float(r2["sp_pass"]) + float(r2["sp_rush"])
			o["de"] += float(r2["e_pass"]) + float(r2["e_rush"])
	# the league's own level is the zero: the baseline is rescaled so that the league as a whole earns exactly what the baseline says (this
	# is what keeps the rating centred as the league changes over the seasons, without recalibrating from games)
	var sp_all: float = 0.0
	var e_all: float = 0.0
	for tid0 in t:
		sp_all += float(t[tid0]["sp"])
		e_all += float(t[tid0]["e"])
	var level: float = sp_all / maxf(e_all, 1.0)
	var off_raw: Dictionary = {}
	var def_raw: Dictionary = {}
	for tid in t:
		var d2: Dictionary = t[tid]
		off_raw[tid] = float(d2["sp"]) / maxf(float(d2["e"]) * level, 1.0) - 1.0
		def_raw[tid] = float(d2["dsp"]) / maxf(float(d2["de"]) * level, 1.0) - 1.0
	# the opponent adjustment: an offense is credited for the quality of the defenses it faced (and the other way round), a few times over
	var off_adj: Dictionary = off_raw.duplicate()
	var def_adj: Dictionary = def_raw.duplicate()
	for it in ITERATIONS:
		var no: Dictionary = {}
		var nd: Dictionary = {}
		for tid2 in t:
			var opps: Array = t[tid2]["opps"]
			var faced_def: float = 0.0
			var faced_off: float = 0.0
			for o2 in opps:
				faced_def += float(def_adj.get(o2, 0.0))
				faced_off += float(off_adj.get(o2, 0.0))
			var n: float = maxf(float(opps.size()), 1.0)
			no[tid2] = float(off_raw[tid2]) - faced_def / n
			nd[tid2] = float(def_raw[tid2]) - faced_off / n
		off_adj = no
		def_adj = nd
	var out: Dictionary = {}
	for tid3 in t:
		var d3: Dictionary = t[tid3]
		out[tid3] = {"games": d3["games"], "off_raw": 100.0 * float(off_raw[tid3]), "def_raw": 100.0 * float(def_raw[tid3]),
				"off": 100.0 * float(off_adj[tid3]), "def": 100.0 * float(def_adj[tid3]), "total": 100.0 * (float(off_adj[tid3]) - float(def_adj[tid3])),
				"off_pass": 100.0 * (float(d3["spp"]) / maxf(float(d3["ep"]) * level, 1.0) - 1.0),
				"off_rush": 100.0 * (float(d3["spr"]) / maxf(float(d3["er"]) * level, 1.0) - 1.0), "level": level}
	return out
