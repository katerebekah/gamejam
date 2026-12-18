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
## shelf: true (with screens) shows a close-up of a bookshelf with one empty
## slot per item above the floor books. Any pick lifts that book and slides it,
## spine out, into the next slot. When the shelf is full it is checked: in order,
## it holds for a beat and succeeds; out of order, that is one wrong move, every
## book slides back to the floor, and a line shows. wrong_line: that line.
## wrong_lines_by_item: {item: line}, used instead when that item is the one
## fix: moving just it to its slot would put the whole shelf in order. speaker and mood: who says it.

const DEFAULT_ITEMS := ["Once", "upon", "a", "time", "there"]
const GAP := 4.0
const SCREEN_H := 36.0
const NOTE := 4.0
const GLOW := Color(0.55, 0.95, 0.85, 0.5)
const GLOW_EDGE := Color(0.8, 1.0, 0.92, 0.9)
const NOTE_SIZE := Vector2(56, 28)
const SHELF_Y := 14.0
const SHELF_H := 42.0
const HOLD := 0.9
const TAKEN := Color(0, 0, 0, 0.55)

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
var _shelf := false
## The empty slots on the shelf, filled left to right.
var _slots: Array[Rect2] = []
## True while a book is in the air; picks wait for it.
var _busy := false
## The floor slots of the books on the shelf, left to right, and their copies.
var _shelved: Array[int] = []
var _books: Array[Label] = []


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
	_shelf = settings.get("shelf", false)
	if _shelf:
		_make_shelf(count)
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
	_note.z_index = 10  # Above the screen's candle meter and lamp icon, top left.
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.add_theme_font_size_override("font_size", 16)
	var paper := StyleBoxFlat.new()
	if settings.get("closeup", "note") == "spine":
		_note.add_theme_color_override("font_color", Color(0.98, 0.85, 0.5))
		_note.add_theme_font_size_override("font_size", 8)
		paper = _spine_box(8)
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


## Cloth book spine with gilt bands at either end.
func _spine_box(margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.45, 0.13, 0.12)
	box.border_color = Color(0.85, 0.66, 0.3)
	box.border_width_left = 3
	box.border_width_right = 3
	box.border_width_top = 1
	box.border_width_bottom = 1
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = 0
	box.content_margin_bottom = 0
	return box


## The shelf close-up: a wooden case with a row of empty slots.
func _make_shelf(count: int) -> void:
	var wood := StyleBoxFlat.new()
	wood.bg_color = Color(0.2, 0.12, 0.07)
	wood.border_color = Color(0.45, 0.29, 0.15)
	wood.set_border_width_all(2)
	wood.border_width_bottom = 5  # The shelf board.
	wood.shadow_color = Color(0, 0, 0, 0.55)
	wood.shadow_size = 1
	wood.shadow_offset = Vector2(2, 2)
	_panel(Rect2(8, SHELF_Y, MinigameUI.SCREEN.x - 16, SHELF_H), wood)
	var gap := StyleBoxFlat.new()
	gap.bg_color = Color(0.1, 0.06, 0.04)
	gap.border_color = Color(0.3, 0.19, 0.1)
	gap.set_border_width_all(1)
	var w := minf(60.0, (MinigameUI.SCREEN.x - 28.0 - GAP * (count - 1)) / count)
	var x := (MinigameUI.SCREEN.x - (w * count + GAP * (count - 1))) / 2.0
	for i in count:
		var r := Rect2(x + i * (w + GAP), SHELF_Y + 4, w, SHELF_H - 11)
		_slots.append(r)
		_panel(r, gap)


func _panel(r: Rect2, box: StyleBox) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", box)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = r.position
	p.size = r.size
	add_child(p)


## A copy of the floor book in `slot`, spine out, ready to fly.
func _book(slot: int) -> Label:
	var b := _buttons[slot]
	var book := Label.new()
	book.text = _items[_slot_item[slot]]
	book.clip_text = true
	book.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	book.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	book.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	book.add_theme_stylebox_override("normal", _spine_box(3))
	book.add_theme_color_override("font_color", Color(0.98, 0.85, 0.5))
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(book)
	book.add_theme_font_size_override("font_size", 8)
	book.position = b.position
	book.size = b.size
	book.pivot_offset = b.size / 2.0
	return book


## Lifts the floor book in `slot` and slides it into the next empty slot.
## Once every slot is full, checks the order.
func _shelve(slot: int) -> void:
	_busy = true
	_note.hide()
	var book := _book(slot)
	var target := _slots[_shelved.size()]
	_shelved.append(slot)
	_books.append(book)
	var t := create_tween()
	t.tween_property(book, "position:y", book.position.y - 8, 0.15).set_ease(Tween.EASE_OUT)
	t.tween_property(book, "position", target.position, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(book, "size", target.size, 0.4).set_trans(Tween.TRANS_SINE)
	await t.finished
	Audio.play_sfx("books_shelve")
	if _shelved.size() < _items.size():
		_busy = false
		_focus_next_dark()
		return
	var line: Variant = _shelf_mistake()
	if line == null:
		await get_tree().create_timer(HOLD).timeout
		finish(true)
		return
	await get_tree().create_timer(HOLD / 2.0).timeout
	report_wrong()
	await _unshelve()
	if not is_done() and screen and not str(line).is_empty():
		var speaker: String = settings.get("speaker", "")
		await screen.show_text(line, speaker, Content.portrait(speaker, settings.get("mood", "")) if not speaker.is_empty() else "")
		if not is_done():
			screen.clear_text()
	_busy = false
	if not is_done():
		_buttons[0].grab_focus()


## null when the shelf is in order. Otherwise the line to show: the
## wrong_lines_by_item line of a book that is the one fix (moving just that
## book to its slot would put the whole shelf in order), else wrong_line.
func _shelf_mistake() -> Variant:
	var shelf: Array = []
	for slot in _shelved:
		shelf.append(_items[_slot_item[slot]])
	if shelf == _items:
		return null
	var by_item: Dictionary = settings.get("wrong_lines_by_item", {})
	for word in shelf:
		if by_item.has(word) and _without(shelf, word) == _without(_items, word):
			return by_item[word]
	return settings.get("wrong_line", "")


func _without(words: Array, word: String) -> Array:
	var rest := words.duplicate()
	rest.erase(word)
	return rest


## Slides every book off the shelf back to its place on the floor.
func _unshelve() -> void:
	var t := create_tween().set_parallel()
	for i in _books.size():
		var b := _buttons[_shelved[i]]
		t.tween_property(_books[i], "position", b.position, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN).set_delay(i * 0.06)
		t.tween_property(_books[i], "size", b.size, 0.45).set_trans(Tween.TRANS_SINE).set_delay(i * 0.06)
	await t.finished
	Audio.play_sfx("book_fall")
	for book in _books:
		book.queue_free()
	_books.clear()
	_shelved.clear()
	_darken_all()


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
	if _shelf:
		b.draw_rect(Rect2(Vector2.ZERO, b.size), TAKEN)  # The book has left the floor.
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
	if is_done() or b.disabled or _busy:
		return
	if _shelf:
		b.disabled = true
		for style in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(style, _lit_box)
		_shelve(slot)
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
