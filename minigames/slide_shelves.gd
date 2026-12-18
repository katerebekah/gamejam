extends Minigame
## Slide shelves: a top-down plan of compact shelving on rails. Select a bank
## or the cart (click it, or press its number), then move it one cell along its
## track (arrow keys, the direction buttons, or click the free cell next to it).
## Walls and other pieces block it. When open floor joins `start` to `exit`,
## light traces the walkway back to the entrance and the minigame succeeds.
## Undo and Reset; no move limit and no wrong moves.
## Settings: grid [w, h], walls [[x, y], ...], start [x, y], exit [x, y],
## pieces [{id, kind: "shelf" or "cart", cells: [[x, y], ...], axis: "x" or "y",
## locked_until: a flag that must be set before it moves}], prompt,
## locked_line (shown when a locked piece is picked), wrong_cost (unused).

const CELL := 14.0
const BOARD_TOP := 16.0
const AMBER := Color(1.0, 0.8, 0.45)
const FLOOR := Color(0.16, 0.15, 0.14)
const WALL := Color(0.05, 0.05, 0.06)
const STEEL := Color(0.45, 0.5, 0.56)
const CART := Color(0.55, 0.36, 0.2)

var _w := 8
var _h := 6
var _walls := {}
var _start := Vector2i.ZERO
var _exit := Vector2i.ZERO
## Each piece: {id, kind, cells: Array[Vector2i], axis, locked_until}.
var _pieces: Array[Dictionary] = []
## Current offset of each piece from its starting cells.
var _offsets: Array[Vector2i] = []
var _history: Array = []
var _selected := -1
var _origin := Vector2.ZERO
var _board: Control
var _status: Label
var _dir_buttons: Array[Button] = []
var _trace: Array[Vector2i] = []
var _tracing := false


func begin() -> void:
	var g: Array = settings.get("grid", [8, 6])
	_w = int(g[0])
	_h = int(g[1])
	for c in settings.get("walls", []):
		_walls[Vector2i(c[0], c[1])] = true
	_start = _cell(settings.get("start", [0, 0]))
	_exit = _cell(settings.get("exit", [_w - 1, 0]))
	for p in settings.get("pieces", []):
		var cells: Array[Vector2i] = []
		for c in p.get("cells", []):
			cells.append(_cell(c))
		_pieces.append({"id": p.get("id", ""), "kind": p.get("kind", "shelf"), "cells": cells, "axis": p.get("axis", "x"), "locked_until": p.get("locked_until", "")})
		_offsets.append(Vector2i.ZERO)
	_origin = Vector2(roundf((MinigameUI.SCREEN.x - _w * CELL) / 2.0), BOARD_TOP)
	_board = Control.new()
	_board.position = _origin
	_board.size = Vector2(_w, _h) * CELL
	_board.mouse_filter = MOUSE_FILTER_STOP
	_board.gui_input.connect(_board_input)
	_board.draw.connect(_draw_board)
	add_child(_board)
	MinigameUI.label(self, settings.get("prompt", "Clear a walkway to the door."), Vector2(40, 2), Vector2(240, 10))
	_status = MinigameUI.label(self, "", Vector2(4, 104), Vector2(90, 12), HORIZONTAL_ALIGNMENT_LEFT)
	var bx := _origin.x + _w * CELL + 6
	for d in [[Vector2i.UP, "Up"], [Vector2i.LEFT, "Left"], [Vector2i.RIGHT, "Right"], [Vector2i.DOWN, "Down"]]:
		var b := MinigameUI.button(self, d[1], Vector2(bx, 30 + _dir_buttons.size() * 18), Vector2(36, 16), _move_selected.bind(d[0]))
		b.focus_mode = FOCUS_NONE
		_dir_buttons.append(b)
	for b in [MinigameUI.button(self, "Undo", Vector2(_origin.x, 104), Vector2(36, 14), _undo), MinigameUI.button(self, "Reset", Vector2(_origin.x + 40, 104), Vector2(40, 14), _reset)]:
		b.focus_mode = FOCUS_NONE
	MinigameUI.back_button(self)
	_refresh()


func _cell(c: Array) -> Vector2i:
	return Vector2i(int(c[0]), int(c[1]))


func _cells_of(i: int) -> Array[Vector2i]:
	return _cells_at(i, _offsets[i])


func _cells_at(i: int, offset: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in _pieces[i].cells:
		out.append(c + offset)
	return out


func _occupied(skip := -1) -> Dictionary:
	var out := _walls.duplicate()
	for i in _pieces.size():
		if i != skip:
			for c in _cells_of(i):
				out[c] = true
	return out


func _locked(i: int) -> bool:
	var flag: String = _pieces[i].locked_until
	return not flag.is_empty() and not GameState.has_flag(flag)


func _can_move(i: int, dir: Vector2i) -> bool:
	if _locked(i) or (dir.x != 0) != (_pieces[i].axis == "x"):
		return false
	var blocked := _occupied(i)
	for c in _cells_at(i, _offsets[i] + dir):
		if c.x < 0 or c.y < 0 or c.x >= _w or c.y >= _h or blocked.has(c):
			return false
	return true


## Moves a piece one cell. Returns false when it can't go that way.
func move(i: int, dir: Vector2i) -> bool:
	if _tracing or is_done() or not _can_move(i, dir):
		return false
	_history.append(_offsets.duplicate())
	_offsets[i] += dir
	Audio.play_sfx("lock_click")  # The heavy clunk of a bank settling.
	_refresh()
	var path := _walkway()
	if not path.is_empty():
		_celebrate(path)
	return true


func _move_selected(dir: Vector2i) -> void:
	if _selected >= 0:
		move(_selected, dir)


func _undo() -> void:
	if _tracing or _history.is_empty():
		return
	_offsets.assign(_history.pop_back())
	_refresh()


func _reset() -> void:
	if _tracing or _history.is_empty():
		return
	_offsets.assign(_history[0])
	_history.clear()
	_refresh()


func _select(i: int) -> void:
	_selected = i
	_refresh()


func _refresh() -> void:
	var text := ""
	if _selected >= 0:
		text = settings.get("locked_line", "The brake is on.") if _locked(_selected) else ("Slides left and right." if _pieces[_selected].axis == "x" else "Slides up and down.")
	_status.text = text
	for b in _dir_buttons:
		var dir: Vector2i = [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN][_dir_buttons.find(b)]
		b.visible = _selected >= 0 and (dir.x != 0) == (_pieces[_selected].axis == "x")
		b.disabled = _selected < 0 or not _can_move(_selected, dir)
	_board.queue_redraw()


## The open walkway from start to exit as a list of cells, or [] when blocked.
func _walkway() -> Array[Vector2i]:
	var blocked := _occupied()
	var none: Array[Vector2i] = []
	if blocked.has(_start) or blocked.has(_exit):
		return none
	var prev := {_start: _start}
	var queue: Array[Vector2i] = [_start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == _exit:
			var path: Array[Vector2i] = [c]
			while c != _start:
				c = prev[c]
				path.append(c)
			return path  # From the exit back to the entrance.
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var n: Vector2i = c + d
			if n.x >= 0 and n.y >= 0 and n.x < _w and n.y < _h and not blocked.has(n) and not prev.has(n):
				prev[n] = c
				queue.append(n)
	return none


## Light runs from under the door back to the entrance, then the room goes on.
func _celebrate(path: Array[Vector2i]) -> void:
	_tracing = true
	_selected = -1
	_refresh()
	for c in path:
		_trace.append(c)
		_board.queue_redraw()
		await get_tree().create_timer(0.07).timeout
	await get_tree().create_timer(0.5).timeout
	finish(true)


func _board_input(event: InputEvent) -> void:
	if _tracing or is_done() or not event.is_action_pressed("click"):
		return
	_board.accept_event()
	var c := Vector2i((event.position / CELL).floor())
	for i in _pieces.size():
		if c in _cells_of(i):
			_select(i)
			return
	# A free cell beside the selected piece, along its track, moves it there.
	if _selected >= 0:
		for dir in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
			if c in _cells_at(_selected, _offsets[_selected] + dir) and not c in _cells_of(_selected):
				move(_selected, dir)
				return


func _unhandled_input(event: InputEvent) -> void:
	if _tracing or is_done():
		return
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		finish(false)
	elif event.is_action_pressed("ui_left"):
		_move_selected(Vector2i.LEFT)
	elif event.is_action_pressed("ui_right"):
		_move_selected(Vector2i.RIGHT)
	elif event.is_action_pressed("menu_up") or event.is_action_pressed("ui_up"):
		_move_selected(Vector2i.UP)
	elif event.is_action_pressed("menu_down") or event.is_action_pressed("ui_down"):
		_move_selected(Vector2i.DOWN)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_BACKSPACE:
		_undo()
	else:
		var i := MinigameUI.chosen_index(event, _pieces.size())
		if i >= 0:
			_select(i)
		else:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _rect(c: Vector2i) -> Rect2:
	return Rect2(Vector2(c) * CELL, Vector2(CELL, CELL))


func _draw_board() -> void:
	var b := _board
	for y in _h:
		for x in _w:
			var c := Vector2i(x, y)
			b.draw_rect(_rect(c), WALL if _walls.has(c) else FLOOR)
			if not _walls.has(c):
				b.draw_rect(_rect(c), Color(1, 1, 1, 0.04), false)
	# Rails: each piece's track across every cell it could ever cover.
	for i in _pieces.size():
		var p: Dictionary = _pieces[i]
		for c in p.cells:
			var line := Rect2(Vector2(0, (c.y + _offsets[i].y) * CELL + CELL / 2 - 1), Vector2(_w * CELL, 2)) if p.axis == "x" else Rect2(Vector2((c.x + _offsets[i].x) * CELL + CELL / 2 - 1, 0), Vector2(2, _h * CELL))
			b.draw_rect(line, Color(0.5, 0.45, 0.35, 0.35))
	for c in _trace:
		b.draw_rect(_rect(c), Color(AMBER, 0.55))
	# The entrance and the door, with light under it.
	b.draw_rect(_rect(_start).grow(-3), Color(0.35, 0.7, 0.45, 0.8), false)
	b.draw_rect(Rect2(_rect(_exit).position + Vector2(1, 1), Vector2(CELL - 2, CELL - 3)), Color(0.42, 0.26, 0.14))
	b.draw_rect(Rect2(_rect(_exit).position + Vector2(1, CELL - 3), Vector2(CELL - 2, 2)), AMBER)
	for i in _pieces.size():
		var p: Dictionary = _pieces[i]
		var cells := _cells_of(i)
		var box := _rect(cells[0])
		for c in cells:
			box = box.merge(_rect(c))
		box = box.grow(-1)
		if p.kind == "cart":
			b.draw_rect(box.grow(-2), CART)
			b.draw_rect(Rect2(box.position + Vector2(3, 4), Vector2(box.size.x - 6, 1)), Color(0.75, 0.55, 0.3))
			for w in [Vector2(2, 1), Vector2(box.size.x - 3, 1), Vector2(2, box.size.y - 2), Vector2(box.size.x - 3, box.size.y - 2)]:
				b.draw_circle(box.position + w, 1.5, Color(0.1, 0.1, 0.1))
			if _locked(i):
				b.draw_rect(Rect2(box.get_center() - Vector2(2, 2), Vector2(4, 4)), Color(0.85, 0.15, 0.12))
		else:
			b.draw_rect(box, STEEL)
			var long := box.size.x > box.size.y
			for k in range(3, int(box.size.x if long else box.size.y) - 2, 4):
				if long:
					b.draw_line(box.position + Vector2(k, 2), box.position + Vector2(k, box.size.y - 2), Color(0.3, 0.33, 0.38))
				else:
					b.draw_line(box.position + Vector2(2, k), box.position + Vector2(box.size.x - 2, k), Color(0.3, 0.33, 0.38))
			b.draw_rect(box, Color(0.25, 0.27, 0.3), false)
		if i == _selected:
			b.draw_rect(box.grow(1), AMBER, false)
		b.draw_string(get_theme_default_font(), box.position + Vector2(1, 7), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.8))
