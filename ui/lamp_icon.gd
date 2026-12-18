extends Control
## Lamp icon, 16x16: the ui_lamp art, or a stand-in terracotta oil lamp.

const CLAY := Color("b5603a")
const CLAY_DARK := Color("6e3420")
const FLAME := Color("fff1c2")

var _texture: Texture2D


func _ready() -> void:
	custom_minimum_size = Vector2(16, 16)
	mouse_filter = MOUSE_FILTER_IGNORE
	_texture = Assets.texture("ui_lamp")


func _draw() -> void:
	if _texture:
		draw_texture(_texture, Vector2.ZERO)
		return
	draw_rect(Rect2(2, 9, 10, 3), CLAY)
	draw_rect(Rect2(3, 12, 8, 1), CLAY_DARK)
	draw_rect(Rect2(5, 8, 4, 1), CLAY_DARK)
	draw_rect(Rect2(12, 9, 3, 2), CLAY)
	draw_rect(Rect2(0, 9, 2, 1), CLAY_DARK)
	draw_rect(Rect2(14, 6, 1, 3), FLAME)
	draw_rect(Rect2(13, 7, 3, 2), FLAME)
