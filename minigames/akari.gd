extends Minigame
## Akari: a scale model of the library. Place lamps on floor tiles; light
## shines along rows and columns until a bookcase or the edge. Succeeds once
## every floor tile is lit, every numbered bookcase has exactly that many lamps
## beside it, and no two lamps shine on each other. Checked by these rules,
## never against a stored answer. No wrong moves, cost or timer.
## Settings: board (row strings: "." floor, "#" blank bookcase, "0"-"4"
## numbered bookcase), rules (the text inside the lid; omit or "" to hide the
## lid), card (a line or lines the "Read the card" button shows in the text box,
## as often as the player likes), lamps (optional count: a "Lamps to set: N"
## tag counts down as lamps are placed), hints (lines shown in
## order from the Hint button; the last repeats), speaker (who says the hints,
## "" for the narrator), prompt (the line above the board), and art ids, each
## drawn as a placeholder when missing: frame_art (the base and board frame,
## the board plus 6 px on every side: 102 x 102 for 5 x 5), and TILE x TILE
## sprites tile_art (a floor tile), lit_art (light over a floor tile),
## case_art (a bookcase), plate_art (an id prefix: the brass plate for number n
## is plate_art + n, such as "akari_plate_2"), lamp_art, cross_art (the pencil
## cross), conflict_art (the broken halo on a lamp that sees another), and
## check_art (on a numbered bookcase whose quota is met).
## Click a floor tile, or move with the arrows and press Enter, to place or
## remove a lamp. Mark mode or X toggles a pencil cross. C reads the card, H
## shows a hint. Undo (Backspace),
## Reset, Back. Back keeps the arrangement for the next visit, in
## GameState.puzzles, which a New Game clears.

const TILE := 18.0
const ORIGIN := Vector2(116, 20)
const DIRS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const PARQUET := Color(0.5, 0.33, 0.19)
const WOOD := Color(0.22, 0.13, 0.07)
const BRASS := Color(0.85, 0.66, 0.3)
const AMBER := Color(1.0, 0.75, 0.3)
const ALARM := Color(0.95, 0.3, 0.2)
const HOLD := 1.0

var _rows: Array = []
var _size := Vector2i.ZERO
var _lamps: Dictionary = {}  # Vector2i -> true
var _marks: Dictionary = {}  # Vector2i -> true
var _undo: Array = []
var _cursor := Vector2i.ZERO
var _mark_mode := false
var _hint := 0
var _counter: Label
var _busy := false
var _canvas: Control
var _mark_button: Button
var _art: Dictionary = {}


func begin() -> void:
	_parse(settings.get("board", []))
	for key in ["frame_art", "tile_art", "lit_art", "lamp_art", "case_art", "cross_art", "conflict_art", "check_art"]:
		_art[key] = Assets.texture(settings.get(key, ""))
	for n in 5:
		_art["plate_%d" % n] = Assets.texture(settings.get("plate_art", "") + str(n)) if settings.has("plate_art") else null
	var saved: Dictionary = GameState.puzzles.get(_key(), {})
	for c in saved.get("lamps", []):
		_lamps[c] = true
	for c in saved.get("marks", []):
		_marks[c] = true
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	MinigameUI.label(self, settings.get("prompt", "Light every aisle."), Vector2(40, 2), Vector2(240, 10))
	if _has_lid():
		var lid := MinigameUI.label(self, settings.rules, Vector2(10, 20), Vector2(96, 96), HORIZONTAL_ALIGNMENT_LEFT)
		lid.add_theme_color_override("font_color", Color(0.25, 0.17, 0.08))
		lid.size = Vector2(96, 96)  # Again, now that it has the screen's font.
	var x := ORIGIN.x + _size.x * TILE + 12
	var buttons: Array[Button] = [
		MinigameUI.button(self, "Mark (X)", Vector2(x, 20), Vector2(56, 12), _toggle_mark_mode),
		MinigameUI.button(self, "Undo", Vector2(x, 36), Vector2(56, 12), _undo_move),
		MinigameUI.button(self, "Reset", Vector2(x, 52), Vector2(56, 12), _reset),
	]
	var y := 68.0
	if not _card().is_empty():
		buttons.append(MinigameUI.button(self, "Read the card", Vector2(x, y), Vector2(72, 12), _read_card))
		y += 16
	if not settings.get("hints", []).is_empty():
		buttons.append(MinigameUI.button(self, "Hint", Vector2(x, y), Vector2(56, 12), _show_hint))
		y += 16
	if settings.has("lamps"):
		_counter = MinigameUI.label(self, "", Vector2(x, y + 4), Vector2(80, 10), HORIZONTAL_ALIGNMENT_LEFT)
		_counter.add_theme_color_override("font_color", AMBER)
	buttons.append(MinigameUI.back_button(self))
	for b in buttons:
		b.focus_mode = FOCUS_NONE
	_mark_button = buttons[0]
	_cursor = _first_floor()
	_refresh()


func _parse(board: Array) -> void:
	_rows = board
	_size = Vector2i(0, board.size())
	for row in board:
		_size.x = maxi(_size.x, row.length())


func _key() -> String:
	return "akari:" + GameState.room_id + ":" + "/".join(_rows)


func _cell(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.y >= _size.y or c.x >= _rows[c.y].length():
		return ""
	return _rows[c.y][c.x]


func _is_floor(c: Vector2i) -> bool:
	return _cell(c) == "."


func _first_floor() -> Vector2i:
	for y in _size.y:
		for x in _size.x:
			if _is_floor(Vector2i(x, y)):
				return Vector2i(x, y)
	return Vector2i.ZERO


## Floor tiles a lamp at `c` shines on, not counting `c` itself.
func _beam(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRS:
		var p := c + d
		while _is_floor(p):
			out.append(p)
			p += d
	return out


func _lit() -> Dictionary:
	var lit := {}
	for lamp in _lamps:
		lit[lamp] = true
		for p in _beam(lamp):
			lit[p] = true
	return lit


## Pairs of lamps that shine on each other.
func _conflicts() -> Array:
	var pairs := []
	for lamp in _lamps:
		for p in _beam(lamp):
			if _lamps.has(p) and (lamp.y < p.y or (lamp.y == p.y and lamp.x < p.x)):
				pairs.append([lamp, p])
	return pairs


## Lamps beside the bookcase at `c`, minus its number.
func _quota_gap(c: Vector2i) -> int:
	var n := 0
	for d in DIRS:
		if _lamps.has(c + d):
			n += 1
	return n - int(_cell(c))


func _solved() -> bool:
	var lit := _lit()
	for y in _size.y:
		for x in _size.x:
			var c := Vector2i(x, y)
			if _is_floor(c) and not lit.has(c):
				return false
			if _cell(c).is_valid_int() and _quota_gap(c) != 0:
				return false
	return _conflicts().is_empty()


func _tile_rect(c: Vector2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(c) * TILE, Vector2(TILE, TILE))


func _draw_all() -> void:
	var cv := _canvas
	# The lid, with the rules inside.
	if _has_lid():
		cv.draw_rect(Rect2(6, 16, 104, 102), Color(0.36, 0.22, 0.12))
		cv.draw_rect(Rect2(8, 18, 100, 98), Color(0.9, 0.84, 0.7))
	var board := Rect2(ORIGIN, Vector2(_size) * TILE)
	if _art.frame_art:
		cv.draw_texture_rect(_art.frame_art, board.grow(6), false)
	else:
		cv.draw_rect(board.grow(6), Color(0.16, 0.09, 0.05))
		cv.draw_rect(board.grow(6), Color(0.35, 0.22, 0.12), false, 1.0)
	var lit := _lit()
	var font := get_theme_default_font()
	for y in _size.y:
		for x in _size.x:
			var c := Vector2i(x, y)
			var r := _tile_rect(c)
			var kind := _cell(c)
			if kind == ".":
				if _art.tile_art:
					cv.draw_texture_rect(_art.tile_art, r, false)
				else:
					cv.draw_rect(r, PARQUET)
					cv.draw_line(r.position + Vector2(0, 9), r.position + Vector2(18, 9), Color(0, 0, 0, 0.2))
					cv.draw_rect(r, Color(0, 0, 0, 0.35), false, 1.0)
				if lit.has(c):
					if _art.lit_art:
						cv.draw_texture_rect(_art.lit_art, r, false)
					else:
						cv.draw_rect(r, Color(AMBER, 0.45))
				if _marks.has(c) and not _lamps.has(c) and _art.cross_art:
					cv.draw_texture_rect(_art.cross_art, r, false)
				elif _marks.has(c) and not _lamps.has(c):
					cv.draw_line(r.position + Vector2(6, 6), r.end - Vector2(6, 6), Color(0.15, 0.15, 0.18, 0.8))
					cv.draw_line(Vector2(r.end.x - 6, r.position.y + 6), Vector2(r.position.x + 6, r.end.y - 6), Color(0.15, 0.15, 0.18, 0.8))
			elif not kind.is_empty():
				if _art.case_art:
					cv.draw_texture_rect(_art.case_art, r, false)
				else:
					cv.draw_rect(r, WOOD)
					for k in 3:
						cv.draw_line(r.position + Vector2(2, 5 + k * 5), r.position + Vector2(16, 5 + k * 5), Color(0.4, 0.25, 0.12))
				if kind.is_valid_int():
					var plate := Rect2(r.position + Vector2(4, 4), Vector2(10, 10))
					var plate_tex: Texture2D = _art.get("plate_" + kind)
					if plate_tex:
						cv.draw_texture_rect(plate_tex, r, false)
					else:
						cv.draw_rect(plate, BRASS)
						cv.draw_string(font, plate.position + Vector2(0, 8), kind, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, 8, Color(0.2, 0.12, 0.05))
					var gap := _quota_gap(c)
					if gap == 0 and _art.check_art:
						cv.draw_texture_rect(_art.check_art, r, false)
					elif gap == 0:
						cv.draw_polyline(PackedVector2Array([r.end + Vector2(-6, -4), r.end + Vector2(-4, -2), r.end + Vector2(0, -7)]), BRASS, 1.5)
					elif gap > 0:
						# Bottom right, where the check goes, on a dark tag so it reads.
						var tag := Rect2(r.end - Vector2(8, 11), Vector2(7, 10))
						cv.draw_rect(tag, Color(0.08, 0.04, 0.03))
						cv.draw_rect(tag, ALARM, false, 1.0)
						cv.draw_string(font, tag.position + Vector2(0, 8), "!", HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 8, ALARM)
	# Lamps facing each other: the line between them, and a broken halo on each.
	var clashing := {}
	for pair in _conflicts():
		cv.draw_line(_tile_rect(pair[0]).get_center(), _tile_rect(pair[1]).get_center(), Color(ALARM, 0.8), 1.0)
		clashing[pair[0]] = true
		clashing[pair[1]] = true
	for lamp in _lamps:
		var r := _tile_rect(lamp)
		var mid := r.get_center()
		if _art.lamp_art:
			cv.draw_texture_rect(_art.lamp_art, r, false)
		else:
			cv.draw_circle(mid, 7.0, Color(AMBER, 0.35))
			cv.draw_rect(Rect2(mid + Vector2(-1, -1), Vector2(2, 6)), BRASS)
			cv.draw_colored_polygon(PackedVector2Array([mid + Vector2(-5, 0), mid + Vector2(5, 0), mid + Vector2(2, -5), mid + Vector2(-2, -5)]), Color(0.2, 0.55, 0.3))
		if clashing.has(lamp) and _art.conflict_art:
			cv.draw_texture_rect(_art.conflict_art, r, false)
		elif clashing.has(lamp):
			for k in 6:
				var a := k * TAU / 6.0
				cv.draw_arc(mid, 8.0, a, a + TAU / 12.0, 4, ALARM, 1.5)
	cv.draw_rect(_tile_rect(_cursor).grow(-0.5), Color(1.0, 0.9, 0.6), false, 1.0)


func _refresh() -> void:
	_mark_button.text = "Marking" if _mark_mode else "Mark (X)"
	if _counter:
		var left := int(settings.lamps) - _lamps.size()
		_counter.text = "Lamps to set: %d" % left if left >= 0 else "Lamps to set: 0 (%d too many)" % -left
	GameState.puzzles[_key()] = {"lamps": _lamps.keys(), "marks": _marks.keys()}
	_canvas.queue_redraw()
	if _solved() and not _busy:
		_busy = true
		Audio.play_sfx("lock_click")
		await get_tree().create_timer(HOLD).timeout
		finish(true)


func _push_undo() -> void:
	_undo.append([_lamps.duplicate(), _marks.duplicate()])


func _toggle_lamp(c: Vector2i) -> void:
	if not _is_floor(c):
		return
	_push_undo()
	if _lamps.has(c):
		_lamps.erase(c)
	else:
		_lamps[c] = true
		_marks.erase(c)  # A lamp replaces the cross.
	_refresh()


func _toggle_mark(c: Vector2i) -> void:
	if not _is_floor(c) or _lamps.has(c):
		return
	_push_undo()
	if _marks.has(c):
		_marks.erase(c)
	else:
		_marks[c] = true
	_refresh()


func _toggle_mark_mode() -> void:
	_mark_mode = not _mark_mode
	_refresh()


func _undo_move() -> void:
	if _busy or _undo.is_empty():
		return
	var last: Array = _undo.pop_back()
	_lamps = last[0]
	_marks = last[1]
	_refresh()


func _reset() -> void:
	if _busy or (_lamps.is_empty() and _marks.is_empty()):
		return
	_push_undo()
	_lamps.clear()
	_marks.clear()
	_refresh()


func _has_lid() -> bool:
	return not str(settings.get("rules", "")).is_empty()


func _card() -> Array:
	var card = settings.get("card", [])
	return card if card is Array else ([card] if not str(card).is_empty() else [])


## Shows the card's lines in the text box; it can be reread any time.
func _read_card() -> void:
	if _busy or not screen:
		return
	_busy = true
	mouse_filter = MOUSE_FILTER_IGNORE
	for line in _card():
		await screen.show_text(line, "", "")
		if is_done():
			return
	mouse_filter = MOUSE_FILTER_STOP
	_busy = false
	screen.clear_text()


func _show_hint() -> void:
	var hints: Array = settings.get("hints", [])
	if _busy or hints.is_empty() or not screen:
		return
	_busy = true
	mouse_filter = MOUSE_FILTER_IGNORE
	var speaker: String = settings.get("speaker", "")
	await screen.show_text(hints[mini(_hint, hints.size() - 1)], speaker, Content.portrait(speaker) if not speaker.is_empty() else "")
	_hint += 1
	mouse_filter = MOUSE_FILTER_STOP
	_busy = false
	if not is_done():
		screen.clear_text()


func _gui_input(event: InputEvent) -> void:
	if is_done() or _busy or not event.is_action_pressed("click"):
		return
	var p: Vector2 = (event.position - ORIGIN) / TILE
	var c := Vector2i(floori(p.x), floori(p.y))
	if _cell(c).is_empty():
		return
	accept_event()
	_cursor = c
	if _mark_mode:
		_toggle_mark(c)
	else:
		_toggle_lamp(c)
	_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if is_done():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
		return
	if _busy:
		return
	var move := Vector2i.ZERO
	if event.is_action_pressed("ui_left", true):
		move = Vector2i.LEFT
	elif event.is_action_pressed("ui_right", true):
		move = Vector2i.RIGHT
	elif event.is_action_pressed("menu_up", true):
		move = Vector2i.UP
	elif event.is_action_pressed("menu_down", true):
		move = Vector2i.DOWN
	if move != Vector2i.ZERO:
		_cursor = (_cursor + move).clamp(Vector2i.ZERO, _size - Vector2i.ONE)
		_canvas.queue_redraw()
	elif event.is_action_pressed("confirm"):
		if _mark_mode:
			_toggle_mark(_cursor)
		else:
			_toggle_lamp(_cursor)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X:
		_toggle_mark(_cursor)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_BACKSPACE:
		_undo_move()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C and not _card().is_empty():
		_read_card()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		_show_hint()
	else:
		return
	get_viewport().set_input_as_handled()
