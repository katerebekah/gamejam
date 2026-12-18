extends Minigame
## Sequence: click the screens in the order of settings.items. A wrong click
## turns every screen dark again and reports a wrong move.
## Settings: items (the words in the right order), shuffle (default true),
## layout (the same words in the order the screens appear left to right; it
## replaces shuffle),
## prompt (the line above the screens), wrong_cost (read by the game).
## screens: optional [x, y, w, h] rects over the monitors in the room art, one
## per layout entry, left to right. When set, the box row isn't drawn: each rect
## is a clickable screen with its word on it, outlined on hover and focus, and
## it fills with a soft glow when woken. The glow leaves out the top-right
## NOTE x NOTE pixels, where each monitor's sticky note sits.

const DEFAULT_ITEMS := ["Once", "upon", "a", "time", "there"]
const GAP := 4.0
const SCREEN_H := 36.0
const NOTE := 4.0
const GLOW := Color(0.55, 0.95, 0.85, 0.5)
const GLOW_EDGE := Color(0.8, 1.0, 0.92, 0.9)

var _items: Array = []
var _buttons: Array[Button] = []
var _slot_item: Array[int] = []  # slot -> index into _items
var _next := 0
var _dark_box := StyleBoxFlat.new()
var _lit_box := StyleBoxFlat.new()
var _hover_box := StyleBoxFlat.new()


func begin() -> void:
	_items = settings.get("items", DEFAULT_ITEMS)
	_dark_box.bg_color = Color(0.05, 0.07, 0.1)
	_dark_box.border_color = Color(0.3, 0.32, 0.36)
	_dark_box.set_border_width_all(1)
	_lit_box.bg_color = Color(0.2, 0.55, 0.35)
	_lit_box.border_color = Color(0.6, 1.0, 0.7)
	_lit_box.set_border_width_all(1)
	var count := _items.size()
	var layout: Array = settings.get("layout", [])
	if not layout.is_empty():
		# Each screen shows the next unused item with its word, so repeated words work.
		var used := {}
		for word in layout:
			for i in count:
				if _items[i] == word and not used.has(i):
					used[i] = true
					_slot_item.append(i)
					break
		if _slot_item.size() != count:
			push_error("sequence: layout %s doesn't hold the same words as items %s" % [layout, _items])
			_slot_item.clear()
	if _slot_item.is_empty():
		for i in count:
			_slot_item.append(i)
		if settings.get("shuffle", true):
			_slot_item.shuffle()
	MinigameUI.label(self, settings.get("prompt", "Wake the screens the way a story wakes."), Vector2(8, 22), Vector2(304, 20))
	var screens: Array = settings.get("screens", [])
	if not screens.is_empty() and screens.size() != count:
		push_error("sequence: %d screens for %d items; drawing boxes instead" % [screens.size(), count])
		screens = []
	if screens.is_empty():
		_make_boxes(count)
	else:
		_make_screens(screens)
	_darken_all()
	_buttons[0].grab_focus()
	MinigameUI.back_button(self)


func _make_boxes(count: int) -> void:
	var width := minf(56.0, (MinigameUI.SCREEN.x - 8.0 - GAP * (count - 1)) / count)
	var x := (MinigameUI.SCREEN.x - (width * count + GAP * (count - 1))) / 2.0
	for slot in count:
		var b := MinigameUI.button(self, "%d\n%s" % [slot + 1, _items[_slot_item[slot]]], Vector2(x + slot * (width + GAP), 52), Vector2(width, SCREEN_H), _press.bind(slot))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_buttons.append(b)


## Clickable screens over the monitors in the art. Dark screens are clear, so
## the art shows through; woken ones glow.
func _make_screens(screens: Array) -> void:
	_dark_box.draw_center = false
	_dark_box.set_border_width_all(0)
	_hover_box.draw_center = false
	_hover_box.border_color = Color(1.0, 0.85, 0.5)
	_hover_box.set_border_width_all(1)
	_lit_box.draw_center = false
	_lit_box.set_border_width_all(0)
	for slot in screens.size():
		var r: Array = screens[slot]
		var b := MinigameUI.button(self, "", Vector2(r[0], r[1]), Vector2(r[2], r[3]), _press.bind(slot))
		var word := MinigameUI.label(b, _items[_slot_item[slot]], Vector2(-8, 0), Vector2(r[2] + 16, r[3]))
		word.autowrap_mode = TextServer.AUTOWRAP_OFF
		word.add_theme_constant_override("outline_size", 3)
		word.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		word.size.y = 0
		word.position.y = (r[3] - word.get_combined_minimum_size().y) / 2.0
		b.draw.connect(_draw_glow.bind(b))
		_buttons.append(b)


## A woken screen's glow, notched at the top right so the sticky note shows.
func _draw_glow(b: Button) -> void:
	if not b.disabled:
		return
	var w := b.size.x
	var h := b.size.y
	b.draw_rect(Rect2(0, 0, w - NOTE, h), GLOW)
	b.draw_rect(Rect2(w - NOTE, NOTE, NOTE, h - NOTE), GLOW)
	b.draw_polyline(PackedVector2Array([Vector2(0.5, 0.5), Vector2(w - NOTE, 0.5), Vector2(w - NOTE, NOTE), Vector2(w - 0.5, NOTE), Vector2(w - 0.5, h - 0.5), Vector2(0.5, h - 0.5), Vector2(0.5, 0.5)]), GLOW_EDGE)


func _unhandled_input(event: InputEvent) -> void:
	if is_done():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
		return
	var slot := MinigameUI.chosen_index(event, _buttons.size())
	if slot >= 0:
		get_viewport().set_input_as_handled()
		_press(slot)


func _press(slot: int) -> void:
	var b := _buttons[slot]
	if is_done() or b.disabled:
		return
	# Compare words, so a repeated word ("a ... a") may wake either screen.
	if _items[_slot_item[slot]] == _items[_next]:
		_next += 1
		b.disabled = true
		for style in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(style, _lit_box)
		Audio.play_sfx("screen_on")
		if _next == _items.size():
			finish(true)
		else:
			_focus_next_dark()
		return
	_next = 0
	_darken_all()
	_buttons[0].grab_focus()
	report_wrong()


func _darken_all() -> void:
	var outline := _hover_box if not settings.get("screens", []).is_empty() else _dark_box
	for b in _buttons:
		b.disabled = false
		for style in ["normal", "pressed", "disabled"]:
			b.add_theme_stylebox_override(style, _dark_box)
		for style in ["hover", "focus"]:
			b.add_theme_stylebox_override(style, outline)


func _focus_next_dark() -> void:
	for b in _buttons:
		if not b.disabled:
			b.grab_focus()
			return
