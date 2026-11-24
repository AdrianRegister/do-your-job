extends SceneTree
## Tackle assists on long completions: does an assist ever go to a defender who was covering another receiver, and how
## often does the deep help on the target get one?
## godot --headless --path . --script res://tools/assist_check.gd -- [games]

func _initialize() -> void:
	var cl: PackedStringArray = OS.get_cmdline_user_args()
	var games: int = int(cl[0]) if cl.size() > 0 else 40
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var n_long: int = 0
	var with_help: int = 0
	var help_assisted: int = 0
	var assists: int = 0
	var bad: int = 0
	var ex: Array = []
	var by_slot: Dictionary = {}
	for g in games:
		var gs := GameState.new()
		gs.start(teams[ids[g % ids.size()]], teams[ids[(g + 1 + g / ids.size()) % ids.size()]], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage" and res.outcome == "complete" and res.yards >= 15 and not res.touchdown:
				n_long += 1
				var helpers: Array = []
				var busy: Dictionary = {}
				for m in ctx.matchups:
					if m.role == "help" and m.off_slot == res.target_slot:
						helpers.append(String(m.def_slot))
					if (m.role == "route" or m.role == "route_rep") and m.off_slot != res.target_slot and not bool(m.meta.get("hook", false)):
						busy[String(m.def_slot)] = true
				if not helpers.is_empty():
					with_help += 1
					for h in helpers:
						if res.assist_slots.has(h) or res.tackler_slot == h:
							help_assisted += 1
							break
				for a in res.assist_slots:
					assists += 1
					by_slot[a] = int(by_slot.get(a, 0)) + 1
					if busy.has(String(a)):
						bad += 1
						if ex.size() < 4:
							ex.append("%s covering another receiver got an assist on a %d-yard catch (%s)" % [a, res.yards, ctx.def_call["id"]])
			gs.apply_result(ctx, res)
	print("long completions %d | with deep help on the target %d, of which the help man got the tackle or an assist: %d (%.0f%%) | assists %d, to a man covering another receiver: %d" % [n_long, with_help, help_assisted, 100.0 * help_assisted / maxf(with_help, 1), assists, bad])
	print("assists by slot: ", by_slot)
	for e in ex:
		print("  e.g. ", e)
	quit()
