extends Minigame
## Sequence: click the screens in the order of settings.items. A wrong click
## turns every screen dark again and reports a wrong move.
## Settings: items (the words in the right order), shuffle (default true),
## layout (the same words in the order the screens appear left to right; it
## replaces shuffle),
## prompt (the line above the screens), wrong_cost (read by the game).
## screens: optional [x, y, w, h] rects over the monitors in the room art, one
## per layout entry, left to right. When set, the box row isn't drawn: each rect
## is a clickable screen, outlined on hover and focus. The words are on the
## sticky notes in the art, so hovering or focusing a screen shows a big
## close-up of its note above it. closeup: "note" (default, a yellow sticky
## note) or "spine" (the word as a title on a cloth book spine). A woken screen fills with a soft glow. The glow leaves out the top-right
## NOTE x NOTE pixels, where each monitor's sticky note sits.

const DEFAULT_ITEMS := ["Once", "upon", "a", "time", "there"]
const GAP := 4.0
const SCREEN_H := 36.0
const NOTE := 4.0
const GLOW := Color(0.55, 0.95, 0.85, 0.5)
const GLOW_EDGE := Color(0.8, 1.0, 0.92, 0.9)
const NOTE_SIZE := Vector2(56, 28)

var _items: Array = []
var _buttons: Array[Button] = []
var _slot_item: Array[int] = []  # slot -> index into _items
var _next := 0
var _dark_box := StyleBoxFlat.new()
var _lit_box := StyleBoxFlat.new()
var _hover_box := StyleBoxFlat.new()
var _screens: Array = []
## The close-up of the focused screen's sticky note.
var _note: Label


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
	var prompt := MinigameUI.label(self, settings.get("prompt", "Wake the screens the way a story wakes."), Vector2(8, 22), Vector2(304, 20))
	_screens = settings.get("screens", [])
	if not _screens.is_empty() and _screens.size() != count:
		push_error("sequence: %d screens for %d items; drawing boxes instead" % [_screens.size(), count])
		_screens = []
	if _screens.is_empty():
		_make_boxes(count)
	else:
		prompt.position = Vector2(40, 2)  # Top, clear of the note close-ups.
		prompt.size = Vector2(240, 10)
		_make_screens(_screens)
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
		b.draw.connect(_draw_glow.bind(b))
		b.mouse_entered.connect(b.grab_focus)  # Hover and keyboard focus show the same note.
		b.focus_entered.connect(_show_note.bind(slot))
		_buttons.append(b)
	_note = MinigameUI.label(self, "", Vector2.ZERO, NOTE_SIZE)
	_note.autowrap_mode = TextServer.AUTOWRAP_OFF
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.add_theme_font_size_override("font_size", 16)
	var paper := StyleBoxFlat.new()
	if settings.get("closeup", "note") == "spine":
		_note.add_theme_color_override("font_color", Color(0.98, 0.85, 0.5))
		_note.add_theme_font_size_override("font_size", 8)
		paper.bg_color = Color(0.45, 0.13, 0.12)
		paper.border_color = Color(0.85, 0.66, 0.3)  # Gilt bands at either end.
		paper.border_width_left = 3
		paper.border_width_right = 3
		paper.border_width_top = 1
		paper.border_width_bottom = 1
		paper.content_margin_left = 8
		paper.content_margin_right = 8
	else:
		_note.add_theme_color_override("font_color", Color(0.22, 0.16, 0.08))
		paper.bg_color = Color(0.98, 0.86, 0.32)
		paper.border_color = Color(0.78, 0.6, 0.16)
		paper.set_border_width_all(1)
	paper.shadow_color = Color(0, 0, 0, 0.55)
	paper.shadow_size = 1
	paper.shadow_offset = Vector2(2, 2)
	_note.add_theme_stylebox_override("normal", paper)
	_note.hide()


## Shows the sticky note of the screen in `slot`, large, above the monitor.
func _show_note(slot: int) -> void:
	var r: Array = _screens[slot]
	_note.text = _items[_slot_item[slot]]
	# Wide enough for a long title such as "Hansel and Gretel".
	var size := Vector2(maxf(NOTE_SIZE.x, _note.get_theme_font("font").get_string_size(_note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _note.get_theme_font_size("font_size")).x + 20), NOTE_SIZE.y)
	_note.size = size
	_note.position = Vector2(clampf(r[0] + r[2] / 2.0 - size.x / 2.0, 4, MinigameUI.SCREEN.x - size.x - 4), maxf(14, r[1] - size.y - 6))
	_note.show()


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
