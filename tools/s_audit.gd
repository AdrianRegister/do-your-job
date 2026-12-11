extends SceneTree
## Safety reps: for deep-help reps the safety wins dominantly (and loses badly), what the play was made of:
## outcome, route class of the target, explosive, and the yards. Also: run plays and the safety's pursuit / block reps.
var t: Dictionary = {}

func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	for i in ids.size():
		for g in 10:
			var oid: String = ids[(i + 1 + g) % ids.size()]
			if oid == ids[i]:
				oid = ids[(i + 2 + g) % ids.size()]
			var gs := GameState.new()
			gs.start(teams[ids[i]], teams[oid], pb)
			gs.role = RoleRegistry.create("S", teams[ids[i]], "S_F")
			var guard: int = 0
			while not gs.game_over and guard < 500:
				guard += 1
				var ctx: PlayContext = gs.prepare_play()
				var res: PlayResult = gs.execute(ctx)
				_rec(ctx, res)
				gs.apply_result(ctx, res)
	var keys: Array = t.keys()
	keys.sort()
	for k in keys:
		print("%-48s %d" % [k, t[k]])
	quit()

func _inc(k: String) -> void:
	t[k] = int(t.get(k, 0)) + 1

func _rec(ctx: PlayContext, res: PlayResult) -> void:
	if res.matchups.is_empty() or String(ctx.off_call.get("type", "")) != "pass":
		return
	var cls: String = "?"
	for m in res.matchups:
		if m.role == "route" and m.off_slot == res.target_slot:
			cls = String(m.meta.get("class", "?"))
	for m in res.matchups:
		if m.role != "help" or not m.rolled or m.off_slot != res.target_slot or not String(m.def_slot).begins_with("S_"):
			continue
		var g: String = ("DOM" if m.grade == "BEATEN BADLY" else "WIN") if not m.won else ("BAD" if m.grade == "DOMINANT WIN" else "LOSS")
		if g != "DOM" and g != "BAD":
			continue
		var base: String = "help %s | " % g
		_inc(base + "n")
		_inc(base + "outcome " + res.outcome)
		if res.outcome == "complete":
			_inc(base + "complete class " + cls)
			if res.yards >= 12:
				_inc(base + "complete 12+ yds, class " + cls)
			if res.explosive:
				_inc(base + "explosive")
			if res.touchdown:
				_inc(base + "touchdown")
			if res.yards < 12:
				_inc(base + "complete <12 yds")
