extends Minigame
## Correct the story: the speaker retells each page with one wrong detail, and
## the player picks the right detail from the options. A wrong pick shows the
## page's wrong_line, reports a wrong move, and lets the player pick again.
## Settings: speaker (default librarian), prompt (the line above the options),
## pages: [{says, options, answer, wrong_line, right_line}], wrong_cost (read by the game).

signal _picked(index: int)

var _speaker := ""
var _box: VBoxContainer
var _header: Label
var _back: Button
var _option_count := 0


func begin() -> void:
	_speaker = settings.get("speaker", "librarian")
	_header = MinigameUI.label(self, settings.get("prompt", "That's not right. It was..."), Vector2(80, 16), Vector2(200, 12))
	_box = VBoxContainer.new()
	_box.position = Vector2(80, 30)
	_box.size = Vector2(200, 60)
	_box.add_theme_constant_override("separation", 2)
	add_child(_box)
	_back = MinigameUI.back_button(self)
	_show_options(false)
	_run()


func _run() -> void:
	for page in settings.get("pages", []):
		await _say(page.get("says", ""))
		if is_done():
			return
		while true:
			var options: Array = page.get("options", [])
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
	_option_count = options.size()
	_show_options(true)
	_box.get_child(0).grab_focus()
	var index: int = await _picked
	_show_options(false)
	return index


func _show_options(on: bool) -> void:
	_box.visible = on
	_header.visible = on
	_back.visible = on
	if not on:
		_option_count = 0


func _unhandled_input(event: InputEvent) -> void:
	if is_done() or _option_count == 0:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
		return
	var index := MinigameUI.chosen_index(event, _option_count)
	if index >= 0:
		get_viewport().set_input_as_handled()
		_picked.emit(index)
