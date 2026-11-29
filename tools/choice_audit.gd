extends SceneTree
## Plays many games as ONE role with every choice group set to a RANDOM option each snap and logs, per snap, what was offered, what was
## chosen and how the snap went (tab separated, one line per snap with a primary matchup). tools/choice_audit.py turns the log into a report.
##   godot --headless --path . --script res://tools/choice_audit.gd -- <group> <slot> <games> <out file> [seed]
func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var group: String = a[0]
	var slot: String = a[1]
	var games: int = int(a[2])
	var out_path: String = a[3]
	var seed: int = int(a[4]) if a.size() > 4 else 1
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var book: ChoiceBook = ChoiceBook.shared()
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	f.store_line("game	off	off_type	pa	def	cov	shows	mrole	route	won	grade	down	dist	outcome	yards	td	expl	tgt	pbu	int_mine	pen	bighit	ff	sack	choices")
	for g in games:
		var t_id: String = String(ids[g % ids.size()])
		var o_id: String = String(ids[(g + 1 + rng.randi() % (ids.size() - 1)) % ids.size()])
		if o_id == t_id:
			o_id = String(ids[(g + 1) % ids.size()])
		var gs := GameState.new()
		var home_user: bool = g % 2 == 0
		gs.start(teams[t_id], teams[o_id], pb, {"seed": seed * 1000 + g})
		var role: PlayerRole = RoleRegistry.create(group, teams[t_id], slot)
		gs.role = role
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var m: Matchup = null
			var chosen: Array = []
			if ctx.kind == "scrimmage":
				m = role.primary_matchup(ctx)
				if m != null:
					for grp in role.choice_groups(ctx, m):
						var opts: Array = grp["options"]
						var o: Dictionary = opts[rng.randi() % opts.size()]
						gs.choose(role, ctx, m, String(grp["id"]), String(o["key"]))
						var rd: Dictionary = ctx.reads.get(String(grp.get("read", "")), {})
						chosen.append("%s:%s:%.2f:%s" % [grp["id"], o["key"], float(o["bonus"]), ("" if rd.is_empty() else ("R" if bool(rd.get("correct", false)) else "W") + ":" + String(rd.get("shown", "")))])
			var res: PlayResult = gs.execute(ctx)
			if m != null:
				f.store_line("\t".join([str(g), String(ctx.off_call.get("id", "")), String(ctx.off_call.get("type", "")), "1" if bool(ctx.off_call.get("pa", false)) else "0",
						String(ctx.def_call.get("id", "")), String(ctx.def_call.get("coverage", "")), String(ctx.def_call.get("shows", "")), String(m.role), String(m.meta.get("route", "")),
						"1" if role.you_won(m) else "0", String(m.grade), str(gs.down), str(gs.to_go), String(res.outcome), str(res.yards), "1" if res.touchdown else "0", "1" if res.explosive else "0",
						"1" if (res.target_slot != "" and res.target_slot == m.off_slot) else "0", "1" if res.defended_by == slot else "0", "1" if res.int_by == slot else "0", String(res.penalty_kind), "1" if res.big_hit == slot else "0", "1" if res.forced_by == slot else "0", "1" if res.sack_credits.has(slot) else "0", "|".join(chosen)]))
			gs.apply_result(ctx, res)
	f.close()
	quit(0)
