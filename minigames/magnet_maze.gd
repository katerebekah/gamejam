extends Minigame
## Magnet maze, a tilting tray: a glass-topped wooden tray with a steel ring (a
## key hanging from it) wedged in a groove. Tilting does nothing while the ring
## is wedged; the magnet under the tray pulls it free (click the ring, or
## Enter). Once free, each tilt (arrow keys, a click on the tray toward a side
## of the ring, or a drag in a direction) slides the ring until a wall stops
## it, accelerating and bouncing off the wood; the tray visibly tips that way.
## Snags are splintered gouges in the groove floor, drawn so the player can plan
## around them: a ring sliding into one drops in and tips, wedged, and only the
## magnet lifts it out. Reaching E slides the key out through the slot and succeeds.
## No timer; a tilt that moves nothing (wedged, or against a wall) is a wrong
## move only with wrong_tilt: true (its cost is the room's wrong_cost). The
## ring's cell and whether it is free are kept in GameState.puzzles across Back.
## Settings: grid (row strings: S start, E exit, # wood, . groove), snags
## ([[x, y]] cells that stop and wedge the ring; the default 7x7 grid needs
## [2, 3] to be solvable by sliding; "sticky" is the old name), wrong_tilt,
## prompt, tray_at [x, y], cell px, frame px, and art ids tray_art, glass_art,
## ring_art, key_art, magnet_art, glint_art, open_art, snag_art (one gouge,
## drawn over each snag cell; a placeholder gouge when missing), each a
## placeholder when missing. Ring and key scale with the cell, full size at 14.

const GRID := ["S..#...", "##.#.#.", "...#.#.", ".#...##", ".#.#...", "##.###.", "...#..E"]
const SNAGS := [[2, 3]]
const STEEL := Color(0.75, 0.78, 0.82)
const BRASS := Color(0.85, 0.66, 0.25)
const DRAG := 10.0  # A pointer drag at least this long tilts in its direction.

var _rows: Array = GRID
var _size := Vector2i(7, 7)
var _start := Vector2i.ZERO
var _exit := Vector2i.ZERO
var _snags := {}  # Vector2i -> true
var _origin := Vector2(104, 4)  # The tray's top left.
var _cell := 14.0
var _frame := 7.0
var _ring := Vector2i.ZERO
var _free := false
var _ring_px := Vector2.ZERO  # Where the ring is drawn.
var _key_px := Vector2.ZERO
var _mag := Vector2(-100, -100)
var _press := Vector2(-1, -1)
var _tilt := Vector2.ZERO  # Which way the tray tips, and how far: up to length 1.
var _drop := 0.0  # 1 as the ring drops into a snag, easing to 0.
var _m := Transform2D.IDENTITY  # The tray's tilt, applied to everything on it.
var _nudge := Vector2.ZERO
var _caught := 0.0  # Flash when the magnet frees the ring.
var _shake := 0.0  # The ring rattles in place after a tilt that moves nothing.
var _shake_dir := Vector2.RIGHT
var _busy := false
var _out := false  # The key is sliding out.
var _open := false
var _art := {}
var _canvas: Control
var _cue: Label


func begin() -> void:
	_rows = settings.get("grid", GRID)
	_size = Vector2i(_rows[0].length(), _rows.size())
	var at: Array = settings.get("tray_at", [104, 4])
	_origin = Vector2(at[0], at[1])
	_cell = float(settings.get("cell", 14))
	_frame = float(settings.get("frame", 7))
	for c in settings.get("snags", settings.get("sticky", SNAGS)):
		_snags[Vector2i(c[0], c[1])] = true
	for y in _size.y:
		for x in _size.x:
			if _rows[y][x] == "S":
				_start = Vector2i(x, y)
			elif _rows[y][x] == "E":
				_exit = Vector2i(x, y)
	_ring = _start
	var saved = GameState.puzzles.get(_key(), {})
	if saved is Dictionary and saved.has("cell") and _open_at(Vector2i(saved.cell[0], saved.cell[1])):
		_ring = Vector2i(saved.cell[0], saved.cell[1])
		_free = bool(saved.get("free", false))
	_ring_px = _center(_ring)
	_key_px = _ring_px - Vector2(8, 0)
	for key in ["tray_art", "glass_art", "ring_art", "key_art", "magnet_art", "glint_art", "open_art", "snag_art"]:
		_art[key] = Assets.texture(settings.get(key, ""))
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	# Sized again once on screen, as the screen's font is smaller than the default.
	MinigameUI.label(self, settings.get("prompt", "Free the ring with the magnet, then tilt the tray to the slot."), Vector2(36, 24), Vector2(64, 50)).size = Vector2(64, 50)
	_cue = MinigameUI.label(self, "", Vector2(36, 80), Vector2(64, 50))
	_cue.size = Vector2(64, 50)
	_cue.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP
	_refresh()


func _key() -> String:
	return "magnet_maze:%s" % GameState.room_id


func _open_at(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _size.x and c.y < _size.y and _rows[c.y][c.x] != "#"


func _center(c: Vector2i) -> Vector2:
	return _origin + Vector2(_frame, _frame) + (Vector2(c) + Vector2(0.5, 0.5)) * _cell


func _tray() -> Rect2:
	return Rect2(_origin, Vector2(_size) * _cell + Vector2(_frame, _frame) * 2)


func _refresh() -> void:
	GameState.puzzles[_key()] = {"cell": [_ring.x, _ring.y], "free": _free}
	if _out:
		_cue.text = ""
	elif _free:
		_cue.text = "Tilt the tray: arrows, or click or drag toward a side."
	else:
		_cue.text = "Wedged. Pull it free with the magnet: click it, or Enter."


## The cells the ring slides through when the tray tips toward `d`: until wood,
## the exit, or a snag.
func _path(d: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c := _ring
	while _open_at(c + d):
		c += d
		out.append(c)
		if c == _exit or _snags.has(c):
			break
	return out


func _pull() -> void:
	if _free or _busy or _out:
		return
	_busy = true
	_mag = _center(_ring) + Vector2(0, 2)
	Audio.play_sfx("magnet_tick")
	Audio.play_sfx("magnet_pull")
	for k in 6:  # The ring strains against the groove, then gives.
		_nudge = Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))
		await get_tree().create_timer(0.06).timeout
	_nudge = Vector2.ZERO
	_caught = 0.4
	_free = true
	_busy = false
	_refresh()


func _tip(d: Vector2i) -> void:
	if _busy or _out:
		return
	_busy = true
	Audio.play_sfx("tray_tilt")
	var lean := create_tween()
	lean.tween_property(self, "_tilt", Vector2(d), 0.12).set_ease(Tween.EASE_OUT)
	await lean.finished
	var path := _path(d) if _free else ([] as Array[Vector2i])
	if path.is_empty():
		_shake = 0.4
		_shake_dir = Vector2(d)
		Audio.play_sfx("ring_stop")
		if settings.get("wrong_tilt", false):
			report_wrong()
		await get_tree().create_timer(0.2).timeout
		_level()
		_busy = false
		return
	# The ring starts slow and gathers speed down the tipped groove.
	Audio.play_sfx("ring_roll")
	var end := _center(path[-1])
	var roll := create_tween()
	roll.tween_property(self, "_ring_px", end, 0.1 + 0.055 * path.size()).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await roll.finished
	_ring = path[-1]
	if _ring == _exit:
		_level()
		_busy = false
		_refresh()
		_slide_out()
		return
	Audio.play_sfx("ring_stop")
	if _snags.has(_ring):
		# It drops into the gouge and tips over.
		_free = false
		_drop = 1.0
		create_tween().tween_property(self, "_drop", 0.0, 0.3).set_ease(Tween.EASE_OUT)
		_refresh()
		await get_tree().create_timer(0.15).timeout
	else:
		# A knock against the wood: a bounce back, then a smaller one.
		var back := -Vector2(d) * _cell
		var b := create_tween()
		b.tween_property(self, "_ring_px", end + back * 0.22, 0.07).set_ease(Tween.EASE_OUT)
		b.tween_property(self, "_ring_px", end, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		b.tween_property(self, "_ring_px", end + back * 0.07, 0.05).set_ease(Tween.EASE_OUT)
		b.tween_property(self, "_ring_px", end, 0.05).set_ease(Tween.EASE_IN)
		await b.finished
	_level()
	_busy = false
	_refresh()


## The tray settles back level.
func _level() -> void:
	create_tween().tween_property(self, "_tilt", Vector2.ZERO, 0.25).set_trans(Tween.TRANS_SINE)


func _gui_input(event: InputEvent) -> void:
	if is_done() or _out:
		return
	if event is InputEventMouseMotion:
		_mag = event.position
	elif event.is_action_pressed("click"):
		accept_event()
		_press = event.position
	elif event.is_action_released("click") and _press.x >= 0:
		accept_event()
		var from := _press
		_press = Vector2(-1, -1)
		var pos: Vector2 = event.position
		if pos.distance_to(from) >= DRAG:
			_tip(_axis(pos - from))
		elif not _free and pos.distance_to(_center(_ring)) < _cell * 0.8:
			_pull()
		elif _tray().has_point(pos) and pos.distance_to(_center(_ring)) >= _cell * 0.5:
			_tip(_axis(pos - _center(_ring)))


## The main direction of `v`, as one orthogonal step.
func _axis(v: Vector2) -> Vector2i:
	if absf(v.x) >= absf(v.y):
		return Vector2i(signi(int(signf(v.x))), 0)
	return Vector2i(0, int(signf(v.y)))


func _unhandled_input(event: InputEvent) -> void:
	if is_done() or _out:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
		return
	if event.is_action_pressed("confirm"):
		get_viewport().set_input_as_handled()
		_pull()
		return
	var dirs := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
	for action in dirs:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			_tip(dirs[action])
			return


func _slide_out() -> void:
	_out = true
	await get_tree().create_timer(0.3).timeout
	Audio.play_sfx("key_slide")
	var t := create_tween()
	var slot := _center(_exit) + Vector2(_cell * 0.5 + _frame + 20, 0)
	t.tween_property(self, "_ring_px", slot, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await t.finished
	_open = true
	Audio.play_sfx("false_bottom")
	await get_tree().create_timer(1.0).timeout
	finish(true)


func _process(delta: float) -> void:
	if is_done():
		return
	_caught = maxf(0.0, _caught - delta)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		_nudge = _shake_dir * sin(_shake * 70.0) * 2.0 * (_shake / 0.4 + 0.3)
	elif not _busy:
		_nudge = _nudge.move_toward(Vector2.ZERO, delta * 16.0)
	# The key hangs from the ring and trails it, turning at bends.
	var trail := _key_px - _ring_px
	if trail.length() > 7.0:
		_key_px = _ring_px + trail.normalized() * 7.0
	_canvas.queue_redraw()


## Sets the draw transform to `pos` (and `angle`, `scale`) on the tilted tray.
func _at(pos: Vector2, angle := 0.0, scale := Vector2.ONE) -> void:
	_canvas.draw_set_transform_matrix(_m * Transform2D(angle, scale, 0.0, pos))


func _draw_all() -> void:
	var cv := _canvas
	cv.draw_rect(Rect2(Vector2.ZERO, MinigameUI.SCREEN), Color(0.03, 0.025, 0.02))
	var tray := _tray()
	# Tipping: the tray narrows a little along the tilt and its low side drops
	# toward the viewer; the raised edge shows its top face and the shadow
	# slides to the low side.
	var t := _tilt
	var a := t.length()
	var c := tray.get_center()
	var sc := Vector2(1.0 - 0.08 * absf(t.x), 1.0 - 0.08 * absf(t.y))
	_m = Transform2D(0.0, sc, 0.0, c + t * 3.0 - c * sc)
	if a > 0.0:
		cv.draw_rect(Rect2(tray.position + t * 7.0 + Vector2(1, 2), tray.size), Color(0, 0, 0, 0.6 * a))
		var r := Rect2(_m * tray.position, tray.size * sc)
		var lip := 5.0 * a
		var face := Color(0.7, 0.5, 0.3)
		if t.x > 0.0:
			cv.draw_rect(Rect2(r.position.x - lip, r.position.y, lip, r.size.y), face)
		elif t.x < 0.0:
			cv.draw_rect(Rect2(r.end.x, r.position.y, lip, r.size.y), face)
		if t.y > 0.0:
			cv.draw_rect(Rect2(r.position.x, r.position.y - lip, r.size.x, lip), face)
		elif t.y < 0.0:
			cv.draw_rect(Rect2(r.position.x, r.end.y, r.size.x, lip), face)
	cv.draw_set_transform_matrix(_m)
	if _art.tray_art:
		cv.draw_texture_rect(_art.tray_art, tray, false)
	else:
		cv.draw_rect(tray, Color(0.45, 0.3, 0.17))
		for y in _size.y:
			for x in _size.x:
				var cell := Vector2i(x, y)
				if not _open_at(cell):
					continue
				# Grooves: each open cell, joined to its open neighbours.
				var p := _center(cell)
				var w := _cell * 0.6
				cv.draw_rect(Rect2(p - Vector2(w, w) / 2, Vector2(w, w)), Color(0.2, 0.12, 0.07))
				for d in [Vector2i.RIGHT, Vector2i.DOWN]:
					if _open_at(cell + d):
						cv.draw_line(p, _center(cell + d), Color(0.2, 0.12, 0.07), w)
		# The slot through the frame at the exit.
		var e := _center(_exit)
		cv.draw_rect(Rect2(e + Vector2(_cell * 0.3, -2), Vector2(_cell * 0.2 + _frame, 4)), Color(0.05, 0.03, 0.02))
	for snag in _snags:
		_draw_snag(snag)
	if _open:
		var under := Rect2(tray.position + Vector2(0, tray.size.y + 4), Vector2(tray.size.x, 40))
		if _art.open_art:
			cv.draw_texture_rect(_art.open_art, tray, false)
		else:
			cv.draw_rect(under, Color(0.3, 0.2, 0.12))
			cv.draw_rect(Rect2(under.position + Vector2(36, 8), Vector2(40, 24)), Color(0.92, 0.88, 0.76))
	# The key below the glass, then the ring, both sized to the grooves.
	var k := _cell / 14.0
	_at(_key_px, (_ring_px - _key_px).angle(), Vector2(k, k))
	if _art.key_art:
		cv.draw_texture_rect(_art.key_art, Rect2(Vector2(-7, -4), Vector2(14, 8)), false)
	else:
		cv.draw_rect(Rect2(-7, -1, 10, 2), BRASS)
		cv.draw_rect(Rect2(-7, 0, 2, 3), BRASS)
		cv.draw_circle(Vector2(5, 0), 3.0, BRASS)
	var ring := _ring_px + _nudge
	var lift := 1.0 + 0.3 * _drop  # Dropping into a snag: it falls from a little above.
	if _free or _out:  # Lying flat, a shadow under it.
		_at(ring)
		cv.draw_circle(Vector2(1, 2) * k, 5.5 * k, Color(0, 0, 0, 0.35))
		_at(ring, 0.0, Vector2(k, k))
	else:  # Wedged: tipped on edge into the gouge, half sunk in its dark gap.
		_at(ring)
		cv.draw_rect(Rect2(Vector2(-6, 1) * k, Vector2(12, 4) * k), Color(0.04, 0.02, 0.01, 0.85))
		_at(ring + Vector2(0, 1 - 3.0 * _drop), -0.45, Vector2(1.0, 0.5 + 0.5 * _drop) * k * lift)
	if _art.ring_art:
		cv.draw_texture_rect(_art.ring_art, Rect2(Vector2(-6, -6), Vector2(12, 12)), false)
	else:
		cv.draw_arc(Vector2.ZERO, 4.5, 0, TAU, 16, STEEL, 2.0)
	cv.draw_set_transform_matrix(_m)
	if _caught > 0.0:
		cv.draw_circle(ring, 8.0 * k, Color(1, 1, 0.9, _caught))
	# The glass over it all, its reflection along the frame clear of the grooves.
	if _art.glass_art:
		cv.draw_texture_rect(_art.glass_art, tray, false)
	else:
		cv.draw_line(tray.position + Vector2(3, 3), tray.position + Vector2(30, 3), Color(1, 1, 1, 0.25), 1.0)
	# A glint on a wedged ring: the magnet's job.
	if not _free and not _out:
		var g_a := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
		var g := ring + Vector2(3, -3) * k
		if _art.glint_art:
			cv.draw_texture_rect(_art.glint_art, Rect2(g - Vector2(4.5, 4.5), Vector2(9, 9)), false, Color(1, 1, 1, g_a))
		else:
			cv.draw_line(g - Vector2(3, 0), g + Vector2(3, 0), Color(1, 1, 0.9, g_a))
			cv.draw_line(g - Vector2(0, 3), g + Vector2(0, 3), Color(1, 1, 0.9, g_a))
	cv.draw_set_transform_matrix(Transform2D.IDENTITY)
	# The magnet under the tray, its tip at the pointer.
	if _mag.x >= 0 and not _out:
		if _art.magnet_art:
			cv.draw_texture_rect(_art.magnet_art, Rect2(_mag - Vector2(8, 31), Vector2(16, 32)), false, Color(1, 1, 1, 0.85))
		else:
			cv.draw_rect(Rect2(_mag - Vector2(2, 30), Vector2(4, 26)), Color(0.25, 0.25, 0.3))
			cv.draw_rect(Rect2(_mag - Vector2(2, 5), Vector2(4, 5)), STEEL)


## A snag: a splintered gouge in the groove floor, the art if there is some.
func _draw_snag(cell: Vector2i) -> void:
	var cv := _canvas
	var p := _center(cell)
	if _art.snag_art:
		cv.draw_texture_rect(_art.snag_art, Rect2(p - Vector2(_cell, _cell) / 2.0, Vector2(_cell, _cell)), false)
		return
	var w := _cell * 0.7
	var h := _cell * 0.44
	cv.draw_rect(Rect2(p - Vector2(w, h) / 2.0, Vector2(w, h)), Color(0.05, 0.025, 0.01))
	cv.draw_rect(Rect2(p - Vector2(w - 2, h - 2) / 2.0, Vector2(w - 2, h - 2)), Color(0.0, 0.0, 0.0))
	var splinter := Color(0.85, 0.66, 0.42)
	for s in [[Vector2(-0.5, -0.5), Vector2(-0.85, -0.95)], [Vector2(0.5, -0.4), Vector2(0.9, -0.9)], [Vector2(0.3, 0.5), Vector2(0.55, 0.95)], [Vector2(-0.4, 0.5), Vector2(-0.75, 0.85)]]:
		cv.draw_line(p + s[0] * Vector2(w, h), p + s[1] * Vector2(w, h), splinter, 1.0)
