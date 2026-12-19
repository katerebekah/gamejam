extends Minigame
## Balance power: put every machine on a circuit without overloading one. Each
## row is a selector with positions OFF and one per circuit; a row with `parts`
## is several machines whose handles are joined by a metal bridge and move
## together. Gauges show each circuit's load against its limit as you go: a
## check on a full gauge, red with "A +2" over it. Test (the lever, or Enter)
## blinks any OFF row, or trips the breaker and names the overloaded circuit,
## or succeeds. Checked by these rules, never against a stored answer. No cost
## or wrong moves; switch positions are kept in GameState.puzzles across Back.
## Click a position, or Up/Down for a row and Left/Right for its setting
## (skipping broken contacts); H shows the next hint.
## Settings: circuits [{id, limit}], rows [{id, name, load, broken: [circuit
## ids], parts: [{name, load}] for linked machines}], prompt, hints, broken_line,
## off_line, overload_line ({circuit} is filled in), and art ids panel_art
## (256x152 at (32, 8)), gauge_art (44x30, needle pivot at (22, 26)),
## handle_art (12x12), bridge_art (12x10), contact_art and broken_art (8x8),
## lever_up_art and lever_down_art (16x24), each a placeholder when missing.

const GAUGE := Vector2(44, 30)
const PIVOT := Vector2(22, 26)
const ROW_Y := 66.0
const LINE := 15.0
const POS_X := 142.0  # The OFF contact; circuits follow every STEP px.
const STEP := 28.0
const LEVER := Rect2(266, 96, 16, 24)
const CREAM := Color(0.93, 0.89, 0.76)
const RED := Color(0.9, 0.25, 0.2)
const GREEN := Color(0.45, 0.8, 0.4)
const AMBER := Color(1.0, 0.75, 0.3)

var _circuits: Array = []
var _rows: Array = []
var _pos: Array[int] = []  # Per row: 0 OFF, k = circuit k - 1.
var _row := 0
var _needles: Array[float] = []  # Shown loads, easing to the real ones.
var _blink := 0.0
var _tripped := 0.0
var _lever_down := 0.0
var _hint := 0
var _busy := false
var _art := {}
var _canvas: Control


func begin() -> void:
	_circuits = settings.get("circuits", [])
	_rows = settings.get("rows", [])
	var saved: Array = GameState.puzzles.get(_key(), [])
	for i in _rows.size():
		_pos.append(int(saved[i]) if i < saved.size() else 0)
	for c in _circuits:
		_needles.append(0.0)
	for key in ["panel_art", "gauge_art", "handle_art", "bridge_art", "contact_art", "broken_art", "lever_up_art", "lever_down_art"]:
		_art[key] = Assets.texture(settings.get(key, ""))
	if screen:
		screen.clear_text()
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	MinigameUI.label(self, settings.get("prompt", "Connect every machine. Keep each needle at or below its limit."), Vector2(20, 0), Vector2(260, 10)).size = Vector2(260, 10)
	# Gauge readouts, row names and the column heads.
	for k in _circuits.size():
		var l := MinigameUI.label(self, "", _gauge_at(k) + Vector2(-8, GAUGE.y), Vector2(GAUGE.x + 16, 10))
		l.size = Vector2(GAUGE.x + 16, 10)
		l.name = "Reading%d" % k
	for i in _rows.size():
		var names: Array = _parts(i).map(func(p): return "%s (%d)" % [p.name, p.load])
		for j in names.size():
			var l := MinigameUI.label(self, names[j], Vector2(36, _line_y(i, j) - 5), Vector2(100, 10), HORIZONTAL_ALIGNMENT_LEFT)
			l.size = Vector2(100, 10)
		var broken: Array = _rows[i].get("broken", [])
		if not broken.is_empty():
			var l := MinigameUI.label(self, ", ".join(broken) + " broken", Vector2(_pos_x(_circuits.size()) + 8, _line_y(i, 0) - 5), Vector2(40, 10), HORIZONTAL_ALIGNMENT_LEFT)
			l.size = Vector2(40, 10)
			l.add_theme_color_override("font_color", RED)
	var heads := ["OFF"] + _circuits.map(func(c): return c.id)
	for k in heads.size():
		MinigameUI.label(self, heads[k], Vector2(_pos_x(k) - 12, ROW_Y - 14), Vector2(24, 10)).size = Vector2(24, 10)
	MinigameUI.label(self, "Test", Vector2(LEVER.position.x - 4, LEVER.end.y + 1), Vector2(24, 10)).size = Vector2(24, 10)
	if not settings.get("hints", []).is_empty():
		MinigameUI.button(self, "Hint", Vector2(258, 152), Vector2(32, 12), _show_hint).focus_mode = FOCUS_NONE
	MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP
	_refresh()


func _key() -> String:
	return "balance_power:%s" % GameState.room_id


func _gauge_at(k: int) -> Vector2:
	var span := 240.0 / _circuits.size()
	return Vector2(40 + span * k + (span - GAUGE.x) / 2.0, 11)


func _parts(i: int) -> Array:
	var r: Dictionary = _rows[i]
	return r.get("parts", [{"name": r.get("name", r.get("id", "?")), "load": r.get("load", 0)}])


func _load(i: int) -> int:
	var total := 0
	for p in _parts(i):
		total += int(p.load)
	return total


## The screen y of a row's line `j` (linked machines take a line each).
func _line_y(i: int, j: int) -> float:
	var n := 0
	for k in i:
		n += _parts(k).size()
	return ROW_Y + (n + j) * LINE


func _pos_x(p: int) -> float:
	return POS_X + p * STEP


func _circuit_index(id: String) -> int:
	for k in _circuits.size():
		if _circuits[k].id == id:
			return k
	return -1


func _broken(i: int, p: int) -> bool:
	return p > 0 and _circuits[p - 1].id in _rows[i].get("broken", [])


func _loads() -> Array[int]:
	var out: Array[int] = []
	out.resize(_circuits.size())
	for i in _rows.size():
		if _pos[i] > 0:
			out[_pos[i] - 1] += _load(i)
	return out


func _refresh() -> void:
	var loads := _loads()
	for k in _circuits.size():
		var l: Label = get_node("Reading%d" % k)
		var over: int = loads[k] - int(_circuits[k].limit)
		l.text = "%s +%d" % [_circuits[k].id, over] if over > 0 else "%s %d/%d" % [_circuits[k].id, loads[k], _circuits[k].limit]
		l.add_theme_color_override("font_color", RED if over > 0 else (GREEN if over == 0 else Color(0.9, 0.9, 0.85)))
	GameState.puzzles[_key()] = _pos.duplicate()
	_canvas.queue_redraw()


func _switch(i: int, p: int) -> void:
	if _busy or is_done():
		return
	_row = i
	if _broken(i, p):
		Audio.play_sfx("contact_dry")
		await _say([settings.get("broken_line", "That contact has snapped clean off.")])
		return
	if _pos[i] != p:
		_pos[i] = p
		Audio.play_sfx("selector_click")
	_refresh()


## Left/Right: the next working position, skipping broken contacts.
func _step(i: int, d: int) -> void:
	var p := _pos[i] + d
	while p >= 0 and p <= _circuits.size() and _broken(i, p):
		p += d
	if p >= 0 and p <= _circuits.size():
		_switch(i, p)


func _test() -> void:
	if _busy or is_done():
		return
	_lever_down = 0.6
	_refresh()
	if _pos.has(0):
		# The OFF rows blink first: the text box would cover the lower rows.
		_busy = true
		_blink = 1.5
		await get_tree().create_timer(1.5).timeout
		_busy = false
		await _say([settings.get("off_line", "Something is still switched OFF.")])
		return
	var loads := _loads()
	var over: Array = []
	for k in _circuits.size():
		if loads[k] > int(_circuits[k].limit):
			over.append(_circuits[k].id)
	if not over.is_empty():
		_tripped = 1.0
		Audio.play_sfx("breaker_trip")
		if screen:
			screen.shake()
		_busy = true
		await get_tree().create_timer(1.0).timeout
		_busy = false
		await _say([settings.get("overload_line", "The breaker kicks back. Circuit {circuit} is overloaded.").format({"circuit": " and ".join(over)})])
		return
	_busy = true
	Audio.play_sfx("panel_hum")
	await get_tree().create_timer(1.4).timeout
	finish(true)


func _show_hint() -> void:
	var hints: Array = settings.get("hints", [])
	if hints.is_empty():
		return
	await _say([hints[mini(_hint, hints.size() - 1)]])
	_hint += 1


## Shows lines in the text box; clicks pass through to advance them.
func _say(lines: Array) -> void:
	if _busy or not screen:
		return
	_busy = true
	mouse_filter = MOUSE_FILTER_IGNORE
	for line in lines:
		await screen.show_text(line, "", "")
		if is_done():
			return
	mouse_filter = MOUSE_FILTER_STOP
	_busy = false
	screen.clear_text()


func _gui_input(event: InputEvent) -> void:
	if is_done() or _busy or not event.is_action_pressed("click"):
		return
	accept_event()
	var pos: Vector2 = event.position
	if LEVER.grow(4).has_point(pos):
		_test()
		return
	for i in _rows.size():
		for j in _parts(i).size():
			if absf(pos.y - _line_y(i, j)) > LINE / 2.0:
				continue
			for p in _circuits.size() + 1:
				if absf(pos.x - _pos_x(p)) < STEP / 2.0:
					_switch(i, p)
					return


func _unhandled_input(event: InputEvent) -> void:
	if is_done() or _busy:
		return
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		finish(false)
	elif event.is_action_pressed("menu_up", true):
		_row = posmod(_row - 1, _rows.size())
		_canvas.queue_redraw()
	elif event.is_action_pressed("menu_down", true):
		_row = posmod(_row + 1, _rows.size())
		_canvas.queue_redraw()
	elif event.is_action_pressed("ui_left", true):
		_step(_row, -1)
	elif event.is_action_pressed("ui_right", true):
		_step(_row, 1)
	elif event.is_action_pressed("confirm"):
		_test()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		_show_hint()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if is_done():
		return
	var loads := _loads()
	var moving := false
	for k in _needles.size():
		var target := float(loads[k])
		if _tripped > 0.0:
			target = 0.0  # The breaker drops every needle for a moment.
		_needles[k] = move_toward(_needles[k], target, delta * 12.0)
		moving = moving or _needles[k] != target
	_blink = maxf(0.0, _blink - delta)
	_tripped = maxf(0.0, _tripped - delta)
	_lever_down = maxf(0.0, _lever_down - delta)
	if moving or _blink > 0.0 or _tripped > 0.0 or _lever_down > 0.0:
		_canvas.queue_redraw()


func _draw_all() -> void:
	var cv := _canvas
	var panel := Rect2(32, 8, 256, 152)
	cv.draw_rect(Rect2(Vector2.ZERO, MinigameUI.SCREEN), Color(0.06, 0.06, 0.07))
	if _art.panel_art:
		cv.draw_texture_rect(_art.panel_art, panel, false)
	else:
		cv.draw_rect(panel, Color(0.36, 0.38, 0.36))
		cv.draw_rect(panel, Color(0.22, 0.23, 0.22), false, 2.0)
		for c in [panel.position + Vector2(4, 4), Vector2(panel.end.x - 4, panel.position.y + 4), panel.end - Vector2(4, 4), Vector2(panel.position.x + 4, panel.end.y - 4)]:
			cv.draw_circle(c, 1.5, Color(0.6, 0.6, 0.58))
	# Gauges: the needle sweeps a half circle; the limit sits at two thirds.
	var loads := _loads()
	for k in _circuits.size():
		var at := _gauge_at(k)
		if _art.gauge_art:
			cv.draw_texture_rect(_art.gauge_art, Rect2(at, GAUGE), false)
		else:
			cv.draw_rect(Rect2(at, GAUGE), CREAM)
			cv.draw_arc(at + PIVOT, 19, -PI / 3.0, 0, 8, RED, 3.0)
			for t in 7:
				var a := PI + t * PI / 6.0
				cv.draw_line(at + PIVOT + Vector2.from_angle(a) * 17, at + PIVOT + Vector2.from_angle(a) * 20, Color(0.2, 0.2, 0.2))
		var limit := float(_circuits[k].limit)
		var a := PI + clampf(_needles[k] / (limit * 1.5), 0.0, 1.0) * PI
		cv.draw_line(at + PIVOT, at + PIVOT + Vector2.from_angle(a) * 18, Color(0.1, 0.1, 0.1), 1.0)
		cv.draw_circle(at + PIVOT, 1.5, Color(0.1, 0.1, 0.1))
		if loads[k] == int(limit) and _tripped == 0.0:
			_draw_check(at + Vector2(GAUGE.x - 9, 3))
	# The selected row, then each row's contacts and handle.
	var first := _line_y(_row, 0)
	var last := _line_y(_row, _parts(_row).size() - 1)
	cv.draw_rect(Rect2(34, first - 7, 222, last - first + 14), Color(1, 0.8, 0.4, 0.12))
	cv.draw_rect(Rect2(34, first - 7, 222, last - first + 14), Color(1, 0.8, 0.4, 0.5), false, 1.0)
	for i in _rows.size():
		var off := _pos[i] == 0 and _blink > 0.0 and fmod(_blink, 0.5) < 0.25
		for j in _parts(i).size():
			var y := _line_y(i, j)
			cv.draw_line(Vector2(_pos_x(0), y), Vector2(_pos_x(_circuits.size()), y), Color(0.15, 0.15, 0.15), 2.0)
			for p in _circuits.size() + 1:
				var r := Rect2(Vector2(_pos_x(p), y) - Vector2(4, 4), Vector2(8, 8))
				if _broken(i, p):
					if _art.broken_art:
						cv.draw_texture_rect(_art.broken_art, r, false)
					else:
						cv.draw_rect(r.grow(-2), Color(0.5, 0.4, 0.2))
						cv.draw_line(r.position, r.end, RED, 1.0)
						cv.draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), RED, 1.0)
				elif _art.contact_art:
					cv.draw_texture_rect(_art.contact_art, r, false)
				else:
					cv.draw_rect(r, Color(0.8, 0.62, 0.28))
			var h := Rect2(Vector2(_pos_x(_pos[i]), y) - Vector2(6, 6), Vector2(12, 12))
			if _art.handle_art:
				cv.draw_texture_rect(_art.handle_art, h, false, Color(1, 0.4, 0.3) if off else Color.WHITE)
			else:
				cv.draw_rect(h, RED if off else Color(0.08, 0.08, 0.08))
				cv.draw_rect(h.grow(-3), Color(0.3, 0.3, 0.3))
		# Linked machines: a metal bridge between their handles.
		for j in _parts(i).size() - 1:
			var b := Rect2(Vector2(_pos_x(_pos[i]) - 6, _line_y(i, j) + 5), Vector2(12, LINE - 10))
			if _art.bridge_art:
				cv.draw_texture_rect(_art.bridge_art, Rect2(b.position, Vector2(12, 10)), false)
			else:
				cv.draw_rect(b, Color(0.7, 0.72, 0.75))
	# The test lever.
	var down := _lever_down > 0.0
	var lever: Texture2D = _art.lever_down_art if down else _art.lever_up_art
	if lever:
		cv.draw_texture_rect(lever, LEVER, false)
	else:
		cv.draw_rect(LEVER, Color(0.2, 0.2, 0.2))
		var knob := LEVER.position + Vector2(8, 19 if down else 5)
		cv.draw_line(LEVER.get_center(), knob, Color(0.7, 0.7, 0.7), 2.0)
		cv.draw_circle(knob, 3.0, RED)
	if _tripped > 0.0:
		cv.draw_rect(Rect2(Vector2.ZERO, MinigameUI.SCREEN), Color(1, 0.9, 0.6, _tripped * 0.25))


func _draw_check(at: Vector2) -> void:
	_canvas.draw_polyline(PackedVector2Array([at + Vector2(0, 3), at + Vector2(2, 6), at + Vector2(7, 0)]), Color(0.2, 0.6, 0.25), 1.5)
