extends Minigame
## Sequence: click the screens in the order of settings.items. A wrong click
## turns every screen dark again and reports a wrong move.
## Settings: items (the words in the right order), shuffle (default true),
## layout (the same words in the order the screens appear left to right; it
## replaces shuffle),
## prompt (the line above the screens), wrong_cost (read by the game).

const DEFAULT_ITEMS := ["Once", "upon", "a", "time", "there"]
const GAP := 4.0
const SCREEN_H := 36.0

var _items: Array = []
var _buttons: Array[Button] = []
var _slot_item: Array[int] = []  # slot -> index into _items
var _next := 0
var _dark_box := StyleBoxFlat.new()
var _lit_box := StyleBoxFlat.new()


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
	var width := minf(56.0, (MinigameUI.SCREEN.x - 8.0 - GAP * (count - 1)) / count)
	var x := (MinigameUI.SCREEN.x - (width * count + GAP * (count - 1))) / 2.0
	for slot in count:
		var b := MinigameUI.button(self, "%d\n%s" % [slot + 1, _items[_slot_item[slot]]], Vector2(x + slot * (width + GAP), 52), Vector2(width, SCREEN_H), _press.bind(slot))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_buttons.append(b)
	_darken_all()
	_buttons[0].grab_focus()
	MinigameUI.back_button(self)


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
	for b in _buttons:
		b.disabled = false
		for style in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(style, _dark_box)


func _focus_next_dark() -> void:
	for b in _buttons:
		if not b.disabled:
			b.grab_focus()
			return
