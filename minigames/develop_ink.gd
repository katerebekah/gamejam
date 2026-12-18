extends Minigame
## Develop ink: move a lamp glow over a blank sheet with the mouse or the
## arrows. Ink develops wherever the glow rests and stays. Each region fills
## completely once the glow has rested on it for `dwell` seconds. No timer and
## no wrong moves; it succeeds once every region is developed.
## Settings: blank and full (art ids of the sheet before and after; drawn as
## placeholders when missing), sheet_rect ([x, y, w, h] on screen, default
## [80, 16, 160, 100]), regions ([x, y, w, h] screen rects that must develop),
## dwell (seconds of glow each region needs, default 1.5), hint_curl ([x, y]
## per region: where a faint curl of ink shows when that region is the last one
## left; default its top-right corner), prompt (the line above the sheet).

const GLOW_R := 16.0
const CELL := 4.0
const SPEED := 90.0
const HOLD := 1.2
const PAPER := Color(0.93, 0.89, 0.78)
const INK := Color(0.32, 0.2, 0.1)

var _sheet := Rect2()
var _regions: Array[Rect2] = []
var _curls: Array[Vector2] = []
var _region_time: Array[float] = []
var _blank: Texture2D
var _full: Texture2D
## Development of each CELL x CELL square of the sheet, 0 to 1.
var _cells := PackedFloat32Array()
var _cols := 0
var _rows := 0
var _dwell := 1.5
var _glow := Vector2.ZERO
var _canvas: Control
var _finishing := false


func begin() -> void:
	_sheet = _rect(settings.get("sheet_rect", [80, 16, 160, 100]))
	_dwell = maxf(0.1, float(settings.get("dwell", 1.5)))
	var curls: Array = settings.get("hint_curl", [])
	for i in settings.get("regions", []).size():
		var r := _rect(settings.regions[i])
		_regions.append(r)
		_region_time.append(0.0)
		_curls.append(Vector2(curls[i][0], curls[i][1]) if i < curls.size() else Vector2(r.end.x - 2, r.position.y + 2))
	_blank = Assets.texture(settings.get("blank", ""))
	_full = Assets.texture(settings.get("full", ""))
	if not _blank:
		_blank = _placeholder(false)
	if not _full:
		_full = _placeholder(true)
	_cols = ceili(_sheet.size.x / CELL)
	_rows = ceili(_sheet.size.y / CELL)
	_cells.resize(_cols * _rows)
	_cells.fill(0.0)
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	MinigameUI.label(self, settings.get("prompt", "Hold the lamp over the sheet."), Vector2(40, 2), Vector2(240, 10))
	MinigameUI.back_button(self)
	# Starts just left of the sheet, in view and clear of the text box.
	_move_glow(Vector2(_sheet.position.x - GLOW_R - 4, _sheet.get_center().y))


func _rect(a: Array) -> Rect2:
	return Rect2(a[0], a[1], a[2], a[3])


## Plain paper, or paper with brown ink blocks in each region.
func _placeholder(inked: bool) -> Texture2D:
	var img := Image.create(int(_sheet.size.x), int(_sheet.size.y), false, Image.FORMAT_RGBA8)
	img.fill(PAPER)
	if inked:
		for r in _regions:
			var local := Rect2i(r.position - _sheet.position, r.size)
			if r.size.y > 24:  # A picture: a framed hatch.
				img.fill_rect(local, INK)
				img.fill_rect(local.grow(-2), PAPER)
				for x in range(local.position.x + 4, local.end.x - 2, 4):
					img.fill_rect(Rect2i(x, local.position.y + 4, 2, local.size.y - 8), Color(INK, 0.6))
			else:  # Lines of writing.
				for y in range(local.position.y + 1, local.end.y - 1, 5):
					img.fill_rect(Rect2i(local.position.x, y, local.size.x - (y * 7) % 19, 2), INK)
	return ImageTexture.create_from_image(img)


func _draw_all() -> void:
	var cv := _canvas
	cv.draw_rect(_sheet.grow(1), Color(0.55, 0.45, 0.3))
	cv.draw_texture_rect(_blank, _sheet, false)
	var src_scale := _full.get_size() / _sheet.size
	for row in _rows:
		for col in _cols:
			var a := _cells[row * _cols + col]
			if a <= 0.0:
				continue
			var cell := Rect2(_sheet.position + Vector2(col, row) * CELL, Vector2(CELL, CELL)).intersection(_sheet)
			var src := Rect2((cell.position - _sheet.position) * src_scale, cell.size * src_scale)
			cv.draw_texture_rect_region(_full, cell, src, Color(1, 1, 1, a))
	# A faint curl at the edge of the last region left.
	var left := _undeveloped()
	if left.size() == 1:
		var p := _curls[left[0]]
		var pulse := 0.35 + 0.2 * sin(Time.get_ticks_msec() / 300.0)
		cv.draw_arc(p, 3.0, PI * 0.2, PI * 1.6, 8, Color(INK, pulse), 1.0)
		cv.draw_arc(p + Vector2(3, 1), 1.5, PI, PI * 2.2, 6, Color(INK, pulse), 1.0)
	# The lamp's glow.
	# Warm and strong enough to find on cream paper by keyboard too.
	cv.draw_circle(_glow, GLOW_R, Color(1.0, 0.7, 0.3, 0.18))
	cv.draw_circle(_glow, GLOW_R * 0.55, Color(1.0, 0.75, 0.35, 0.22))
	cv.draw_arc(_glow, GLOW_R, 0.0, TAU, 32, Color(0.85, 0.45, 0.1, 0.75), 1.0)
	cv.draw_circle(_glow, 2.5, Color(0.95, 0.55, 0.15, 0.95))
	cv.draw_circle(_glow, 1.0, Color(1.0, 0.95, 0.75))


func _undeveloped() -> Array[int]:
	var left: Array[int] = []
	for i in _regions.size():
		if _region_time[i] < _dwell:
			left.append(i)
	return left


func _process(delta: float) -> void:
	if is_done() or _finishing:
		return
	var dir := Input.get_vector("ui_left", "ui_right", "menu_up", "menu_down")
	if dir != Vector2.ZERO:
		_move_glow(_glow + dir * SPEED * delta)
	_develop(delta)
	_canvas.queue_redraw()


## Ink under the glow develops; a region the glow rests on for `dwell` fills.
func _develop(delta: float) -> void:
	if not _sheet.grow(GLOW_R).has_point(_glow):
		return
	var rate := delta / _dwell
	for row in _rows:
		for col in _cols:
			var c := _sheet.position + (Vector2(col, row) + Vector2(0.5, 0.5)) * CELL
			var d := c.distance_to(_glow)
			if d < GLOW_R:
				var i := row * _cols + col
				_cells[i] = minf(1.0, _cells[i] + rate * (1.0 - d / GLOW_R) * 1.5)
	for i in _regions.size():
		if _region_time[i] >= _dwell or not _regions[i].grow(GLOW_R * 0.5).has_point(_glow):
			continue
		_region_time[i] += delta
		if _region_time[i] >= _dwell:
			_fill(_regions[i])
			if _undeveloped().is_empty():
				_succeed()


## Fades every cell of `r` in to full ink.
func _fill(r: Rect2) -> void:
	Audio.play_sfx("page_rustle")
	var t := create_tween()
	t.tween_method(func(v: float):
		for row in _rows:
			for col in _cols:
				var cell := Rect2(_sheet.position + Vector2(col, row) * CELL, Vector2(CELL, CELL))
				if cell.intersects(r):
					var i := row * _cols + col
					_cells[i] = maxf(_cells[i], v)
		_canvas.queue_redraw(), 0.0, 1.0, 0.6)


func _succeed() -> void:
	_finishing = true
	await get_tree().create_timer(HOLD).timeout
	finish(true)


func _move_glow(pos: Vector2) -> void:
	_glow = pos.clamp(Vector2.ZERO, MinigameUI.SCREEN)
	if screen:
		screen.set_light_center(_glow)


func _gui_input(event: InputEvent) -> void:
	if is_done() or _finishing:
		return
	if event is InputEventMouseMotion or event.is_action_pressed("click"):
		_move_glow(event.position)


func _unhandled_input(event: InputEvent) -> void:
	if not is_done() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
