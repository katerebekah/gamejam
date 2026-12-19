extends Minigame
## Place items: put each item from a rack into its tray. Select an item (click
## it, or arrows and Enter), then a tray or an empty rack hole; an occupied
## place swaps. The focused item's name shows under the rack. Once every tray
## is full, "Close the lid" checks the arrangement against `answer`: right
## succeeds with the lid latched; wrong springs the lid back with `wrong_line`
## and keeps every placement. The field notes show in the text box, one per box,
## at any time (click the card, the Notes button, or N); H or the Hint button shows `hint`. No timer, cost or wrong
## moves. Back and Escape go one level at a time: out of the notes or hint
## (placements kept), then Escape cancels a selection, then backs out to the room. Places
## are kept in GameState.puzzles across Back.
## Settings: items [{id, name, art}] (rack order), answer (item id per tray,
## row-major), trays [[x, y, w, h]] (default a `grid` [cols, rows] layout),
## rack [[x, y]] hole centres, notes (lines), notes_rect [x, y, w, h] (the
## card), hint (optional), wrong_line, title, prompt, background and lid (art
## ids), each drawn as a placeholder when missing.

const ITEM := Vector2(32, 32)
const HOLE := 9.0
const VELVET := Color(0.2, 0.32, 0.22)
const GOLD := Color(1.0, 0.82, 0.4)

var _items: Array = []  # [{id, name, art (Texture2D or null)}]
var _trays: Array[Rect2] = []
var _rack: Array[Vector2] = []
var _place := {}  # item id -> slot: trays first, then rack holes.
var _sel := ""
var _focus := 0  # A slot, or a button after them.
var _buttons: Array[Button] = []
var _lid_button: Button
var _lid := 0.0  # 1 while the lid shows closed.
var _dip := {}  # slot -> seconds left of the velvet's dip.
var _busy := false
var _reading := 0  # Counts each read of the notes or hint, so Back can stop one.
var _placed := [-1, 0]  # The slot last filled and when (msec), so a double click there doesn't pick it back up.
var _kbd := false
var _bg: Texture2D
var _lid_art: Texture2D
var _canvas: Control
var _name_label: Label


func begin() -> void:
	for it in settings.get("items", []):
		_items.append({"id": it.id, "name": it.get("name", it.id), "art": Assets.texture(it.get("art", ""))})
	var grid: Array = settings.get("grid", [3, 2])
	for r in settings.get("trays", []):
		_trays.append(Rect2(r[0], r[1], r[2], r[3]))
	if _trays.is_empty():
		for y in grid[1]:
			for x in grid[0]:
				_trays.append(Rect2(88 + x * 49, 33 + y * 43, 46, 42))
	for p in settings.get("rack", []):
		_rack.append(Vector2(p[0], p[1]))
	while _rack.size() < _items.size():
		_rack.append(Vector2(96 + _rack.size() * 25.6, 152))
	var saved: Dictionary = GameState.puzzles.get(_key(), {})
	for i in _items.size():
		_place[_items[i].id] = int(saved.get(_items[i].id, _trays.size() + i))
	_bg = Assets.texture(settings.get("background", ""))
	_lid_art = Assets.texture(settings.get("lid", ""))
	if screen:
		screen.clear_text()  # The whole close-up is the play area.
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	# Each sized again once on screen, as the screen's font is smaller than the default.
	MinigameUI.label(self, settings.get("title", ""), Vector2(24, 3), Vector2(260, 10)).size = Vector2(260, 10)
	MinigameUI.label(self, settings.get("prompt", "Put each item in its place."), Vector2(24, 14), Vector2(260, 10)).size = Vector2(260, 10)
	_name_label = MinigameUI.label(self, "", Vector2(80, 164), Vector2(160, 10))
	_name_label.size = Vector2(160, 10)
	_name_label.add_theme_color_override("font_color", GOLD)
	_add_button("Notes", _read_notes)
	if not str(settings.get("hint", "")).is_empty():
		_add_button("Hint", _show_hint)
	_lid_button = _add_button("Close the lid", _close_lid)
	# Back goes one level at a time: out of the notes or hint, then out of the case.
	var back := MinigameUI.button(self, "Back", Vector2(MinigameUI.SCREEN.x - 34, 2), Vector2(32, 12), _back)
	back.focus_mode = FOCUS_NONE
	mouse_filter = MOUSE_FILTER_STOP
	_refresh()


func _add_button(text: String, action: Callable) -> Button:
	var b := MinigameUI.button(self, text, Vector2(246, 40 + _buttons.size() * 18), Vector2(68, 14), action)
	b.focus_mode = FOCUS_NONE  # Keys move the focus drawn on the cabinet instead.
	_buttons.append(b)
	return b


func _key() -> String:
	return "place_items:%s" % GameState.room_id


func _slots() -> int:
	return _trays.size() + _rack.size()


func _center(slot: int) -> Vector2:
	return _trays[slot].get_center() if slot < _trays.size() else _rack[slot - _trays.size()]


func _item_in(slot: int) -> String:
	for id in _place:
		if _place[id] == slot:
			return id
	return ""


func _full() -> bool:
	for t in _trays.size():
		if _item_in(t).is_empty():
			return false
	return true


func _item(id: String) -> Dictionary:
	for it in _items:
		if it.id == id:
			return it
	return {}


func _refresh() -> void:
	_lid_button.visible = _full()
	if _focus >= _slots() + _buttons.size() or (_focus == _slots() + _buttons.find(_lid_button) and not _lid_button.visible):
		_focus = 0
	var shown := _item_in(_focus) if _focus < _slots() else ""
	if shown.is_empty() and not _sel.is_empty():
		shown = _sel
	_name_label.text = _item(shown).get("name", "") if not shown.is_empty() else ""
	_canvas.queue_redraw()


## Picks a slot: selects its item, or puts the selected item there.
func _pick(slot: int) -> void:
	_focus = slot
	var here := _item_in(slot)
	if _sel.is_empty():
		_sel = here
	elif _place[_sel] == slot:
		_sel = ""
	else:
		if not here.is_empty():
			_place[here] = _place[_sel]  # Swap.
			_dip[_place[here]] = 0.2
		_place[_sel] = slot
		_dip[slot] = 0.2
		_sel = ""
		_placed = [slot, Time.get_ticks_msec()]
		Audio.play_sfx("specimen_tick")
		var save := {}
		for id in _place:
			save[id] = _place[id]
		GameState.puzzles[_key()] = save
	_refresh()


func _slot_at(pos: Vector2) -> int:
	for t in _trays.size():
		if _trays[t].has_point(pos):
			return t
	for r in _rack.size():
		if pos.distance_to(_rack[r]) < HOLE + 4:
			return _trays.size() + r
	return -1


func _notes_rect() -> Rect2:
	var r: Array = settings.get("notes_rect", [8, 55, 55, 66])
	return Rect2(r[0], r[1], r[2], r[3])


func _gui_input(event: InputEvent) -> void:
	if is_done() or _busy:
		return
	if event is InputEventMouseMotion:
		var s := _slot_at(event.position)
		_kbd = false
		if s >= 0 and s != _focus:
			_focus = s
			_refresh()
	elif event.is_action_pressed("click"):
		accept_event()
		var s := _slot_at(event.position)
		if s == _placed[0] and Time.get_ticks_msec() - _placed[1] < 400:
			return  # The second press of a double click (or doubled touch) on the slot just filled.
		if s >= 0:
			_pick(s)
		elif _notes_rect().has_point(event.position):
			_read_notes()


func _unhandled_input(event: InputEvent) -> void:
	if is_done():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _busy and not _sel.is_empty():
			_sel = ""
			_refresh()
		else:
			_back()
		return
	if _busy:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N:
		get_viewport().set_input_as_handled()
		_read_notes()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H and settings.has("hint"):
		get_viewport().set_input_as_handled()
		_show_hint()
		return
	if event.is_action_pressed("confirm"):
		get_viewport().set_input_as_handled()
		_kbd = true
		if _focus < _slots():
			_pick(_focus)
		else:
			_buttons[_focus - _slots()].pressed.emit()
		return
	var dirs := {"ui_left": Vector2.LEFT, "ui_right": Vector2.RIGHT, "ui_up": Vector2.UP, "ui_down": Vector2.DOWN}
	for action in dirs:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			_kbd = true
			_move_focus(dirs[action])
			return


## Moves the focus to the nearest slot or button in direction `d`.
func _move_focus(d: Vector2) -> void:
	var from := _focus_pos(_focus)
	var best := -1
	var best_score := INF
	for i in _slots() + _buttons.size():
		if i == _focus or (i >= _slots() and not _buttons[i - _slots()].visible):
			continue
		var v := _focus_pos(i) - from
		var along := v.dot(d)
		if along <= 1.0:
			continue
		var score := along + absf(v.cross(d)) * 2.0
		if score < best_score:
			best_score = score
			best = i
	if best >= 0:
		_focus = best
		_refresh()


func _focus_pos(i: int) -> Vector2:
	if i < _slots():
		return _center(i)
	var b := _buttons[i - _slots()]
	return b.position + b.size / 2.0


## Shows the field notes in the text box, one per box; placements stay put.
func _read_notes() -> void:
	var lines: Array = settings.get("notes", [])
	await _say(range(lines.size()).map(func(k): return "%d. %s" % [k + 1, lines[k]]))


## Back or Esc: from the notes or hint, back to the case as it was; from the
## case, back to the room.
func _back() -> void:
	if is_done():
		return
	if not _busy:
		finish(false)
		return
	_reading += 1  # The lines still showing stop at once.
	_busy = false
	mouse_filter = MOUSE_FILTER_STOP
	screen.cancel_text()
	_refresh()


## Shows lines in the text box. Clicks pass through to the screen meanwhile, so
## they advance the text.
func _say(lines: Array) -> void:
	if _busy or not screen:
		return
	_busy = true
	_reading += 1
	var reading := _reading
	mouse_filter = MOUSE_FILTER_IGNORE
	for line in lines:
		await screen.show_text(line, "", "")
		if is_done() or reading != _reading:
			return
	mouse_filter = MOUSE_FILTER_STOP
	_busy = false
	screen.clear_text()


func _show_hint() -> void:
	await _say([settings.hint])


func _close_lid() -> void:
	if _busy or not _full():
		return
	_busy = true
	_sel = ""
	var answer: Array = settings.get("answer", [])
	var right := true
	for t in _trays.size():
		if t >= answer.size() or _item_in(t) != answer[t]:
			right = false
	_lid = 1.0
	_refresh()
	if right:
		Audio.play_sfx("lid_latch")
		await get_tree().create_timer(1.2).timeout
		finish(true)
		return
	Audio.play_sfx("lid_spring")
	await get_tree().create_timer(0.35).timeout
	create_tween().tween_property(self, "_lid", 0.0, 0.25)
	_busy = false
	await _say([settings.get("wrong_line", "The lid won't close.")])


func _process(delta: float) -> void:
	for s in _dip.keys():
		_dip[s] -= delta
		if _dip[s] <= 0.0:
			_dip.erase(s)
	if not _dip.is_empty() or _lid > 0.0 or not _sel.is_empty():
		_canvas.queue_redraw()


func _draw_all() -> void:
	var cv := _canvas
	if _bg:
		cv.draw_texture_rect(_bg, Rect2(Vector2.ZERO, MinigameUI.SCREEN), false)
	else:
		cv.draw_rect(Rect2(Vector2.ZERO, MinigameUI.SCREEN), Color(0.12, 0.08, 0.05))
		var case := Rect2(_trays[0].position - Vector2(6, 6), _trays[-1].end - _trays[0].position + Vector2(12, 12))
		cv.draw_rect(case, Color(0.4, 0.26, 0.14))
		for t in _trays:
			cv.draw_rect(t, VELVET)
			cv.draw_circle(t.get_center(), 1.5, Color(0.8, 0.65, 0.3))
		for r in _rack:
			cv.draw_circle(r, HOLE, Color(0.06, 0.04, 0.03))
		var n := _notes_rect()
		cv.draw_rect(n, Color(0.88, 0.84, 0.72))
		for k in 6:
			cv.draw_line(n.position + Vector2(5, 10 + k * 9), n.position + Vector2(n.size.x - 5, 10 + k * 9), Color(0.5, 0.45, 0.4))
	# The focus: a gold frame on a tray or rack hole, or under a button.
	if _focus < _slots():
		if _focus < _trays.size():
			cv.draw_rect(_trays[_focus].grow(1), GOLD, false, 1.0)
		else:
			cv.draw_arc(_center(_focus), HOLE + 3, 0, TAU, 20, GOLD, 1.0)
	else:
		var b := _buttons[_focus - _slots()]
		cv.draw_rect(Rect2(b.position - Vector2(1, 1), b.size + Vector2(2, 2)), GOLD, false, 1.0)
	for it in _items:
		var slot: int = _place[it.id]
		var at := _center(slot) + Vector2(0, 1 if _dip.has(slot) else 0)
		if it.id == _sel:
			at += Vector2(0, -3 + sin(Time.get_ticks_msec() / 150.0))  # Lifted.
		var r := Rect2(at - ITEM / 2.0, ITEM)
		if it.art:
			cv.draw_texture_rect(it.art, r, false)
		else:
			cv.draw_circle(at, 10.0, Color.from_hsv(float(_items.find(it)) / _items.size(), 0.45, 0.85))
			cv.draw_string(ThemeDB.fallback_font, at + Vector2(-8, 3), it.id.substr(0, 4), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.1, 0.1, 0.1))
		if it.id == _sel:
			cv.draw_rect(r.grow(1), Color(1, 1, 1, 0.8), false, 1.0)
	if _lid > 0.0:
		var c := Color(1, 1, 1, _lid)
		if _lid_art:
			cv.draw_texture_rect(_lid_art, Rect2(Vector2.ZERO, MinigameUI.SCREEN), false, c)
		else:
			var case := Rect2(_trays[0].position - Vector2(6, 6), _trays[-1].end - _trays[0].position + Vector2(12, 12))
			cv.draw_rect(case, Color(0.7, 0.85, 0.9, 0.25 * _lid))
			cv.draw_rect(case, Color(0.8, 0.65, 0.3, _lid), false, 2.0)
