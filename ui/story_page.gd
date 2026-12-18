extends Control
## A storybook page in the woodcut voice of the tale, over the whole screen:
## parchment, a double ink frame, a blackletter title, the page's woodcut, and
## its text. Also draws the end card. Missing woodcut art shows a hatched
## stand-in labeled with its asset id.

const PARCHMENT := Color("e9dcbc")
const PARCHMENT_DARK := Color("d6c49a")
const INK := Color("2b2118")
const ART_RECT := Rect2(96, 27, 128, 96)

var _title: Label
var _art: TextureRect
var _art_id := ""
var _text: Label
var _footer: Label


func setup(body_font: Font, story_font: Font) -> void:
	position = Vector2.ZERO
	size = Vector2(320, 180)
	mouse_filter = MOUSE_FILTER_IGNORE
	_title = _label(Rect2(12, 5, 296, 21), story_font, 21)
	_art = TextureRect.new()
	_art.position = ART_RECT.position
	_art.size = ART_RECT.size
	add_child(_art)
	_text = _label(Rect2(24, 127, 272, 37), body_font, 8)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer = _label(Rect2(12, 164, 296, 9), body_font, 8)
	hide()


func show_page(page: Dictionary) -> void:
	_title.position.y = 5
	_title.size.y = 21
	_title.add_theme_font_size_override("font_size", 21)
	_title.text = page.title
	_art_id = page.art
	_art.texture = Assets.texture(page.art)
	_art.show()
	_text.position.y = 127
	_text.text = page.text
	_footer.position.y = 164
	_footer.text = "~ %d ~" % page.number
	_open()


## The end card: title and thanks centered inside the border, the prompt near
## its bottom with the same margin as the title has at the top of a page.
func show_end() -> void:
	_title.position.y = 58
	_title.size.y = 42
	_title.add_theme_font_size_override("font_size", 42)
	_title.text = "The End"
	_art_id = ""
	# Clear the last page's woodcut too, or its frame still draws.
	_art.texture = null
	_art.hide()
	_text.position.y = 106
	_text.text = "Thank you for playing."
	_footer.position.y = 157
	_footer.text = "Click or press Enter"
	_open()


func _open() -> void:
	queue_redraw()
	show()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PARCHMENT)
	draw_rect(Rect2(3, 3, 314, 174), INK, false, 1.0)
	draw_rect(Rect2(6, 6, 308, 168), INK, false, 1.0)
	for corner in [Vector2(3, 3), Vector2(313, 3), Vector2(3, 173), Vector2(313, 173)]:
		draw_rect(Rect2(corner, Vector2(4, 4)), INK)
	if _art_id.is_empty() or _art.texture:
		if _art.texture:
			draw_rect(ART_RECT.grow(1), INK, false, 1.0)
		return
	# Stand-in woodcut: ink frame, diagonal hatching, and the asset id.
	draw_rect(ART_RECT, PARCHMENT_DARK)
	for x in range(-int(ART_RECT.size.y), int(ART_RECT.size.x), 4):
		var a := Vector2(maxf(x, 0), maxf(-x, 0))
		var b := Vector2(minf(x + ART_RECT.size.y, ART_RECT.size.x), minf(ART_RECT.size.x - x, ART_RECT.size.y))
		draw_line(ART_RECT.position + a, ART_RECT.position + b, INK.lerp(PARCHMENT_DARK, 0.55), 1.0)
	draw_rect(ART_RECT, INK, false, 1.0)
	var font := _footer.get_theme_font("font")
	var tag := "[%s]" % _art_id
	var w := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var box := Rect2(ART_RECT.get_center().x - w / 2 - 3, ART_RECT.get_center().y - 6, w + 6, 11)
	draw_rect(box, PARCHMENT)
	draw_rect(box, INK, false, 1.0)
	draw_string(font, Vector2(box.position.x + 3, box.position.y + 8), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, INK)


func _label(rect: Rect2, font: Font, font_size: int) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", INK)
	label.add_theme_constant_override("line_spacing", 0)
	add_child(label)
	return label
