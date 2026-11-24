class_name ChoiceBook
extends RefCounted
## Pre-snap choices and reads for every position, loaded from data/choices.json.
##
## - A GROUP is a set of options the player picks from before the snap.
##   Option bonuses can depend on the opponent's STYLE (speed / power / balanced).
## - A READ is a hidden truth (e.g. the defensive call) the player gets a hint of. The hint is
##   right with a probability set by one of his stats; a matrix scores every option against
##   every truth.
## Everything is data, so a new position is mostly new JSON (and a career mode can gate options).

static var _shared: ChoiceBook

var groups: Dictionary = {}
var reads: Dictionary = {}
var speed_gap: float = 8.0


static func shared() -> ChoiceBook:
	if _shared == null:
		_shared = from_file()
	return _shared


static func from_file(path: String = "res://data/choices.json") -> ChoiceBook:
	var raw: Dictionary = DataLoader.load_json(path)
	var cb := ChoiceBook.new()
	cb.groups = raw.get("groups", {})
	cb.reads = raw.get("reads", {})
	cb.speed_gap = float(raw.get("styles", {}).get("speed_gap", 8.0))
	return cb


## Opponent profile from his stats: "speed" if he wins with speed, "power" with strength.
func style_of(foe: Player) -> String:
	var d: float = foe.stat("speed") - foe.stat("strength")
	if d >= speed_gap:
		return "speed"
	if d <= -speed_gap:
		return "power"
	return "balanced"


## {bonus, hold, stamina} of one option against an opponent style.
func option_effect(option: Dictionary, style: String, truth: String = "") -> Dictionary:
	var b: Dictionary = option.get("bonus", {})
	return {
		"bonus": float(b.get("base", 0.0)) + float(b.get("vs_" + style, 0.0)) + (float(b.get("vs_" + truth, 0.0)) if truth != "" else 0.0),
		"hold": float(option.get("hold", 1.0)),
		"stamina": float(option.get("stamina", 1.0)),
	}


## A group ready for the UI: options carry their computed bonus for THIS opponent style.
## `truth` is the hidden value a read-driven group's bonuses depend on (e.g. "zone"); the player never
## sees the resulting bonus, only his read of it.
func build_group(id: String, style: String, truth: String = "") -> Dictionary:
	var src: Dictionary = groups.get(id, {})
	var g: Dictionary = {
		"id": id,
		"handler": String(src.get("handler", "matchup")),
		"head": String(src.get("head", "Choice")).replace("{style}", (style.to_upper() + " type") if style != "" else "this opponent"),
		"default": String(src.get("default", "")),
		"read": String(src.get("read", "")),
		"options": [],
	}
	for o in src.get("options", []):
		var fx: Dictionary = option_effect(o, style, truth)
		(g["options"] as Array).append({
			"key": String(o["key"]), "label": String(o["label"]), "desc": String(o.get("desc", "")),
			"bonus": fx["bonus"], "hold": fx["hold"], "stamina": fx["stamina"],
			"help": o.get("help", {}), "fx": o.get("fx", {}),
		})
	return g


# ------------------------------------------------------------------- reads

## Probability the player reads the truth correctly (his stat decides).
func read_accuracy(read_id: String, player: Player) -> float:
	var r: Dictionary = reads.get(read_id, {})
	var acc: Dictionary = r.get("accuracy", {})
	var st: Variant = r.get("stat", "awareness")
	var sv: float = 0.0
	if st is Array:
		for k in st:
			sv += player.stat(String(k))
		sv /= maxf(float((st as Array).size()), 1.0)
	else:
		sv = player.stat(String(st))
	var v: float = float(acc.get("base", 0.35)) + sv / 100.0 * float(acc.get("slope", 0.6))
	return clampf(v, float(acc.get("min", 0.35)), float(acc.get("max", 0.95)))


## Builds what the player SEES: {"hint": text, "correct": bool, "shown": truth key he believes}.
func make_read(read_id: String, truth_key: String, player: Player, rng: RandomNumberGenerator) -> Dictionary:
	var r: Dictionary = reads.get(read_id, {})
	var hints: Dictionary = r.get("hints", {})
	var shown: String = truth_key
	var correct: bool = true
	if rng.randf() > read_accuracy(read_id, player):
		var others: Array = hints.keys()
		others.erase(truth_key)
		if not others.is_empty():
			shown = String(others[rng.randi() % others.size()])
			correct = false
	return {"hint": String(hints.get(shown, "")), "correct": correct, "shown": shown, "intro": String(r.get("intro", "Your read"))}


## The true value of a read on this snap (e.g. the defensive call id).
func truth_key(read_id: String, ctx: PlayContext) -> String:
	match String(reads.get(read_id, {}).get("truth", "")):
		"def_call":
			return String(ctx.def_call.get("id", ""))
		"def_coverage":
			return String(ctx.def_call.get("coverage", ""))
		"play_type":
			return String(ctx.off_call.get("type", ""))
		"route_family":
			for m in ctx.matchups:
				if (m.role == "route" or m.role == "route_rep") and m.def_slot == ctx.human_slot:
					var rt: String = String(m.meta.get("route", ""))
					if ["slant", "curl", "flat", "drag", "spot", "stick", "swing", "texas", "shallow"].has(rt):
						return "short"
					if ["go", "seam", "post", "sail", "wheel", "corner", "fade"].has(rt):
						return "deep"
					return "break"
			return "break"
		"play_kind":
			if String(ctx.off_call.get("type", "")) == "run":
				return "run"
			return "play_action" if bool(ctx.off_call.get("pa", false)) else "pass"
	return ""


## The look the defense SHOWS before the snap for a read about its call: a disguised call (creeper, rotation) shows
## the look of another call. Reads about anything else show the truth.
func shown_key(read_id: String, ctx: PlayContext) -> String:
	var tk: String = truth_key(read_id, ctx)
	if String(reads.get(read_id, {}).get("truth", "")) == "def_call":
		return String(ctx.def_call.get("shows", tk))
	return tk


## make_read() for what the defense shows; "correct" is judged against what it really is.
func make_look(read_id: String, ctx: PlayContext, player: Player, rng: RandomNumberGenerator) -> Dictionary:
	var rd: Dictionary = make_read(read_id, shown_key(read_id, ctx), player, rng)
	rd["correct"] = String(rd["shown"]) == truth_key(read_id, ctx)
	return rd


func matrix_row(read_id: String, truth_key: String) -> Dictionary:
	return reads.get(read_id, {}).get("matrix", {}).get(truth_key, {})


func option_value(read_id: String, truth_key: String, option: String) -> float:
	return float(matrix_row(read_id, truth_key).get(option, 0.0))


## The option with the highest value against this truth (ties keep the read's default).
func best_option(read_id: String, truth_key: String) -> String:
	var row: Dictionary = matrix_row(read_id, truth_key)
	var best: String = String(reads.get(read_id, {}).get("default_option", ""))
	var best_v: float = -1e9
	for k in row:
		var v: float = float(row[k])
		if v > best_v:
			best_v = v
			best = String(k)
	return best
