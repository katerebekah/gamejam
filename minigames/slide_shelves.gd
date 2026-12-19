extends Minigame
## Slide shelves: a top-down plan of compact shelving and a cart. Each shelf
## shows its number and chevrons for its one axis; a cart with axis "xy" shows
## wheels and four-way arrows and rolls one cell any way into free floor. Press
## a piece and drag it: it moves one notch each time the pointer passes a notch
## and stops at anything in its way. Selecting a piece outlines it in amber and
## puts gold arrows on the cells it can move into right now; clicking an arrow
## moves it there. By keyboard: pick a piece with Tab, its number, or an arrow,
## then move it with the arrows. A locked piece wears a red padlock; trying to
## move it rattles it and shows locked_line. A piece blocked by walls or other
## pieces only bumps softly. Light spreads from the entrance (`start`), where
## the player's lamp is, over every open cell it can reach, and grows as the
## plan opens up; the closed door stays dark. No piece can roll onto the door
## or the entrance. When the light reaches the door, it opens and the minigame
## succeeds.
## Undo and Reset; no move limit and no wrong moves.
## Settings: grid [w, h], walls [[x, y], ...], start [x, y], exit [x, y],
## pieces [{id, kind: "shelf" or "cart", cells: [[x, y], ...], axis: "x", "y"
## or "xy", locked_until: a flag that must be set before it moves}], prompt,
## locked_line (shown when a locked piece is picked or pushed), wrong_cost (unused).

const CELL := 14.0
const BOARD_TOP := 16.0
const AMBER := Color(1.0, 0.8, 0.45)
const FLOOR := Color(0.16, 0.15, 0.14)
const WALL := Color(0.05, 0.05, 0.06)
const STEEL := Color(0.45, 0.5, 0.56)
const CART := Color(0.55, 0.36, 0.2)
const GOLD := Color(1.0, 0.8, 0.42)
const LOCK := Color(0.85, 0.15, 0.12)
const DIRS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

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
var _hover := -1
## While dragging: the piece, where the press was, its offset then, and the
## offsets before the drag (for Undo, pushed once the piece has moved).
var _drag := -1
var _drag_from := Vector2.ZERO
var _drag_offset := Vector2i.ZERO
var _drag_before: Array = []
## The open cells the light reaches from the entrance (cell -> true).
var _lit := {}
var _door_open := false
var _tracing := false
var _drag_moved := false
var _drag_bumped := false
## A piece shaking in place: rattling when locked, a soft bump when blocked.
var _shake_i := -1
var _shake_t := 0.0
var _shake_dir := Vector2.ZERO
var _rattle := false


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
	MinigameUI.label(self, settings.get("prompt", "Let the light reach the door."), Vector2(40, 2), Vector2(240, 10))
	# Under the board, right of Undo and Reset, on a dark tag like the buttons.
	_status = MinigameUI.label(self, "", Vector2(_origin.x + 84, 104), Vector2(MinigameUI.SCREEN.x - _origin.x - 88, 14), HORIZONTAL_ALIGNMENT_CENTER)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	var tag := StyleBoxFlat.new()
	tag.bg_color = Color(0.05, 0.05, 0.07, 0.85)
	_status.add_theme_stylebox_override("normal", tag)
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


## Whether the piece's axis lets it go `dir` at all.
func _allows(i: int, dir: Vector2i) -> bool:
	var axis: String = _pieces[i].axis
	return axis == "xy" or (dir.x != 0) == (axis == "x")


func _can_move(i: int, dir: Vector2i) -> bool:
	if _locked(i) or not _allows(i, dir):
		return false
	var blocked := _occupied(i)
	for c in _cells_at(i, _offsets[i] + dir):
		if c.x < 0 or c.y < 0 or c.x >= _w or c.y >= _h or blocked.has(c) or c == _exit or c == _start:
			return false
	return true


## Moves a piece one cell. Returns false when it can't go that way: a locked
## piece rattles and says why, a blocked one bumps.
func move(i: int, dir: Vector2i) -> bool:
	if _tracing or is_done():
		return false
	if _locked(i):
		_rattle_locked(i, dir)
		return false
	if not _can_move(i, dir):
		_bump(i, dir)
		return false
	_history.append(_offsets.duplicate())
	_offsets[i] += dir
	_roll_sound(i)
	_settle_sound(i)
	_refresh()
	if _lit.has(_exit):
		_celebrate()
	return true


## The sound of one notch: a heavy roll for a shelf, light wheels for a cart
## with now and then a squeaky caster.
func _roll_sound(i: int) -> void:
	if _pieces[i].kind == "cart":
		Audio.play_sfx("cart_squeak" if randi() % 4 == 0 else "cart_roll")
	else:
		Audio.play_sfx("shelf_roll")


## A shelf comes to rest with a clunk; a cart just stops.
func _settle_sound(i: int) -> void:
	if _pieces[i].kind != "cart":
		Audio.play_sfx("shelf_clunk")


func _shake(i: int, dir: Vector2i, rattle: bool) -> void:
	_shake_i = i
	_shake_t = 0.4 if rattle else 0.18
	_shake_dir = Vector2(dir) if dir != Vector2i.ZERO else Vector2.RIGHT
	_rattle = rattle


func _bump(i: int, dir: Vector2i) -> void:
	Audio.play_sfx("piece_bump")
	_shake(i, dir, false)


func _rattle_locked(i: int, dir: Vector2i) -> void:
	Audio.play_sfx("piece_rattle")
	_shake(i, dir, true)
	_say(settings.get("locked_line", "The brake is on."))


func _process(delta: float) -> void:
	if _shake_t > 0.0:
		_shake_t = maxf(0.0, _shake_t - delta)
		_board.queue_redraw()


## The cells the selected piece can move into right now, each with its
## direction: one past its leading edge.
func _arrows() -> Dictionary:
	var out := {}
	if _selected < 0 or _tracing or _locked(_selected):
		return out
	var cells := _cells_of(_selected)
	for d in DIRS:
		if not _can_move(_selected, d):
			continue
		var lead: Vector2i = cells[0]
		for c in cells:
			if c.x * d.x + c.y * d.y > lead.x * d.x + lead.y * d.y:
				lead = c
		out[lead + d] = d
	return out


func _move_selected(dir: Vector2i) -> void:
	if _selected < 0:
		_select(0)  # The first arrow picks a piece; the next ones move it.
	else:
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
	if _locked(i):
		_rattle_locked(i, Vector2i.ZERO)


## Shows a line; the plan ignores input meanwhile, so the screen can advance it.
func _say(text: String) -> void:
	if not screen or _tracing:
		return
	_tracing = true
	_drag = -1
	_board.mouse_filter = MOUSE_FILTER_IGNORE
	await screen.show_text(text, "", "")
	_board.mouse_filter = MOUSE_FILTER_STOP
	_tracing = false
	if not is_done():
		screen.clear_text()


func _refresh() -> void:
	var text := ""
	if _selected >= 0:
		var axis: String = _pieces[_selected].axis
		text = "Locked." if _locked(_selected) else ("Rolls any way." if axis == "xy" else ("Slides left or right." if axis == "x" else "Slides up or down."))
	_status.text = text
	_status.visible = not text.is_empty()
	_lit = _light()
	_board.queue_redraw()


## Every open cell the light reaches from the entrance, the door included
## once the way to it is clear.
func _light() -> Dictionary:
	var blocked := _occupied()
	var lit := {_start: true}
	var queue: Array[Vector2i] = [_start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var n: Vector2i = c + d
			if n.x >= 0 and n.y >= 0 and n.x < _w and n.y < _h and not blocked.has(n) and not lit.has(n):
				lit[n] = true
				queue.append(n)
	return lit


## The light reaches the door: it swings open onto light, then the room goes on.
func _celebrate() -> void:
	_tracing = true
	_selected = -1
	_refresh()
	_door_open = true
	_board.queue_redraw()
	await get_tree().create_timer(0.9).timeout
	finish(true)


func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i((pos / CELL).floor())


func _piece_at(pos: Vector2) -> int:
	var c := _cell_at(pos)
	for i in _pieces.size():
		if c in _cells_of(i):
			return i
	return -1


func _board_input(event: InputEvent) -> void:
	if _tracing or is_done():
		return
	if event is InputEventMouseMotion:
		if _drag >= 0:
			_drag_to(event.position)
		var over := _piece_at(event.position)
		var cursor := CURSOR_POINTING_HAND if _arrows().has(_cell_at(event.position)) else (CURSOR_DRAG if over >= 0 else CURSOR_ARROW)
		_board.mouse_default_cursor_shape = cursor
		if over != _hover:
			_hover = over
			_board.queue_redraw()
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	_board.accept_event()
	if not event.pressed:
		_end_drag()
		return
	var arrows := _arrows()
	if arrows.has(_cell_at(event.position)):
		move(_selected, arrows[_cell_at(event.position)])
		return
	var i := _piece_at(event.position)
	if i < 0:
		return
	_select(i)
	if not _locked(i):
		_drag = i
		_drag_from = event.position
		_drag_offset = _offsets[i]
		_drag_before = _offsets.duplicate()
		_drag_moved = false
		_drag_bumped = false


## Moves the dragged piece a notch at a time toward the pointer, along its axis
## (a cart along either, the farther one first), stopping at the first thing in
## its way with one soft bump.
func _drag_to(pos: Vector2) -> void:
	var axis: String = _pieces[_drag].axis
	var want := Vector2i(((pos - _drag_from) / CELL).round())
	if axis == "x":
		want.y = 0
	elif axis == "y":
		want.x = 0
	while not _tracing and _drag >= 0:
		var left := want - (_offsets[_drag] - _drag_offset)
		if left == Vector2i.ZERO:
			return
		var steps: Array[Vector2i] = []
		var dx := Vector2i(signi(left.x), 0)
		var dy := Vector2i(0, signi(left.y))
		if absi(left.x) >= absi(left.y):
			steps = [dx, dy]
		else:
			steps = [dy, dx]
		var dir := Vector2i.ZERO
		for d in steps:
			if d != Vector2i.ZERO and _can_move(_drag, d):
				dir = d
				break
		if dir == Vector2i.ZERO:
			if not _drag_bumped:
				_drag_bumped = true
				_bump(_drag, steps[0])
			return
		if _offsets == _drag_before:
			_history.append(_drag_before.duplicate())
		_offsets[_drag] += dir
		_drag_moved = true
		_drag_bumped = false
		_roll_sound(_drag)
		_refresh()
		if _lit.has(_exit):
			_settle_sound(_drag)
			_drag = -1
			_celebrate()


func _end_drag() -> void:
	if _drag >= 0 and _drag_moved:
		_settle_sound(_drag)
	_drag = -1
	_refresh()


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
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var step := -1 if event.is_action_pressed("ui_focus_prev") else 1
		_select(posmod(_selected + step, _pieces.size()) if _selected >= 0 else 0)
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
	# Lamplight from the entrance over the open floor it reaches.
	for c in _lit:
		if c != _exit:
			b.draw_rect(_rect(c), Color(AMBER, 0.55 if _door_open else 0.32))
	# The entrance, and the door: dark while shut, light once open.
	b.draw_rect(_rect(_start).grow(-3), Color(0.35, 0.7, 0.45, 0.8), false)
	var door := Rect2(_rect(_exit).position + Vector2(1, 1), Vector2(CELL - 2, CELL - 2))
	if _door_open:
		b.draw_rect(door, AMBER)
		b.draw_rect(Rect2(door.position, Vector2(3, door.size.y)), Color(0.42, 0.26, 0.14))
	else:
		b.draw_rect(door, Color(0.3, 0.19, 0.11))
		b.draw_rect(Rect2(door.position + Vector2(door.size.x - 4, door.size.y / 2), Vector2(2, 1)), Color(0.55, 0.45, 0.3))
	var font := get_theme_default_font()
	for i in _pieces.size():
		var p: Dictionary = _pieces[i]
		var cells := _cells_of(i)
		var box := _rect(cells[0])
		for c in cells:
			box = box.merge(_rect(c))
		box = box.grow(-1)
		if i == _shake_i and _shake_t > 0.0:
			var amp := 1.5 if _rattle else 1.0
			box.position += _shake_dir * roundf(sin(_shake_t * (60.0 if _rattle else 35.0)) * amp)
		var mid := box.get_center()
		var locked := _locked(i)
		if p.kind == "cart":
			b.draw_rect(box.grow(-1), CART)
			b.draw_rect(box.grow(-1), Color(0.8, 0.58, 0.34), false)
			for w in [Vector2(1, 1), Vector2(box.size.x - 2, 1), Vector2(1, box.size.y - 2), Vector2(box.size.x - 2, box.size.y - 2)]:
				b.draw_circle(box.position + w, 1.6, Color(0.08, 0.08, 0.08))
			if p.axis == "xy" and not locked:
				var arrow := Color(1.0, 0.9, 0.6)
				for d in DIRS:
					_chevron(mid + Vector2(d) * 5.0, Vector2(d), arrow)
		else:
			b.draw_rect(box, STEEL)
			b.draw_rect(box, Color(0.25, 0.27, 0.3), false)
			var along := Vector2.RIGHT if p.axis == "x" else Vector2.DOWN
			var reach := (box.size.x if p.axis == "x" else box.size.y) / 2.0 - 3.0
			for s in [-1.0, 1.0]:
				if locked and s > 0:
					_padlock(mid + along * reach)  # In place of one chevron.
				else:
					_chevron(mid + along * s * reach, along * s, Color(0.88, 0.92, 0.98))
		b.draw_string(font, Vector2(box.position.x, mid.y + 3), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 8, Color(1, 1, 1, 0.95))
		if locked and p.kind == "cart":
			_padlock(box.position + Vector2(box.size.x - 1, 4))
		if i == _selected:
			b.draw_rect(box.grow(1), AMBER, false, 1.0)
		elif i == _hover:
			b.draw_rect(box.grow(1), Color(AMBER, 0.45), false)
	# Gold arrows on the cells the selected piece can move into now.
	var arrows := _arrows()
	for c in arrows:
		var r := _rect(c).grow(-2)
		b.draw_rect(r, Color(GOLD, 0.9))
		_chevron(r.get_center(), Vector2(arrows[c]), Color(0.16, 0.1, 0.04), 3.0)


## A small solid arrowhead at `at` pointing along `d`.
func _chevron(at: Vector2, d: Vector2, color: Color, size := 2.0) -> void:
	var side := Vector2(-d.y, d.x)
	_board.draw_colored_polygon(PackedVector2Array([at + d * size, at - d * size * 0.5 + side * size, at - d * size * 0.5 - side * size]), color)


## A red padlock: a shackle over a body with a keyhole.
## Drawn in whole pixels with the shackle closed: both legs run into the body.
func _padlock(at: Vector2) -> void:
	var o := at.floor()
	var dark := Color(0.12, 0.02, 0.02)
	# A dark outline so it reads on steel and on wood.
	_board.draw_rect(Rect2(o + Vector2(-3, -5), Vector2(6, 3)), dark)
	_board.draw_rect(Rect2(o + Vector2(-4, -2), Vector2(8, 7)), dark)
	# Shackle: a top bar and two legs down into the body.
	_board.draw_rect(Rect2(o + Vector2(-2, -4), Vector2(4, 1)), LOCK)
	_board.draw_rect(Rect2(o + Vector2(-2, -4), Vector2(1, 3)), LOCK)
	_board.draw_rect(Rect2(o + Vector2(1, -4), Vector2(1, 3)), LOCK)
	# Body with a keyhole.
	_board.draw_rect(Rect2(o + Vector2(-3, -1), Vector2(6, 5)), LOCK)
	_board.draw_rect(Rect2(o + Vector2(-1, 0), Vector2(1, 2)), dark)
