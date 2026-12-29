class_name TalentFlow
extends RefCounted
## The league's yearly cycle of talent: everyone ages and progresses, some retire or are let go, and each team refills its
## roster with rookies. Phase 2 uses a plain automatic refill (best prospect at the position of greatest need); Phase 3
## replaces it with the real draft but keeps the same class generator, so the league's average level stays steady.

## Roster targets by finer position (69 = 53 active + 16 practice squad).
const TARGETS: Dictionary = {"QB": 4, "RB": 5, "FB": 1, "WR": 7, "TE": 5, "T": 4, "G": 5, "C": 3, "DE": 5, "DT": 6, "MLB": 4, "OLB": 4, "CB": 5, "NB": 2, "S": 6, "K": 1, "P": 1, "LS": 1}
const POSITION_OF: Dictionary = {"QB": "QB", "RB": "RB", "FB": "FB", "WR": "WR", "TE": "TE", "T": "OL", "G": "OL", "C": "OL", "DE": "DL", "DT": "DL",
		"MLB": "LB", "OLB": "LB", "CB": "CB", "NB": "CB", "S": "S", "K": "K", "P": "P", "LS": "LS"}
## How much less a team wants a specialist with an early pick (added to the AI's pick score of a prospect at that position).
const DRAFT_ADJUST: Dictionary = {"K": -24.0, "P": -26.0, "LS": -38.0}
## How a GM's window drafts: the weight of what a prospect is now (against what the scouts think he can become), and how much a need counts.
## A team going for it wants men who play this year at the spots it has to fill; a rebuild takes the most upside, whatever the position.
const WINDOW_DRAFT: Dictionary = {"win_now": {"now": 0.65, "need": 1.25}, "balanced": {"now": 0.5, "need": 1.0}, "rebuild": {"now": 0.35, "need": 0.8}}
const DRAFT_LOOK: int = 3      # how many of the best prospects at each position a team weighs with its own taste
## How a window keeps players at the cut-down: rating points per year under (or over) 26 added to a player's keep value.
const WINDOW_YOUTH: Dictionary = {"win_now": -0.25, "balanced": 0.0, "rebuild": 0.35}


## Makes sure every real player of the starting rosters has potential (they have none in the data files).
static func prepare_book(book: Dictionary, rng: RandomNumberGenerator) -> void:
	var ids: Array = book.keys()
	ids.sort()
	for id in ids:
		var rec: PlayerRecord = book[id]
		if rec.potential.is_empty():
			CareerProgression.assign_potential(rec, rng)


## The mean overall of the best `count` players per finer position among a team's active-or-practice records.
static func ref_overalls(book: Dictionary, rosters: Dictionary) -> Dictionary:
	var by_pos: Dictionary = {}
	for tid in rosters:
		var r: TeamRoster = rosters[tid]
		for slot in r.depth:
			var rec: PlayerRecord = book[r.depth[slot]]
			var p: String = rec.position
			if not by_pos.has(p):
				by_pos[p] = []
			by_pos[p].append(CareerProgression.overall(rec))
	var out: Dictionary = {}
	for p2 in by_pos:
		var arr: Array = by_pos[p2]
		var s: float = 0.0
		for v in arr:
			s += float(v)
		out[p2] = s / float(arr.size())
	return out


## One full offseason for the whole league. Returns a report {retired, released, rookies, avg_age, class}.
## `id_seq` is a one-element array used as a shared counter for new player ids.
static func offseason(book: Dictionary, rosters: Dictionary, year: int, rng: RandomNumberGenerator, id_seq: Array,
		protected_ids: Array = [], user_id: String = "", draft_slots: Array = [], scout_noise: Dictionary = {}, prospect_id: String = "", modes: Dictionary = {}) -> Dictionary:
	var refs: Dictionary = ref_overalls(book, rosters)
	var retired: int = 0
	var released: int = 0
	var team_ids: Array = rosters.keys()
	team_ids.sort()
	for tid in team_ids:
		var r: TeamRoster = rosters[tid]
		var keep_active: Array = []
		var keep_ps: Array = []
		var keep_ir: Array = []
		for pass_ids in [r.active_ids, r.practice_ids, r.ir_ids]:
			for id in pass_ids:
				var rec: PlayerRecord = book[id]
				var tier: String = rec.squad_tier
				if id == user_id:
					CareerProgression.offseason(rec, rec.xp_bank, rng, Practice.focus_shares(rec))   # his own practice and games
				else:
					CareerProgression.offseason(rec, CareerProgression.auto_xp(tier, rng), rng)
				var gone: bool = false
				if not protected_ids.has(id):
					var p: float = CareerProgression.retire_chance(rec, float(refs.get(rec.position, 70.0)))
					if rng.randf() < p:
						gone = true
				if gone:
					rec.status = "retired"
					rec.team_id = ""
					rec.slot = ""
					rec.retired_season = year
					retired += 1
				elif pass_ids == r.active_ids:
					keep_active.append(id)
				elif pass_ids == r.practice_ids:
					keep_ps.append(id)
				else:
					keep_ir.append(id)
		r.active_ids = keep_active
		r.practice_ids = keep_ps
		r.ir_ids = keep_ir
	InjuryCare.age_pool(book, year, rng, user_id)   # the free-agent pool ages and develops (before this year's unsigned prospects join it)
	NickelRules.relabel(book, [user_id, prospect_id])   # a corner who has grown into a slot player is a nickel now (and back)
	# the rookie class: every team fills its holes, best prospect at its biggest need, in a random order that repeats each round
	var ids_seen: Dictionary = {}
	for id2 in book:
		ids_seen[(book[id2] as PlayerRecord).name] = true
	var needs: Dictionary = {}
	var total_need: Dictionary = {}
	for tid2 in team_ids:
		var cnt: Dictionary = _counts(book, rosters[tid2])
		var n: Dictionary = {}
		for d in TARGETS:
			var need: int = int(TARGETS[d]) - int(cnt.get(d, 0))
			if need > 0:
				n[d] = need
				total_need[d] = int(total_need.get(d, 0)) + need
		needs[tid2] = n
	var pool: Dictionary = {}    # finer position -> [PlayerRecord]
	var class_size: int = 0
	for d2 in total_need:
		pool[d2] = []
		var want: int = int(ceil(float(total_need[d2]) * 1.25)) + 2
		for i in want:
			id_seq[0] = int(id_seq[0]) + 1
			var rec2: PlayerRecord = PlayerFactory.generate_prospect("P%d-%04d" % [year, int(id_seq[0])], String(POSITION_OF[d2]), String(d2), year, rng, ids_seen)
			book[rec2.id] = rec2
			pool[d2].append(rec2)
			class_size += 1
	# the user's new player (a prospect of this draft) is one of the class: his combine moves his stock like any other prospect's
	var bonus: Dictionary = {}
	if prospect_id != "" and book.has(prospect_id):
		var pr: PlayerRecord = book[prospect_id]
		var pd: String = DepthRules.detail_of(pr)
		if not pool.has(pd):
			pool[pd] = []
		(pool[pd] as Array).append(pr)
		class_size += 1
		bonus[prospect_id] = float(Combine.data()["stock"]["combine"]) * (float(pr.combine.get("grade", 50.0)) - 50.0) * 0.5
	for d5 in pool:
		(pool[d5] as Array).sort_custom(func(a, b): return _value(a) + float(bonus.get(a.id, 0.0)) > _value(b) + float(bonus.get(b.id, 0.0)))
	var rookies: int = 0
	# the draft: every pick (224) is made by whoever owns it, in order; a team takes the best prospect, leaning toward its needs
	var bars: Dictionary = DraftNeed.bars(book, rosters)      # what a good starter is at each position
	var took: Dictionary = {}          # team -> finer position -> picks made there in this draft
	var took_r1: Dictionary = {}       # team -> position group -> true (a first-round pick at the group)
	for slot in draft_slots:
		var otid: String = String(slot["owner"])
		var nd0: Dictionary = needs.get(otid, {})
		var best_pos: String = ""
		var best_sc: float = -1e9
		var noise_sd: float = float(scout_noise.get(otid, 1.5))
		var taste: Dictionary = WINDOW_DRAFT.get(String(modes.get(otid, "balanced")), WINDOW_DRAFT["balanced"])
		var cnt0: Dictionary = _counts(book, rosters[otid])
		var tk: Dictionary = took.get(otid, {})
		var best_cand: PlayerRecord = null
		for dpos in pool:
			if (pool[dpos] as Array).is_empty():
				continue
			var nd_pos: float = DraftNeed.need(rosters[otid], book, String(dpos), float(bars.get(dpos, 70.0)), int(cnt0.get(dpos, 0)) + int(tk.get(dpos, 0)), int(tk.get(dpos, 0)))
			if int(slot["round"]) == 1 and (took_r1.get(otid, {}) as Dictionary).has(POSITION_OF[dpos]) and nd_pos < 0.8:
				continue          # not a second first-round pick at the same position unless the need is great
			var base: float = float(DraftNeed.PREMIUM.get(dpos, 0.0)) + float(DraftNeed.NEED_WEIGHT.get(dpos, 0.0)) * nd_pos * float(taste["need"]) + float(DRAFT_ADJUST.get(dpos, 0.0))
			var noise: float = rng.randfn(0.0, noise_sd)
			for ci in mini(DRAFT_LOOK, (pool[dpos] as Array).size()):
				var cand: PlayerRecord = (pool[dpos] as Array)[ci]
				var sc: float = _value_for(cand, float(taste["now"])) + float(bonus.get(cand.id, 0.0)) + base + noise
				if sc > best_sc:
					best_sc = sc
					best_pos = String(dpos)
					best_cand = cand
		if best_pos == "":
			continue
		var drafted: PlayerRecord = best_cand
		(pool[best_pos] as Array).erase(drafted)
		var tkd: Dictionary = took.get(otid, {})
		tkd[best_pos] = int(tkd.get(best_pos, 0)) + 1
		took[otid] = tkd
		if int(slot["round"]) == 1:
			var tr1: Dictionary = took_r1.get(otid, {})
			tr1[POSITION_OF[best_pos]] = true
			took_r1[otid] = tr1
		if nd0.has(best_pos):
			nd0[best_pos] = int(nd0[best_pos]) - 1
			if int(nd0[best_pos]) <= 0:
				nd0.erase(best_pos)
		_sign(book, rosters[otid], drafted, rng)
		drafted.draft = {"season": year, "round": int(slot["round"]), "pick": int(slot["overall"]), "team": otid, "undrafted": false}
		drafted.contract = Contracts.rookie_deal(int(slot["overall"]), year, otid)
		rookies += 1
	var order: Array = team_ids.duplicate()
	var rounds: int = 0
	while rounds < 30:
		rounds += 1
		var any: bool = false
		_shuffle(order, rng)
		for tid3 in order:
			var nd: Dictionary = needs[tid3]
			if nd.is_empty():
				continue
			var best_d: String = ""
			var best_n: int = 0
			for d3 in nd.keys():
				if not pool.has(d3) or (pool[d3] as Array).is_empty():
					nd.erase(d3)      # nobody left at that position (the draft took them): the need goes unfilled, a free agent fills it later
					continue
				if int(nd[d3]) > best_n or (int(nd[d3]) == best_n and rng.randf() < 0.5):
					best_n = int(nd[d3])
					best_d = String(d3)
			if best_d == "":
				continue
			var pk: PlayerRecord = (pool[best_d] as Array).pop_front()
			nd[best_d] = int(nd[best_d]) - 1
			if int(nd[best_d]) <= 0:
				nd.erase(best_d)
			_sign(book, rosters[tid3], pk, rng)
			pk.draft = {"season": year, "round": 0, "pick": 0, "team": String(tid3), "undrafted": true}      # signed as an undrafted free agent
			pk.contract = Contracts.rookie_deal(0, year, String(tid3))
			rookies += 1
			any = true
		if not any:
			break
	# unsigned prospects leave the pool
	for d4 in pool:
		for pk2 in pool[d4]:
			(pk2 as PlayerRecord).status = "free_agent"
	# rosters: cut each back to 53 + 16 and set the depth chart
	var avg_age: float = 0.0
	var n_players: int = 0
	for tid4 in team_ids:
		var r2: TeamRoster = rosters[tid4]
		var all_recs: Array = r2.records(book, "active") + r2.records(book, "practice")
		var cut: Dictionary = TeamRoster.cut_down(all_recs, 53, 16, float(WINDOW_YOUTH.get(String(modes.get(tid4, "balanced")), 0.0)))
		r2.active_ids = []
		r2.practice_ids = []
		for rc in cut["active"]:
			rc.status = "active"
			r2.active_ids.append(rc.id)
		for rc2 in cut["practice"]:
			rc2.status = "practice_squad"
			r2.practice_ids.append(rc2.id)
		for rc3 in cut["released"]:
			rc3.status = "free_agent"
			rc3.team_id = ""
			rc3.slot = ""
			released += 1
		r2.auto_depth(book)
		for id3 in r2.active_ids + r2.practice_ids:
			avg_age += float((book[id3] as PlayerRecord).age)
			n_players += 1
	return {"retired": retired, "released": released, "rookies": rookies, "class": class_size, "avg_age": avg_age / float(maxi(n_players, 1))}


## How good the AI thinks a prospect is: a blend of what he is now and what a scout thinks he can become.
static func _value(rec: PlayerRecord) -> float:
	return _value_for(rec, 0.5)


## The same with `now` the weight of what he is today (the rest is the scouts' letter): a team's window sets it (WINDOW_DRAFT).
static func _value_for(rec: PlayerRecord, now: float) -> float:
	var scouted: int = CareerPotential.band(String(rec.potential.get("scouted_letter", "C")))[0]
	return now * CareerProgression.overall(rec) + (1.0 - now) * float(scouted)


static func _counts(book: Dictionary, r: TeamRoster) -> Dictionary:
	var cnt: Dictionary = {}
	for id in r.active_ids + r.practice_ids:
		var d: String = DepthRules.detail_of(book[id])
		cnt[d] = int(cnt.get(d, 0)) + 1
	return cnt


static func _sign(book: Dictionary, r: TeamRoster, rec: PlayerRecord, rng: RandomNumberGenerator) -> void:
	var used: Dictionary = {}
	for id in r.active_ids + r.practice_ids:
		used[(book[id] as PlayerRecord).number] = true
	if rec.number <= 0 or used.has(rec.number):
		rec.number = PlayerFactory.free_number(rec.position, used, rng)      # (the user's new player keeps the number he chose when it is free)
	rec.team_id = r.team_id
	rec.status = "practice_squad"
	rec.squad_tier = "backup"
	r.practice_ids.append(rec.id)


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
