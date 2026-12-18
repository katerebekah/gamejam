extends Minigame
## Light search: sweep the light circle over the search area with the mouse or
## arrow keys, and click (or press Enter) on the hidden target. Clicking a decoy
## reports a wrong move. Things only show inside the light circle, fading at its edge.
## Settings: target ("key" or "crumbs"), decoys (count), area ([x, y, w, h]),
## background (asset id to search over, default the room's), speed (arrow-key
## pixels per second, default 90), wrong_cost (read by the game).

const DEFAULT_AREA := [8, 16, 304, 100]
const DEFAULT_RADIUS := 28.0
const ITEM_SIZE := Vector2(14, 10)
const DECOY_COLORS := [Color(0.55, 0.5, 0.42), Color(0.45, 0.38, 0.3), Color(0.6, 0.6, 0.55)]

var _area: Rect2
var _light := Vector2(160, 66)
var _speed := 90.0
var _target := "key"
var _target_rect: Rect2
var _decoys: Array[Rect2] = []
var _layer: Control


func begin() -> void:
	var a: Array = settings.get("area", DEFAULT_AREA)
	_area = Rect2(a[0], a[1], a[2], a[3])
	_target = settings.get("target", "key")
	_speed = float(settings.get("speed", 90))
	_light = _area.get_center()
	_layer = Control.new()
	_layer.set_anchors_preset(PRESET_FULL_RECT)
	_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_layer.draw.connect(_draw_things)
	add_child(_layer)
	var bg := Assets.texture(settings.get("background", ""))
	if bg:
		var rect := TextureRect.new()
		rect.texture = bg
		rect.mouse_filter = MOUSE_FILTER_IGNORE
		_layer.add_child(rect)
		_layer.move_child(rect, 0)
	_place_things(int(settings.get("decoys", 3)))
	MinigameUI.label(self, "Sweep the light. Click what you find.", Vector2(8, 106), Vector2(240, 10), HORIZONTAL_ALIGNMENT_LEFT)
	MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP
	_move_light(_light)


func _place_things(decoys: int) -> void:
	var taken: Array[Rect2] = []
	_target_rect = _free_rect(taken, Vector2(40, 10) if _target == "crumbs" else ITEM_SIZE)
	taken.append(_target_rect.grow(6))
	for i in decoys:
		var r := _free_rect(taken, ITEM_SIZE)
		taken.append(r.grow(6))
		_decoys.append(r)


func _free_rect(taken: Array[Rect2], size: Vector2) -> Rect2:
	var r := Rect2()
	for attempt in 40:
		r = Rect2(Vector2(randf_range(_area.position.x, _area.end.x - size.x), randf_range(_area.position.y, _area.end.y - size.y)), size)
		if not taken.any(func(t: Rect2): return t.intersects(r)):
			break
	return r


func _draw_things() -> void:
	for i in _decoys.size():
		var r := _decoys[i]
		var a := _lit(r)
		if a > 0.0:
			_layer.draw_rect(r, Color(DECOY_COLORS[i % DECOY_COLORS.size()], a))
			_layer.draw_rect(r, Color(0.2, 0.17, 0.12, a), false)
	var r := _target_rect
	var alpha := _lit(r)
	if alpha <= 0.0:
		return
	if _target == "crumbs":
		for i in 6:
			_layer.draw_circle(r.position + Vector2(3 + i * 7, 5 + (2 if i % 2 else -2)), 1.5, Color(0.85, 0.7, 0.4, alpha))
	else:
		var c := Color(0.95, 0.8, 0.3, alpha)
		_layer.draw_circle(r.position + Vector2(3, 5), 3, c)
		_layer.draw_line(r.position + Vector2(5, 5), r.position + Vector2(14, 5), c, 2)
		_layer.draw_line(r.position + Vector2(11, 5), r.position + Vector2(11, 8), c, 1)


## How much the light shows a thing: 1 near the center, fading to 0 at the edge.
func _lit(r: Rect2) -> float:
	var nearest := _light.clamp(r.position, r.end)
	var radius := _radius()
	return 1.0 - smoothstep(radius * 0.6, radius, nearest.distance_to(_light))


func _radius() -> float:
	var r := screen.light_radius() if screen else 0.0
	if r <= 0.0:
		return DEFAULT_RADIUS
	return minf(r, 1000.0)  # 400 or more already covers the whole screen.


func _move_light(pos: Vector2) -> void:
	_light = pos.clamp(Vector2.ZERO, MinigameUI.SCREEN)
	if screen:
		screen.set_light_center(_light)
	_layer.queue_redraw()


func _process(delta: float) -> void:
	if is_done():
		return
	var dir := Input.get_vector("ui_left", "ui_right", "menu_up", "menu_down")
	if dir != Vector2.ZERO:
		_move_light(_light + dir * _speed * delta)


func _gui_input(event: InputEvent) -> void:
	if is_done():
		return
	if event is InputEventMouseMotion:
		_move_light(event.position)
	elif event.is_action_pressed("click"):
		accept_event()
		_move_light(event.position)
		_look_at(event.position)


func _unhandled_input(event: InputEvent) -> void:
	if is_done():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
	elif event.is_action_pressed("confirm"):
		get_viewport().set_input_as_handled()
		_look_at(_light)


## The player looks at `pos`: only what the light reaches counts.
func _look_at(pos: Vector2) -> void:
	if pos.distance_to(_light) > _radius():
		return
	if _target_rect.grow(3).has_point(pos):
		finish(true)
		return
	for r in _decoys:
		if r.grow(2).has_point(pos):
			_decoys.erase(r)  # Turned over: nothing there.
			_layer.queue_redraw()
			report_wrong()
			return
