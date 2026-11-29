extends SceneTree
## Zone landmarks: who owns each route in every zone call (spread over the defenders), how often a throw has defenders waiting in
## the window, and how completion, interceptions and the interceptor change with the crowd.
## godot --headless --path . --script res://tools/zone_check.gd -- [snaps per call, default 600]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var snaps: int = int(args[0]) if args.size() > 0 else 600
	var teams: Dictionary = DataLoader.load_teams()
	var pb: Playbook = Playbook.from_file()
	var ids: Array = teams.keys()
	ids.sort()
	var gs := GameState.new()
	gs.start(teams[ids[0]], teams[ids[1]], pb)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	gs.resolver.rng = rng
	var pass_plays: Array = []
	for o in pb.offense:
		if String(pb.offense[o]["type"]) == "pass" and not bool(pb.offense[o].get("screen", false)):
			pass_plays.append(String(o))
	pass_plays.sort()
	var calls: Array = []
	for d in pb.defense:
		if String(pb.defense[d].get("coverage", "")) == "zone" and pb.defense[d].has("zones"):
			calls.append(String(d))
	calls.sort()
	print("zone calls: ", calls.size(), " pass plays: ", pass_plays.size())
	var bucket_names: Array = ["no window", "crowd <1", "crowd 1-2", "crowd 2+"]
	var tot: Array = []
	for i in 4:
		tot.append({"att": 0, "comp": 0, "int": 0, "int_other": 0, "yds": 0, "n": 0})
	var by_pair: Dictionary = {}
	for d in calls:
		var who: Dictionary = {}
		var wins: Array = [0, 0, 0]
		var routes_n: int = 0
		for k in snaps:
			var o: String = pass_plays[rng.randi() % pass_plays.size()]
			var play: Dictionary = pb.offense[o]
			var pers: String = String((play.get("personnel", ["11"]) as Array)[0])
			var forms: Array = Coordinator.formation_table(pb, play, pers, {}).keys()
			var form: String = String(forms[rng.randi() % forms.size()]) if not forms.is_empty() else "ace"
			var ctx: PlayContext = gs.resolver.build_context(teams[ids[0]], teams[ids[1]], play, pb.defense[d], 0.0, pers, "base", 0.0, form)
			for m in ctx.matchups:
				if m.role != "route":
					continue
				routes_n += 1
				who[m.def_slot] = int(who.get(m.def_slot, 0)) + 1
				if d == "cover3":
					var kk: String = "%s>%s" % [ctx.base_o(m.off_slot), ctx.base_d(m.def_slot)]
					by_pair[kk] = int(by_pair.get(kk, 0)) + 1
				var w: int = (m.meta.get("window", []) as Array).size()
				wins[mini(w, 2)] += 1
			var res: PlayResult = gs.resolver.resolve(ctx)
			if res.outcome != "complete" and res.outcome != "incomplete" and res.outcome != "interception":
				continue
			var b: int = 0
			if res.crowd > 0.0:
				b = 1 if res.crowd < 1.0 else (2 if res.crowd < 2.0 else 3)
			var t: Dictionary = tot[b]
			t["att"] += 1
			t["comp"] += 1 if res.outcome == "complete" else 0
			t["yds"] += res.yards if res.outcome == "complete" else 0
			if res.outcome == "interception":
				t["int"] += 1
				var prim: String = ""
				for m in ctx.matchups:
					if m.role == "route" and m.off_slot == res.target_slot:
						prim = String(m.def_slot)
				if res.int_by != "" and res.int_by != prim:
					t["int_other"] += 1
		var parts: Array = []
		var ks: Array = who.keys()
		ks.sort()
		for s in ks:
			parts.append("%s %d%%" % [s, roundi(100.0 * float(who[s]) / float(routes_n))])
		print("%-14s routes owned: %s | window 0/1/2+: %d/%d/%d%%" % [d, ", ".join(parts), roundi(100.0 * wins[0] / routes_n), roundi(100.0 * wins[1] / routes_n), roundi(100.0 * wins[2] / routes_n)])
	var pk: Array = by_pair.keys()
	pk.sort()
	print("cover3 route owner by receiver: ", ", ".join(pk.map(func(k): return "%s %d" % [k, by_pair[k]])))
	print("--- man calls: how often the DC doubles the best receiver, and what a throw to a doubled receiver looks like")
	var mcalls: Array = []
	for d in pb.defense:
		if String(pb.defense[d].get("coverage", "")) == "man":
			mcalls.append(String(d))
	mcalls.sort()
	var mt: Dictionary = {"dbl": {"att": 0, "comp": 0, "int": 0, "int_other": 0}, "free": {"att": 0, "comp": 0, "int": 0, "int_other": 0}, "none": {"att": 0, "comp": 0, "int": 0, "int_other": 0}}
	for d in mcalls:
		var n_dbl: int = 0
		var n_all: int = 0
		for k in snaps:
			var o: String = pass_plays[rng.randi() % pass_plays.size()]
			var play: Dictionary = pb.offense[o]
			var pers: String = String((play.get("personnel", ["11"]) as Array)[0])
			var forms: Array = Coordinator.formation_table(pb, play, pers, {}).keys()
			var form: String = String(forms[rng.randi() % forms.size()]) if not forms.is_empty() else "ace"
			var ctx: PlayContext = gs.resolver.build_context(teams[ids[0]], teams[ids[1]], play, pb.defense[d], 0.0, pers, "base", 0.0, form)
			n_all += 1
			if ctx.double_on != "":
				n_dbl += 1
			var res: PlayResult = gs.resolver.resolve(ctx)
			if res.outcome != "complete" and res.outcome != "incomplete" and res.outcome != "interception":
				continue
			var grp: String = "none"
			if ctx.double_on != "" and res.target_slot == ctx.real_o(ctx.double_on):
				grp = "dbl"
			elif res.crowd > 0.0:
				grp = "free"
			var t: Dictionary = mt[grp]
			t["att"] += 1
			t["comp"] += 1 if res.outcome == "complete" else 0
			if res.outcome == "interception":
				t["int"] += 1
				var prim: String = ""
				for m in ctx.matchups:
					if m.role == "route" and m.off_slot == res.target_slot:
						prim = String(m.def_slot)
				if res.int_by != "" and res.int_by != prim:
					t["int_other"] += 1
		print("%-14s doubled on %d%% of snaps | free safeties %s" % [d, roundi(100.0 * n_dbl / n_all), str(pb.defense[d].get("free", "none"))])
	for g in mt:
		var t: Dictionary = mt[g]
		if int(t["att"]) > 0:
			print("man, %-5s att %5d  comp %.1f%%  int %.1f%%  interceptions by someone else %.0f%%" % [g, t["att"], 100.0 * t["comp"] / t["att"], 100.0 * t["int"] / t["att"], (100.0 * t["int_other"] / t["int"]) if int(t["int"]) > 0 else 0.0])
	print("--- throws by how many defenders waited in the window (zone calls only)")
	for i in 4:
		var t: Dictionary = tot[i]
		if int(t["att"]) == 0:
			continue
		print("%-11s att %5d  comp %.1f%%  ypa %.2f  int %.1f%%  interceptions by a waiting defender %.0f%%" % [bucket_names[i], t["att"], 100.0 * t["comp"] / t["att"], float(t["yds"]) / t["att"], 100.0 * t["int"] / t["att"], (100.0 * t["int_other"] / t["int"]) if int(t["int"]) > 0 else 0.0])
	quit(0)
