class_name Playbook
extends RefCounted
## Offensive plays, defensive calls, the matchup-kind table and the scheme matrix, loaded from JSON.

var offense: Dictionary = {}        # id -> play dict
var defense: Dictionary = {}        # id -> call dict (inheritance already merged)
var matchup_kinds: Dictionary = {}  # kind -> {label, edge, off:{stat:w}, def:{stat:w}}
var scheme: Dictionary = {}         # offense id -> { defense id -> rating points for the offense }
var scheme_model: Dictionary = {}   # tag rules that produce `scheme`
var formations: Dictionary = {}     # offensive alignments (ace, doubles, trips, bunch, empty, pistol, I, ...)
var qb_depth: Dictionary = {}       # under center / shotgun / pistol effects
var situations: Dictionary = {}     # down / distance / field / score rules that tilt the coordinators' calls
var fronts: Dictionary = {}         # defensive fronts: alignments and run fits over the same 11 slots (over, under, odd, bear, goal line)
var front_model: Dictionary = {}    # small play-vs-front rating rules
var motions: Dictionary = {}        # pre-snap motion types (jet, orbit, tight end across, ...)
var motion_model: Dictionary = {}   # how often a snap has motion and what it does
var package_model: Dictionary = {}  # the DC's personnel decisions (PackageRules)
var shifts: Dictionary = {}         # formation shifts after the DC has picked his package
var personnel: Dictionary = {}      # offensive groupings (11, 12, 13, 21, 22)
var packages: Dictionary = {}       # defensive packages (base, nickel, dime)
var rules: Dictionary = {}          # engine switches (check-down, WR blocking effect)
var explosive: Dictionary = {}      # explosive-play rates (see data/playbook.json)
var zone_model: Dictionary = {}     # zone coverage by landmark: route end points, window and double-coverage tuning
var zone_shells: Dictionary = {}    # shell id -> {base defensive slot: [depth, lateral, half-depth, half-width]}


static func from_file(path: String = "res://data/playbook.json") -> Playbook:
	var raw: Dictionary = DataLoader.load_json(path)
	var pb := Playbook.new()
	pb.matchup_kinds = raw["matchup_kinds"]
	pb.scheme_model = raw.get("scheme_model", {})
	pb.formations = raw.get("formations", {})
	pb.qb_depth = raw.get("qb_depth", {})
	pb.situations = raw.get("situations", {})
	pb.fronts = raw.get("fronts", {})
	pb.front_model = raw.get("front_model", {})
	pb.motions = raw.get("motions", {})
	pb.motion_model = raw.get("motion_model", {})
	pb.package_model = raw.get("package_model", {})
	pb.shifts = raw.get("shifts", {})
	pb.explosive = raw.get("explosive", {})
	pb.zone_model = raw.get("zone_model", {})
	pb.zone_shells = raw.get("zone_shells", {})
	pb.rules = raw.get("rules", {})
	pb.personnel = raw.get("personnel", {})
	pb.packages = raw.get("packages", {})

	var off_raw: Dictionary = raw["offense"]
	for id in off_raw:
		var play: Dictionary = off_raw[id]
		play["id"] = String(id)
		pb.offense[String(id)] = play

	var def_raw: Dictionary = raw["defense"]
	for id in def_raw:
		var call: Dictionary = _resolve_call(def_raw, String(id))
		call["id"] = String(id)
		pb.defense[String(id)] = call
	pb._build_scheme()
	return pb


## A defensive call with its whole inheritance chain merged (a call may inherit from one that inherits from another).
static func _resolve_call(def_raw: Dictionary, id: String) -> Dictionary:
	var call: Dictionary = (def_raw[id] as Dictionary).duplicate(true)
	if call.has("inherit"):
		var merged: Dictionary = _resolve_call(def_raw, String(call["inherit"]))
		for k in call:
			merged[k] = call[k]
		call = merged
	return call


## Computes the play-vs-call advantage table from tags (data/playbook.json "scheme_model"): every rule whose play
## tag and call tag are both present adds its value, then the table is double-centred so no play and no call is
## better on average. "manual" entries override a single pairing afterwards.
func _build_scheme() -> void:
	scheme = {}
	var rules: Array = scheme_model.get("rules", [])
	var raw: Dictionary = {}
	for o in offense:
		var ptags: Array = offense[o].get("tags", [])
		raw[o] = {}
		for d in defense:
			var ctags: Array = defense[d].get("tags", [])
			var v: float = 0.0
			for r in rules:
				if ptags.has(String(r["play"])) and ctags.has(String(r["call"])):
					v += float(r["v"])
			raw[o][d] = v
	var n_o: int = offense.size()
	var n_d: int = defense.size()
	if n_o == 0 or n_d == 0:
		return
	var grand: float = 0.0
	var row_m: Dictionary = {}
	var col_m: Dictionary = {}
	for o in offense:
		row_m[o] = 0.0
	for d in defense:
		col_m[d] = 0.0
	for o in offense:
		for d in defense:
			var v2: float = float(raw[o][d])
			row_m[o] += v2 / float(n_d)
			col_m[d] += v2 / float(n_o)
			grand += v2 / float(n_o * n_d)
	for o in offense:
		scheme[o] = {}
		for d in defense:
			scheme[o][d] = snappedf(float(raw[o][d]) - float(row_m[o]) - float(col_m[d]) + grand, 0.1)
	var manual: Dictionary = scheme_model.get("manual", {})
	for o in manual:
		for d in manual[o]:
			if scheme.has(o):
				scheme[o][d] = float(manual[o][d])


## Rating points the offense gets from the play against the defense's front (front_model rules, summed).
func front_adv(off_id: String, front_id: String) -> float:
	if front_id == "" or not fronts.has(front_id) or not offense.has(off_id):
		return 0.0
	var ptags: Array = offense[off_id].get("tags", [])
	var ftags: Array = fronts[front_id].get("tags", [])
	var v: float = 0.0
	for r in front_model.get("rules", []):
		if ptags.has(String(r["play"])) and (ftags.has(String(r["front"])) or String(r["front"]) == front_id):
			v += float(r["v"])
	return v


## Rating points the OFFENSE gets from this play-vs-call pairing (negative = defense counters it).
func scheme_adv(off_id: String, def_id: String) -> float:
	var row: Dictionary = scheme.get(off_id, {})
	return float(row.get(def_id, 0.0))
