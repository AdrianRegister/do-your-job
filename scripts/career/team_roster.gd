class_name TeamRoster
extends RefCounted
## One team's roster: every PlayerRecord on it (active and practice squad), the depth chart (engine slot -> player id), and the
## builder that turns the depth chart into an engine `Team`. The records themselves live in CareerState.players; a roster holds
## their ids so a player's record is the one source of truth.

## The league's usual special teams depth (st_unit raw) and its spread: measured over the 32 rosters (tools/st_unit_measure.gd).
const ST_DEPTH_MEAN: float = 70.4
const ST_DEPTH_SD: float = 1.6
const DATA_DIR: String = "res://data/career/rosters"

var team_id: String = ""
var city: String = ""
var nickname: String = ""
var color_hex: String = "#FFFFFF"
var alt_hex: String = "#F2F2F2"
var coordinators: Dictionary = {}     # {head_coach, oc{name,play_calling,adaptability}, dc{...}}: a copy of the staff (CoachingStaff.sync)
var staff: Dictionary = {}            # slot (hc, oc, dc, st) -> coach id in CareerState.coaches
var calls: Dictionary = {}            # side (offense / defense) -> coach id: who the head coach has decided calls it (CoachingStaff.play_caller)
var coach_owed: Array = []            # [{id, name, role, salary ($k a season), years}]: what the owner still owes coaches he fired (CoachContracts)
var style: String = ""
var active_ids: Array = []            # player ids on the 53-man roster
var practice_ids: Array = []          # player ids on the practice squad
var ir_ids: Array = []                # player ids on injured reserve (they do not count against the 53)
var depth: Dictionary = {}            # engine slot -> player id (the 27 starters)
var benched: Array = []               # ids the coaches keep out of the starting slots (a backup or role player, even if he rates higher)
var rank_hint: Dictionary = {}        # id -> where the coaches put him in the bench order of his position (0 = first man off the bench)
var pinned: Dictionary = {}           # slot -> player id the coaches have decided to start (honoured by auto_depth)
var specials: Dictionary = {}         # special teams job (K, P, LS, KR, PR) -> player id: the specialists and the two returners (see auto_specials)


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
	rec.position = ("CB" if det == "NB" else det) if group == "DB" else group      # (a nickel is a CB whose finer position is NB)
	rec.team_id = tid
	rec.status = String(row.get("status", "active"))
	rec.squad_tier = "none"
	var keys: Array = schema[group]
	var vals: Array = row["stats"]
	for i in mini(keys.size(), vals.size()):
		rec.stats[String(keys[i])] = float(vals[i])
	rec.history = []
	return rec


# ---------------------------------------------------------------------- save

func to_dict() -> Dictionary:
	return {"team_id": team_id, "city": city, "nickname": nickname, "color": color_hex, "alt": alt_hex, "coordinators": coordinators.duplicate(true), "staff": staff.duplicate(), "calls": calls.duplicate(), "coach_owed": coach_owed.duplicate(true),
			"style": style, "active": active_ids.duplicate(), "practice": practice_ids.duplicate(), "ir": ir_ids.duplicate(), "depth": depth.duplicate(), "pinned": pinned.duplicate(), "benched": benched.duplicate(), "rank_hint": rank_hint.duplicate(), "specials": specials.duplicate()}


static func from_dict(d: Dictionary) -> TeamRoster:
	var r := TeamRoster.new()
	r.team_id = String(d.get("team_id", ""))
	r.city = String(d.get("city", ""))
	r.nickname = String(d.get("nickname", ""))
	r.color_hex = String(d.get("color", "#FFFFFF"))
	r.alt_hex = String(d.get("alt", "#F2F2F2"))
	r.coordinators = CareerJson.ints(d.get("coordinators", {}))
	for sk in d.get("staff", {}):
		r.staff[String(sk)] = String(d["staff"][sk])
	for ck in d.get("calls", {}):
		r.calls[String(ck)] = String(d["calls"][ck])
	for oe in d.get("coach_owed", []):
		r.coach_owed.append(CareerJson.ints(oe))
	if not (r.coordinators.get("st", {}) as Dictionary).has("name"):
		# a save from before the special teams coordinators: he comes with the team (from the shipped data)
		var shipped: Dictionary = DataLoader.load_json("%s/%s.json" % [DATA_DIR, r.team_id]).get("coordinators", {})
		if shipped.has("st"):
			r.coordinators["st"] = (shipped["st"] as Dictionary).duplicate(true)
	r.style = String(d.get("style", ""))
	for id in d.get("active", []):
		r.active_ids.append(String(id))
	for id2 in d.get("practice", []):
		r.practice_ids.append(String(id2))
	for id4 in d.get("ir", []):
		r.ir_ids.append(String(id4))
	for s in d.get("depth", {}):
		r.depth[String(s)] = String(d["depth"][s])
	for s2 in d.get("pinned", {}):
		r.pinned[String(s2)] = String(d["pinned"][s2])
	for b in d.get("benched", []):
		r.benched.append(String(b))
	for h in d.get("rank_hint", {}):
		r.rank_hint[String(h)] = int(d["rank_hint"][h])
	for sp in d.get("specials", {}):
		r.specials[String(sp)] = String(d["specials"][sp])
	return r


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
## When a slot has nobody who fits (a wave of injuries): the groups that can stand in for it, best first. A quarterback never plays
## anywhere else.
const SUBSTITUTES: Dictionary = {
	"QB": ["QB"], "RB": ["RB", "FB", "WR", "TE"], "FB": ["FB", "RB", "TE", "OL"], "TE": ["TE", "WR", "RB", "FB", "OL"], "WR": ["WR", "TE", "RB"],
	"OL_T": ["OL", "TE"], "OL_G": ["OL", "TE"], "OL_C": ["OL"],
	"DE": ["DL", "LB"], "DT": ["DL", "LB"], "LB": ["LB", "DL", "DB"], "CB": ["DB", "LB"], "S": ["DB", "LB"]}


func auto_depth(book: Dictionary) -> void:
	depth = {}
	var taken: Dictionary = {}
	var pool: Array = records(book, "active").filter(func(rc): return InjuryCare.available(rc))   # the hurt do not play
	for pslot in pinned.keys():
		var pid: String = String(pinned[pslot])
		if active_ids.has(pid) and not taken.has(pid):
			if InjuryCare.available(book[pid]):
				depth[pslot] = pid
				taken[pid] = true
			# (a hurt player's pin stays for when he is back)
		else:
			pinned.erase(pslot)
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
				if benched.has(rec.id) and DepthRules.BASE_SLOTS.has(slot):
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
	_settle_corners(book)
	# a slot nobody fits (the only fullback is hurt): the best healthy player takes it, out of position; when the healthy run out
	# (a wave of injuries between two roster top-ups) the hurt and the practice squad play
	var last_resort: Array = pool.duplicate()
	for rec8 in records(book, "active") + records(book, "practice"):
		if not last_resort.has(rec8):
			last_resort.append(rec8)
	for slot3 in DepthRules.FILL_ORDER:
		if depth.has(slot3):
			continue
		var fb_best: PlayerRecord = null
		var fb_v: float = -1e9
		# who may stand in, in order: a tight end slot takes a receiver or a back, never a quarterback or a lineman first
		var kind3: String = String(DepthRules.SLOTS[slot3]["kind"])
		var near_groups: Array = SUBSTITUTES.get(kind3, [])
		for stage in [pool, last_resort]:         # the healthy first; the hurt and the practice squad only when no healthy player can stand in
			for rec3 in stage:
				if taken.has(rec3.id):
					continue
				var grp3: String = rec3.engine_group()
				var rank3: int = near_groups.find(grp3)
				if rank3 < 0:
					continue
				var v3: float = DepthRules.overall_at(rec3.stats, kind3) - 25.0 - 8.0 * float(rank3)
				if v3 > fb_v:
					fb_v = v3
					fb_best = rec3
			if fb_best != null:
				break
		if fb_best == null:
			# nobody of a close position: any healthy-first non-quarterback (a roster this thin should not happen; the weekly top-up prevents it)
			for rec4 in last_resort:
				if taken.has(rec4.id) or rec4.engine_group() == "QB" or DepthRules.SPECIALISTS.has(rec4.engine_group()):
					continue
				var v4: float = DepthRules.overall_at(rec4.stats, kind3) - 25.0
				if v4 > fb_v:
					fb_v = v4
					fb_best = rec4
		if fb_best != null:
			depth[slot3] = fb_best.id
			taken[fb_best.id] = true
	for rec0 in records(book, "active"):
		rec0.slot = ""
		rec0.squad_tier = "backup"
	for slot in depth:
		var rec2: PlayerRecord = book[depth[slot]]
		rec2.slot = String(slot)
		rec2.squad_tier = "starter" if (DepthRules.BASE_SLOTS.has(slot) or slot == "CB3") else "role"      # (the nickel corner starts in today's game: most snaps are nickel)
	for id in practice_ids:
		(book[id] as PlayerRecord).slot = ""
		(book[id] as PlayerRecord).squad_tier = "practice_squad"
	auto_specials(book)


## The corners are filled in order (outside first, then the nickel and dime), so a nickel specialist with the best outside rating
## would be taken outside even when the team is better with him in the slot. Swap an outside corner with the nickel / dime corner
## whenever the two fit better the other way round (the slot rates him as a nickel, DepthRules.SLOTS CB3): the stats decide, over
## the three spots together, each weighted by the share of snaps it is on the field (SLOT_SHARE: the nickel and dime corners
## only play in those packages). Pinned players (the user's coaches' decision) stay where they are.
const SLOT_SHARE: Dictionary = {"CB_L": 1.0, "CB_R": 1.0, "CB3": 0.65, "CB4": 0.15}


func _settle_corners(book: Dictionary) -> void:
	var pinned_ids: Array = pinned.values()
	for _round in 3:
		var swapped: bool = false
		for o in ["CB_L", "CB_R"]:
			for sl in ["CB3", "CB4"]:
				if not depth.has(o) or not depth.has(sl):
					continue
				var a_id: String = String(depth[o])
				var b_id: String = String(depth[sl])
				if pinned_ids.has(a_id) or pinned_ids.has(b_id) or benched.has(b_id):
					continue
				var a_rec: PlayerRecord = book[a_id]
				var b_rec: PlayerRecord = book[b_id]
				var wo: float = float(SLOT_SHARE[o])
				var ws: float = float(SLOT_SHARE[sl])
				var now: float = wo * DepthRules.fit(a_rec, o) + ws * DepthRules.fit(b_rec, sl)
				var other: float = ws * DepthRules.fit(a_rec, sl) + wo * DepthRules.fit(b_rec, o)
				if other > now + 0.01:
					depth[o] = b_id
					depth[sl] = a_id
					swapped = true
		if not swapped:
			return


## The special teams: the best healthy kicker, punter and long snapper of the active roster, and the two returners (the best returner among
## the backs, receivers and defensive backs; a starter never, unless nobody else is healthy).
func auto_specials(book: Dictionary) -> void:
	specials = {}
	for job in DepthRules.SPECIALISTS:
		var best: PlayerRecord = null
		var best_v: float = -1e9
		for rec in records(book, "active"):
			if DepthRules.detail_of(rec) != job or not InjuryCare.available(rec):
				continue
			var v: float = CareerProgression.overall(rec)
			if v > best_v:
				best_v = v
				best = rec
		if best != null:
			specials[job] = best.id
			best.slot = job
			best.squad_tier = "starter"
	# the returners come from the role players and backups: a starter returns kicks only when nobody else can (a wave of injuries)
	var cands: Array = []
	for rec2 in records(book, "active"):
		if DepthRules.RETURN_GROUPS.has(rec2.engine_group()) and InjuryCare.available(rec2) and not is_starter(rec2):
			cands.append(rec2)
	if cands.is_empty():
		for rec3 in records(book, "active"):
			if DepthRules.RETURN_GROUPS.has(rec3.engine_group()) and InjuryCare.available(rec3):
				cands.append(rec3)
	for job2 in ["KR", "PR"]:
		var rbest: PlayerRecord = null
		var rbest_v: float = -1e9
		for rec4 in cands:
			var rv: float = DepthRules.return_rating(rec4.stats)
			if rv > rbest_v:
				rbest_v = rv
				rbest = rec4
		if rbest != null:
			specials[job2] = rbest.id
	# the gunners: the two best role players or backups at receiver and defensive back (a starter only when there are no others)
	var gcands: Array = []
	for rec5 in records(book, "active"):
		if (rec5.engine_group() == "WR" or rec5.engine_group() == "DB") and InjuryCare.available(rec5) and not is_starter(rec5):
			gcands.append(rec5)
	if gcands.size() < 2:
		for rec6 in records(book, "active"):
			if (rec6.engine_group() == "WR" or rec6.engine_group() == "DB") and InjuryCare.available(rec6) and not gcands.has(rec6):
				gcands.append(rec6)
	gcands.sort_custom(func(a, b): return gunner_rating(a) > gunner_rating(b))
	for gi in mini(2, gcands.size()):
		specials["G%d" % (gi + 1)] = (gcands[gi] as PlayerRecord).id


## A key starter: he holds one of the 22 spots of the depth chart (the kickers and the snapper are specialists, not these).
func is_starter(rec: PlayerRecord) -> bool:
	return depth.values().has(rec.id)


## How good a coverage man a receiver or defensive back is: speed first, then the ability to get off a jam and tackle.
static func gunner_rating(rec: PlayerRecord) -> float:
	var second: float = float(rec.stats.get("blocking", 55.0)) if rec.engine_group() == "WR" else (0.5 * float(rec.stats.get("man_coverage", 55.0)) + 0.5 * float(rec.stats.get("tackling", 55.0)))
	return 0.6 * float(rec.stats.get("speed", 55.0)) + 0.4 * second


## What a role player or backup is worth on a special teams unit (coverage, return blocking, protection): speed, contact and strength.
static func st_aptitude(rec: PlayerRecord) -> float:
	var st: Dictionary = rec.stats
	var contact: float
	match rec.engine_group():
		"LB", "DL", "DB":
			contact = float(st.get("tackling", 55.0))
		"OL":
			contact = float(st.get("run_block", 55.0))
		"WR":
			contact = float(st.get("blocking", 55.0))
		"TE", "FB":
			contact = float(st.get("run_block", 55.0))
		_:
			contact = float(st.get("pass_block", 55.0))
	return 0.4 * float(st.get("speed", 55.0)) + 0.4 * contact + 0.2 * float(st.get("strength", st.get("power", 55.0)))


## The coverage, return and protection unit (about ten men besides the specialists and the gunners): the best role players and backups
## by position, mostly linemen and linebackers; a starter only fills a spot nobody else can (and counts for less).
## Returns {ids: [...], raw: mean aptitude}.
const ST_QUOTA: Dictionary = {"OL": 2, "DL": 2, "LB": 3, "TE": 1, "DB": 2, "RB": 1}


func st_unit(book: Dictionary) -> Dictionary:
	var ids: Array = []
	var total: float = 0.0
	var taken: Dictionary = {}
	for sid in specials.values():
		taken[String(sid)] = true
	for g in ST_QUOTA:
		var pool: Array = []
		for rec in records(book, "active"):
			if rec.engine_group() == g and InjuryCare.available(rec) and not taken.has(rec.id):
				var v: float = st_aptitude(rec)
				pool.append([v - (1000.0 if is_starter(rec) else 0.0), rec.id, v])      # (a starter only when no role player or backup is left for the spot)
		pool.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
		for i in mini(int(ST_QUOTA[g]), pool.size()):
			ids.append(String(pool[i][1]))
			taken[String(pool[i][1])] = true
			total += float(pool[i][2])
	for gk in ["G1", "G2"]:
		if specials.has(gk) and book.has(String(specials[gk])):
			total += gunner_rating(book[String(specials[gk])])
			ids.append(String(specials[gk]))
	return {"ids": ids, "raw": total / float(maxi(ids.size(), 1))}


## How much better (+1) or worse (-1) than the league's usual special teams depth this roster is.
func st_depth_edge(book: Dictionary) -> float:
	return clampf((float(st_unit(book)["raw"]) - ST_DEPTH_MEAN) / ST_DEPTH_SD, -1.0, 1.0)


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
	t.depth_ordered = true
	t.rest_in_blowouts = true
	t.color = Color.html(color_hex)
	t.base_color = t.color
	t.alt_color = Color.html(alt_hex)
	var oc: Dictionary = coordinators.get("oc", {})
	t.oc_name = String(oc.get("name", "Offensive Coordinator"))
	t.oc_title = String(oc.get("title", "OC"))
	t.oc_calling = float(oc.get("play_calling", 70))
	t.oc_adapt = float(oc.get("adaptability", 70))
	var dc: Dictionary = coordinators.get("dc", {})
	t.dc_name = String(dc.get("name", "Defensive Coordinator"))
	t.dc_title = String(dc.get("title", "DC"))
	t.dc_calling = float(dc.get("play_calling", 70))
	t.dc_adapt = float(dc.get("adaptability", 70))
	t.dc_nickel_lean = float(dc.get("nickel_lean", PackageRules.default_lean(t.dc_name)))
	var stc: Dictionary = coordinators.get("st", {})
	t.st_name = String(stc.get("name", "Special Teams Coordinator"))
	t.st_calling = float(stc.get("play_calling", 70))
	t.st_adapt = float(stc.get("adaptability", 70))
	var used: Dictionary = {}
	for chk in DepthRules.FILL_ORDER:
		if not depth.has(chk):
			auto_depth(book)          # (a slot is empty: the depth chart is stale after a wave of injuries)
			break
	for side in [["offense", DepthRules.OFFENSE_SLOTS], ["defense", DepthRules.DEFENSE_SLOTS]]:
		for slot in side[1]:
			var pid: String = String(depth.get(slot, ""))
			if not book.has(pid):
				# a roster too thin to fill every slot (between the offseason's departures and the top-up): a man at the same kind of slot
				# doubles up, so the team can still be rated. Never in a game (the weekly top-up keeps 53).
				push_warning("%s: depth slot %s cannot be filled (active %d, practice %d, ir %d)" % [team_id, slot, active_ids.size(), practice_ids.size(), ir_ids.size()])
				var kind: String = String(DepthRules.SLOTS[slot]["kind"])
				var sub: String = ""
				for s2 in depth:
					if book.has(depth[s2]) and (sub == "" or String(DepthRules.SLOTS[s2]["kind"]) == kind):
						sub = String(depth[s2])
						if String(DepthRules.SLOTS[s2]["kind"]) == kind:
							break
				if sub == "":
					continue
				pid = sub      # (not written to the depth chart)
			var rec: PlayerRecord = book[pid]
			var p: Player = rec.to_engine_player()
			p.slot = String(slot)
			t.players[p.slot] = p
			t.starters[p.slot] = p
			used[rec.id] = true
			if String(side[0]) == "offense":
				t.off_slots.append(p.slot)
			else:
				t.def_slots.append(p.slot)
	var stale: bool = specials.is_empty() or not specials.has("G1")      # (a save from before the gunners)
	for sj in specials:
		if not active_ids.has(String(specials[sj])) or not InjuryCare.available(book[String(specials[sj])]):
			stale = true      # a specialist was released, traded or hurt since the chart was made
	if stale:
		auto_specials(book)
	for job in specials:
		var sid: String = String(specials[job])
		var sp: Player = (book[sid] as PlayerRecord).to_engine_player()
		sp.slot = ""
		match String(job):
			"K":
				t.kicker = sp
				used[sid] = true
			"P":
				t.punter = sp
				used[sid] = true
			"LS":
				t.long_snapper = sp
				used[sid] = true
			"KR":
				t.kick_returner = sp
			"PR":
				t.punt_returner = sp
			"G1", "G2":
				t.gunners.append(sp)
	t.st_depth = st_depth_edge(book)
	for id in active_ids:
		if not used.has(id) and InjuryCare.available(book[id]):
			var bp: Player = (book[id] as PlayerRecord).to_engine_player()
			bp.slot = ""
			t.bench_all.append(bp)
	# the coaches' order off the bench: best player of each position first (a role player or backup the coaches have chosen to
	# keep behind others keeps his place through `benched` only for starting slots)
	var by_pos: Dictionary = {}
	for bp2 in t.bench_all:
		var arr: Array = by_pos.get((bp2 as Player).pos, [])
		arr.append(bp2)
		by_pos[(bp2 as Player).pos] = arr
	for g in by_pos:
		var lst: Array = by_pos[g]
		lst.sort_custom(func(a, b): return _bench_value(book, a) > _bench_value(book, b))
		for hp in lst.duplicate():
			if rank_hint.has((hp as Player).uid):
				lst.erase(hp)
				lst.insert(mini(int(rank_hint[(hp as Player).uid]), lst.size()), hp)
		for i in lst.size():
			(lst[i] as Player).depth_rank = i
	t.bench = t.bench_all.duplicate()
	return t


func _bench_value(book: Dictionary, p: Player) -> float:
	var rec: PlayerRecord = book[p.uid]
	var v: float = DepthRules.natural_overall(rec)
	if rec.squad_tier == "role":
		v += 20.0      # the coaches' role players come in before the rest of the bench (see also rank_hint)
	return v


# --------------------------------------------------------------------- cut-down

## How much a team wants to keep a player: what he is now, plus a little for the room a young player still has.
static func keep_value(rec: PlayerRecord) -> float:
	var o: float = DepthRules.natural_overall(rec)
	var ceiling: float = float(rec.potential.get("ceiling", o))
	return o + maxf(0.0, 25.0 - float(rec.age)) * 0.05 * maxf(0.0, ceiling - o)


## Trims a set of records to `active_n` active and `ps_n` practice-squad players, keeping every position's minimum
## (DepthRules.MIN_ACTIVE) and otherwise the best players. Returns {active: [], practice: [], released: []}.
## `youth`: rating points per year under 26 added to the keep value (negative per year over), from the GM's window: a rebuild keeps its young
## players, a team going for it its veterans.
static func cut_down(recs: Array, active_n: int = 53, ps_n: int = 16, youth: float = 0.0) -> Dictionary:
	var sorted: Array = recs.duplicate()
	sorted.sort_custom(func(a, b): return keep_value(a) + youth * float(26 - a.age) > keep_value(b) + youth * float(26 - b.age))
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
