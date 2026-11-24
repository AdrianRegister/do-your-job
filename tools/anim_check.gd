extends SceneTree
## Windowed: renders a few plays at t = 0, .25, .5, .75, 1 and prints the text/matchups
## so animation and result can be compared.
## godot --path . --script res://tools/anim_check.gd -- <out_dir> [play_count]

var main: Control
var frames: int = 0
var out_dir: String = "."
var want: int = 6
var done: int = 0
var stage: int = 0
var cur: Dictionary = {}
var tidx: int = 0
const TS := [0.35, 0.65, 1.0]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "."
	want = int(args[1]) if args.size() > 1 else 6
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		main.call("_start_game")
		return false
	if frames < 8:
		return false
	var field: FieldView = main.field
	if stage == 0:
		# resolve a play without playing the real-time tween
		var ctx: PlayContext = main.ctx
		if ctx.kind != "scrimmage":
			var r0: PlayResult = main.game.execute(ctx)
			main.game.apply_result(ctx, r0)
			main.call("_next_call")
			return false
		var header: String = main.game.status_text()
		var res: PlayResult = main.game.execute(ctx)
		var anim: Dictionary = PlayAnimator.build(ctx, res, main.role)
		print("=== play %d: %s | %s" % [done, header, ctx.off_call["name"]])
		print("  defense: %s | outcome=%s yards=%d target=%s" % [ctx.def_call["name"], res.outcome, res.yards, res.target_slot])
		for l in res.lines:
			print("  text: ", l)
		for m in ctx.matchups:
			if m.rolled:
				print("  matchup %s %s vs %s: %s" % [m.role, m.off_slot, m.def_slot, m.grade])
		cur = {"anim": anim, "ctx": ctx, "res": res}
		field._anim = anim
		tidx = 0
		stage = 1
		return false
	if stage == 1:
		field.anim_t = TS[tidx]
		field._cam_ready = true
		field.cam_x = field._cam_target()
		field.queue_redraw()
		stage = 2
		return false
	if stage == 2:
		root.get_texture().get_image().save_png("%s/p%d_t%d.png" % [out_dir, done, tidx])
		tidx += 1
		stage = 1 if tidx < TS.size() else 3
		return false
	if stage == 3:
		main.game.apply_result(cur["ctx"], cur["res"])
		done += 1
		if done >= want:
			quit(0)
			return true
		main.call("_next_call")
		stage = 0
	return false
