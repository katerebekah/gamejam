extends Minigame
## Shadow cast: three glass cases, each with a lamp whose shadow falls on a
## framed picture. Each case has a slider with a handle: drag it (or pick a
## slider with up/down or 1-3 and move it with left/right) and the case's shadow
## slides the same way across the picture. The handle snaps to the case's three
## shadow positions. When every case's shadow is at its `answer`, the finished
## picture shows and the minigame succeeds. No wrong moves. A click on a case
## (not its slider), or Enter, shows its plaque line in the text box.
## Settings: picture (asset id), picture_rect [x, y, w, h], finished (asset id
## drawn over the picture on success), prompt, cases: [{name, label (the plaque
## line), silhouette (asset id), rect (the case in the art), shadow_rects (three
## rects: where the shadow falls with the lamp in each of its three places),
## answer (0-2, an index into shadow_rects), start (0-2, default 1)}].
## The slider's stops run left to right by where each shadow falls, whatever
## the order of shadow_rects.
## closeup: true shows the picture as a close-up over a dark wall instead of
## over the room art, with the cases as a column of cards on the left, each
## with its silhouette, name and slider; case rect is then ignored. Use a
## picture_rect such as [80, 6, 160, 96], with each case's three shadow_rects in
## the picture's three arches. Without closeup, each slider sits under its case.
## Missing art is drawn as placeholders, picked by words in the asset ids:
## "moon", "tree"/"forest", "cottage"/"house".

const AMBER := Color(1.0, 0.8, 0.45)
const PAPER := Color(0.86, 0.82, 0.7)
const INK := Color(0.12, 0.1, 0.09)
const CARD := Vector2(72, 28)
const GRAB := 6.0
## Draws with the draw call's color, shaped by the texture's alpha, added to
## what is below: dark silhouette art becomes light.
const LIGHT_SHADER := """shader_type canvas_item;
render_mode blend_add;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() { COLOR = vec4(tint.rgb * tint.a, 1.0) * texture(TEXTURE, UV).a; }
"""  # How far from the track a press still grabs the slider.

var _picture_rect := Rect2(60, 12, 200, 56)
var _picture: Texture2D
var _finished: Texture2D
var _finished_id := ""
## Each case: {name, label, silhouette_id, silhouette (Texture2D or null),
## rect, shadows: Array[Rect2], answer, lamp (an index into shadows),
## order (shadow indices left to right), pos (the handle, in stops 0-2),
## track (the slider's line: from, to)}.
var _cases: Array[Dictionary] = []
var _selected := 0
var _drag := -1
var _canvas: Control
var _light: Control
var _status: Label
var _hint: Label
var _back: Button
var _done_drawing := false
var _glow := 0.0
var _reveal := 0.0
var _busy := false
var _closeup := false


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
		var order := range(shadows.size())
		order.sort_custom(func(a, b): return shadows[a].position.x < shadows[b].position.x)
		var lamp := clampi(int(c.get("start", 1)), 0, shadows.size() - 1)
		_cases.append({
			"name": c.get("name", ""), "label": c.get("label", ""),
			"silhouette_id": c.get("silhouette", ""), "silhouette": Assets.texture(c.get("silhouette", "")),
			"rect": _rect(c.get("rect", [0, 0, 0, 0])), "shadows": shadows,
			"answer": int(c.get("answer", 1)), "lamp": lamp, "order": order, "pos": float(order.find(lamp)),
		})
	for i in _cases.size():
		var c: Dictionary = _cases[i]
		if _closeup:
			c.rect = Rect2(Vector2(4, 18 + i * (CARD.y + 4)), CARD)
			c.track = [c.rect.position + Vector2(26, 21), c.rect.position + Vector2(66, 21)]
		else:
			var y: float = c.rect.end.y + 7
			c.track = [Vector2(c.rect.position.x + 4, y), Vector2(c.rect.end.x - 4, y)]
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	# The solve's light: each shadow's shape in flat light, added over the picture.
	_light = Control.new()
	_light.set_anchors_preset(PRESET_FULL_RECT)
	_light.mouse_filter = MOUSE_FILTER_IGNORE
	var glow := ShaderMaterial.new()
	glow.shader = Shader.new()
	glow.shader.code = LIGHT_SHADER
	_light.material = glow
	_light.draw.connect(_draw_light)
	add_child(_light)
	_status = MinigameUI.label(self, "", Vector2(_picture_rect.position.x, 107) if _closeup else Vector2(20, 2), Vector2(_picture_rect.size.x, 10) if _closeup else Vector2(260, 10))
	if _closeup:
		_hint = MinigameUI.label(self, "Drag a slider. Click a case to read its plaque.", Vector2(_picture_rect.end.x + 6, 30), Vector2(MinigameUI.SCREEN.x - _picture_rect.end.x - 10, 60))
		_hint.size = Vector2(MinigameUI.SCREEN.x - _picture_rect.end.x - 10, 60)
		_hint.add_theme_color_override("font_color", Color(0.75, 0.7, 0.6))
	_back = MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP
	_refresh()


func _rect(r: Array) -> Rect2:
	return Rect2(r[0], r[1], r[2], r[3])


func _stops(c: Dictionary) -> int:
	return c.order.size()


## The point on the slider for handle position `pos` (in stops).
func _handle(c: Dictionary) -> Vector2:
	var n := maxi(1, _stops(c) - 1)
	return c.track[0].lerp(c.track[1], c.pos / n)


## The shadow drawn for the handle's position: between two stops while dragged.
func _shadow(c: Dictionary) -> Rect2:
	var n := _stops(c) - 1
	var k := clampi(int(floor(c.pos)), 0, maxi(0, n - 1))
	var a: Rect2 = c.shadows[c.order[k]]
	var b: Rect2 = c.shadows[c.order[mini(k + 1, n)]]
	var t := clampf(c.pos - k, 0.0, 1.0)
	return Rect2(a.position.lerp(b.position, t), a.size.lerp(b.size, t))


func select(i: int) -> void:
	if _busy or is_done() or i < 0 or i >= _cases.size():
		return
	_selected = i
	_refresh()


## Moves case `i`'s handle to stop `k`, sliding the shadow there.
func _set_stop(i: int, k: int) -> void:
	var c: Dictionary = _cases[i]
	k = clampi(k, 0, _stops(c) - 1)
	var lamp: int = c.order[k]
	if lamp != c.lamp:
		Audio.play_sfx("selector_click")
	c.lamp = lamp
	create_tween().tween_method(func(p: float):
		c.pos = p
		_canvas.queue_redraw(), float(c.pos), float(k), 0.15)
	_refresh()
	if _cases.all(func(x): return x.lamp == x.answer):
		_win()


func _read_plaque(i: int) -> void:
	if _busy or not screen:
		return
	var text: String = _cases[i].label
	if text.is_empty():
		return
	_busy = true
	mouse_filter = MOUSE_FILTER_IGNORE
	await screen.show_text(text, "", "")
	if not is_done():
		screen.clear_text()
	mouse_filter = MOUSE_FILTER_STOP
	_busy = false
	_refresh()


## The solve plays once: the shadows light up (_glow 0 to 1), then the finished
## picture fades in over them and settles (_reveal 0 to 1). Set
## hold_on_success in the room so it stays through the success text.
func _win() -> void:
	_busy = true
	_done_drawing = true
	_status.text = ""
	_back.hide()  # Solved: Back would step out as unsolved.
	if _hint:
		_hint.hide()
	await get_tree().create_timer(0.2).timeout
	Audio.play_sfx("lock_click")
	var t := create_tween()
	t.tween_method(func(v: float):
		_glow = v
		_light.queue_redraw(), 0.0, 1.0, 0.7).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.25)
	t.tween_method(func(v: float):
		_reveal = v
		_light.queue_redraw()
		_canvas.queue_redraw(), 0.0, 1.0, 1.3).set_trans(Tween.TRANS_SINE)
	await t.finished
	await get_tree().create_timer(0.3).timeout
	# With hold_on_success the picture stays through the success text; clicks
	# from here on go to the text box.
	mouse_filter = MOUSE_FILTER_IGNORE
	finish(true)


func _refresh() -> void:
	if not _done_drawing:
		_status.text = settings.get("prompt", "Slide each lamp until its shadow fills an arch.")
	_canvas.queue_redraw()


func _track_hit(c: Dictionary, p: Vector2) -> bool:
	var r := Rect2(c.track[0], Vector2.ZERO).expand(c.track[1]).grow(GRAB)
	return r.has_point(p)


func _gui_input(event: InputEvent) -> void:
	if _busy or is_done():
		return
	if event is InputEventMouseMotion and _drag >= 0:
		accept_event()
		var c: Dictionary = _cases[_drag]
		var from: Vector2 = c.track[0]
		var to: Vector2 = c.track[1]
		var t := clampf((event.position.x - from.x) / maxf(1.0, to.x - from.x), 0.0, 1.0)
		c.pos = t * (_stops(c) - 1)
		var near: int = c.order[roundi(c.pos)]
		if near != c.lamp:  # A notch passes under the handle.
			c.lamp = near
			Audio.play_sfx("selector_click")
		_canvas.queue_redraw()
	elif event.is_action_pressed("click"):
		for i in _cases.size():
			var c: Dictionary = _cases[i]
			if _track_hit(c, event.position):
				accept_event()
				_selected = i
				_drag = i
				_gui_input(_motion(event.position))
				return
		for i in _cases.size():
			if _cases[i].rect.grow(2).has_point(event.position):
				accept_event()
				select(i)
				_read_plaque(i)
				return
	elif event.is_action_released("click") and _drag >= 0:
		accept_event()
		var i := _drag
		_drag = -1
		var c: Dictionary = _cases[i]
		_set_stop(i, roundi(c.pos))


func _motion(p: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = p
	return e


func _unhandled_input(event: InputEvent) -> void:
	if _busy or is_done() or _drag >= 0:
		return
	var handled := true
	var c: Dictionary = _cases[_selected] if _selected < _cases.size() else {}
	if event.is_action_pressed("ui_cancel"):
		finish(false)
	elif c.is_empty():
		handled = false
	elif event.is_action_pressed("ui_left"):
		_set_stop(_selected, roundi(c.pos) - 1)
	elif event.is_action_pressed("ui_right"):
		_set_stop(_selected, roundi(c.pos) + 1)
	elif event.is_action_pressed("ui_up"):
		select(posmod(_selected - 1, _cases.size()))
	elif event.is_action_pressed("ui_down"):
		select(posmod(_selected + 1, _cases.size()))
	elif event.is_action_pressed("confirm"):
		_read_plaque(_selected)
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
		_draw_shape(c, _shadow(c), Color(INK, 0.75 if i == _selected and not _done_drawing else 0.55), true)
	if _reveal > 0.0:
		if _finished:
			cv.draw_texture_rect(_finished, _picture_rect, false, Color(1, 1, 1, _reveal))
		else:
			# Placeholder woodcut: hatch the shadows in warm ink.
			for c in _cases:
				var r: Rect2 = c.shadows[c.lamp]
				for k in range(0, int(r.size.x + r.size.y), 3):
					var a := r.position + Vector2(k, 0)
					var b := r.position + Vector2(k - r.size.y, r.size.y)
					cv.draw_line(Vector2(clampf(a.x, r.position.x, r.end.x), a.y + maxf(0, a.x - r.end.x)), Vector2(clampf(b.x, r.position.x, r.end.x), b.y - maxf(0, r.position.x - b.x)), Color(0.55, 0.3, 0.1, 0.6 * _reveal))
	if _closeup:
		for i in _cases.size():
			_draw_card(i)
		return
	# The cases, their objects and sliders.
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
		_draw_slider(i)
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


## The solve's light: each shadow glows warm with a halo, then fades as the
## finished picture comes in.
func _draw_light() -> void:
	var a := _glow * (1.0 - _reveal)
	if a <= 0.0:
		return
	for c in _cases:
		var r := _shadow(c)
		for k in 3:
			_draw_shape(c, r.grow(2.0 + k * 2.5 * _glow), Color(1.0, 0.6, 0.2, 0.12 * a), true, _light)
		_draw_shape(c, r, Color(1.0, 0.8, 0.45, 0.7 * a), true, _light)


## A case card in the close-up: number, silhouette, name and its slider.
func _draw_card(i: int) -> void:
	var cv := _canvas
	var c: Dictionary = _cases[i]
	var r: Rect2 = c.rect
	cv.draw_rect(r, Color(0.2, 0.15, 0.1))
	cv.draw_rect(r, AMBER if i == _selected else Color(0.45, 0.35, 0.2), false)
	var icon := Rect2(r.position + Vector2(3, 3), Vector2(16, 16))
	var size: Vector2 = c.shadows[0].size if not c.shadows.is_empty() else icon.size
	var fit := minf(icon.size.x / size.x, icon.size.y / size.y)
	_draw_shape(c, Rect2(icon.get_center() - size * fit / 2.0, size * fit), Color(0.85, 0.8, 0.68), true)
	var font := get_theme_default_font()
	cv.draw_string(font, r.position + Vector2(22, 10), "%d %s" % [i + 1, c.name], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24, 8, Color(0.95, 0.9, 0.8))
	_draw_slider(i)


## A case's slider: a groove with a notch at each stop and a brass handle
## topped by the lit lamp.
func _draw_slider(i: int) -> void:
	var cv := _canvas
	var c: Dictionary = _cases[i]
	var from: Vector2 = c.track[0]
	var to: Vector2 = c.track[1]
	cv.draw_line(from, to, Color(0.08, 0.06, 0.04), 3.0)
	for k in _stops(c):
		var p: Vector2 = from.lerp(to, float(k) / maxi(1, _stops(c) - 1))
		cv.draw_line(p - Vector2(0, 3), p + Vector2(0, 3), Color(0.5, 0.4, 0.26), 1.0)
	var h := _handle(c)
	var live := i == _selected or i == _drag
	cv.draw_rect(Rect2(h - Vector2(3, 4), Vector2(6, 8)), AMBER if live else Color(0.7, 0.55, 0.3))
	cv.draw_rect(Rect2(h - Vector2(3, 4), Vector2(6, 8)), Color(0.25, 0.17, 0.08), false)
	cv.draw_circle(h - Vector2(0, 6), 3.5 if live else 2.5, Color(AMBER, 0.35))
	cv.draw_circle(h - Vector2(0, 6), 1.2, AMBER)


## A shadow: the silhouette art if it exists, else a placeholder shape.
func _draw_shape(c: Dictionary, r: Rect2, color: Color, solid: bool, cv: Control = _canvas) -> void:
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
