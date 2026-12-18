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
	_draw_panel()
	_draw_strip()
	for s in _sockets:
		_draw_socket(_socket_rect(s))
	# Cables first, then the plugs over their ends.
	for i in _cords.size():
		var p := _plug_rect(i)
		var top := Vector2(p.get_center().x, PANEL.position.y - 2)
		if _cords[i].socket >= 0:
			top.x = lerpf(top.x, PANEL.position.x + 30 + i * 20, 0.5)
		_draw_cable(top, Vector2(p.get_center().x, p.position.y), CABLE_COLORS[i % CABLE_COLORS.size()])
	for i in _cords.size():
		_draw_plug(i)


## Pixel-art pieces, drawn in a few flat shades with a 1 px light edge on top
## and a dark edge below, like the room art.
func _px(r: Rect2, color: Color) -> void:
	_canvas.draw_rect(Rect2(r.position.floor(), r.size.floor()), color)


## The patch of floor under the desk: dark boards in a wooden frame.
func _draw_panel() -> void:
	var r := PANEL
	_px(r, Color(0.2, 0.13, 0.08))  # Frame.
	_px(Rect2(r.position, Vector2(r.size.x, 1)), Color(0.45, 0.32, 0.2))
	_px(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), Color(0.1, 0.06, 0.04))
	var inner := r.grow(-2)
	_px(inner, Color(0.09, 0.08, 0.1, 0.97))
	for y in range(int(inner.position.y) + 5, int(inner.end.y), 6):  # Floorboards.
		_px(Rect2(inner.position.x, y, inner.size.x, 1), Color(0.14, 0.12, 0.14))
		for x in range(int(inner.position.x) + (y * 7) % 37, int(inner.end.x), 41):
			_px(Rect2(x, y - 5, 1, 5), Color(0.06, 0.05, 0.07))
	_px(Rect2(inner.position, Vector2(inner.size.x, 2)), Color(0.03, 0.03, 0.04, 0.9))  # The desk's shadow.


## The power strip: cream plastic with rounded ends, screws, its own cord
## and a red rocker switch.
func _draw_strip() -> void:
	var r := STRIP
	var line := Color(0.32, 0.27, 0.2)
	# Its own cord, out the left end to the wall.
	_draw_cable(Vector2(PANEL.position.x + 2, r.get_center().y + 3), Vector2(r.position.x, r.get_center().y), Color(0.85, 0.83, 0.78))
	_px(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.45))  # Shadow.
	_px(Rect2(r.position.x + 1, r.position.y, r.size.x - 2, r.size.y), line)
	_px(Rect2(r.position.x, r.position.y + 1, r.size.x, r.size.y - 2), line)
	var body := r.grow(-1)
	_px(body, Color(0.86, 0.82, 0.71))
	_px(Rect2(body.position, Vector2(body.size.x, 1)), Color(0.97, 0.94, 0.86))
	_px(Rect2(body.position.x, body.end.y - 2, body.size.x, 2), Color(0.69, 0.64, 0.54))
	_px(Rect2(body.position.x, body.position.y, 1, body.size.y - 2), Color(0.93, 0.9, 0.8))
	# A screw at the cord end.
	for x in [r.position.x + 4]:
		_px(Rect2(x, r.position.y + 5, 3, 3), Color(0.55, 0.52, 0.46))
		_px(Rect2(x, r.position.y + 6, 3, 1), Color(0.3, 0.28, 0.24))
	# The rocker switch in its dark housing.
	var sw := Rect2(r.end.x - 15, r.position.y + 2, 10, 10)
	_px(sw, Color(0.18, 0.15, 0.13))
	_px(Rect2(sw.position + Vector2(1, 1), Vector2(8, 4)), Color(0.92, 0.32, 0.25))
	_px(Rect2(sw.position + Vector2(1, 5), Vector2(8, 4)), Color(0.58, 0.13, 0.1))
	_px(Rect2(sw.position + Vector2(2, 1), Vector2(6, 1)), Color(1.0, 0.6, 0.5))
	_px(Rect2(sw.position + Vector2(4, 2), Vector2(2, 2)), Color(1.0, 0.9, 0.85))  # The "I".


## One socket: a recessed face with two slots and a round ground hole.
func _draw_socket(r: Rect2) -> void:
	_px(r, Color(0.6, 0.55, 0.46))
	var face := r.grow(-1)
	_px(face, Color(0.8, 0.76, 0.66))
	_px(Rect2(face.position, Vector2(face.size.x, 1)), Color(0.52, 0.48, 0.4))  # Shadow inside the recess.
	_px(Rect2(face.position, Vector2(1, face.size.y)), Color(0.6, 0.56, 0.47))
	var slot := Color(0.06, 0.05, 0.05)
	_px(Rect2(r.position + Vector2(3, 2), Vector2(1, 4)), slot)
	_px(Rect2(r.position + Vector2(8, 2), Vector2(1, 4)), slot)
	_px(Rect2(r.position + Vector2(5, 6), Vector2(2, 2)), slot)
	_px(Rect2(r.position + Vector2(5, 8), Vector2(2, 1)), Color(0.45, 0.41, 0.34))


## A cable sagging from `from` to `to`: dark outline, its color, a highlight.
func _draw_cable(from: Vector2, to: Vector2, color: Color) -> void:
	var mid := from.lerp(to, 0.5) + Vector2(0, 5)
	var pts := PackedVector2Array()
	for k in 9:
		var t := k / 8.0
		pts.append(from.lerp(mid, t).lerp(mid.lerp(to, t), t).floor() + Vector2(0.5, 0.5))
	_canvas.draw_polyline(pts, color.darkened(0.6), 4)
	_canvas.draw_polyline(pts, color, 2)
	var shine := PackedVector2Array()
	for q in pts:
		shine.append(q + Vector2(-1, -1))
	_canvas.draw_polyline(shine, color.lightened(0.35), 1)


## A plug: a grippy body with a strain relief, prongs showing while it dangles.
func _draw_plug(i: int) -> void:
	var p := _plug_rect(i)
	p.position = p.position.floor()
	var cable: Color = CABLE_COLORS[i % CABLE_COLORS.size()]
	var body := Color(0.24, 0.23, 0.22) if cable.v < 0.5 else Color(0.82, 0.8, 0.74)
	var plugged: bool = _cords[i].socket >= 0
	if plugged:
		_px(Rect2(p.position + Vector2(1, 1), p.size), Color(0, 0, 0, 0.5))
	else:
		for x in [3, 6]:  # Brass prongs.
			_px(Rect2(p.position + Vector2(x, p.size.y), Vector2(1, 3)), Color(0.85, 0.72, 0.4))
			_px(Rect2(p.position + Vector2(x, p.size.y + 2), Vector2(1, 1)), Color(0.55, 0.45, 0.25))
	_px(Rect2(p.position + Vector2(3, -2), Vector2(4, 2)), body.darkened(0.25))  # Strain relief.
	_px(p, body.darkened(0.55))
	var inner := p.grow(-1)
	_px(inner, body)
	_px(Rect2(inner.position, Vector2(inner.size.x, 1)), body.lightened(0.3))
	_px(Rect2(inner.position.x, inner.end.y - 1, inner.size.x, 1), body.darkened(0.3))
	for x in [2, 4, 6]:  # Grip ridges.
		_px(Rect2(inner.position + Vector2(x, 2), Vector2(1, inner.size.y - 3)), body.darkened(0.2))
	if i == _selected or i == _hover:
		_canvas.draw_rect(p.grow(1.5), AMBER, false, 1.0)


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
