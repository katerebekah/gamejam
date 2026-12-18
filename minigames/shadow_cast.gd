extends Minigame
## Shadow cast: three glass cases, each with a lamp that sits left, center, or
## right. Select a case (click it, or press 1-3), move its lamp (arrow keys or
## the Lamp buttons) and watch its shadow slide the opposite way across the
## framed picture. Confirm (Enter) leaves the outline on the picture; select the
## case again to reposition it. When every case is confirmed in its `answer`
## position, the finished picture shows and the minigame succeeds. No wrong moves.
## Settings: picture (asset id), picture_rect [x, y, w, h], finished (asset id
## drawn over the picture on success), prompt, cases: [{name, label (the plaque
## line), silhouette (asset id), rect (the case in the art), shadow_rects (three
## rects: where the shadow falls with the lamp left, center, right), answer (0-2),
## start (0-2, where the lamp begins, default 1 for center),
## lamps (optional: three [x, y] centers of the lamp sockets in the art; by
## default they sit just under the case)}].
## closeup: true shows the picture as a close-up over a dark wall instead of
## over the room art, with the cases as a column of cards on the left (each
## with its silhouette, name and three lamp dots) and the lamp, Confirm and
## Plaque buttons on the right; case rect and lamps are then ignored. Use a
## picture_rect such as [80, 6, 160, 96], with each case's three shadow_rects in
## the picture's three arches.
## Missing art is drawn as placeholders, picked by words in the asset ids:
## "moon", "tree"/"forest", "cottage"/"house".

const AMBER := Color(1.0, 0.8, 0.45)
const PAPER := Color(0.86, 0.82, 0.7)
const INK := Color(0.12, 0.1, 0.09)

var _picture_rect := Rect2(60, 12, 200, 56)
var _picture: Texture2D
var _finished: Texture2D
var _finished_id := ""
## Each case: {name, label, silhouette_id, silhouette (Texture2D or null),
## rect, shadows: Array[Rect2], answer, lamp, confirmed}.
var _cases: Array[Dictionary] = []
var _selected := -1
## Where the selected case's preview shadow is drawn while it slides.
var _preview := Rect2()
var _slide: Tween
var _canvas: Control
var _status: Label
var _controls: Array[Button] = []
var _done_drawing := false
var _busy := false
var _closeup := false
const CARD := Vector2(72, 28)


func begin() -> void:
	_closeup = settings.get("closeup", false)
	_picture_rect = _rect(settings.get("picture_rect", [80, 6, 160, 96] if _closeup else [60, 12, 200, 56]))
	_picture = Assets.texture(settings.get("picture", ""))
	_finished_id = settings.get("finished", "")
	_finished = Assets.texture(_finished_id)
	for c in settings.get("cases", []):
		var shadows: Array[Rect2] = []
		for r in c.get("shadow_rects", []):
			shadows.append(_rect(r))
		_cases.append({
			"name": c.get("name", ""), "label": c.get("label", ""),
			"silhouette_id": c.get("silhouette", ""), "silhouette": Assets.texture(c.get("silhouette", "")),
			"rect": _rect(c.get("rect", [0, 0, 0, 0])), "shadows": shadows,
			"answer": int(c.get("answer", 1)), "lamp": clampi(int(c.get("start", 1)), 0, 2), "confirmed": false,
			"lamps": c.get("lamps", []).map(func(p): return Vector2(p[0], p[1])),
		})
	if _closeup:
		for i in _cases.size():
			_cases[i].rect = Rect2(Vector2(4, 18 + i * (CARD.y + 4)), CARD)
			_cases[i].lamps = []
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	# One centered line at the top: the prompt, or the selected case's name.
	_status = MinigameUI.label(self, "", Vector2(_picture_rect.position.x, 107) if _closeup else Vector2(20, 2), Vector2(_picture_rect.size.x, 10) if _closeup else Vector2(260, 10))
	var x := 108.0
	for b in [["< Lamp", _move_lamp.bind(-1), 42], ["Lamp >", _move_lamp.bind(1), 42], ["Confirm", _confirm, 46], ["Plaque", _read_plaque, 40]]:
		var pos := Vector2(_picture_rect.end.x + 8, 22 + _controls.size() * 18) if _closeup else Vector2(x, 106)
		var size := Vector2(MinigameUI.SCREEN.x - pos.x - 4, 14) if _closeup else Vector2(b[2], 12)
		var button := MinigameUI.button(self, b[0], pos, size, b[1])
		button.focus_mode = FOCUS_NONE
		_controls.append(button)
		x += b[2] + 4
	MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP
	_refresh()


func _rect(r: Array) -> Rect2:
	return Rect2(r[0], r[1], r[2], r[3])


func select(i: int) -> void:
	if _busy or is_done() or i < 0 or i >= _cases.size():
		return
	_selected = i
	_cases[i].confirmed = false  # Selecting a placed case lets it move again.
	_preview = _cases[i].shadows[_cases[i].lamp]
	_refresh()


func _move_lamp(step: int) -> void:
	if _busy or _selected < 0:
		return
	var c: Dictionary = _cases[_selected]
	var lamp := clampi(c.lamp + step, 0, c.shadows.size() - 1)
	if lamp == c.lamp:
		return
	c.lamp = lamp
	if _slide:
		_slide.kill()
	_slide = create_tween()
	_slide.tween_method(func(r: Rect2):
		_preview = r
		_canvas.queue_redraw(), _preview, c.shadows[lamp], 0.25)
	_refresh()


func _confirm() -> void:
	if _busy or _selected < 0:
		return
	_cases[_selected].confirmed = true
	Audio.play_sfx("page_rustle")
	_selected = -1
	_refresh()
	if _cases.all(func(c): return c.confirmed):
		if _cases.all(func(c): return c.lamp == c.answer):
			_win()
		else:
			_status.text = "Something in the picture doesn't fit yet."


func _read_plaque() -> void:
	if _busy or _selected < 0 or not screen:
		return
	var text: String = _cases[_selected].label
	if text.is_empty():
		return
	_busy = true
	mouse_filter = MOUSE_FILTER_IGNORE
	for b in _controls:
		b.hide()
	await screen.show_text(text, "", "")
	if not is_done():
		screen.clear_text()
	mouse_filter = MOUSE_FILTER_STOP
	_busy = false
	_refresh()


func _win() -> void:
	_busy = true
	_done_drawing = true
	for b in _controls:
		b.hide()
	_status.text = ""
	_canvas.queue_redraw()
	Audio.play_sfx("lock_click")
	await get_tree().create_timer(1.2).timeout
	finish(true)


func _refresh() -> void:
	var has := _selected >= 0
	for b in _controls:
		b.visible = has and not _busy
	if has:
		var c: Dictionary = _cases[_selected]
		_controls[0].disabled = c.lamp == 0
		_controls[1].disabled = c.lamp == c.shadows.size() - 1
		_controls[3].disabled = c.label.is_empty()
		_status.text = c.name
	elif not _cases.all(func(c): return c.confirmed):
		_status.text = settings.get("prompt", "Match the shadows to the picture.")
	_canvas.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _busy or is_done() or not event.is_action_pressed("click"):
		return
	for i in _cases.size():
		if _cases[i].rect.grow(2).has_point(event.position):
			accept_event()
			select(i)
			return


func _unhandled_input(event: InputEvent) -> void:
	if _busy or is_done():
		return
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		finish(false)
	elif event.is_action_pressed("ui_left"):
		_move_lamp(-1)
	elif event.is_action_pressed("ui_right"):
		_move_lamp(1)
	elif event.is_action_pressed("confirm"):
		_confirm()
	else:
		var i := MinigameUI.chosen_index(event, _cases.size())
		if i >= 0:
			select(i)
		else:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _draw_all() -> void:
	var cv := _canvas
	if _closeup:
		cv.draw_rect(Rect2(Vector2.ZERO, MinigameUI.SCREEN), Color(0.11, 0.14, 0.12, 0.96))  # The gallery wall.
	# The framed picture.
	cv.draw_rect(_picture_rect.grow(3), Color(0.45, 0.32, 0.16))
	cv.draw_rect(_picture_rect.grow(1), Color(0.7, 0.55, 0.28))
	if _picture:
		cv.draw_texture_rect(_picture, _picture_rect, false)
	else:
		cv.draw_rect(_picture_rect, PAPER)
		if _closeup:
			_draw_arches()
		for c in _cases:
			_draw_clue(c)
	for i in _cases.size():
		var c: Dictionary = _cases[i]
		if c.confirmed:
			_draw_shape(c, c.shadows[c.lamp], Color(INK, 0.8), true)
		elif i == _selected:
			_draw_shape(c, _preview, Color(INK, 0.4), false)
	if _done_drawing:
		if _finished:
			cv.draw_texture_rect(_finished, _picture_rect, false)
		else:
			# Placeholder woodcut: hatch the shadows in warm ink.
			for c in _cases:
				var r: Rect2 = c.shadows[c.lamp]
				for k in range(0, int(r.size.x + r.size.y), 3):
					var a := r.position + Vector2(k, 0)
					var b := r.position + Vector2(k - r.size.y, r.size.y)
					cv.draw_line(Vector2(clampf(a.x, r.position.x, r.end.x), a.y + maxf(0, a.x - r.end.x)), Vector2(clampf(b.x, r.position.x, r.end.x), b.y - maxf(0, r.position.x - b.x)), Color(0.55, 0.3, 0.1, 0.6))
	if _closeup:
		for i in _cases.size():
			_draw_card(i)
		return
	# The cases, their objects and lamps.
	for i in _cases.size():
		var c: Dictionary = _cases[i]
		var r: Rect2 = c.rect
		# With silhouette art, the room art already shows the case, its object,
		# and the lamp sockets; draw only the selection and the lit lamp.
		var placeholder: bool = c.silhouette == null
		if placeholder:
			cv.draw_rect(Rect2(r.position + Vector2(-2, r.size.y), Vector2(r.size.x + 4, 4)), Color(0.35, 0.3, 0.26))
			cv.draw_rect(r, Color(0.75, 0.85, 0.9, 0.12))
			_draw_shape(c, Rect2(r.get_center() - r.size * 0.25, r.size * 0.5), Color(0.55, 0.5, 0.42), true)
		if placeholder or i == _selected:
			cv.draw_rect(r, AMBER if i == _selected else Color(0.8, 0.88, 0.92, 0.5), false)
		for k in 3:
			var p: Vector2 = c.lamps[k] if c.lamps.size() == 3 else Vector2(r.position.x + r.size.x * (0.15 + 0.35 * k), r.end.y + 7)
			if k == c.lamp:
				cv.draw_circle(p, 5.0, Color(AMBER, 0.25))
				cv.draw_circle(p, 2.0, AMBER)
			elif placeholder:
				cv.draw_circle(p, 1.0, Color(0.5, 0.45, 0.35))
		cv.draw_string(get_theme_default_font(), r.position + Vector2(2, 8), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.7))


## Placeholder for carved arches: the picture split into three arched panels.
func _draw_arches() -> void:
	var w := _picture_rect.size.x / 3.0
	for k in 3:
		var r := Rect2(_picture_rect.position + Vector2(k * w + 2, 2), Vector2(w - 4, _picture_rect.size.y - 4))
		var top := r.position.y + r.size.x / 2.0
		var pts := PackedVector2Array([Vector2(r.position.x, r.end.y), Vector2(r.position.x, top)])
		for a in 9:
			pts.append(Vector2(r.get_center().x, top) + Vector2(-cos(a * PI / 8.0), -sin(a * PI / 8.0)) * r.size.x / 2.0)
		pts.append(Vector2(r.end.x, r.end.y))
		_canvas.draw_polyline(pts, Color(0.55, 0.45, 0.3), 1.0)


## A case card in the close-up: number, silhouette, name and the three lamps.
func _draw_card(i: int) -> void:
	var cv := _canvas
	var c: Dictionary = _cases[i]
	var r: Rect2 = c.rect
	cv.draw_rect(r, Color(0.2, 0.15, 0.1))
	cv.draw_rect(r, AMBER if i == _selected else (Color(0.6, 0.8, 0.5) if c.confirmed else Color(0.45, 0.35, 0.2)), false)
	var icon := Rect2(r.position + Vector2(3, 3), Vector2(16, 16))
	var size: Vector2 = c.shadows[0].size if not c.shadows.is_empty() else icon.size
	var fit := minf(icon.size.x / size.x, icon.size.y / size.y)
	_draw_shape(c, Rect2(icon.get_center() - size * fit / 2.0, size * fit), Color(0.85, 0.8, 0.68), true)
	var font := get_theme_default_font()
	cv.draw_string(font, r.position + Vector2(22, 10), "%d %s" % [i + 1, c.name], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24, 8, Color(0.95, 0.9, 0.8))
	for k in 3:
		var p := r.position + Vector2(30 + k * 12, r.size.y - 6)
		cv.draw_rect(Rect2(p - Vector2(4, 1), Vector2(8, 2)), Color(0.4, 0.32, 0.22))
		if k == c.lamp:
			cv.draw_circle(p + Vector2(0, -2), 4.0, Color(AMBER, 0.3))
			cv.draw_circle(p + Vector2(0, -2), 1.5, AMBER)


## A shadow: the silhouette art if it exists, else a placeholder shape.
func _draw_shape(c: Dictionary, r: Rect2, color: Color, solid: bool) -> void:
	var cv := _canvas
	if c.silhouette:
		cv.draw_texture_rect(c.silhouette, r, false, color)
		return
	var id: String = c.silhouette_id.to_lower()
	if "moon" in id:
		var radius := minf(r.size.x, r.size.y) / 2.0
		cv.draw_circle(r.get_center(), radius, color)
		cv.draw_circle(r.get_center() + Vector2(radius * 0.45, -radius * 0.2), radius * 0.85, PAPER if r.intersects(_picture_rect) else Color(0.1, 0.1, 0.1))
	elif "tree" in id or "forest" in id:
		for k in 3:
			var w := r.size.x / 3.0
			var x := r.position.x + w * k
			cv.draw_colored_polygon(PackedVector2Array([Vector2(x + w / 2, r.position.y + (k % 2) * 3), Vector2(x + w, r.end.y), Vector2(x, r.end.y)]), color)
	elif "cottage" in id or "house" in id:
		var roof := r.position.y + r.size.y * 0.4
		cv.draw_colored_polygon(PackedVector2Array([Vector2(r.position.x, roof), r.position + Vector2(r.size.x / 2, 0), Vector2(r.end.x, roof)]), color)
		cv.draw_rect(Rect2(r.position.x + 2, roof, r.size.x - 4, r.end.y - roof), color)
	else:
		cv.draw_rect(r, color)
	if not solid:
		cv.draw_rect(r, Color(color, 0.8), false)


## Placeholder picture clues where each shadow belongs: a pond under the moon,
## stumps under the trees, and a path ending at the cottage.
func _draw_clue(c: Dictionary) -> void:
	var cv := _canvas
	var r: Rect2 = c.shadows[c.answer]
	var ground := _picture_rect.end.y - 5
	var id: String = c.silhouette_id.to_lower()
	if "moon" in id:
		cv.draw_rect(Rect2(r.position.x - 4, ground - 1, r.size.x + 8, 5), Color(0.45, 0.6, 0.7))
		cv.draw_circle(Vector2(r.get_center().x, ground + 1), 2.0, Color(0.9, 0.9, 0.75))
	elif "tree" in id or "forest" in id:
		for k in 3:
			cv.draw_rect(Rect2(r.position.x + r.size.x / 3.0 * k + r.size.x / 6.0 - 2, ground, 4, 3), Color(0.45, 0.32, 0.2))
	elif "cottage" in id or "house" in id:
		var path := PackedVector2Array([Vector2(_picture_rect.position.x + 10, _picture_rect.end.y), Vector2(r.get_center().x - 20, ground + 2), Vector2(r.get_center().x, r.end.y)])
		cv.draw_polyline(path, Color(0.6, 0.5, 0.35), 2)
