extends Minigame
## Name guess: the player types a name and presses Enter. The right name counts
## only once the answer_requires flag is set; before that it is a wrong guess
## and shows early_line. Each wrong guess shows the next of wrong_lines (they
## cycle) and reports a wrong move.
## Settings: answers (accepted spellings, compared ignoring case, spaces,
## hyphens, and punctuation), typos (letters a guess may be off by, default 2),
## answer_requires (a flag, "" for none), speaker (who replies), prompt (the line
## above the field), wrong_lines, early_line, right_line (his reply to the right
## name, "" for none), wrong_mood (the speaker's portrait mood for wrong_lines
## and early_line, "" for neutral), right_mood (the mood for right_line),
## wrong_cost (read by the game).

var _field: LineEdit
var _box: Control
var _back: Button
var _speaker := ""
var _wrong_count := 0
var _busy := false


func begin() -> void:
	_speaker = settings.get("speaker", "")
	_box = Control.new()
	_box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_box)
	MinigameUI.label(_box, settings.get("prompt", "What is his name?"), Vector2(80, 40), Vector2(160, 12))
	_field = LineEdit.new()
	_field.position = Vector2(80, 54)
	_field.size = Vector2(160, 16)
	_field.custom_minimum_size = Vector2(160, 16)
	_field.max_length = 32
	_field.placeholder_text = "Type a name, then Enter"
	_field.alignment = HORIZONTAL_ALIGNMENT_LEFT  # The caret starts before the placeholder, not inside it.
	_field.keep_editing_on_text_submit = true
	_field.text_submitted.connect(_submit)
	_box.add_child(_field)
	_back = MinigameUI.back_button(self)
	_focus_field()


## Escape steps out. _input runs before the field, which would otherwise keep Escape.
func _input(event: InputEvent) -> void:
	if not is_done() and not _busy and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)


func _submit(text: String) -> void:
	if is_done() or _busy or normalize(text).is_empty():
		return
	_field.clear()
	if _matches(text):
		var needs: String = settings.get("answer_requires", "")
		if needs.is_empty() or GameState.has_flag(needs):
			await _say(settings.get("right_line", ""), settings.get("right_mood", ""))
			finish(true)
			return
		await _say(settings.get("early_line", "How did you... no. No! That's not it."), settings.get("wrong_mood", ""))
	else:
		var lines: Array = settings.get("wrong_lines", ["No!"])
		await _say(lines[_wrong_count % lines.size()] if not lines.is_empty() else "No!", settings.get("wrong_mood", ""))
		_wrong_count += 1
	report_wrong()


func _matches(text: String) -> bool:
	var guess := normalize(text)
	var typos := int(settings.get("typos", 2))
	for answer in settings.get("answers", []):
		if guess.length() > 2 and distance(guess, normalize(answer)) <= typos:
			return true
	return false


## Shows one reply. The field hides meanwhile, so Enter and clicks advance the text.
func _say(text: String, mood: String) -> void:
	if text.is_empty() or not screen:
		return
	_busy = true
	_box.hide()
	_back.hide()
	await screen.show_text(text, _speaker, Content.portrait(_speaker, mood))
	if not is_done():
		screen.clear_text()
	_busy = false
	if not is_done():
		_box.show()
		_back.show()
		_focus_field()


## Lowercase letters and digits only: "Rumpel-stiltskin!" -> "rumpelstiltskin".
static func normalize(text: String) -> String:
	var out := ""
	for c in text.to_lower():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
	return out


## Levenshtein distance: letters added, removed, or changed.
static func distance(a: String, b: String) -> int:
	var prev: Array[int] = []
	for j in b.length() + 1:
		prev.append(j)
	for i in a.length():
		var cur: Array[int] = [i + 1]
		for j in b.length():
			cur.append(mini(mini(prev[j + 1] + 1, cur[j] + 1), prev[j] + (0 if a[i] == b[j] else 1)))
		prev = cur
	return prev[b.length()]


## Since Godot 4.4 a focused LineEdit takes typing only while it is editing.
func _focus_field() -> void:
	_field.grab_focus()
	_field.edit()
