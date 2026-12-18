extends Control
## Candle meter, 16x48. With the ui_candle art, it keeps the flame (the top
## FLAME_ROWS rows) and crops the wax below it as the candle burns. Without the
## art it draws a stand-in candle whose wax has one notch per unit.

const FLAME_ROWS := 12
const WAX := Color("efe3c4")
const WAX_SHADE := Color("c9b48a")
const DISH := Color("8a6a3a")
const FLAME := Color("ffb347")
const FLAME_CORE := Color("fff1a8")

var units := 0
var max_units := 0
var _texture: Texture2D
var _frame := 0


func _ready() -> void:
	custom_minimum_size = Vector2(16, 48)
	mouse_filter = MOUSE_FILTER_IGNORE
	_texture = Assets.texture("ui_candle")
	var timer := Timer.new()
	timer.wait_time = 0.15
	timer.autostart = true
	timer.timeout.connect(func():
		_frame += 1
		queue_redraw())
	add_child(timer)


func set_units(new_units: int, new_max: int) -> void:
	units = new_units
	max_units = new_max
	visible = max_units > 0
	queue_redraw()


func _draw() -> void:
	if max_units <= 0:
		return
	var fraction := clampf(float(units) / max_units, 0.0, 1.0)
	if _texture:
		var wax_h := roundi((48 - FLAME_ROWS) * fraction)
		var wax := Rect2(0, 48 - wax_h, 16, wax_h)
		draw_texture_rect_region(_texture, wax, wax)
		if units > 0:
			draw_texture_rect_region(_texture, Rect2(0, 48 - wax_h - FLAME_ROWS, 16, FLAME_ROWS), Rect2(0, 0, 16, FLAME_ROWS))
		return
	# Stand-in: a dish, a notched stub of wax, a wick, and a two-frame flame.
	draw_rect(Rect2(1, 45, 14, 2), DISH)
	draw_rect(Rect2(3, 47, 10, 1), DISH.darkened(0.4))
	var unit_h := 30.0 / max_units
	var wax_h := roundi(30 * fraction)
	var top := 45 - wax_h
	draw_rect(Rect2(5, top, 6, wax_h), WAX)
	draw_rect(Rect2(9, top, 2, wax_h), WAX_SHADE)
	for u in range(1, units):
		draw_rect(Rect2(5, 45 - roundi(u * unit_h), 6, 1), WAX_SHADE)
	draw_rect(Rect2(7, top - 2, 1, 2), Color.BLACK)
	if units > 0:
		var sway := _frame % 3 - 1
		draw_rect(Rect2(6 + sway, top - 7, 3, 4), FLAME)
		draw_rect(Rect2(7 + sway, top - 9, 1, 2), FLAME)
		draw_rect(Rect2(7, top - 5, 1, 2), FLAME_CORE)
