extends Minigame
## Correct the story: the speaker retells each page with one wrong detail, and
## the player picks the right detail from the options. A wrong pick shows the
## page's wrong_line, reports a wrong move, and lets the player pick again.
## Settings: speaker (default librarian), prompt (the line above the options;
## a page's own prompt overrides it for that page),
## pages: [{says, options, answer, wrong_line, right_line, prompt}], wrong_cost (read by the game).
## While the options show, "Read the pages" opens a small book of the story
## pages found so far (GameState.pages_found, by number). Click the page or
## use the arrows to turn it; Close, Enter, or Escape shuts the book.

const INK := Color(0.24, 0.16, 0.08)

signal _picked(index: int)

var _speaker := ""
var _box: VBoxContainer
var _header: Label
var _back: Button
var _option_count := 0
var _read: Button
var _book: Control
var _page: Control
var _page_art: TextureRect
var _page_text: Label
var _page_count: Label
var _book_index := 0
var _turning := false


func begin() -> void:
	_speaker = settings.get("speaker", "librarian")
	_header = MinigameUI.label(self, settings.get("prompt", "That's not right. It was..."), Vector2(80, 16), Vector2(200, 12))
	_box = VBoxContainer.new()
	_box.position = Vector2(80, 30)
	_box.size = Vector2(200, 60)
	_box.add_theme_constant_override("separation", 2)
	add_child(_box)
	_back = MinigameUI.back_button(self)
	_read = MinigameUI.button(self, "Read the pages", Vector2(80, 80), Vector2(84, 12), _open_book)
	_make_book()
	_show_options(false)
	_run()


func _run() -> void:
	for page in settings.get("pages", []):
		await _say(page.get("says", ""))
		if is_done():
			return
		while true:
			var options: Array = page.get("options", [])
			_header.text = page.get("prompt", settings.get("prompt", "That's not right. It was..."))
			var choice: int = await _choose(options)
			if is_done():
				return
			if options[choice] == page.get("answer", ""):
				break
			await _say(page.get("wrong_line", "Hm, no..."))
			if is_done():
				return
			report_wrong()
			if is_done():
				return
		if not page.get("right_line", "").is_empty():
			await _say(page.right_line)
			if is_done():
				return
	finish(true)


## Shows one line from the speaker. The options and Back hide meanwhile, so
## the player can only advance the text.
func _say(text: String) -> void:
	if text.is_empty():
		return
	_show_options(false)
	await screen.show_text(text, _speaker, Content.portrait(_speaker))


func _choose(options: Array) -> int:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	for i in options.size():
		var b := MinigameUI.button(_box, "%d %s" % [i + 1, options[i]], Vector2.ZERO, Vector2(200, 14), func(): _picked.emit(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_show_options(true)
	_box.get_child(0).grab_focus()
	var index: int = await _picked
	_show_options(false)
	return index


func _show_options(on: bool) -> void:
	_box.visible = on
	_header.visible = on
	_back.visible = on
	_read.visible = on
	if on:
		# Just under the last option, at its own size, so it never covers an option.
		_read.position = Vector2(_box.position.x, _box.position.y + _box.get_combined_minimum_size().y + 3)
		_read.reset_size()
	_option_count = _box.get_child_count() if on else 0


func _make_book() -> void:
	_book = Control.new()
	_book.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_book)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.size = Vector2(320, 120)
	_book.add_child(dim)
	_page = ColorRect.new()
	_page.color = Color(0.93, 0.87, 0.72)
	_page.position = Vector2(76, 13)  # Right of the speaker's portrait.
	_page.size = Vector2(240, 98)
	_page.pivot_offset = Vector2(0, 49)  # Turns from the spine on the left.
	_page.mouse_filter = MOUSE_FILTER_STOP
	_page.gui_input.connect(func(e: InputEvent):
		if e.is_action_pressed("click"):
			_turn(1))
	_book.add_child(_page)
	_page_art = TextureRect.new()
	_page_art.position = Vector2(1, 1)
	_page_art.size = Vector2(128, 96)
	_page_art.mouse_filter = MOUSE_FILTER_IGNORE
	_page.add_child(_page_art)
	_page_text = MinigameUI.label(_page, "", Vector2(134, 4), Vector2(102, 74), HORIZONTAL_ALIGNMENT_LEFT)
	_page_text.add_theme_color_override("font_color", INK)
	_page_count = MinigameUI.label(_book, "", Vector2(76, 1), Vector2(240, 11), HORIZONTAL_ALIGNMENT_LEFT)
	_link("< Prev", Vector2(134, 84), _turn.bind(-1))
	_link("Next >", Vector2(166, 84), _turn.bind(1))
	_link("Close", Vector2(212, 84), _close_book)
	_book.hide()


## A clickable ink word on the page. Labels need no padding, so it fits
## under the text, and it never takes focus, so Enter and the arrows stay
## with the book.
func _link(text: String, pos: Vector2, action: Callable) -> void:
	var l := MinigameUI.label(_page, text, pos, Vector2(32, 10), HORIZONTAL_ALIGNMENT_LEFT)
	l.add_theme_color_override("font_color", INK)
	l.mouse_filter = MOUSE_FILTER_STOP
	l.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	l.mouse_entered.connect(func(): l.add_theme_color_override("font_color", Color(0.75, 0.38, 0.05)))
	l.mouse_exited.connect(func(): l.add_theme_color_override("font_color", INK))
	l.gui_input.connect(func(e: InputEvent):
		if e.is_action_pressed("click"):
			l.accept_event()
			action.call())


func _found_pages() -> Array:
	var numbers: Array = GameState.pages_found.duplicate()
	numbers.sort()
	return numbers


func _open_book() -> void:
	_show_options(false)
	_back.visible = false
	_book_index = 0
	_fill_page()
	_book.show()
	Audio.play_sfx("page_rustle")


func _close_book() -> void:
	if _turning:
		return
	_book.hide()
	_show_options(true)
	_box.get_child(0).grab_focus()


## Turns `step` pages with the page folding shut and open at the spine.
func _turn(step: int) -> void:
	var count := _found_pages().size()
	if _turning or count < 2:
		return
	_turning = true
	Audio.play_sfx("page_rustle")
	var tween := create_tween()
	tween.tween_property(_page, "scale:x", 0.0, 0.12)
	await tween.finished
	_book_index = posmod(_book_index + step, count)
	_fill_page()
	tween = create_tween()
	tween.tween_property(_page, "scale:x", 1.0, 0.12)
	await tween.finished
	_turning = false


func _fill_page() -> void:
	var numbers := _found_pages()
	if numbers.is_empty():
		_page_art.texture = null
		_page_text.text = "You haven't found any pages yet."
		_page_count.text = ""
		return
	var page: Dictionary = Content.page(numbers[_book_index])
	_page_art.texture = Assets.texture(page.art)
	_page_text.text = page.text
	_page_count.text = "Page %d   (%d of %d)" % [page.number, _book_index + 1, numbers.size()]


func _unhandled_input(event: InputEvent) -> void:
	if is_done():
		return
	if _book.visible:
		if event.is_action_pressed("ui_left"):
			_turn(-1)
		elif event.is_action_pressed("ui_right"):
			_turn(1)
		elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("confirm"):
			_close_book()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if _option_count == 0:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
		return
	var index := MinigameUI.chosen_index(event, _option_count)
	if index >= 0:
		get_viewport().set_input_as_handled()
		_picked.emit(index)
