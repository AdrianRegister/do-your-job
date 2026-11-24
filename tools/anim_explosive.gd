extends SceneTree
## Windowed: finds specific kinds of plays and renders each at 4 moments (2x2 sheet).
## godot --path . --script res://tools/anim_explosive.gd -- <out_dir>
## Kinds: explosive run, explosive deep pass, explosive yac pass, ordinary 10-16 yard completion.

const TIMES := [0.45, 0.65, 0.85, 1.0]
const SCALE := 0.5

var main: Control
var out_dir: String = "."
var frames: int = 0
var kinds: Array = ["complete_12", "pass_yac", "pass_deep"]
var ki: int = 0
var ti: int = 0
var stage: int = 0
var sheet: Image
var cur_anim: Dictionary = {}
var pb: Playbook


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "."
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _matches(kind: String, res: PlayResult) -> bool:
	match kind:
		"rb_check_down":
			return res.outcome == "complete" and res.target_slot == "RB" and not res.lines.is_empty() and String(main.ctx.off_call["id"]) != "screen"
		"screen_done":
			return res.outcome == "complete" and String(main.ctx.off_call["id"]) == "screen"
		"power_pull":
			return res.outcome == "run" and String(main.ctx.off_call["id"]) == "power"
		"inside_zone_stuff":
			return res.outcome == "run" and String(main.ctx.off_call["id"]) == "inside_zone" and res.yards <= 1
		"run_explosive":
			return res.outcome == "run" and res.explosive and not res.touchdown and res.yards >= 20
		"pass_deep":
			return res.outcome == "complete" and res.explosive and res.explosive_kind == "deep" and not res.touchdown
		"pass_yac":
			return res.outcome == "complete" and res.explosive and res.explosive_kind == "yac" and not res.touchdown
		"complete_12":
			return res.outcome == "complete" and not res.explosive and res.yards >= 11 and res.yards <= 16
	return false


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.call("_start_game")
		pb = main.playbook
		return false
	if frames < 8:
		return false
	var field: FieldView = main.field
	match stage:
		0:
			if ki >= kinds.size():
				quit(0)
				return true
			var gs: GameState = main.game
			var found: bool = false
			var tries: int = 0
			while not found and tries < 4000:
				tries += 1
				gs.ball_on = 30
				gs.offense = gs.user_team
				var oids: Array = pb.offense.keys()
				var dids: Array = pb.defense.keys()
				var o: String = String(oids[randi() % oids.size()])
				var d: String = String(dids[randi() % dids.size()])
				var ctx: PlayContext = gs.resolver.build_context(gs.user_team, gs.opp_team, pb.offense[o], pb.defense[d])
				ctx.ball_on = 30
				var res: PlayResult = gs.execute(ctx)
				main.ctx = ctx
				if _matches(String(kinds[ki]), res):
					found = true
					main.ctx = ctx
					main.call("_refresh_presnap")
					cur_anim = PlayAnimator.build(ctx, res, main.role)
					field._anim = cur_anim
					print("%s: %s vs %s -> %s %d (dur %.1fs, tackler %s) | %s" % [kinds[ki], pb.offense[o]["name"], pb.defense[d]["name"], res.outcome, res.yards, float(cur_anim["duration"]), String(cur_anim.get("tackler", "")), " / ".join(res.lines)])
			if not found:
				print("not found: ", kinds[ki])
				ki += 1
				return false
			ti = 0
			sheet = null
			stage = 1
		1:
			field.anim_t = TIMES[ti]
			field._cam_ready = true
			field.cam_x = field._cam_target()
			field.queue_redraw()
			stage = 2
		2:
			var img: Image = root.get_texture().get_image()
			var crop: Image = img.get_region(Rect2i(main.field.get_global_rect()))
			crop.convert(Image.FORMAT_RGBA8)
			crop.resize(int(crop.get_width() * SCALE), int(crop.get_height() * SCALE), Image.INTERPOLATE_BILINEAR)
			if sheet == null:
				sheet = Image.create(crop.get_width() * 2, crop.get_height() * 2, false, Image.FORMAT_RGBA8)
			sheet.blit_rect(crop, Rect2i(0, 0, crop.get_width(), crop.get_height()),
					Vector2i((ti % 2) * crop.get_width(), (ti / 2) * crop.get_height()))
			ti += 1
			if ti < TIMES.size():
				stage = 1
			else:
				sheet.save_png("%s/%s.png" % [out_dir, kinds[ki]])
				ki += 1
				stage = 0
	return false
