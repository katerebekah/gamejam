extends Minigame
## Code lock: a row of dials, one per character of `answer`. Click the bottom
## half of a dial, or press down, to move it forward (A to B, 1 to 2); the top
## half, or up, moves it back. The selected dial turns;
## left/right select another, and typing a digit or letter sets the selected
## dial and moves on. Enter or Try checks the code. A wrong code shows the next
## of wrong_lines (they cycle) and is one wrong move.
## Settings: answer, charset ("digits", default, or "letters"), prompt,
## wrong_lines, right_line, speaker (who replies, "" for the narrator),
## wrong_cost (read by the game).
## The prompt sits on a dark strip so it reads over any room art. Look (Tab)
## hides the dials so the player can reread the room; Dials (Tab) brings them back.

const DIAL := Vector2(18, 26)
const GAP := 4.0
const TOP := 52.0
const AMBER := Color(1.0, 0.8, 0.45)

var _chars := "0123456789"
var _answer := ""
var _values: Array[int] = []
var _dials: Array[Label] = []
var _selected := 0
var _wrong_count := 0
var _busy := false
var _box: Control
var _back: Button
var _look: Button
var _normal := StyleBoxFlat.new()
var _active := StyleBoxFlat.new()


func begin() -> void:
	if settings.get("charset", "digits") == "letters":
		_chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	_answer = str(settings.get("answer", "0000")).to_upper()
	_normal.bg_color = Color(0.1, 0.08, 0.06, 0.92)
	_normal.border_color = Color(0.45, 0.36, 0.24)
	_normal.set_border_width_all(1)
	_active.bg_color = _normal.bg_color
	_active.border_color = AMBER
	_active.set_border_width_all(1)
	if screen:
		screen.clear_text()  # The action's line is read; don't leave it under the dials.
	_box = Control.new()
	_box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_box)
	var prompt := MinigameUI.label(_box, settings.get("prompt", "Set the dials, then try the lock."), Vector2(40, 34), Vector2(240, 12))
	prompt.autowrap_mode = TextServer.AUTOWRAP_OFF
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(0.05, 0.04, 0.04, 0.85)
	strip.content_margin_left = 6
	strip.content_margin_right = 6
	prompt.add_theme_stylebox_override("normal", strip)
	prompt.size = Vector2(0, 12)
	prompt.reset_size()  # Hug the text, then center it.
	prompt.position = Vector2((MinigameUI.SCREEN.x - prompt.size.x) / 2.0, 34)
	var count := _answer.length()
	var x := (MinigameUI.SCREEN.x - (DIAL.x * count + GAP * (count - 1))) / 2.0
	for i in count:
		_values.append(0)
		var d := MinigameUI.label(_box, "", Vector2(x + i * (DIAL.x + GAP), TOP), DIAL)
		d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		d.autowrap_mode = TextServer.AUTOWRAP_OFF
		d.add_theme_font_size_override("font_size", 16)
		d.mouse_filter = MOUSE_FILTER_STOP
		d.gui_input.connect(_dial_input.bind(i))
		d.draw.connect(_draw_chevrons.bind(d))
		_dials.append(d)
	var try := MinigameUI.button(_box, "Try", Vector2(140, TOP + DIAL.y + 6), Vector2(40, 12), _check)
	try.focus_mode = FOCUS_NONE
	_look = MinigameUI.button(self, "Look (Tab)", Vector2(MinigameUI.SCREEN.x - 66, 104), Vector2(62, 12), _toggle_look)
	_look.focus_mode = FOCUS_NONE
	_back = MinigameUI.back_button(self)
	_refresh()


func _draw_chevrons(d: Label) -> void:
	var c := Color(AMBER, 0.6)
	var mid := d.size.x / 2.0
	d.draw_polyline(PackedVector2Array([Vector2(mid - 3, 4), Vector2(mid, 1), Vector2(mid + 3, 4)]), c)
	d.draw_polyline(PackedVector2Array([Vector2(mid - 3, d.size.y - 4), Vector2(mid, d.size.y - 1), Vector2(mid + 3, d.size.y - 4)]), c)


func _dial_input(event: InputEvent, i: int) -> void:
	if _busy or is_done() or not event.is_action_pressed("click"):
		return
	_dials[i].accept_event()
	_selected = i
	_turn(-1 if event.position.y < DIAL.y / 2.0 else 1)


func _turn(step: int) -> void:
	_values[_selected] = posmod(_values[_selected] + step, _chars.length())
	_refresh()


func _refresh() -> void:
	for i in _dials.size():
		_dials[i].text = _chars[_values[i]]
		_dials[i].add_theme_stylebox_override("normal", _active if i == _selected else _normal)


## Hides the dials so the room shows, or brings them back.
func _toggle_look() -> void:
	if _busy or is_done():
		return
	_box.visible = not _box.visible
	_look.text = "Look (Tab)" if _box.visible else "Dials (Tab)"


## Runs before any focused control, so arrows, Enter, and number keys stay with the lock.
func _input(event: InputEvent) -> void:
	if _busy or is_done() or not event is InputEventKey or not event.pressed:
		return
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		finish(false)
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		_toggle_look()
	elif not _box.visible:
		handled = false
	elif event.is_action_pressed("confirm"):
		_check()
	elif event.is_action_pressed("menu_up") or event.is_action_pressed("ui_up"):
		_turn(-1)
	elif event.is_action_pressed("menu_down") or event.is_action_pressed("ui_down"):
		_turn(1)
	elif event.is_action_pressed("ui_left"):
		_selected = posmod(_selected - 1, _dials.size())
		_refresh()
	elif event.is_action_pressed("ui_right"):
		_selected = posmod(_selected + 1, _dials.size())
		_refresh()
	else:
		var typed := String.chr(event.unicode).to_upper() if event.unicode > 0 else ""
		var index := _chars.find(typed) if not typed.is_empty() else -1
		if index >= 0:
			_values[_selected] = index
			_selected = mini(_selected + 1, _dials.size() - 1)
			_refresh()
		else:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _check() -> void:
	if _busy or is_done():
		return
	var code := ""
	for v in _values:
		code += _chars[v]
	if code == _answer:
		Audio.play_sfx("lock_click")
		await _say(settings.get("right_line", ""))
		finish(true)
		return
	var lines: Array = settings.get("wrong_lines", [])
	await _say(lines[_wrong_count % lines.size()] if not lines.is_empty() else "The lock doesn't budge.")
	_wrong_count += 1
	report_wrong()


## Shows one reply. The dials hide meanwhile, so Enter and clicks advance the text.
func _say(text: String) -> void:
	if text.is_empty() or not screen:
		return
	var speaker: String = settings.get("speaker", "")
	_busy = true
	_box.hide()
	_back.hide()
	_look.hide()
	await screen.show_text(text, speaker, Content.portrait(speaker))
	if not is_done():
		screen.clear_text()
	_busy = false
	if not is_done():
		_box.show()
		_back.show()
		_look.show()
		_look.text = "Look (Tab)"
