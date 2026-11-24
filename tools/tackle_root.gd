extends SceneTree
## Why does each defensive slot make the tackles it does? Counts, per slot, tackles+assists and the reasons a
## slot could not be a candidate on run plays.
func _initialize() -> void:
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var tk: Dictionary = {}
	var tfl: Dictionary = {}
	var sk: Dictionary = {}
	var runs: int = 0
	var passes_c: int = 0
	var by_band: Dictionary = {"short": 0, "mid": 0, "long": 0}
	var reasons: Dictionary = {}
	for g in 40:
		var a: String = String(ids[rng.randi() % ids.size()])
		var b: String = a
		while b == a:
			b = String(ids[rng.randi() % ids.size()])
		var gs := GameState.new()
		gs.start(teams[a], teams[b], pb)
		var guard: int = 0
		while not gs.game_over and guard < 500:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "scrimmage":
				var is_run: bool = String(ctx.off_call["type"]) == "run"
				var base_of: Callable = func(s: String) -> String: return ctx.base_d(s)
				if is_run and (res.outcome == "run") and not res.touchdown:
					runs += 1
					by_band["short" if res.yards < 4 else ("mid" if res.yards < 10 else "long")] += 1
					for slot in ["LB_M", "LB_L", "LB_R", "S_F", "S_S"]:
						var real: String = ctx.real_d(slot)
						var rs: Dictionary = reasons.get(slot, {"plays": 0, "has_block": 0, "block_lost_by_def": 0, "tied_up": 0, "carry_beaten": 0, "free": 0, "named": 0})
						rs["plays"] += 1
						var blk: bool = false
						var tied: bool = false
						var beaten: bool = false
						for m in ctx.matchups:
							if m.role == "block" and m.def_slot == real:
								blk = true
								if m.won:
									tied = true
							if m.role == "wr_block" and m.def_slot == real and m.won:
								tied = true
							if m.role == "carry" and m.def_slot == real and m.won:
								beaten = true
						if blk:
							rs["has_block"] += 1
						if tied:
							rs["tied_up"] += 1
						if beaten:
							rs["carry_beaten"] += 1
						if not tied and not beaten:
							rs["free"] += 1
						if res.tackler_slot == real or res.assist_slots.has(real):
							rs["named"] += 1
						reasons[slot] = rs
				if res.tackler_slot != "" and not res.touchdown:
					var key: String = String(ctx.base_d(res.tackler_slot))
					tk[key] = int(tk.get(key, 0)) + 1
					if res.yards < 0:
						var share: float = 0.5 if not res.assist_slots.is_empty() else 1.0
						tfl[key] = float(tfl.get(key, 0.0)) + share
						for s0 in res.assist_slots:
							var k0: String = String(ctx.base_d(String(s0)))
							tfl[k0] = float(tfl.get(k0, 0.0)) + 0.5
					for s in res.assist_slots:
						var k2: String = String(ctx.base_d(String(s)))
						tk[k2] = int(tk.get(k2, 0)) + 1
			for sc in res.sack_credits:
				var ks: String = String(ctx.base_d(String(sc)))
				sk[ks] = float(sk.get(ks, 0.0)) + float(res.sack_credits[sc])
			gs.apply_result(ctx, res)
	print("run plays analysed: %d  (gain <4: %d, 4-9: %d, 10+: %d)" % [runs, by_band["short"], by_band["mid"], by_band["long"]])
	var line: Array = []
	for k in tk:
		line.append("%s %.1f" % [k, float(tk[k]) / 80.0])
	print("tackles + assists per team game by slot: %s" % ", ".join(line))
	for slot in reasons:
		var r: Dictionary = reasons[slot]
		var n: float = float(r["plays"])
		print("  %s on runs: has a block rep %.0f%% | offense won that block (tied up) %.0f%% | lost the carry contest %.0f%% | free %.0f%% | named tackler/assist %.0f%%" % [
				slot, 100.0 * r["has_block"] / n, 100.0 * r["tied_up"] / n, 100.0 * r["carry_beaten"] / n, 100.0 * r["free"] / n, 100.0 * r["named"] / n])
	var l2: Array = []
	for k in tfl:
		l2.append("%s %.2f (=%.1f a season)" % [k, float(tfl[k]) / 80.0, 17.0 * float(tfl[k]) / 80.0])
	print("run/completion tackles for loss per team game by slot (sacks excluded): %s" % ", ".join(l2))
	var l3: Array = []
	for k in sk:
		l3.append("%s %.2f" % [k, float(sk[k]) / 80.0])
	print("sacks per team game by slot: %s" % ", ".join(l3))
	quit()
