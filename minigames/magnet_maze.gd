extends Minigame
## Magnet maze: a glass-topped wooden tray with a steel ring (a key hanging from
## it) in a groove. Hold the magnet above the glass: touching the ring, clicking
## it or Enter catches it, and then it follows the magnet only along connected
## grooves, one orthogonal cell at a time through every cell the pointer crosses,
## so a fast swipe can't jump a wall. Pulled more than one cell away from a
## blocked ring, the magnet lets go and a glint marks the waiting ring. Clicking
## a groove next to the ring moves it there; arrows move it one cell. No timer,
## cost or wrong moves. Back keeps the ring's cell in GameState.puzzles. Reaching
## E slides the key out through the slot and succeeds.
## Settings: grid (row strings: S start, E exit, # wood, . groove), prompt,
## tray_at [x, y], cell px, frame px, and art ids tray_art, glass_art, ring_art,
## key_art, magnet_art, glint_art, open_art, each a placeholder when missing.

const GRID := ["S..#...", "##.#.#.", "...#.#.", ".#...##", ".#.#...", "##.###.", "...#..E"]
const STEEL := Color(0.75, 0.78, 0.82)
const BRASS := Color(0.85, 0.66, 0.25)

var _rows: Array = GRID
var _size := Vector2i(7, 7)
var _exit := Vector2i.ZERO
var _origin := Vector2(104, 4)  # The tray's top left.
var _cell := 14.0
var _frame := 7.0
var _ring := Vector2i.ZERO
var _ring_px := Vector2.ZERO  # Where the ring is drawn; eases to its cell.
var _key_px := Vector2.ZERO
var _mag := Vector2(-100, -100)
var _held := false
var _nudge := Vector2.ZERO
var _bumped := Vector2i(-1, -1)  # The divider the ring last hit, so the stop sounds once.
var _caught := 0.0  # Flash when the ring catches.
var _out := false  # The key is sliding out.
var _open := false
var _art := {}
var _canvas: Control


func begin() -> void:
	_rows = settings.get("grid", GRID)
	_size = Vector2i(_rows[0].length(), _rows.size())
	_origin = Vector2(settings.get("tray_at", [104, 4])[0], settings.get("tray_at", [104, 4])[1])
	_cell = float(settings.get("cell", 14))
	_frame = float(settings.get("frame", 7))
	for y in _size.y:
		for x in _size.x:
			if _rows[y][x] == "S":
				_ring = Vector2i(x, y)
			elif _rows[y][x] == "E":
				_exit = Vector2i(x, y)
	var saved: Array = GameState.puzzles.get(_key(), [])
	if saved.size() == 2 and _open_at(Vector2i(saved[0], saved[1])):
		_ring = Vector2i(saved[0], saved[1])
	_ring_px = _center(_ring)
	_key_px = _ring_px - Vector2(8, 0)
	for key in ["tray_art", "glass_art", "ring_art", "key_art", "magnet_art", "glint_art", "open_art"]:
		_art[key] = Assets.texture(settings.get(key, ""))
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	# Sized again once on screen, as the screen's font is smaller than the default.
	MinigameUI.label(self, settings.get("prompt", "Catch the ring. Follow the grooves to the slot."), Vector2(36, 30), Vector2(64, 50)).size = Vector2(64, 50)
	MinigameUI.label(self, "Enter: catch\nArrows: move", Vector2(36, 84), Vector2(64, 24)).size = Vector2(64, 24)
	MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP


func _key() -> String:
	return "magnet_maze:%s" % GameState.room_id


func _open_at(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _size.x and c.y < _size.y and _rows[c.y][c.x] != "#"


func _center(c: Vector2i) -> Vector2:
	return _origin + Vector2(_frame, _frame) + (Vector2(c) + Vector2(0.5, 0.5)) * _cell


func _cell_at(p: Vector2) -> Vector2i:
	var q := (p - _origin - Vector2(_frame, _frame)) / _cell
	return Vector2i(floori(q.x), floori(q.y))


func _catch() -> void:
	if _held:
		return
	_held = true
	_caught = 0.4
	Audio.play_sfx("magnet_tick")


## Moves the ring one cell, if that cell is an open groove.
func _step(d: Vector2i) -> bool:
	var to := _ring + d
	if not _open_at(to):
		if _bumped != to:
			_bumped = to
			_nudge = Vector2(d) * 2.0  # The ring knocks against the divider.
			Audio.play_sfx("ring_stop")
		return false
	_bumped = Vector2i(-1, -1)
	_ring = to
	Audio.play_sfx("ring_slide")
	GameState.puzzles[_key()] = [_ring.x, _ring.y]
	if _ring == _exit:
		_slide_out()
	return true


## The ring follows the magnet toward cell `c` through open grooves. Returns
## false when the magnet is pulled more than a cell from a blocked ring.
func _follow(c: Vector2i) -> bool:
	for i in 4:
		if _out or c == _ring:
			return true
		var d := c - _ring
		var sx := Vector2i(signi(d.x), 0)
		var sy := Vector2i(0, signi(d.y))
		var first := sx if absi(d.x) >= absi(d.y) else sy
		var second := sy if first == sx else sx
		if not ((first != Vector2i.ZERO and _step(first)) or (second != Vector2i.ZERO and _step(second))):
			break
	return maxi(absi(c.x - _ring.x), absi(c.y - _ring.y)) <= 1


func _gui_input(event: InputEvent) -> void:
	if is_done() or _out:
		return
	if event is InputEventMouseMotion:
		var from := _mag
		_mag = event.position
		if not _held:
			if _mag.distance_to(_center(_ring)) < _cell * 0.6:
				_catch()
			return
		# Check every cell the pointer crossed, in small steps.
		if from.x < 0:
			from = _mag
		var n := maxi(1, ceili(from.distance_to(_mag) / (_cell / 4.0)))
		for k in range(1, n + 1):
			if not _follow(_cell_at(from.lerp(_mag, float(k) / n))):
				_held = false
				Audio.play_sfx("ring_detach")
				break
	elif event.is_action_pressed("click"):
		accept_event()
		_mag = event.position
		var c := _cell_at(event.position)
		if c == _ring:
			_catch()
		elif absi(c.x - _ring.x) + absi(c.y - _ring.y) == 1 and _open_at(c):
			_catch()
			_step(c - _ring)


func _unhandled_input(event: InputEvent) -> void:
	if is_done() or _out:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
		return
	var dirs := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
	if event.is_action_pressed("confirm"):
		get_viewport().set_input_as_handled()
		_catch()
		_mag = _ring_px + Vector2(0, -2)
		return
	for action in dirs:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			_catch()
			_step(dirs[action])
			_mag = _center(_ring) + Vector2(0, -2)
			return


func _slide_out() -> void:
	_out = true
	_held = false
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
	_nudge = _nudge.move_toward(Vector2.ZERO, delta * 16.0)
	if not _out:
		_ring_px = _ring_px.lerp(_center(_ring), minf(1.0, delta * 18.0))
	# The key hangs from the ring and trails it, turning at bends.
	var trail := _key_px - _ring_px
	if trail.length() > 7.0:
		_key_px = _ring_px + trail.normalized() * 7.0
	_canvas.queue_redraw()


func _draw_all() -> void:
	var cv := _canvas
	cv.draw_rect(Rect2(Vector2.ZERO, MinigameUI.SCREEN), Color(0.03, 0.025, 0.02))
	var tray := Rect2(_origin, Vector2(_size) * _cell + Vector2(_frame, _frame) * 2)
	if _art.tray_art:
		cv.draw_texture_rect(_art.tray_art, tray, false)
	else:
		cv.draw_rect(tray, Color(0.45, 0.3, 0.17))
		for y in _size.y:
			for x in _size.x:
				var c := Vector2i(x, y)
				if not _open_at(c):
					continue
				# Grooves: each open cell, joined to its open neighbours.
				var p := _center(c)
				var w := _cell * 0.6
				cv.draw_rect(Rect2(p - Vector2(w, w) / 2, Vector2(w, w)), Color(0.2, 0.12, 0.07))
				for d in [Vector2i.RIGHT, Vector2i.DOWN]:
					if _open_at(c + d):
						cv.draw_line(p, _center(c + d), Color(0.2, 0.12, 0.07), w)
		# The slot through the frame at the exit.
		var e := _center(_exit)
		cv.draw_rect(Rect2(e + Vector2(_cell * 0.3, -2), Vector2(_cell * 0.2 + _frame, 4)), Color(0.05, 0.03, 0.02))
	if _open:
		var under := Rect2(tray.position + Vector2(0, tray.size.y + 4), Vector2(tray.size.x, 40))
		if _art.open_art:
			cv.draw_texture_rect(_art.open_art, Rect2(tray.position, tray.size), false)
		else:
			cv.draw_rect(under, Color(0.3, 0.2, 0.12))
			cv.draw_rect(Rect2(under.position + Vector2(36, 8), Vector2(40, 24)), Color(0.92, 0.88, 0.76))
	# The key below the glass, then the ring.
	var angle := (_ring_px - _key_px).angle()
	cv.draw_set_transform(_key_px, angle)
	if _art.key_art:
		cv.draw_texture_rect(_art.key_art, Rect2(Vector2(-7, -4), Vector2(14, 8)), false)
	else:
		cv.draw_rect(Rect2(-7, -1, 10, 2), BRASS)
		cv.draw_rect(Rect2(-7, 0, 2, 3), BRASS)
		cv.draw_circle(Vector2(5, 0), 3.0, BRASS)
	cv.draw_set_transform(Vector2.ZERO)
	var ring := _ring_px + _nudge
	if _art.ring_art:
		cv.draw_texture_rect(_art.ring_art, Rect2(ring - Vector2(6, 6), Vector2(12, 12)), false)
	else:
		cv.draw_arc(ring, 4.5, 0, TAU, 16, STEEL, 2.0)
	if _caught > 0.0:
		cv.draw_circle(_ring_px, 8.0, Color(1, 1, 0.9, _caught))
	# The glass over it all, its reflection along the frame clear of the grooves.
	if _art.glass_art:
		cv.draw_texture_rect(_art.glass_art, tray, false)
	else:
		cv.draw_line(tray.position + Vector2(3, 3), tray.position + Vector2(30, 3), Color(1, 1, 1, 0.25), 1.0)
	# A glint on the waiting ring.
	if not _held and not _out:
		var a := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
		var g := _ring_px + Vector2(3, -3)
		if _art.glint_art:
			cv.draw_texture_rect(_art.glint_art, Rect2(g - Vector2(4.5, 4.5), Vector2(9, 9)), false, Color(1, 1, 1, a))
		else:
			cv.draw_line(g - Vector2(3, 0), g + Vector2(3, 0), Color(1, 1, 0.9, a))
			cv.draw_line(g - Vector2(0, 3), g + Vector2(0, 3), Color(1, 1, 0.9, a))
	# The magnet, its tip at the pointer.
	if _mag.x >= 0 and not _out:
		if _art.magnet_art:
			cv.draw_texture_rect(_art.magnet_art, Rect2(_mag - Vector2(8, 31), Vector2(16, 32)), false)
		else:
			cv.draw_rect(Rect2(_mag - Vector2(2, 30), Vector2(4, 26)), Color(0.25, 0.25, 0.3))
			cv.draw_rect(Rect2(_mag - Vector2(2, 5), Vector2(4, 5)), STEEL)
