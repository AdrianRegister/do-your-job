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
var stances: Dictionary = {}     # group id -> {conservative, aggressive}: what each stance picks (balanced = the default)
var cue_model: Dictionary = {}   # what a player can see before the snap and what it points to (fitted from simulated snaps)
var speed_gap: float = 8.0
var style_split: float = 0.6
var style_base: Dictionary = {}       # engine position group -> [mean, sd] of (speed - strength), so a type is relative to his own position


static func shared() -> ChoiceBook:
	if _shared == null:
		_shared = from_file()
	return _shared


static func from_file(path: String = "res://data/choices.json") -> ChoiceBook:
	var raw: Dictionary = DataLoader.load_json(path)
	var cb := ChoiceBook.new()
	cb.groups = raw.get("groups", {})
	cb.reads = raw.get("reads", {})
	cb.cue_model = raw.get("cue_model", {})
	cb.stances = (raw.get("stances", {}) as Dictionary).get("picks", {})
	cb.speed_gap = float(raw.get("styles", {}).get("speed_gap", 8.0))
	cb.style_split = float(raw.get("styles", {}).get("split", 0.6))
	cb.style_base = raw.get("styles", {}).get("baseline", {})
	return cb


## The option a stance picks in a built group: "balanced" = the default, "conservative" / "aggressive" from the stance table, "coach" =
## the best option on what you can see (see coach_pick).
func stance_pick(g: Dictionary, stance: String, ctx: PlayContext) -> String:
	var def: String = String(g.get("default", ""))
	var key: String = def
	match stance:
		"coach":
			key = coach_pick(g, ctx)
		"conservative", "aggressive":
			key = String((stances.get(String(g["id"]), {}) as Dictionary).get(stance, def))
	for o in g["options"]:
		if String(o["key"]) == key and preset_allows(o, stance):
			return key
	return def


## An option marked "preset_only" (data/choices.json) is picked only by that stance's preset (or by hand): the coach's call, the conservative
## and the balanced presets never choose it. (Jumping the snap risks an offside flag, so only the aggressive preset takes the gamble.)
static func preset_allows(option: Dictionary, stance: String) -> bool:
	var only: String = String(option.get("preset_only", ""))
	return only == "" or only == stance


## The coach's call for a group: with a read, the option the matrix scores best against what you BELIEVE you saw (a wrong read gives a
## wrong call); otherwise the option with the best rating for the opponent's style you can see, nudged away from options that cost
## legs or draw flags.
func coach_pick(g: Dictionary, ctx: PlayContext) -> String:
	var def: String = String(g.get("default", ""))
	var read_id: String = String(g.get("read", ""))
	if read_id != "":
		var rd: Dictionary = ctx.reads.get(read_id, {})
		if rd.is_empty():
			return def
		var row: Dictionary = matrix_row(read_id, String(rd.get("shown", "")))
		var best: String = def
		var best_v: float = -1e9
		for o in g["options"]:
			if not preset_allows(o, "coach") or not row.has(String(o["key"])):
				continue      # (an option only a preset takes is never the coach's call)
			var rv: float = float(row[String(o["key"])])
			if rv > best_v or (rv == best_v and String(o["key"]) == def):
				best_v = rv
				best = String(o["key"])
		return best
	if String(g["handler"]) != "matchup":
		return def
	var best_k: String = def
	var best_v: float = -1e9
	for o in g["options"]:
		if not preset_allows(o, "coach"):
			continue
		var v: float = float(o["bonus"]) - 3.0 * (float(o["stamina"]) - 1.0) - 2.0 * (float(o["hold"]) - 1.0)
		if String(o["key"]) == def:
			v += 0.01   # ties keep the default
		if v > best_v:
			best_v = v
			best_k = String(o["key"])
	return best_k


## Opponent profile from his stats: "speed" if he wins with speed, "power" with strength.
func style_of(foe: Player) -> String:
	var d: float = foe.stat("speed") - foe.stat("strength")
	if style_base.has(foe.pos):
		var z: float = (d - float(style_base[foe.pos][0])) / maxf(float(style_base[foe.pos][1]), 1.0)
		if z >= style_split:
			return "speed"
		if z <= -style_split:
			return "power"
		return "balanced"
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
			"help": o.get("help", {}), "fx": o.get("fx", {}), "preset_only": String(o.get("preset_only", "")),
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
func make_look(read_id: String, ctx: PlayContext, player: Player, rng: RandomNumberGenerator, cues: bool = false) -> Dictionary:
	if cues and not cue_model.is_empty():
		match String(reads.get(read_id, {}).get("cues", "")):
			"offense":
				return look_offense(read_id, ctx, player, rng)
			"defense":
				return look_defense(read_id, ctx, player, rng)
			"coverage":
				return look_coverage(read_id, ctx, player, rng)
			"route":
				return look_route(read_id, ctx, player, rng)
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

# ------------------------------------------------------------------- cue-based reads
# A human player never sees the opposing call. He sees what is on the field before the snap (the cues) and reads them: how many he picks
# up and how well he weighs them is his awareness. The hint says what he saw, then what he makes of it.

static var _defense_cache: Dictionary = {}
static var _pb: Playbook


func playbook() -> Playbook:
	if _pb == null:
		_pb = Playbook.from_file()
	return _pb


func _defense_calls() -> Dictionary:
	if _defense_cache.is_empty():
		_defense_cache = playbook().defense
	return _defense_cache


func _logsumexp(a: float, b: float) -> float:
	var m: float = maxf(a, b)
	return m + log(exp(a - m) + exp(b - m))


## How much of the subtle stuff a reader with this accuracy picks up (1.0 at an average reader, more for a sharp one).
func _aw(acc: float) -> float:
	return clampf((acc - 0.2) / 0.55, 0.3, 1.35)


## The offense's pre-snap tell on this snap (drawn once and kept): about half the snaps show one, and it is usually the truth; play-action
## is built to show the run.
func _draw_tell(ctx: PlayContext, rng: RandomNumberGenerator) -> String:
	if ctx.tell != "?":
		return ctx.tell
	var tm: Dictionary = cue_model.get("tell", {})
	ctx.tell = ""
	if rng.randf() < float(tm.get("p", 0.55)):
		var kind: String = truth_key("lb_key", ctx)
		var honest: float = float(tm.get("honest", {}).get(kind, 0.85))
		var truthful: String = "pass" if kind == "pass" else "run"
		if kind == "play_action":
			truthful = "run"   # the fake shows the run
		var other: String = "pass" if truthful == "run" else "run"
		ctx.tell = truthful if rng.randf() < honest else other
	return ctx.tell


## The cues a defender sees of the offense before the snap, as {feature: value}.
func offense_cues(ctx: PlayContext) -> Dictionary:
	var b: String = "short" if ctx.to_go <= 2 else ("mid" if ctx.to_go <= 6 else "long")
	var z: String = "mid"
	if ctx.ball_on >= 95:
		z = "goal"
	elif ctx.ball_on >= 80:
		z = "red"
	elif ctx.ball_on <= 12:
		z = "back"
	return {"qb": ctx.qb_class, "form": ctx.formation, "pers": ctx.personnel,
			"dd": "1st" if ctx.down == 1 else "%d_%s" % [ctx.down, b], "zone": z, "motion": "yes" if not ctx.motion.is_empty() else "no"}


func _cue_words(f: String, ctx: PlayContext) -> String:
	var labels: Dictionary = cue_model.get("labels", {})
	match f:
		"qb":
			return String((labels.get("qb", {}) as Dictionary).get(ctx.qb_class, ctx.qb_class)).to_lower()
		"form":
			return String((labels.get("form", {}) as Dictionary).get(ctx.formation, ctx.formation))
		"pers":
			return String((labels.get("pers", {}) as Dictionary).get(ctx.personnel, ctx.personnel))
		"dd":
			return "%s and %d" % [["1st", "2nd", "3rd", "4th"][clampi(ctx.down - 1, 0, 3)], ctx.to_go]
		"zone":
			var z: String = String(offense_cues(ctx)["zone"])
			return {"goal": "at the goal line", "red": "in the red zone", "back": "backed up near their own goal", "mid": "midfield"}.get(z, "")
		"motion":
			return "a man in motion" if not ctx.motion.is_empty() else ""
	return ""


## Run / pass / play-action: a naive-Bayes read of the visible cues (weights fitted from simulated snaps, tools/cue_fit.gd).
func look_offense(read_id: String, ctx: PlayContext, player: Player, rng: RandomNumberGenerator) -> Dictionary:
	var r: Dictionary = reads.get(read_id, {})
	var hints: Dictionary = r.get("hints", {})
	var two: bool = not hints.has("play_action")
	var acc: float = read_accuracy(read_id, player)
	var prior: Dictionary = cue_model.get("prior", {})
	var score: Dictionary = {"run": float(prior.get("run", 0.0)), "pass": float(prior.get("pass", 0.0)), "play_action": float(prior.get("play_action", 0.0))}
	var seen: Array = []
	var cues: Dictionary = offense_cues(ctx)
	var notice: Dictionary = cue_model.get("notice", {})
	for f in cues:
		var p: float = clampf(float(notice.get(f, 0.8)) * _aw(acc), 0.0, 1.0)
		if rng.randf() > p:
			continue
		seen.append(f)
		var row: Dictionary = ((cue_model.get("weights", {}) as Dictionary).get(f, {}) as Dictionary).get(String(cues[f]), {})
		for k in score:
			score[k] = float(score[k]) + float(row.get(k, 0.0))
	var tell: String = _draw_tell(ctx, rng)
	var tell_seen: bool = false
	if tell != "" and rng.randf() <= clampf((acc - 0.45) / 0.45, 0.05, 0.95):
		tell_seen = true
		var trow: Dictionary = (cue_model.get("tell", {}).get("weights", {}) as Dictionary).get(tell, {})
		for k in score:
			score[k] = float(score[k]) + float(trow.get(k, 0.0))
	var classes: Array = ["run", "pass"] if two else ["run", "pass", "play_action"]
	var sc: Dictionary = {}
	for k in classes:
		sc[k] = float(score[k])
	if two:
		sc["pass"] = _logsumexp(float(score["pass"]), float(score["play_action"]))
	var sharp: float = 0.9 + 1.6 * acc
	var tot: float = 0.0
	var pr: Dictionary = {}
	var mx: float = -1e9
	for k in classes:
		mx = maxf(mx, float(sc[k]))
	for k in classes:
		pr[k] = exp(sharp * (float(sc[k]) - mx))
		tot += float(pr[k])
	var roll: float = rng.randf() * tot
	var shown: String = String(classes[0])
	for k in classes:
		roll -= float(pr[k])
		if roll <= 0.0:
			shown = String(k)
			break
	# football sense: a sharp reader names the likelier call instead of rolling against the odds, and sometimes just knows what it is
	var gsn: Dictionary = cue_model.get("game_sense", {})
	if not gsn.is_empty():
		var likelier: String = String(classes[0])
		for k2 in classes:
			if float(sc[k2]) > float(sc[likelier]):
				likelier = String(k2)
		var p_best: float = clampf((acc - float(gsn["best_from"])) / float(gsn["best_span"]), 0.0, 1.0) * float(gsn["best_max"])
		var p_know: float = clampf((acc - float(gsn["know_from"])) / float(gsn["know_span"]), 0.0, 1.0) * float(gsn["know_max"])
		var tk: String = truth_key(read_id, ctx)
		if classes.has(tk) and rng.randf() < p_know:
			shown = tk
		elif rng.randf() < p_best:
			shown = likelier
	var words: Array = []
	for f in seen:
		var w: String = _cue_words(String(f), ctx)
		if w != "":
			words.append(w)
	if tell_seen:
		words.append(String((cue_model.get("tell", {}).get("words", {}) as Dictionary).get(tell, "")))
	var infer: Dictionary = cue_model.get("inference", {})
	var text: String = ("You see: %s." % ", ".join(words)) if not words.is_empty() else "You get no clear look."
	text += " " + String((infer.get("two" if two else "three", {}) as Dictionary).get(shown, hints.get(shown, "")))
	return {"hint": text, "correct": shown == truth_key(read_id, ctx), "shown": shown, "intro": String(r.get("intro", "Your read"))}


## What a defense shows, by the looks a player can pick out: how many safeties are deep, the box, man or zone, and pressure.
func call_look(call_id: String) -> Dictionary:
	var tags: Array = (_defense_calls().get(call_id, {}) as Dictionary).get("tags", [])
	var shell: String = "one"
	if tags.has("no_help"):
		shell = "zero"
	elif tags.has("two_high") or tags.has("split_safety") or tags.has("four_deep"):
		shell = "two"
	return {"shell": shell, "box": "heavy" if tags.has("heavy_box") else "light", "type": "man" if tags.has("man") else "zone",
			"press": "blitz" if (tags.has("blitz") or tags.has("simulated")) else "base"}


func _look_words(cat: String, v: String) -> String:
	var w: Dictionary = {
		"shell": {"zero": "nobody deep", "one": "one safety deep", "two": "two safeties deep"},
		"box": {"heavy": "a crowded box", "light": "a light box"},
		"type": {"man": "the corners tight on their men", "zone": "the corners off and facing the quarterback"},
		"press": {"blitz": "linebackers and defensive backs creeping toward the line", "base": "no extra rushers showing"}}
	return String((w.get(cat, {}) as Dictionary).get(v, ""))


## A read of the defense's call: he picks up some of the looks, and guesses among the calls that fit them.
func look_defense(read_id: String, ctx: PlayContext, player: Player, rng: RandomNumberGenerator) -> Dictionary:
	var r: Dictionary = reads.get(read_id, {})
	var hints: Dictionary = r.get("hints", {})
	var acc: float = read_accuracy(read_id, player)
	var shown_id: String = shown_key(read_id, ctx)
	var truth_id: String = truth_key(read_id, ctx)
	var look: Dictionary = call_look(shown_id)
	var notice: Dictionary = cue_model.get("defense_notice", {"shell": 0.95, "box": 0.85, "type": 0.6, "press": 0.55})
	var known: Dictionary = {}
	for c in look:
		if rng.randf() <= clampf(float(notice.get(c, 0.7)) * _aw(acc), 0.0, 1.0):
			known[c] = look[c]
	var cands: Array = []
	for cid in hints:
		var cl: Dictionary = call_look(String(cid))
		var ok: bool = true
		for c in known:
			if String(cl[c]) != String(known[c]):
				ok = false
		if ok:
			cands.append(String(cid))
	if cands.is_empty():
		cands = [shown_id]
	var total_w: float = 0.0
	var weights: Dictionary = {}
	for cid in cands:
		var w: float = 1.0 + (acc * 6.0 if cid == shown_id else 0.0)
		weights[cid] = w
		total_w += w
	var roll: float = rng.randf() * total_w
	var guess: String = String(cands[0])
	for cid in cands:
		roll -= float(weights[cid])
		if roll <= 0.0:
			guess = String(cid)
			break
	var words: Array = []
	for c in ["shell", "box", "type", "press"]:
		if known.has(c):
			words.append(_look_words(c, String(known[c])))
	var text: String = ("You see: %s." % ", ".join(words)) if not words.is_empty() else "You can't pick out much from the look."
	text += " " + String(hints.get(guess, ""))
	if cands.size() > 1:
		var names: Array = []
		for cid in cands:
			if cid != guess and names.size() < 3:
				names.append(String((_defense_calls().get(cid, {}) as Dictionary).get("name", cid)))
		text += " (Could also be %s.)" % ", ".join(names)
	return {"hint": text, "correct": call_look(guess) == call_look(truth_id), "shown": guess, "intro": String(r.get("intro", "Your read"))}


## Man or zone: the corners' stance is the tell, and not everyone picks it up.
func look_coverage(read_id: String, ctx: PlayContext, player: Player, rng: RandomNumberGenerator) -> Dictionary:
	var r: Dictionary = reads.get(read_id, {})
	var hints: Dictionary = r.get("hints", {})
	var acc: float = read_accuracy(read_id, player)
	var truth: String = truth_key(read_id, ctx)
	var seen: bool = rng.randf() <= clampf(0.5 * _aw(acc) + 0.12, 0.0, 0.97)
	var shown: String = truth
	if not seen:
		shown = "zone" if rng.randf() < 0.62 else "man"
	var cue: String = "You see: %s." % _look_words("type", shown) if seen else "You can't tell from the stances."
	return {"hint": cue + " " + String(hints.get(shown, "")), "correct": shown == truth, "shown": shown, "intro": String(r.get("intro", "Your read"))}


## The family of the route: a mistake is a neighbour (a short route read as a breaking one), not the opposite.
func look_route(read_id: String, ctx: PlayContext, player: Player, rng: RandomNumberGenerator) -> Dictionary:
	var r: Dictionary = reads.get(read_id, {})
	var hints: Dictionary = r.get("hints", {})
	var truth: String = truth_key(read_id, ctx)
	var shown: String = truth
	if rng.randf() > read_accuracy(read_id, player):
		var near: Dictionary = {"short": ["break"], "break": ["short", "deep"], "deep": ["break"]}
		var opts: Array = near.get(truth, [])
		if not opts.is_empty():
			shown = String(opts[rng.randi() % opts.size()])
	return {"hint": String(hints.get(shown, "")), "correct": shown == truth, "shown": shown, "intro": String(r.get("intro", "Your read"))}
