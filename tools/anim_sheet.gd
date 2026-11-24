extends SceneTree
## Windowed: renders contact sheets of every offense play x defense call.
## godot --path . --script res://tools/anim_sheet.gd -- <out_dir>
## One PNG per (play, group of 3 defenses); each row shows t=0.40 and t=1.00 of one snap.

const TIMES := [0.4, 1.0]
const SCALE := 0.5
const ROWS_PER_SHEET := 3

var main: Control
var out_dir: String = "."
var frames: int = 0
var combos: Array = []      # [offense_id, defense_id]
var ci: int = 0
var ti: int = 0
var stage: int = 0
var sheet: Image
var sheet_idx: int = 0
var row_in_sheet: int = 0
var cur_ctx: PlayContext
var cur_res: PlayResult
var cur_anim: Dictionary = {}
var pb: Playbook


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "."
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.call("_start_game")
		pb = main.playbook
		for o in pb.offense:
			for d in pb.defense:
				combos.append([String(o), String(d)])
		return false
	if frames < 8:
		return false
	var field: FieldView = main.field
	match stage:
		0:
			if ci >= combos.size():
				_flush_sheet()
				quit(0)
				return true
			var o: String = combos[ci][0]
			var d: String = combos[ci][1]
			var gs: GameState = main.game
			gs.ball_on = 25
			gs.offense = gs.user_team
			var ctx: PlayContext = gs.resolver.build_context(gs.user_team, gs.opp_team, pb.offense[o], pb.defense[d])
			ctx.ball_on = 25
			var res: PlayResult = gs.execute(ctx)
			cur_ctx = ctx
			cur_res = res
			cur_anim = PlayAnimator.build(ctx, res, main.role)
			main.ctx = ctx
			main.call("_refresh_presnap")
			print("%s | %s -> %s %d: %s" % [pb.offense[o]["name"], pb.defense[d]["name"], res.outcome, res.yards, " / ".join(res.lines)])
			field._anim = cur_anim
			ti = 0
			stage = 1
		1:
			field.anim_t = TIMES[ti]
			field._cam_ready = true
			field.cam_x = field._cam_target()
			field.queue_redraw()
			stage = 2
		2:
			_grab()
			ti += 1
			if ti < TIMES.size():
				stage = 1
			else:
				ci += 1
				row_in_sheet += 1
				if row_in_sheet >= ROWS_PER_SHEET:
					_flush_sheet()
				stage = 0
	return false


func _grab() -> void:
	var img: Image = root.get_texture().get_image()
	var rect: Rect2i = Rect2i(main.field.get_global_rect())
	var crop: Image = img.get_region(rect)
	crop.convert(Image.FORMAT_RGBA8)
	crop.resize(int(crop.get_width() * SCALE), int(crop.get_height() * SCALE), Image.INTERPOLATE_BILINEAR)
	if sheet == null:
		sheet = Image.create(crop.get_width() * TIMES.size(), crop.get_height() * ROWS_PER_SHEET, false, Image.FORMAT_RGBA8)
		sheet.fill(Color(0, 0, 0, 1))
	sheet.blit_rect(crop, Rect2i(0, 0, crop.get_width(), crop.get_height()),
			Vector2i(ti * crop.get_width(), row_in_sheet * crop.get_height()))


func _flush_sheet() -> void:
	if sheet == null:
		return
	sheet.save_png("%s/sheet_%02d.png" % [out_dir, sheet_idx])
	sheet_idx += 1
	sheet = null
	row_in_sheet = 0
