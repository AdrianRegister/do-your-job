extends SceneTree
## Rates of the kicking game over full AI games: kickoff results (touchback / return / ...), mean start, returns out of the end zone,
## and punt results (touchback rate, return, fair catch ...).
## godot --headless --path . --script res://tools/st_rates.gd -- <games>
func _initialize() -> void:
	var games: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 100
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var ko: Dictionary = {}
	var ko_start: float = 0.0
	var ko_n: int = 0
	var ez_catch: int = 0
	var ez_ret: int = 0
	var ret_yds: float = 0.0
	var ret_n: int = 0
	var pu: Dictionary = {}
	var pu_net: float = 0.0
	var pu_gross: float = 0.0
	var pu_n: int = 0
	for g in games:
		var gs := GameState.new()
		gs.record_kicks = true
		gs.start(teams[ids[g % ids.size()]], teams[ids[(g + 1 + g / ids.size()) % ids.size()]], pb, {"seed": 5000 + g})
		var guard: int = 0
		while not gs.game_over and guard < 700:
			guard += 1
			var ctx: PlayContext = gs.prepare_play()
			while not gs.kick_log.is_empty():
				var e: Dictionary = gs.kick_log.pop_front()
				var k: Dictionary = e["ko"]
				var kind: String = String(k.get("kind", ""))
				ko[kind] = int(ko.get(kind, 0)) + 1
				if ["touchback", "return", "short", "out", "td"].has(kind):
					ko_start += float(k.get("start", 0))
					ko_n += 1
				if int(k.get("catch", 1)) < 0:
					ez_catch += 1
					if kind == "return" or kind == "td":
						ez_ret += 1
				if kind == "return":
					ret_yds += float(k.get("ret", 0))
					ret_n += 1
			var res: PlayResult = gs.execute(ctx)
			if ctx.kind == "punt":
				var sp: Dictionary = res.special
				var kk: String = String(sp.get("kind", res.outcome))
				pu[kk] = int(pu.get(kk, 0)) + 1
				pu_n += 1
				pu_net += float(sp.get("net", 0))
				pu_gross += float(sp.get("gross", 0))
			gs.apply_result(ctx, res)
	print("KICKOFFS ", ko, "  mean start ", snappedf(ko_start / maxf(ko_n, 1), 0.1), "  caught in the end zone ", ez_catch, " of them run out ", ez_ret, "  mean return ", snappedf(ret_yds / maxf(ret_n, 1), 0.1))
	print("PUNTS ", pu_n, " ", pu, "  gross ", snappedf(pu_gross / maxf(pu_n, 1), 0.1), "  net ", snappedf(pu_net / maxf(pu_n, 1), 0.1))
	quit()
