class_name ScoutTeam
extends RefCounted
## A practice squad as a football team, for the half-length practice squad games: the squad's own players first, generated
## "scout team" players for every position it lacks, and coordinators rated lower (the competition is lower level).

const FILLER_OVERALL: float = 56.0
const COORD_PENALTY: float = 8.0


## Builds the engine Team for a roster's practice squad. `extra` are records (e.g. the user) forced into the squad's player list.
static func build(roster: TeamRoster, book: Dictionary, rng: RandomNumberGenerator, pin_id: String = "") -> Team:
	var tmp_book: Dictionary = {}
	var tmp := TeamRoster.new()
	tmp.team_id = roster.team_id
	tmp.city = roster.city
	tmp.nickname = roster.nickname
	tmp.color_hex = roster.color_hex
	tmp.alt_hex = roster.alt_hex
	tmp.coordinators = roster.coordinators.duplicate(true)
	for id in roster.practice_ids:
		var rec: PlayerRecord = PlayerRecord.from_dict(book[id].to_dict())   # a copy: building a team sets slots and tiers on its records
		tmp_book[id] = rec
		tmp.active_ids.append(id)
	var used_names: Dictionary = {}
	for id2 in tmp_book:
		used_names[(tmp_book[id2] as PlayerRecord).name] = true
	var counts: Dictionary = {}
	for id3 in tmp.active_ids:
		var d: String = DepthRules.detail_of(tmp_book[id3])
		counts[d] = int(counts.get(d, 0)) + 1
	# a filler for every slot the squad cannot fill naturally, plus one extra of each position for the bench
	var need: Dictionary = {}
	for slot in DepthRules.FILL_ORDER:
		var det: String = ""
		for dd in DepthRules.SLOTS[slot]["prefer"]:
			if int(DepthRules.SLOTS[slot]["prefer"][dd]) == 0:
				det = String(dd)
		need[det] = int(need.get(det, 0)) + 1
	var seq: int = 0
	for det2 in need:
		var want: int = int(need[det2]) + 1
		var have: int = int(counts.get(det2, 0))
		for i in maxi(0, want - have):
			seq += 1
			var rec2: PlayerRecord = _filler("SCOUT-%s-%d" % [roster.team_id, seq], det2, rng, used_names)
			tmp_book[rec2.id] = rec2
			tmp.active_ids.append(rec2.id)
	if pin_id != "" and tmp_book.has(pin_id):
		var pr: PlayerRecord = tmp_book[pin_id]
		var ps: String = CoachEval._home_slot(pr)
		if ps != "":
			tmp.pinned[ps] = pin_id
	tmp.auto_depth(tmp_book)
	var t: Team = tmp.build_engine_team(tmp_book)
	t.oc_calling -= COORD_PENALTY
	t.oc_adapt -= COORD_PENALTY
	t.dc_calling -= COORD_PENALTY
	t.dc_adapt -= COORD_PENALTY
	t.st_calling -= COORD_PENALTY
	t.st_adapt -= COORD_PENALTY
	return t


static func _filler(rec_id: String, detail: String, rng: RandomNumberGenerator, used: Dictionary) -> PlayerRecord:
	var pos: String = String(TalentFlow.POSITION_OF.get(detail, detail))
	var rec := PlayerRecord.new()
	rec.id = rec_id
	rec.name = PlayerFactory.random_name(rng, used)
	rec.position = pos
	rec.detail = detail
	rec.number = rng.randi_range(1, 99)
	rec.age = rng.randi_range(22, 27)
	var arch: Array = PlayerFactory.archetype_list(pos)
	var stats: Dictionary = {}
	if not arch.is_empty():
		stats = PlayerFactory.template_stats(pos, String(arch[rng.randi_range(0, arch.size() - 1)]["id"]))
	else:
		for k in PlayerRecord.schema_for(PlayerFactory.group_of(pos)):
			stats[String(k)] = 60.0 + rng.randfn(0.0, 4.0)
	rec.stats = PlayerFactory.shift_to_overall(stats, detail, FILLER_OVERALL + rng.randfn(0.0, 2.5))
	rec.status = "active"
	rec.squad_tier = "backup"
	rec.team_id = ""
	return rec
