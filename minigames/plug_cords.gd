extends Minigame
## Plug cords: a close-up of a power strip with `sockets` sockets and more
## dangling cords than sockets. Click a cord, then a socket, to plug it in (or
## press the cord's number key to plug it into the next free socket). Pointing
## at a cord highlights the device it leads to, its `rect` in the room art, and
## names it. An unneeded cord is a wrong move: its `text` shows and it pops back
## out. Plugging in every `needed` cord wins. A cord's `lit` is an asset id
## drawn over the whole scene while that cord is in a socket, such as a
## device's standby light; while its art is missing, a warm glow shows at its `rect`.
## Settings: sockets (default 4), cords: [{name, rect: [x, y, w, h], needed,
## text, lit}], prompt, background (asset id drawn behind, default the room's),
## wrong_cost (read by the game).

const PANEL := Rect2(40, 86, 240, 32)  # Below the desk, so the devices stay visible.
const STRIP := Rect2(60, 102, 200, 14)
const PLUG := Vector2(10, 8)
const PLUG_Y := 90.0
const AMBER := Color(1.0, 0.8, 0.45)
const CABLE_COLORS := [Color(0.15, 0.15, 0.17), Color(0.85, 0.83, 0.78), Color(0.55, 0.2, 0.15), Color(0.2, 0.3, 0.5)]

## Each cord: {name, rect: Rect2, needed, text, socket (-1 when dangling)}.
var _cords: Array[Dictionary] = []
var _sockets := 4
var _selected := -1
var _hover := -1
var _busy := false
var _canvas: Control
var _name: Label
var _back: Button


func begin() -> void:
	_sockets = int(settings.get("sockets", 4))
	for c in settings.get("cords", []):
		var r: Array = c.get("rect", [0, 0, 0, 0])
		_cords.append({"name": c.get("name", ""), "rect": Rect2(r[0], r[1], r[2], r[3]), "needed": c.get("needed", false), "text": c.get("text", ""), "lit_id": c.get("lit", ""), "lit": Assets.texture(c.get("lit", "")), "socket": -1})
	var needed := _cords.filter(func(c): return c.needed).size()
	if needed > _sockets:
		push_error("plug_cords: %d needed cords but only %d sockets" % [needed, _sockets])
	var bg := Assets.texture(settings.get("background", ""))
	if bg:
		var rect := TextureRect.new()
		rect.texture = bg
		rect.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(rect)
	_canvas = Control.new()
	_canvas.set_anchors_preset(PRESET_FULL_RECT)
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	MinigameUI.label(self, settings.get("prompt", "Plug in the cords that matter."), Vector2(40, 2), Vector2(240, 10))
	_name = MinigameUI.label(self, "", Vector2(40, 13), Vector2(240, 10))
	_name.add_theme_color_override("font_color", AMBER)
	_back = MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP


func _plug_rect(i: int) -> Rect2:
	var c: Dictionary = _cords[i]
	if c.socket >= 0:
		return Rect2(_socket_rect(c.socket).get_center() - PLUG / 2.0, PLUG)
	var step := (PANEL.size.x - 16) / _cords.size()
	var x := PANEL.position.x + 8 + step * (i + 0.5) - PLUG.x / 2.0
	return Rect2(x, PLUG_Y - (3 if i == _selected else 0), PLUG.x, PLUG.y)


func _socket_rect(s: int) -> Rect2:
	var step := STRIP.size.x / _sockets
	return Rect2(STRIP.position.x + step * (s + 0.5) - 6, STRIP.position.y + 2, 12, 10)


func _draw_all() -> void:
	for c in _cords:
		if c.socket >= 0 and not c.lit_id.is_empty():
			if c.lit:
				_canvas.draw_texture_rect(c.lit, Rect2(Vector2.ZERO, MinigameUI.SCREEN), false)
			else:
				for ring in 6:
					_canvas.draw_circle(c.rect.get_center(), c.rect.size.length() / 2.0 + ring * 3, Color(1.0, 0.85, 0.5, 0.12))
	# The device the pointed-at (or picked) cord leads to.
	var shown := _hover if _hover >= 0 else _selected
	if shown >= 0:
		var d: Rect2 = _cords[shown].rect
		_canvas.draw_rect(d, Color(AMBER, 0.18))
		for ring in 3:
			_canvas.draw_rect(d.grow(ring), Color(AMBER, 0.8 - ring * 0.25), false)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.08, 0.07, 0.06, 0.94)
	panel.border_color = Color(0.4, 0.32, 0.22)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(2)
	_canvas.draw_style_box(panel, PANEL)
	_canvas.draw_rect(STRIP, Color(0.88, 0.85, 0.76))
	_canvas.draw_rect(STRIP, Color(0.55, 0.5, 0.42), false)
	_canvas.draw_rect(Rect2(STRIP.end.x - 14, STRIP.position.y + 3, 8, 8), Color(0.75, 0.2, 0.15))  # The switch.
	for s in _sockets:
		var r := _socket_rect(s)
		_canvas.draw_rect(r, Color(0.3, 0.28, 0.25))
		_canvas.draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(2, 4)), Color(0.05, 0.05, 0.05))
		_canvas.draw_rect(Rect2(r.position + Vector2(7, 3), Vector2(2, 4)), Color(0.05, 0.05, 0.05))
	for i in _cords.size():
		var p := _plug_rect(i)
		var color: Color = CABLE_COLORS[i % CABLE_COLORS.size()]
		var top := Vector2(p.get_center().x, PANEL.position.y)
		if _cords[i].socket >= 0:
			top.x = lerpf(top.x, PANEL.position.x + 30 + i * 20, 0.5)
		_canvas.draw_polyline(PackedVector2Array([top, top.lerp(Vector2(p.get_center().x, p.position.y), 0.5) + Vector2(0, 4), Vector2(p.get_center().x, p.position.y)]), color, 2)
		_canvas.draw_rect(p, Color(0.2, 0.19, 0.18) if color.v < 0.5 else Color(0.7, 0.68, 0.62))
		if i == _selected or i == _hover:
			_canvas.draw_rect(p.grow(1), AMBER, false)


func _cord_at(pos: Vector2) -> int:
	for i in _cords.size():
		if _cords[i].socket < 0 and _plug_rect(i).grow(3).has_point(pos):
			return i
	return -1


func _free_socket_at(pos: Vector2) -> int:
	for s in _sockets:
		if _socket_rect(s).grow(3).has_point(pos) and not _cords.any(func(c): return c.socket == s):
			return s
	return -1


func _set_hover(i: int) -> void:
	if i == _hover:
		return
	_hover = i
	var shown := _hover if _hover >= 0 else _selected
	_name.text = "%d  %s" % [shown + 1, _cords[shown].name] if shown >= 0 else ""
	_canvas.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _busy or is_done():
		return
	if event is InputEventMouseMotion:
		_set_hover(_cord_at(event.position))
	elif event.is_action_pressed("click"):
		accept_event()
		var cord := _cord_at(event.position)
		if cord >= 0:
			_selected = -1 if cord == _selected else cord
			_canvas.queue_redraw()
			return
		var socket := _free_socket_at(event.position)
		if socket >= 0 and _selected >= 0:
			_plug(_selected, socket)


func _unhandled_input(event: InputEvent) -> void:
	if _busy or is_done():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
		return
	var i := MinigameUI.chosen_index(event, _cords.size())
	if i >= 0 and _cords[i].socket < 0:
		get_viewport().set_input_as_handled()
		for s in _sockets:
			if not _cords.any(func(c): return c.socket == s):
				_plug(i, s)
				return


func _plug(i: int, socket: int) -> void:
	var cord: Dictionary = _cords[i]
	cord.socket = socket
	_selected = -1
	_hover = -1
	_canvas.queue_redraw()
	if cord.needed:
		Audio.play_sfx("lock_click")
		if _cords.all(func(c): return not c.needed or c.socket >= 0):
			finish(true)
		return
	await _say(cord.text if not cord.text.is_empty() else "Nothing happens. You pull it back out.")
	cord.socket = -1  # Pops back out.
	_canvas.queue_redraw()
	report_wrong()


## Shows a line. The strip ignores input meanwhile, so the screen can advance the text.
func _say(text: String) -> void:
	if not screen:
		return
	_busy = true
	_back.hide()
	mouse_filter = MOUSE_FILTER_IGNORE
	await screen.show_text(text, "", "")
	if not is_done():
		screen.clear_text()
	mouse_filter = MOUSE_FILTER_STOP
	_back.show()
	_busy = false
