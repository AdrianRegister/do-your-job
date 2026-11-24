class_name FieldView
extends Control
## Top-down 2D field, drawn procedurally, with a camera that follows the ball.
## Field x runs 0..100 from the LEFT goal line. The user's team defends the left goal.
## During a snap it plays back keyframe tracks built by PlayAnimator.

const FIELD_W: float = 120.0
const FIELD_H: float = 53.3
const VIEW_H: float = 50.0      # lateral yards visible (zoomed in a little)

var los_abs: float = 25.0
var dir: float = 1.0
var first_down_abs: float = 35.0
var left_color: Color = Color.RED
var right_color: Color = Color.BLUE
var left_name: String = ""
var right_name: String = ""
var off_color: Color = Color.RED
var def_color: Color = Color.BLUE
var show_players: bool = false
var you_slot: String = ""
var you_on_offense: bool = true
var foe_slot: String = ""
var cam_x: float = 25.0

var anim_t: float = 0.0:
	set(v):
		anim_t = v
		queue_redraw()

var _anim: Dictionary = {}
var _ypx: float = 8.0
var _cam_ready: bool = false


func _init() -> void:
	clip_contents = true


func set_state(s: Dictionary) -> void:
	los_abs = float(s.get("los_abs", los_abs))
	dir = float(s.get("dir", dir))
	first_down_abs = float(s.get("first_down_abs", first_down_abs))
	left_color = s.get("left_color", left_color)
	right_color = s.get("right_color", right_color)
	left_name = String(s.get("left_name", left_name))
	right_name = String(s.get("right_name", right_name))
	off_color = s.get("off_color", off_color)
	def_color = s.get("def_color", def_color)
	show_players = bool(s.get("show_players", false))
	you_slot = String(s.get("you_slot", ""))
	you_on_offense = bool(s.get("you_on_offense", true))
	foe_slot = String(s.get("foe_slot", ""))
	_anim = {}
	anim_t = 0.0
	if not _cam_ready:
		_update_scale()
		cam_x = _cam_target()
		_cam_ready = true
	queue_redraw()


## Play back a snap. `done` is called when the animation ends.
func play(anim: Dictionary, done: Callable) -> void:
	_anim = anim
	anim_t = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(self, "anim_t", 1.0, float(anim.get("duration", 2.0))).from(0.0)
	tw.tween_callback(done)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _anim.is_empty():
		_update_scale()
		cam_x = _cam_target()
		queue_redraw()


func _process(delta: float) -> void:
	var target: float = _cam_target()
	if absf(target - cam_x) > 0.02:
		cam_x = lerpf(cam_x, target, clampf(delta * 4.0, 0.0, 1.0))
		queue_redraw()


func _update_scale() -> void:
	_ypx = maxf((size.y - 6.0) / VIEW_H, 1.0)


func _ball_play_pos() -> Vector2:
	if _anim.has("ball") and not (_anim["ball"] as Array).is_empty():
		return PlayAnimator.sample(_anim["ball"], anim_t)
	return Vector2.ZERO


func _cam_target() -> float:
	_update_scale()
	var focus: float = los_abs
	if not _anim.is_empty():
		focus = los_abs + dir * _ball_play_pos().x
	var half_w: float = size.x / (2.0 * _ypx)
	var lo: float = -10.0 + half_w
	var hi: float = 110.0 - half_w
	if lo > hi:
		return 50.0
	return clampf(focus, lo, hi)


func _pt(field_x: float, lateral: float) -> Vector2:
	return Vector2(size.x / 2.0 + (field_x - cam_x) * _ypx, size.y / 2.0 + lateral * _ypx)


func _player_pos(key: String, base: Vector2) -> Vector2:
	if _anim.has("tracks") and (_anim["tracks"] as Dictionary).has(key):
		return PlayAnimator.sample(_anim["tracks"][key], anim_t)
	return base


func _draw() -> void:
	_update_scale()
	var half_h: float = FIELD_H / 2.0

	# turf stripes
	for i in range(0, 20):
		var x0: float = -10.0 + float(i) * 6.0
		var shade: Color = Color(0.13, 0.42, 0.18) if i % 2 == 0 else Color(0.15, 0.46, 0.2)
		draw_rect(Rect2(_pt(x0, -half_h), Vector2(6.0 * _ypx, FIELD_H * _ypx)), shade)
	# area outside the sidelines
	draw_rect(Rect2(Vector2(0, 0), Vector2(size.x, _pt(0, -half_h).y)), Color(0.06, 0.08, 0.1))
	draw_rect(Rect2(Vector2(0, _pt(0, half_h).y), Vector2(size.x, size.y)), Color(0.06, 0.08, 0.1))

	# end zones
	draw_rect(Rect2(_pt(-10.0, -half_h), Vector2(10.0 * _ypx, FIELD_H * _ypx)), left_color.darkened(0.25))
	draw_rect(Rect2(_pt(100.0, -half_h), Vector2(10.0 * _ypx, FIELD_H * _ypx)), right_color.darkened(0.25))
	var ez_size: int = int(maxf(12.0, _ypx * 3.4))
	_draw_rotated_text(left_name, _pt(-5.0, 0.0), -PI / 2.0, ez_size, Color(1, 1, 1, 0.85))
	_draw_rotated_text(right_name, _pt(105.0, 0.0), PI / 2.0, ez_size, Color(1, 1, 1, 0.85))

	# yard lines, numbers, hash marks
	var font: Font = get_theme_default_font()
	var num_size: int = int(maxf(10.0, _ypx * 2.6))
	for yd in range(0, 101, 5):
		var wide: bool = yd % 10 == 0
		draw_line(_pt(float(yd), -half_h), _pt(float(yd), half_h), Color(1, 1, 1, 0.55), 2.0 if wide else 1.0)
		if wide and yd > 0 and yd < 100:
			var n: String = str(yd if yd <= 50 else 100 - yd)
			var w: float = font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, num_size).x
			for lat in [-17.0, 17.0]:
				var p: Vector2 = _pt(float(yd), lat)
				draw_string(font, p + Vector2(-w / 2.0, num_size * 0.4), n,
						HORIZONTAL_ALIGNMENT_LEFT, -1, num_size, Color(1, 1, 1, 0.45))
	for yd in range(1, 100):
		for lat in [-11.8, 11.8]:
			draw_line(_pt(float(yd), lat - 0.4), _pt(float(yd), lat + 0.4), Color(1, 1, 1, 0.35), 1.0)

	# line of scrimmage + first-down line
	draw_line(_pt(los_abs, -half_h), _pt(los_abs, half_h), Color(0.25, 0.55, 1.0), 3.0)
	draw_line(_pt(first_down_abs, -half_h), _pt(first_down_abs, half_h), Color(1.0, 0.9, 0.1), 3.0)

	if show_players:
		var downs: Dictionary = _anim.get("down", {})
		var focus: String = String(_anim.get("focus", ""))
		for s in PlayAnimator.DEF_ALIGN:
			var dkey: String = "d:" + s
			var dp: Vector2 = _player_pos(dkey, PlayAnimator.PRE_DEF.get(s, PlayAnimator.DEF_ALIGN[s]))
			var is_you_d: bool = (not you_on_offense) and s == you_slot
			var is_foe_d: bool = you_on_offense and s == foe_slot
			_draw_player(_pt(los_abs + dir * dp.x, dir * dp.y), def_color, String(PlayAnimator.LABELS[s]),
					is_you_d, is_foe_d, downs.has(dkey) and anim_t >= float(downs[dkey]), focus == dkey)
		for s in PlayAnimator.OFF_ALIGN:
			var okey: String = "o:" + s
			var op: Vector2 = _player_pos(okey, PlayAnimator.PRE_OFF.get(s, PlayAnimator.OFF_ALIGN[s]))
			var is_you_o: bool = you_on_offense and s == you_slot
			var is_foe_o: bool = (not you_on_offense) and s == foe_slot
			_draw_player(_pt(los_abs + dir * op.x, dir * op.y), off_color, String(PlayAnimator.LABELS[s]),
					is_you_o, is_foe_o, downs.has(okey) and anim_t >= float(downs[okey]), focus == okey)

	# penalty flag
	var flag: Array = _anim.get("flag", [])
	if flag.size() == 2 and anim_t >= float(flag[0]):
		var fp: Vector2 = flag[1]
		var fpos: Vector2 = _pt(los_abs + dir * fp.x, dir * fp.y)
		draw_colored_polygon(PackedVector2Array([fpos, fpos + Vector2(16, 6), fpos + Vector2(0, 12)]), PlayAnimator.C_FLAG)
		draw_line(fpos, fpos + Vector2(0, 22), Color.WHITE, 2.0)

	# ball
	var bp: Vector2 = _ball_play_pos()
	var ball_pos: Vector2 = _pt(los_abs + dir * bp.x, dir * bp.y)
	_draw_football(ball_pos, _ball_heading(), maxf(16.0, _ypx * 1.9))

	_draw_callouts()


## Live captions: what is happening RIGHT NOW on the field, in the same words as the result.
func _draw_callouts() -> void:
	var shown: Array = []
	for c in _anim.get("callouts", []):
		if anim_t >= float(c[0]):
			shown.append(c)
	if shown.is_empty():
		return
	var font: Font = get_theme_default_font()
	var lines: Array = shown.slice(maxi(0, shown.size() - 4))
	var y: float = 10.0
	for i in lines.size():
		var newest: bool = i == lines.size() - 1
		var fs: int = 20 if newest else 15
		var txt: String = String(lines[i][1])
		var col: Color = lines[i][2]
		if not newest:
			col.a = 0.6
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_rect(Rect2(Vector2(10.0, y), Vector2(w + 16.0, fs + 10.0)), Color(0.03, 0.05, 0.08, 0.78))
		draw_string(font, Vector2(18.0, y + fs + 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		y += fs + 14.0


func _draw_player(pos: Vector2, color: Color, label: String, is_you: bool, is_foe: bool, is_down: bool, is_focus: bool) -> void:
	var r: float = maxf(9.0, _ypx * 0.95)
	var c: Color = color
	if is_down:
		c = color.darkened(0.45)
		c.a = 0.75
	draw_circle(pos, r, c)
	draw_arc(pos, r, 0.0, TAU, 20, Color(0, 0, 0, 0.8), 1.5)
	var font: Font = get_theme_default_font()
	var fsz: int = 11
	var lw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	draw_string(font, pos + Vector2(-lw / 2.0, 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz,
			Color(1, 1, 1, 0.5) if is_down else Color.WHITE)
	if is_down:
		draw_line(pos + Vector2(-r * 0.6, -r * 0.6), pos + Vector2(r * 0.6, r * 0.6), Color(0, 0, 0, 0.7), 2.0)
		draw_line(pos + Vector2(-r * 0.6, r * 0.6), pos + Vector2(r * 0.6, -r * 0.6), Color(0, 0, 0, 0.7), 2.0)
	if is_you:
		draw_arc(pos, r + 3.0, 0.0, TAU, 28, Color.WHITE, 2.5)
		draw_string(font, pos + Vector2(-12.0, -r - 6.0), "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	elif is_foe:
		draw_arc(pos, r + 3.0, 0.0, TAU, 28, Color(1.0, 0.84, 0.3), 2.5)
	elif is_focus:
		draw_arc(pos, r + 3.0, 0.0, TAU, 28, Color(0.6, 0.85, 1.0), 2.0)


func _draw_rotated_text(text: String, center: Vector2, angle: float, font_size: int, color: Color) -> void:
	var font: Font = get_theme_default_font()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_set_transform(center, angle, Vector2.ONE)
	draw_string(font, Vector2(-w / 2.0, font_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Direction the ball is travelling on screen (a tiny look-ahead along its track); across the field when still.
func _ball_heading() -> float:
	var track: Array = _anim.get("ball", [])
	if track.is_empty():
		return 0.0
	var a: Vector2 = PlayAnimator.sample(track, maxf(anim_t - 0.02, 0.0))
	var b: Vector2 = PlayAnimator.sample(track, minf(anim_t + 0.02, 1.0))
	var d: Vector2 = Vector2((b.x - a.x) * dir_sign(), (b.y - a.y) * dir_sign())
	return d.angle() if d.length() > 0.05 else 0.0


func dir_sign() -> float:
	return dir


## A football: a pointed oval, brown with white stripes near the ends and white laces down the middle.
func _draw_football(pos: Vector2, angle: float, length: float) -> void:
	var half_l: float = length * 0.5
	var half_w: float = length * 0.30
	var pts := PackedVector2Array()
	for i in 24:
		var t: float = TAU * float(i) / 24.0
		var c: float = cos(t)
		var sn: float = sin(t)
		# pointed ends: squeeze the width toward the tips
		pts.append(Vector2(half_l * c, half_w * sn * (1.0 - 0.25 * absf(c))))
	draw_set_transform(pos, angle, Vector2.ONE)
	draw_colored_polygon(pts, Color(0.47, 0.24, 0.09))
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.95, 0.9, 0.85), 1.2)
	# stripes near each tip
	for sx in [-0.62, 0.62]:
		draw_line(Vector2(half_l * sx, -half_w * 0.78), Vector2(half_l * sx, half_w * 0.78), Color.WHITE, 1.6)
	# laces
	draw_line(Vector2(-half_l * 0.36, 0.0), Vector2(half_l * 0.36, 0.0), Color.WHITE, 1.5)
	for lx in [-0.24, -0.08, 0.08, 0.24]:
		draw_line(Vector2(half_l * lx, -half_w * 0.34), Vector2(half_l * lx, half_w * 0.34), Color.WHITE, 1.3)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
