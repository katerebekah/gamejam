extends Minigame
## Strike match: a close-up against black of a matchbox and a short candle.
## Take a match (click the box, or Enter), strike it along the striker (drag at
## least half its length either way, or click one end then the other; a shorter
## stroke scratches and keeps the match; near misses snap to the strip, or press
## Left/Right), then bring the flame to the wick (touch or click it, or Enter).
## A lit match burns only while the pointer moves, `burn` seconds in all, then
## fizzles; after every `box` spent matches a fresh box slides in. No cost and
## no wrong moves. Back or Esc before the wick catches changes nothing.
## Settings: prompt, burn (default 8), box (default 3), box_at [x, y], striker
## [x, y, w, h], candle_at [x, y], wick [x, y], glint (optional [x, y] that
## glints on the flare), and art ids box_art, match_art, spent_art, flame_art,
## candle_art, glint_art, each drawn as a placeholder when missing.
## With tray_art, box_art is the sleeve and the tray is drawn under it: the box
## starts shut, then the tray slides from tray_closed to tray_open ([x, y] from
## the sleeve's top-left) carrying the matches, drawn at match_spots ([[x, y],
## ...] from the tray's top-left, the first one emptying first). Each fresh box opens
## the same way, and a match can be taken only once the tray is open.

enum { EMPTY, HELD, LIT, DONE }

const BOX_SIZE := Vector2(96, 40)
const CANDLE_SIZE := Vector2(16, 48)
const SNAP := 6.0  # How far off the strip a stroke still counts.
const MOVING := 0.12  # Seconds after the last pointer move that still count as moving.
const SHORT := 6.0  # A stroke at least this long, but under half, scratches.
const HEAD := Color(0.62, 0.12, 0.08)
const FLAME := Color(1.0, 0.72, 0.25)

var _state := EMPTY
var _tip := Vector2(160, 100)
var _box_at := Vector2(48, 60)
var _strip := Rect2(87, 89, 54, 8)
var _candle_at := Vector2(236, 52)
var _wick := Vector2(244, 54)
var _burn := 8.0
var _box := 3
var _burned := 0.0
var _spent := 0
var _since_move := 1.0
var _stroke_from := NAN
var _stroke_last := 0.0
var _end_picked := -1  # The striker end clicked first: 0 left, 1 right.
var _flare := 0.0
var _scratch := 0.0
var _box_slide := 0.0  # 1 while a fresh box slides in from the left, down to 0.
var _tray := 1.0  # How far the tray is open: 0 shut, 1 open.
var _tray_closed := Vector2.ZERO
var _tray_open := Vector2.ZERO
var _match_spots: Array[Vector2] = []
var _kbd := false
var _busy := false
var _art := {}
var _canvas: Control
var _cue: Label


func begin() -> void:
	_box_at = _vec(settings.get("box_at", [48, 60]))
	var s: Array = settings.get("striker", [87, 89, 54, 8])
	_strip = Rect2(s[0], s[1], s[2], s[3])
	_candle_at = _vec(settings.get("candle_at", [236, 52]))
	_wick = _vec(settings.get("wick", [244, 54]))
	_burn = float(settings.get("burn", 8))
	_box = maxi(1, int(settings.get("box", 3)))
	for key in ["box_art", "tray_art", "match_art", "spent_art", "flame_art", "candle_art", "glint_art"]:
		_art[key] = Assets.texture(settings.get(key, ""))
	_tray_closed = _vec(settings.get("tray_closed", [0, 0]))
	_tray_open = _vec(settings.get("tray_open", [0, 0]))
	for p in settings.get("match_spots", [[6, 19], [6, 14], [6, 9]]):
		_match_spots.append(_vec(p))
	if _art.tray_art:
		_tray = 0.0
		_open_tray(0.4)
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	MinigameUI.label(self, settings.get("prompt", "Draw the match along the rough edge."), Vector2(40, 2), Vector2(240, 10))
	_cue = MinigameUI.label(self, "", Vector2(20, 104), Vector2(280, 10))
	_cue.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP
	_refresh()


func _vec(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


func _box_rect() -> Rect2:
	var size: Vector2 = _art.box_art.get_size() if _art.box_art else BOX_SIZE
	return Rect2(_box_at - Vector2(_box_slide * (_box_at.x + size.x + 8), 0), size)


## Slides the tray open after `wait` seconds, once.
func _open_tray(wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	if is_done():
		return
	Audio.play_sfx("matchbox_slide")
	create_tween().tween_property(self, "_tray", 1.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _refresh() -> void:
	if _scratch > 0.0:
		_cue.text = "Scratch. Draw it farther along the strip."
	elif _state == EMPTY:
		_cue.text = "Take a match from the box  (click, or Enter)"
	elif _state == HELD:
		_cue.text = "Draw it along the rough edge  (drag, or Left / Right)"
	elif _state == LIT:
		_cue.text = "Bring the flame to the wick  (move there, or Enter)"
	else:
		_cue.text = ""
	_canvas.queue_redraw()


func _take() -> void:
	if _state != EMPTY or _box_slide > 0.0 or _tray < 1.0:
		return
	_state = HELD
	_stroke_from = NAN
	_end_picked = -1
	if _kbd:
		_tip = Vector2(_strip.position.x, _strip.get_center().y)
	_refresh()


## Near the strip, a stroke snaps onto it.
func _on_strip(pos: Vector2) -> bool:
	return Rect2(_strip.position - Vector2(SNAP, SNAP), _strip.size + Vector2(SNAP, SNAP) * 2).has_point(pos)


func _ignite() -> void:
	_state = LIT
	_burned = 0.0
	_flare = 0.5
	_scratch = 0.0
	Audio.play_sfx("match_strike")
	_refresh()


func _fizzle() -> void:
	_state = EMPTY
	_spent += 1
	Audio.play_sfx("match_fizzle")
	if _spent % _box == 0:
		_box_slide = 1.0  # A fresh box.
		Audio.play_sfx("matchbox_slide")
		create_tween().tween_property(self, "_box_slide", 0.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if _art.tray_art:
			_tray = 0.0
			_open_tray(0.8)
	_refresh()


func _light_wick() -> void:
	_state = DONE
	Audio.play_sfx("wick_catch")
	_refresh()
	await get_tree().create_timer(0.9).timeout
	finish(true)


func _process(delta: float) -> void:
	if is_done():
		return
	_since_move += delta
	_flare = maxf(0.0, _flare - delta)
	if _scratch > 0.0:
		_scratch = maxf(0.0, _scratch - delta)
		if _scratch == 0.0:
			_refresh()
	if _state == LIT and not _kbd and not _busy and _since_move < MOVING:
		_burned += delta
		if _burned >= _burn:
			_fizzle()
	_canvas.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if is_done() or _busy or _state == DONE:
		return
	if event is InputEventMouseMotion:
		_kbd = false
		_since_move = 0.0
		_point(event.position)
	elif event.is_action_pressed("click"):
		accept_event()
		_kbd = false
		_tip = event.position
		_click(event.position)


func _point(pos: Vector2) -> void:
	_tip = pos
	if _state == HELD:
		if _on_strip(pos):
			_tip.y = _strip.get_center().y  # Snap onto the strip.
			_tip.x = clampf(pos.x, _strip.position.x, _strip.end.x)
			if is_nan(_stroke_from):
				_stroke_from = _tip.x
			_stroke_last = _tip.x
			if absf(_tip.x - _stroke_from) >= _strip.size.x / 2.0:
				_ignite()
		elif not is_nan(_stroke_from):
			if absf(_stroke_last - _stroke_from) >= SHORT:
				_scratch = 1.2
				Audio.play_sfx("match_scratch")
				_refresh()
			_stroke_from = NAN
	elif _state == LIT and _tip.distance_to(_wick) < 5.0:
		_light_wick()


func _click(pos: Vector2) -> void:
	if _state == EMPTY:
		if _box_rect().grow(4).has_point(pos):
			_take()
	elif _state == HELD:
		if not _on_strip(pos):
			return
		var end := 0 if pos.x < _strip.get_center().x else 1
		if _end_picked < 0 or _end_picked == end:
			_end_picked = end
			_stroke_from = NAN
		else:
			_ignite()
	elif _state == LIT and pos.distance_to(_wick) < 12.0:
		_light_wick()


func _unhandled_input(event: InputEvent) -> void:
	if is_done() or _busy:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _state != DONE:
			finish(false)
		return
	if _state == DONE:
		return
	var handled := true
	if event.is_action_pressed("confirm"):
		_kbd = true
		if _state == EMPTY:
			_take()
		elif _state == LIT:
			_carry_to_wick()
	elif _state == HELD and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		_kbd = true
		_strike_by_key(event.is_action_pressed("ui_left"))
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


## Keyboard: the match runs the length of the strip, then lights.
func _strike_by_key(leftward: bool) -> void:
	_busy = true
	var y := _strip.get_center().y
	_tip = Vector2(_strip.end.x if leftward else _strip.position.x, y)
	var t := create_tween()
	t.tween_property(self, "_tip", Vector2(_strip.position.x if leftward else _strip.end.x, y), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	_busy = false
	if not is_done():
		_ignite()


func _carry_to_wick() -> void:
	_busy = true
	var t := create_tween()
	t.tween_property(self, "_tip", _wick, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_busy = false
	if not is_done():
		_light_wick()


## How lit something at `p` is: dim outlines in the dark, bright near a flame.
func _seen(p: Vector2) -> float:
	var light := 0.0
	if _state == LIT:
		light = 1.0 - smoothstep(25.0, 110.0, p.distance_to(_tip))
	if _state == DONE:
		light = 1.0 - smoothstep(30.0, 140.0, p.distance_to(_wick))
	return lerpf(0.35, 1.0, maxf(light, _flare * 2.0))


func _draw_all() -> void:
	var cv := _canvas
	cv.draw_rect(Rect2(Vector2.ZERO, MinigameUI.SCREEN), Color(0.02, 0.02, 0.03))
	var glow := _tip if _state == LIT else _wick
	if _state == LIT or _state == DONE:
		for k in 5:
			cv.draw_circle(glow, 90.0 - k * 16.0, Color(1.0, 0.6, 0.25, 0.05))
	# The box: its striker along the bottom edge, match heads in the tray.
	var box := _box_rect()
	# Darkened by multiplying, not fading: a faded sleeve would show the tray through it.
	var seen := _seen(box.get_center())
	var tint := Color(seen, seen, seen)
	var left := _box - _spent % _box - (0 if _state == EMPTY else 1)  # Matches still in the tray.
	if _art.box_art:
		# The tray is empty in the art: one match per remaining, head left, at
		# match_spots, the first spot emptying first. With tray_art they ride
		# in the tray, under the sleeve.
		var origin := box.position
		if _art.tray_art:
			origin += _tray_closed.lerp(_tray_open, _tray)
			cv.draw_texture_rect(_art.tray_art, Rect2(origin, _art.tray_art.get_size()), false, tint)
		else:
			cv.draw_texture_rect(_art.box_art, box, false, tint)
		var n := mini(maxi(left, 0), _match_spots.size())
		for k in range(_match_spots.size() - n, _match_spots.size()):
			_draw_box_match(origin + _match_spots[k], tint)
		if _art.tray_art:
			cv.draw_texture_rect(_art.box_art, box, false, tint)  # The sleeve over the tray's back.
	else:
		cv.draw_rect(box, Color(0.42, 0.3, 0.18) * tint)
		cv.draw_rect(Rect2(box.position + Vector2(4, 4), Vector2(56, 24)), Color(0.2, 0.13, 0.08) * tint)
		for k in maxi(left, 0):
			var p := box.position + Vector2(10 + k * 16, 16)
			cv.draw_rect(Rect2(p + Vector2(0, -1), Vector2(26, 2)), Color(0.85, 0.75, 0.55) * tint)
			cv.draw_circle(p + Vector2(26, 0), 2.5, HEAD * tint)
		var strip := Rect2(box.position + (_strip.position - _box_at), _strip.size)
		cv.draw_rect(strip, Color(0.22, 0.14, 0.1) * tint)
		for x in range(int(strip.position.x) + 1, int(strip.end.x), 3):
			cv.draw_rect(Rect2(x, strip.position.y + (x % 2), 1, 1), Color(0.5, 0.36, 0.25) * tint)
	if _state == HELD and _box_slide == 0.0:
		cv.draw_rect(_strip.grow(1), Color(1.0, 0.8, 0.45, 0.35), false, 1.0)  # Where to strike.
		if _end_picked >= 0:
			var e := _strip.position.x if _end_picked == 0 else _strip.end.x
			cv.draw_circle(Vector2(e, _strip.get_center().y), 3.0, Color(1.0, 0.8, 0.45, 0.8))
	# The candle and its wick, glowing as a flame nears.
	var candle := Rect2(_candle_at, CANDLE_SIZE)
	var ctint := Color(1, 1, 1, _seen(candle.get_center()))
	if _art.candle_art:
		cv.draw_texture_rect(_art.candle_art, candle, false, ctint)
	else:
		cv.draw_rect(Rect2(candle.position + Vector2(2, 4), candle.size - Vector2(4, 4)), Color(0.9, 0.86, 0.74) * ctint)
		cv.draw_line(_wick, _wick + Vector2(0, 4), Color(0.15, 0.12, 0.1) * ctint, 1.0)
	if _state == LIT:
		var near := 1.0 - smoothstep(6.0, 40.0, _tip.distance_to(_wick))
		if near > 0.0:
			cv.draw_circle(_wick, 4.0, Color(1.0, 0.55, 0.2, 0.6 * near))
	if _state == DONE:
		_draw_flame(_wick, 1.3)
	# Spent matches, on the table.
	for k in _spent % _box:
		var p := Vector2(150 + k * 14, 86 - k * 3)  # Between the box and the candle, clear of the cue line.
		if _art.spent_art:
			cv.draw_texture_rect(_art.spent_art, Rect2(p, Vector2(32, 5)), false)
		else:
			cv.draw_line(p, p + Vector2(28, -3), Color(0.6, 0.5, 0.35), 2.0)
			cv.draw_circle(p + Vector2(29, -3), 2.0, Color(0.15, 0.12, 0.1))
	# The match in hand.
	if _state == HELD or _state == LIT:
		_draw_match()
		if _state == LIT:
			_draw_flame(_tip, lerpf(1.0, 0.45, _burned / _burn))
	if _scratch > 0.0 and _state == HELD:
		for k in 4:
			cv.draw_rect(Rect2(_tip + Vector2(randf_range(-4, 4), randf_range(-4, 1)), Vector2.ONE), Color(1.0, 0.8, 0.4, _scratch))
	# The flare catches the glass on the small box behind.
	if _flare > 0.0 and settings.has("glint"):
		var g := _vec(settings.glint)
		if _art.glint_art:
			cv.draw_texture_rect(_art.glint_art, Rect2(g - Vector2(4.5, 4.5), Vector2(9, 9)), false, Color(1, 1, 1, _flare * 2.0))
		else:
			var c := Color(1, 1, 0.9, _flare * 2.0)
			cv.draw_line(g - Vector2(4, 0), g + Vector2(4, 0), c)
			cv.draw_line(g - Vector2(0, 4), g + Vector2(0, 4), c)


## One match lying in the box, head left; a placeholder stick without match_art.
func _draw_box_match(at: Vector2, tint: Color) -> void:
	var cv := _canvas
	if _art.match_art:
		cv.draw_set_transform(at + Vector2(32, 0), 0.0, Vector2(-1, 1))
		cv.draw_texture_rect(_art.match_art, Rect2(Vector2.ZERO, Vector2(32, 5)), false, tint)
		cv.draw_set_transform(Vector2.ZERO)
	else:
		cv.draw_rect(Rect2(at + Vector2(3, 2), Vector2(29, 1)), Color(0.85, 0.75, 0.55) * tint)
		cv.draw_circle(at + Vector2(2, 2.5), 2.0, HEAD * tint)


## The match lies along a slight slope, its head at the tip.
func _draw_match() -> void:
	var cv := _canvas
	cv.draw_set_transform(_tip, -0.3)
	if _art.match_art:
		cv.draw_texture_rect(_art.match_art, Rect2(Vector2(-31, -2.5), Vector2(32, 5)), false)
	else:
		cv.draw_rect(Rect2(-30, -1, 28, 2), Color(0.88, 0.78, 0.55))
		cv.draw_circle(Vector2(-1, 0), 2.5, Color(0.12, 0.1, 0.09) if _state == LIT else HEAD)
	cv.draw_set_transform(Vector2.ZERO)


func _draw_flame(at: Vector2, scale: float) -> void:
	var cv := _canvas
	var flicker := 1.0 + 0.1 * sin(Time.get_ticks_msec() / 60.0)
	var size := Vector2(10, 14) * scale * flicker
	if _art.flame_art:
		cv.draw_texture_rect(_art.flame_art, Rect2(at - Vector2(size.x / 2.0, size.y - 2), size), false)
		return
	var base := at + Vector2(0, 1)
	cv.draw_colored_polygon(PackedVector2Array([base + Vector2(-size.x / 2.5, 0), base + Vector2(0, -size.y), base + Vector2(size.x / 2.5, 0), base + Vector2(0, 3)]), FLAME)
	cv.draw_colored_polygon(PackedVector2Array([base + Vector2(-size.x / 6.0, 0), base + Vector2(0, -size.y * 0.55), base + Vector2(size.x / 6.0, 0), base + Vector2(0, 2)]), Color(1.0, 0.95, 0.75))
