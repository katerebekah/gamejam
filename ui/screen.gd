extends ScreenContract
## PLACEHOLDER screen. The screen and UI stream owns ui/ and replaces this with
## the real text box, menu, portrait, candle meter, lamp icon, and page screens.
## Keep the ScreenContract methods (core/screen_contract.gd); everything else is yours.

const SIZE := Vector2(320, 180)
const LIGHT_CENTER := Vector2(160, 66)
const DARK := Color(0.02, 0.03, 0.08)

signal _advanced
signal _picked(index: int)

var _background_fill: ColorRect
var _background: TextureRect
var _background_missing: Label
var _mask: ColorRect
var _minigames: Control
var _candle: Label
var _lamp: Label
var _portrait: TextureRect
var _speaker: Label
var _text: Label
var _menu: VBoxContainer
var _overlay: ColorRect
var _overlay_art: TextureRect
var _overlay_text: Label
var _waiting := false
var _radius := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	theme = Theme.new()
	theme.default_font_size = 8

	# Stands in for missing background art, so the light circle shows.
	_background_fill = _add(ColorRect.new(), Vector2.ZERO, SIZE)
	_background_fill.color = Color(0.42, 0.33, 0.22)
	_background = _add(TextureRect.new(), Vector2.ZERO, SIZE)
	_background_missing = _add(_label(HORIZONTAL_ALIGNMENT_CENTER), Vector2(0, 40), Vector2(320, 12))
	_mask = _add(ColorRect.new(), Vector2.ZERO, SIZE)
	_mask.material = ShaderMaterial.new()
	_mask.material.shader = load("res://shaders/light_mask.gdshader")
	_mask.material.set_shader_parameter("center", LIGHT_CENTER)
	_minigames = _add(Control.new(), Vector2.ZERO, SIZE)
	_candle = _add(_label(), Vector2(4, 2), Vector2(80, 10))
	_lamp = _add(_label(), Vector2(88, 2), Vector2(40, 10))
	_lamp.text = "[lamp]"
	_lamp.hide()
	_portrait = _add(TextureRect.new(), Vector2(4, 54), Vector2(64, 64))
	_speaker = _add(_label(), Vector2(6, 110), Vector2(150, 10))
	var box := _add(ColorRect.new(), Vector2(4, 120), Vector2(312, 56))
	box.color = Color(0, 0, 0, 0.85)
	_text = _add(_label(), Vector2(8, 122), Vector2(304, 52))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu = _add(VBoxContainer.new(), Vector2(206, 46), Vector2(110, 72))
	_menu.alignment = BoxContainer.ALIGNMENT_END
	_menu.add_theme_constant_override("separation", 0)
	_overlay = _add(ColorRect.new(), Vector2.ZERO, SIZE)
	_overlay.color = DARK
	_overlay_art = _add(TextureRect.new(), Vector2(96, 8), Vector2(128, 96), _overlay)
	_overlay_text = _add(_label(HORIZONTAL_ALIGNMENT_CENTER), Vector2(16, 108), Vector2(288, 68), _overlay)
	_overlay_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.hide()
	_menu.hide()
	set_light("lit", 1.0)


func show_title(title: String) -> void:
	await _show_overlay("", "%s\n\n(placeholder title)\nClick or press Enter to begin" % title)


func show_background(asset_id: String) -> void:
	_background.texture = Assets.texture(asset_id)
	_background_fill.visible = not asset_id.is_empty() and _background.texture == null
	_background_missing.text = "[%s]" % asset_id if _background_fill.visible else ""
	_text.text = ""
	_speaker.text = ""
	_portrait.texture = null
	_menu.hide()


func show_text(text: String, speaker: String, portrait: String) -> void:
	_menu.hide()
	_speaker.text = Content.character(speaker).name
	_portrait.texture = Assets.texture(portrait)
	_text.text = text
	Audio.play_blip(speaker)
	await _wait_for_advance()


func choose_action(labels: Array[String]) -> int:
	for child in _menu.get_children():
		_menu.remove_child(child)
		child.queue_free()
	for i in labels.size():
		var button := Button.new()
		button.text = "%d %s" % [i + 1, labels[i]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override("h_separation", 0)
		button.pressed.connect(func(): _picked.emit(i))
		_menu.add_child(button)
	_menu.show()
	_menu.get_child(0).grab_focus()
	var index: int = await _picked
	_menu.hide()
	return index


func set_candle(units: int, max_units: int) -> void:
	_candle.visible = max_units > 0
	_candle.text = "candle %d/%d" % [units, max_units]


func set_lamp(has_lamp: bool) -> void:
	_lamp.visible = has_lamp


func set_light(phase: String, candle_fraction: float) -> void:
	_mask.visible = phase != "lit"
	match phase:
		"dark": _set_radius(0.0)
		"candle": _set_radius(lerpf(16.0, 56.0, candle_fraction))
		"lamp": _set_radius(110.0)


func play_candle_out() -> void:
	var tween := create_tween()
	tween.tween_method(_set_radius, _radius, 0.0, 0.8)
	await tween.finished


func show_page(page: Dictionary) -> void:
	await _show_overlay(page.art, "Page %d\n%s" % [page.number, page.text])


func show_end() -> void:
	await _show_overlay("", "The End\n\n(placeholder end card)")


func minigame_layer() -> Control:
	return _minigames


func _unhandled_input(event: InputEvent) -> void:
	if _waiting and (event.is_action_pressed("confirm") or event.is_action_pressed("click")):
		get_viewport().set_input_as_handled()
		_advanced.emit()
	elif _menu.visible:
		for i in _menu.get_child_count():
			if event.is_action_pressed("choose_%d" % (i + 1)):
				get_viewport().set_input_as_handled()
				_picked.emit(i)


func _wait_for_advance() -> void:
	_waiting = true
	await _advanced
	_waiting = false


func _show_overlay(art_id: String, text: String) -> void:
	_overlay_art.texture = Assets.texture(art_id)
	_overlay_text.text = text if _overlay_art.texture or art_id.is_empty() else "[%s]\n%s" % [art_id, text]
	_overlay.show()
	await _wait_for_advance()
	_overlay.hide()


func _set_radius(radius: float) -> void:
	_radius = radius
	_mask.material.set_shader_parameter("radius", radius)


func _label(align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	return label


func _add(node: Control, pos: Vector2, size: Vector2, parent: Node = self) -> Control:
	node.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(node)
	node.position = pos
	node.size = size
	return node
