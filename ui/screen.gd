extends ScreenContract
## The screen around each room, drawn at 320x180: background under the light
## mask, minigame layer, candle meter and lamp icon, portrait, typewriter text
## box, action menu, title screen, and the storybook page and end card.
## Art comes from the manifest by id; while a file is missing, a drawn stand-in
## labeled with its id takes its place.

const SIZE := Vector2(320, 180)
## Where the light circle rests: left of the menu, above the text box.
const LIGHT_REST := Vector2(108, 60)
## The light circle follows the mouse inside this area, above the text box.
const LIGHT_AREA := Rect2(0, 0, 320, 116)
## How fast the circle catches up with the mouse; higher is snappier.
const LIGHT_FOLLOW := 14.0
## Light in the circle style. Radii are where full light ends; the light then
## fades over the falloff down to the phase's floor, or the room's
## light_ambient if that is higher. The dark phase and candle out stay black.
## The candle's radius shrinks from CANDLE_MAX to CANDLE_MIN as it burns.
const CANDLE_MIN := 24.0
const CANDLE_MAX := 72.0
const CANDLE_FALLOFF := 44.0
const CANDLE_FLOOR := 0.2
const LAMP_RADIUS := 150.0
const LAMP_FALLOFF := 80.0
const LAMP_FLOOR := 0.45
## Where the lamp light rests until the mouse first moves: the screen's middle.
const LAMP_REST := Vector2(160, 60)
## A pinned light (pin_light) is a candle-sized pool from its source, over the
## room's own light_ambient; free_light grows it to the full lamp over this long.
const PIN_RADIUS := CANDLE_MAX
const PIN_FALLOFF := CANDLE_FALLOFF
const PIN_GROW_TIME := 1.5
const LIT_RADIUS := 1000.0
## Room transition: the iris's open radius (past the screen's corners) and its time each way.
const IRIS_OPEN := 196.0
const IRIS_TIME := 0.8
## Wash style: how dark the room gets with a full candle and just before it runs out.
const WASH_FULL := 0.08
const WASH_LOW := 0.7
const CANDLE_TINT := Color(1.0, 0.62, 0.25, 0.12)
const LAMP_TINT := Color(1.0, 0.95, 0.82, 0.05)
## Letters per second the typewriter shows.
const CPS := 45.0
const TEXT := Color("e8dcc0")
const DIM := Color("9a8f7a")
const AMBER := Color("ffb347")
const PANEL := Color(0.035, 0.045, 0.09, 0.93)
const BORDER := Color("8a6a3a")
const MENU_RIGHT := 316.0
const MENU_BOTTOM := 116.0
const MENU_WIDTH := 112.0

const CandleMeter := preload("res://ui/candle_meter.gd")
const LampIcon := preload("res://ui/lamp_icon.gd")
const StoryPage := preload("res://ui/story_page.gd")

signal _advanced
signal _picked(index: int)

var _body_font: Font = preload("res://ui/fonts/Tiny5-Regular.ttf")
var _story_font: Font = preload("res://ui/fonts/Jacquard12-Regular.ttf")

var _background_fill: ColorRect
var _background: TextureRect
var _background_missing: Label
## Holds the room's overlay layers (set_overlays), between the background and the mask.
var _overlays: Control
## Overlays whose manifest entry has "above_light": true, drawn over the mask, so
## they show in the dark (eyes in a blackout).
var _overlays_lit: Control
var _mask: ColorRect
var _minigames: Control
var _candle: Control
var _lamp: Control
var _portrait: Panel
var _portrait_art: TextureRect
var _portrait_missing: Label
var _name_tab: PanelContainer
var _name: Label
var _textbox: Panel
var _text: Label
var _more: Control
var _menu: PanelContainer
var _rows: VBoxContainer
var _title: Control
var _title_label: Label
var _title_prompt: Label
var _page: Control

var _phase := "lit"
var _style := "circle"
## How much of the room shows outside the circle (set_light_ambient).
var _ambient := 0.0
## The current light's fade width in pixels.
var _falloff := CANDLE_FALLOFF
## The current floor the room shows at past the light.
var _floor := 0.0
var _candle_fraction := 1.0
## Where the circle is drawn, and where the mouse last asked it to be.
var _light_pos := LIGHT_REST
var _light_target := LIGHT_REST
## Where the mouse last asked the light to be; pin_light overrides it until free_light.
var _mouse_target := LIGHT_REST
var _mouse_moved := false
var _pinned := false
var _in_minigame := false
## True once the running minigame moves the light itself (the light search).
var _minigame_light := false
var _wash := 0.0
var _radius := 0.0
var _radius_tween: Tween
var _waiting := false
var _typing := false
var _typed := 0.0
var _speaker := ""
var _shown_frame := -1
var _blink := 0.0
var _menu_open := false
var _selected := 0
## The label Escape picks in the open menu (choose_action's `escape`), or -1.
var _escape := -1
## Overlays whose manifest entry has a "watch": one dict each, rebuilt by set_overlays.
var _watchers: Array[Dictionary] = []
var _watch_last := LIGHT_REST
## Picture spots for the next choose_action, one rect per label (set_hotspots).
var _hotspots: Array[Rect2] = []
## Shape masks for those spots (manifest ids, "" for a plain rectangle).
var _hotspot_masks: Array = []
## Every choice on show, by label index: a menu row or a spot on the picture.
var _items: Array[Control] = []
## Label indexes of the menu rows, in order, for the number keys.
var _row_labels: Array[int] = []
var _spots: Control
var _spot_tag: PanelContainer
var _spot_label: Label
var _sound: Control
## Room transition: an iris to black over everything but the sound icon.
var _curtain: ColorRect
var _curtain_tween: Tween
var _covered := false
var _shake_tween: Tween
## Static, so a jump from the gear menu (which reloads the scene) keeps them.
static var _sound_on := true
## On the web, sound starts off and the first click or key turns it on, unless
## the player used the sound icon first.
static var _sound_auto := false


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	theme = Theme.new()
	theme.default_font = _body_font
	theme.default_font_size = 8
	theme.set_color("font_color", "Label", TEXT)
	theme.set_constant("line_spacing", "Label", 0)

	# Stands in for missing background art, so the light circle shows something.
	_background_fill = _add(ColorRect.new(), Vector2.ZERO, SIZE)
	_background_fill.color = Color(0.42, 0.33, 0.22)
	_background = _add(TextureRect.new(), Vector2.ZERO, SIZE)
	_background_missing = _add(_label(HORIZONTAL_ALIGNMENT_CENTER), LIGHT_REST - Vector2(60, 4), Vector2(120, 9))
	_overlays = _add(Control.new(), Vector2.ZERO, SIZE)
	# Spot halos sit under the light mask, so they glow only where the room is
	# lit. Their hover label (_spot_tag) stays above it.
	_spots = _add(Control.new(), Vector2.ZERO, SIZE)
	_mask = _add(ColorRect.new(), Vector2.ZERO, SIZE)
	_mask.material = ShaderMaterial.new()
	_mask.material.shader = load("res://shaders/light_mask.gdshader")
	_mask.material.set_shader_parameter("rect_size", SIZE)
	_overlays_lit = _add(Control.new(), Vector2.ZERO, SIZE)
	_minigames = _add(Control.new(), Vector2.ZERO, SIZE)

	# Candle meter and lamp icon, top left. The row closes up when the candle hides.
	var hud: HBoxContainer = _add(HBoxContainer.new(), Vector2(18, 4), Vector2(40, 48))
	hud.add_theme_constant_override("separation", 2)
	hud.alignment = BoxContainer.ALIGNMENT_BEGIN
	_candle = CandleMeter.new()
	_candle.size_flags_vertical = SIZE_SHRINK_BEGIN
	hud.add_child(_candle)
	_lamp = LampIcon.new()
	_lamp.size_flags_vertical = SIZE_SHRINK_BEGIN
	hud.add_child(_lamp)
	_candle.set_units(0, 0)
	_lamp.hide()

	# Portrait, sitting on the text box's top left.
	_portrait = _add(Panel.new(), Vector2(6, 52), Vector2(64, 64))
	_portrait.add_theme_stylebox_override("panel", _flat_box(Color(0.08, 0.07, 0.1)))
	_portrait_art = _add(TextureRect.new(), Vector2.ZERO, Vector2(64, 64), _portrait)
	_portrait_missing = _add(_label(HORIZONTAL_ALIGNMENT_CENTER), Vector2(2, 2), Vector2(60, 60), _portrait)
	_portrait_missing.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_portrait_missing.add_theme_color_override("font_color", DIM)
	_portrait.hide()

	# Text box with the typewriter and a blinking "more" arrow.
	_textbox = _add(Panel.new(), Vector2(4, 120), Vector2(312, 56))
	_textbox.add_theme_stylebox_override("panel", _frame_style("ui_textbox", 0))
	# Inside the frame art's dark interior, (10, 10) to (302, 46), with a little air: three lines.
	_text = _add(_label(), Vector2(13, 12), Vector2(286, 33), _textbox)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_more = _add(_arrow(true), Vector2(295, 42), Vector2(5, 3), _textbox)
	_textbox.hide()

	# Speaker's name tab on the text box's top edge.
	_name_tab = _add(PanelContainer.new(), Vector2(10, 112), Vector2(0, 0))
	_name_tab.add_theme_stylebox_override("panel", _flat_box(PANEL, 4, 1))
	_name = _label()
	_name.add_theme_color_override("font_color", AMBER)
	_name_tab.add_child(_name)
	_name_tab.hide()

	# Action menu, right of the light circle and above the text box.
	_menu = _add(PanelContainer.new(), Vector2(MENU_RIGHT - MENU_WIDTH, 20), Vector2(MENU_WIDTH, 0))
	_menu.add_theme_stylebox_override("panel", _frame_style("ui_menu", 6))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	_menu.add_child(_rows)
	_menu.hide()

	# Title screen: the title over bg_title, and a blinking prompt.
	_title = _add(Control.new(), Vector2.ZERO, SIZE)
	_title_label = _add(_label(HORIZONTAL_ALIGNMENT_CENTER), Vector2(0, 68), Vector2(320, 42), _title)
	_title_label.add_theme_font_override("font", _story_font)
	_title_label.add_theme_font_size_override("font_size", 42)
	_title_label.add_theme_color_override("font_color", Color("ffe2a8"))
	_title_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.06))
	_title_label.add_theme_constant_override("shadow_offset_x", 2)
	_title_label.add_theme_constant_override("shadow_offset_y", 2)
	_title_prompt = _add(_label(HORIZONTAL_ALIGNMENT_CENTER), Vector2(0, 140), Vector2(320, 9), _title)
	_title_prompt.text = "Click or press Enter to begin"
	_title_prompt.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.06))
	_title_prompt.add_theme_constant_override("shadow_offset_x", 1)
	_title_prompt.add_theme_constant_override("shadow_offset_y", 1)
	_title.hide()

	_page = StoryPage.new()
	add_child(_page)
	_page.setup(_body_font, _story_font)

	# A spot's label, shown near it while it is hovered or selected.
	_spot_tag = _add(PanelContainer.new(), Vector2.ZERO, Vector2.ZERO)
	_spot_tag.add_theme_stylebox_override("panel", _flat_box(PANEL, 3, 0))
	_spot_label = _label()
	_spot_label.add_theme_color_override("font_color", AMBER)
	_spot_tag.add_child(_spot_label)
	_spot_tag.hide()

	# Sound icon, top left and above everything, so it works on every screen.
	_curtain = _add(ColorRect.new(), Vector2.ZERO, SIZE)
	_curtain.material = ShaderMaterial.new()
	_curtain.material.shader = load("res://shaders/iris.gdshader")
	_curtain.material.set_shader_parameter("rect_size", SIZE)
	_curtain.gui_input.connect(func(event: InputEvent):
		if _curtain_tween and event.is_action_pressed("click"):
			_curtain.accept_event()
			_curtain_tween.custom_step(IRIS_TIME))
	_curtain.hide()

	_set_cursors()
	_sound = _sound_icon()
	add_child(_sound)
	_sound.position = Vector2(4, 4)
	_sound.size = Vector2(12, 11)
	if OS.has_feature("web") and not _jumped:
		_sound_auto = true
		_set_sound(false)
	_make_jump_menu()

	Events.minigame_started.connect(func(_type): _in_minigame = true)
	Events.minigame_finished.connect(func(_type, _success):
		_in_minigame = false
		_minigame_light = false
		# The minigame's last prompt doesn't belong to the room's next choice.
		clear_text())
	_apply_light_center(LIGHT_REST)
	set_light("lit", 1.0)


func show_title(title: String) -> void:
	_title_label.text = title
	_title.show()
	if _covered:
		reveal_room()  # After a jump to the title from the gear menu.
	await _wait_for_advance()
	_title.hide()


func show_background(asset_id: String) -> void:
	_background.texture = Assets.texture(asset_id)
	_background_fill.visible = not asset_id.is_empty() and _background.texture == null
	_background_missing.text = "[%s]" % asset_id if _background_fill.visible else ""
	set_overlays([])
	_text.text = ""
	_textbox.hide()
	_name_tab.hide()
	_portrait.hide()
	_close_menu()


func show_text(text: String, speaker: String, portrait: String) -> void:
	_close_menu()
	var speaker_name: String = Content.character(speaker).name if not speaker.is_empty() else ""
	_set_portrait(portrait)
	_name.text = speaker_name
	_name_tab.visible = not speaker_name.is_empty()
	_name_tab.reset_size()
	_name_tab.position.x = 74.0 if _portrait.visible else 10.0
	_textbox.show()
	_text.text = text
	_text.visible_characters = 0
	_speaker = speaker
	_typed = 0.0
	_typing = true
	_more.hide()
	_shown_frame = Engine.get_process_frames()
	await _wait_for_advance()


## Labels with a nonzero rect become spots on the picture instead of menu rows.
## The room runner calls this before each choose_action; the spots clear once
## one choice is picked.
func set_hotspots(rects: Array[Rect2], masks: Array = []) -> void:
	_hotspots = rects
	_hotspot_masks = masks


## Hides the text box, name tab, portrait and "more" arrow, so a minigame gets
## its whole play area back. The next show_text shows them again.
func clear_text() -> void:
	_speaker = ""
	_text.text = ""
	_textbox.hide()
	_name_tab.hide()
	_portrait.hide()
	_more.hide()


func cancel_text() -> void:
	if _waiting:
		_finish_typing()
		_advanced.emit()
	clear_text()


func choose_action(labels: Array[String], escape: int = -1) -> int:
	_clear_choices()
	_escape = escape
	# The last speaker steps aside so they never cover the room's spots or menu,
	# and takes their line along, so it never reads as narration. A narrator's
	# line stays up beside the choices.
	if not _speaker.is_empty():
		clear_text()
	_portrait.hide()
	_name_tab.hide()
	for i in labels.size():
		var rect: Rect2 = _hotspots[i] if i < _hotspots.size() else Rect2()
		var item: Control
		if rect.has_area():
			item = _spot(i, rect, labels[i], _hotspot_masks[i] if i < _hotspot_masks.size() else "")
		else:
			_row_labels.append(i)
			item = _menu_row(i, _row_labels.size(), labels[i])
			_rows.add_child(item)
		_items.append(item)
	_hotspots = []
	_hotspot_masks = []
	_menu.size = Vector2(MENU_WIDTH, 0)
	_menu.reset_size()
	_menu.position.y = MENU_BOTTOM - _menu.size.y
	_more.hide()
	_menu.visible = not _row_labels.is_empty()
	_menu_open = true
	# With no menu rows nothing starts selected, so no spot label shows until
	# the pointer or a key picks one.
	_select(_row_labels[0] if not _row_labels.is_empty() else -1)
	var index: int = await _picked
	_close_menu()
	return index


func set_candle(units: int, max_units: int) -> void:
	_candle.set_units(units, max_units)


func set_lamp(has_lamp: bool) -> void:
	_lamp.visible = has_lamp


## "circle" (a light circle) or "wash" (the whole room shows, dimming as the
## candle burns). The game calls it as each room starts, before set_light.
func set_light_style(style: String) -> void:
	_style = style
	_mask.material.set_shader_parameter("wash_mode", style == "wash")


## How much of the room shows outside the light circle, 0 (black) to 1. The
## "dark" phase and the candle running out stay fully black.
func set_light_ambient(amount: float) -> void:
	_ambient = clampf(amount, 0.0, 1.0)
	_set_floor(_ambient_for(_phase))


## How much of the room shows past the light in `phase`.
func _ambient_for(phase: String) -> float:
	if _pinned and phase == "lamp":
		return _ambient
	match phase:
		"candle": return maxf(_ambient, CANDLE_FLOOR)
		"lamp": return maxf(_ambient, LAMP_FLOOR)
		"dark": return 0.0
	return _ambient


func set_light(phase: String, candle_fraction: float) -> void:
	_apply_light(phase, candle_fraction, 0.6)


func _apply_light(phase: String, candle_fraction: float, duration: float) -> void:
	_phase = phase
	_candle_fraction = candle_fraction
	_mask.visible = phase != "lit"
	if _style == "wash":
		_set_floor(_ambient_for(phase))
		_set_wash_light(phase, candle_fraction)
		return
	var target := 0.0
	var flicker := 0.0
	var tint := CANDLE_TINT
	var falloff := CANDLE_FALLOFF
	match phase:
		"candle":
			target = lerpf(CANDLE_MIN, CANDLE_MAX, clampf(candle_fraction, 0.0, 1.0))
			flicker = 1.5
		"lamp":
			target = PIN_RADIUS if _pinned else LAMP_RADIUS
			falloff = PIN_FALLOFF if _pinned else LAMP_FALLOFF
			flicker = 0.4
			tint = LAMP_TINT
			if not _mouse_moved:
				_mouse_target = LAMP_REST
				if not _pinned:
					_light_target = LAMP_REST
		"lit":
			target = LIT_RADIUS
	_mask.material.set_shader_parameter("flicker", flicker)
	_mask.material.set_shader_parameter("tint", tint)
	if phase == "lit":
		_set_falloff(falloff)
		_set_floor(_ambient_for(phase))
		_tween_radius(target, 0.0)
		return
	# Coming out of "lit", start from just past the screen's corner.
	_tween_radius(target, duration, minf(_radius, 200.0))
	# The fade and the room's floor move with the radius.
	if _radius_tween.is_running() and not _covered:
		_radius_tween.parallel().tween_method(_set_falloff, _falloff, falloff, duration).set_trans(Tween.TRANS_SINE)
		_radius_tween.parallel().tween_method(_set_floor, _floor, _ambient_for(phase), duration).set_trans(Tween.TRANS_SINE)
	else:
		_set_falloff(falloff)
		_set_floor(_ambient_for(phase))


func _set_falloff(falloff: float) -> void:
	_falloff = falloff
	_mask.material.set_shader_parameter("softness", falloff)


func _set_floor(amount: float) -> void:
	_floor = amount
	_mask.material.set_shader_parameter("ambient", amount)


func play_candle_out() -> void:
	_mask.material.set_shader_parameter("flicker", 3.0)
	if _style == "wash":
		_tween_light(_set_wash, _wash, 1.0, 1.2)
	else:
		_tween_radius(0.0, 1.2)
		# The dim room around the circle fades out with it.
		_radius_tween.parallel().tween_method(_set_floor, _floor, 0.0, 1.2)
	await _radius_tween.finished


func show_page(page: Dictionary) -> void:
	_page.show_page(page)
	await _wait_for_advance()
	_page.hide()


func show_end() -> void:
	_textbox.hide()
	_name_tab.hide()
	_portrait.hide()
	_page.show_end()
	await _wait_for_advance()
	_page.hide()


## Full-screen 320x180 layers over the background and under the light mask, in
## order, replacing the previous set. Ids whose art is missing draw nothing.
## An id whose manifest entry has "above_light": true is drawn over the mask instead.
func set_overlays(asset_ids: Array) -> void:
	for layer in [_overlays, _overlays_lit]:
		for child in layer.get_children():
			layer.remove_child(child)
			child.queue_free()
	_watchers.clear()
	for id in asset_ids:
		var texture := Assets.texture(id)
		if texture:
			var lit: bool = Assets.entries[id].get("above_light", false)
			_add(TextureRect.new(), Vector2.ZERO, SIZE, _overlays_lit if lit else _overlays).texture = texture
			_add_watcher(id)


## An overlay whose manifest entry has "watch": {"art", "area", "seconds"} gets a
## layer on top that shows while the light moves inside `area` (screen pixels),
## for up to `seconds`; then it looks away until the light rests or leaves the
## area. `art` is a 320x180 strip of 1 frame, or 3 frames (looking left, ahead,
## right) picked by where the light is across the area.
func _add_watcher(id: String) -> void:
	var watch: Dictionary = Assets.entries[id].get("watch", {})
	if watch.is_empty() or not Assets.exists(watch.get("art", "")):
		return
	var strip: Texture2D = load(Assets.path(watch.art))
	var count := int(Assets.entries[watch.art].get("frames", 1))
	var frames: Array[Texture2D] = []
	for i in count:
		var frame := AtlasTexture.new()
		frame.atlas = strip
		frame.region = Rect2(i * SIZE.x, 0, SIZE.x, SIZE.y)
		frames.append(frame)
	var layer: TextureRect = _add(TextureRect.new(), Vector2.ZERO, SIZE, _overlays)
	layer.hide()
	var a: Array = watch.get("area", [0, 0, SIZE.x, SIZE.y])
	_watchers.append({"layer": layer, "frames": frames, "area": Rect2(a[0], a[1], a[2], a[3]),
		"seconds": float(watch.get("seconds", 2.0)), "time": 0.0, "bored": false, "rest": 0.0})


func _update_watchers(delta: float) -> void:
	var moved := _light_pos.distance_to(_watch_last) > 0.3
	_watch_last = _light_pos
	for w in _watchers:
		var inside: bool = w.area.has_point(_light_pos)
		w.rest = 0.0 if moved else w.rest + delta
		if not inside or w.rest > 1.0:
			w.bored = false
		var watching: bool = inside and not w.bored and (moved or w.time > 0.0)
		if watching:
			w.time += delta
			if w.time > w.seconds:
				w.bored = true
				watching = false
		if not watching:
			w.time = 0.0
		w.layer.visible = watching
		if watching:
			var third: float = (_light_pos.x - w.area.position.x) / w.area.size.x * 3.0
			w.layer.texture = w.frames[clampi(int(third), 0, w.frames.size() - 1) if w.frames.size() == 3 else 0]


## Jolts the whole screen for 0.3 s: whole-pixel jitter that dies away. Returns at once.
func shake() -> void:
	if _shake_tween:
		_shake_tween.kill()
	_shake_tween = create_tween()
	_shake_tween.tween_method(func(t: float):
		var amount := 3.0 * (1.0 - t)
		position = Vector2(randf_range(-amount, amount), randf_range(-amount, amount)).round(),
		0.0, 1.0, 0.3)
	_shake_tween.tween_callback(func(): position = Vector2.ZERO)


## Coroutine. Closes an iris to black from the screen's edge to its middle,
## with a candle-like flicker as it nears the end.
func cover_room() -> void:
	_covered = true
	_curtain.show()
	_curtain.mouse_filter = MOUSE_FILTER_STOP
	await _iris(IRIS_OPEN, 0.0)


## Coroutine. Opens the iris on the new room. Returns at once when nothing is covered.
func reveal_room() -> void:
	if not _covered:
		return
	await _iris(0.0, IRIS_OPEN)
	_covered = false
	_curtain.hide()
	_curtain.mouse_filter = MOUSE_FILTER_IGNORE


func _iris(from: float, to: float) -> void:
	if _curtain_tween:
		_curtain_tween.kill()
	_curtain_tween = create_tween()
	_curtain_tween.tween_method(func(r: float):
		# Stepped 12 times a second with a small wobble, like a guttering flame.
		var t := floorf(Time.get_ticks_msec() / 83.0)
		var wobble := 3.0 * sin(t * 1.7) if r > 4.0 and r < IRIS_OPEN - 8.0 else 0.0
		_curtain.material.set_shader_parameter("radius", maxf(r + wobble, 0.0)),
		from, to, IRIS_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _curtain_tween.finished
	_curtain_tween = null


func minigame_layer() -> Control:
	return _minigames


## Moves the circle for a minigame (the light search sweeps it). While that
## minigame runs, the mouse no longer moves the circle. No effect in "wash".
func set_light_center(position: Vector2) -> void:
	if _style == "wash":
		return
	if _in_minigame:
		_minigame_light = true
	_light_pos = position
	_apply_light_center(position)


## Holds the circle on `position`, easing it there; the mouse no longer moves it.
## A minigame can still move it, and it eases back here when the minigame ends.
func pin_light(position: Vector2) -> void:
	_pinned = true
	_light_target = position
	_apply_light(_phase, _candle_fraction, 0.6)


## Lets the mouse move the circle again; it eases back to the pointer.
func free_light() -> void:
	var was_pinned := _pinned
	_pinned = false
	_light_target = _mouse_target
	if was_pinned:
		_apply_light(_phase, _candle_fraction, PIN_GROW_TIME)


func _apply_light_center(position: Vector2) -> void:
	_mask.material.set_shader_parameter("center", position)


func light_radius() -> float:
	if _phase == "lit" or (_style == "wash" and _wash < 1.0):
		return LIT_RADIUS
	if _style == "wash" or _radius <= 0.0:
		return 0.0
	# Things count as lit to about halfway through the fade.
	return _radius + _falloff * 0.5


func _input(event: InputEvent) -> void:
	if _jump_menu and _jump_menu.visible and event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("ui_cancel"):
			_jump_menu.hide()
		return
	# The first click or key turns web sound on, unless it was on the sound icon.
	if _sound_auto and event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		if not (event is InputEventMouseButton and _sound.get_global_rect().has_point(event.position)):
			_sound_auto = false
			_set_sound(true)
	# Watch every mouse move, even over the menu, without consuming it.
	if event is InputEventMouseMotion:
		_mouse_moved = true
		_mouse_target = (event as InputEventMouseMotion).position.clamp(LIGHT_AREA.position, LIGHT_AREA.end)
		if not _pinned:
			_light_target = _mouse_target


func _process(delta: float) -> void:
	_update_cursor()
	for spot in _spots.get_children():
		spot.queue_redraw()
	_update_watchers(delta)
	if _style == "circle" and not _minigame_light and _light_pos != _light_target:
		_light_pos = _light_pos.lerp(_light_target, 1.0 - exp(-LIGHT_FOLLOW * delta))
		if _light_pos.distance_to(_light_target) < 0.25:
			_light_pos = _light_target
		_apply_light_center(_light_pos)
	_blink += delta
	var blink_on := int(_blink * 2.5) % 2 == 0
	_title_prompt.visible = blink_on
	if _typing:
		_typed += delta * CPS
		var total := _text.get_total_character_count()
		var shown := mini(int(_typed), total)
		var blip := false
		for i in range(_text.visible_characters, shown):
			if i % 2 == 0 and _text.text[i] != " ":
				blip = true
		_text.visible_characters = shown
		if blip:
			Audio.play_blip(_speaker)
		if shown >= total:
			_finish_typing()
	elif _waiting and _textbox.visible and not _page.visible:
		_more.visible = blink_on


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.is_echo():
		return
	# A click or Enter during a room transition skips to its end.
	if _curtain_tween and _is_advance(event):
		get_viewport().set_input_as_handled()
		_curtain_tween.custom_step(IRIS_TIME)
		return
	if _waiting:
		if _is_advance(event):
			get_viewport().set_input_as_handled()
			# Ignore the same press that picked the action that showed this line.
			if Engine.get_process_frames() == _shown_frame:
				return
			if _typing:
				_finish_typing()
			else:
				_advanced.emit()
	elif _menu_open:
		# Arrows and Tab step through menu rows and picture spots alike.
		var count := _items.size()
		if event.is_action_pressed("menu_up") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_focus_prev"):
			get_viewport().set_input_as_handled()
			_select(count - 1 if _selected < 0 else posmod(_selected - 1, count))
		elif event.is_action_pressed("menu_down") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_focus_next"):
			get_viewport().set_input_as_handled()
			_select(posmod(_selected + 1, count))
		elif event.is_action_pressed("confirm") or event.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
			if _selected >= 0:
				_pick(_selected)
		elif event.is_action_pressed("ui_cancel") and _escape >= 0:
			get_viewport().set_input_as_handled()
			_pick(_escape)
		else:
			# Number keys pick menu rows by the number they show.
			for i in mini(_row_labels.size(), 9):
				if event.is_action_pressed("choose_%d" % (i + 1)):
					get_viewport().set_input_as_handled()
					_pick(_row_labels[i])
					return
	if event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_M:
		get_viewport().set_input_as_handled()
		_toggle_sound()


## Enter, Space and click advance text. Number keys don't, so a digit typed
## into a code lock right after a line is never swallowed by that line.
func _is_advance(event: InputEvent) -> bool:
	return event.is_action_pressed("confirm") or event.is_action_pressed("click") or event.is_action_pressed("ui_accept")


func _wait_for_advance() -> void:
	_waiting = true
	await _advanced
	_waiting = false
	_more.hide()


func _finish_typing() -> void:
	_typing = false
	_text.visible_characters = -1
	_blink = 0.0


func _set_portrait(asset_id: String) -> void:
	_portrait.visible = not asset_id.is_empty()
	_portrait_art.texture = Assets.texture(asset_id)
	# Real portraits stand over the room picture; only the stand-in gets the dark box.
	_portrait.self_modulate.a = 0.0 if _portrait_art.texture else 1.0
	_portrait_missing.text = "" if _portrait_art.texture else "[%s]" % asset_id.replace("_", "_\n")


func _menu_row(index: int, number: int, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	row.mouse_filter = MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var cursor := _arrow(false)
	cursor.custom_minimum_size = Vector2(6, 9)
	row.add_child(cursor)
	var label := _label()
	label.text = "%d %s" % [number, text] if number <= 9 else text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(MENU_WIDTH - 12 - 7, 0)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(label)
	row.mouse_entered.connect(func(): _select(index))
	row.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("click"):
			row.accept_event()
			_pick(index))
	return row


func _select(index: int) -> void:
	_selected = index
	_spot_tag.hide()
	for i in _items.size():
		var item := _items[i]
		var on := i == index
		if item.has_meta("spot_label"):
			item.set_meta("hot", on)
			item.queue_redraw()
			if on:
				_show_spot_tag(item)
		else:
			item.get_child(0).modulate.a = 1.0 if on else 0.0
			item.get_child(1).add_theme_color_override("font_color", AMBER if on else TEXT)


## A clickable spot on the picture: a soft amber halo, brighter while hovered
## or selected, with its label shown nearby.
## A picture spot. With a mask, only the mask's opaque pixels inside the rect
## are hot, and the halo traces their outline.
class Spot extends Control:
	## The mask cut to the spot's rect, or null for the whole rect.
	var shape: Image

	func _has_point(point: Vector2) -> bool:
		if shape == null:
			return Rect2(Vector2.ZERO, size).has_point(point)
		var p := Vector2i(point.floor())
		return Rect2i(Vector2i.ZERO, shape.get_size()).has_point(p) and shape.get_pixelv(p).a > 0.5


## Halo rings around a mask's shape, baked once: the shape's own edge and two
## rings outside it, fading out, padded by HALO_PAD on each side. Also the
## shape filled, for the hovered glow.
const HALO_PAD := 2


func _bake_halo(shape: Image) -> Array[Texture2D]:
	var w := shape.get_width()
	var h := shape.get_height()
	var inside := func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < w and y < h and shape.get_pixel(x, y).a > 0.5
	var rings := Image.create_empty(w + 2 * HALO_PAD, h + 2 * HALO_PAD, false, Image.FORMAT_RGBA8)
	var fill := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in range(-HALO_PAD, h + HALO_PAD):
		for x in range(-HALO_PAD, w + HALO_PAD):
			# Distance in pixels to the shape's edge, by Chebyshev rings.
			var ring := -1
			if inside.call(x, y):
				fill.set_pixel(x, y, Color(AMBER, 0.12))
				for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if not inside.call(x + n.x, y + n.y):
						ring = 0
			else:
				for r in range(1, HALO_PAD + 1):
					if ring < 0:
						for dy in range(-r, r + 1):
							for dx in range(-r, r + 1):
								if inside.call(x + dx, y + dy):
									ring = r
			if ring >= 0:
				rings.set_pixel(x + HALO_PAD, y + HALO_PAD, Color(AMBER, 0.8 - 0.25 * ring))
	return [ImageTexture.create_from_image(rings), ImageTexture.create_from_image(fill)]


func _spot(index: int, rect: Rect2, text: String, mask_id := "") -> Control:
	var spot := Spot.new()
	spot.mouse_filter = MOUSE_FILTER_STOP
	spot.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var halo: Array[Texture2D] = []
	var mask := Assets.texture(mask_id) if not mask_id.is_empty() else null
	if mask:
		spot.shape = mask.get_image().get_region(Rect2i(rect))
		spot.shape.convert(Image.FORMAT_RGBA8)
		halo = _bake_halo(spot.shape)
	spot.set_meta("spot_label", text)
	spot.set_meta("hot", false)
	_spots.add_child(spot)
	spot.position = rect.position
	spot.size = rect.size
	spot.draw.connect(func():
		var hot: bool = spot.get_meta("hot")
		var pulse := 0.5 + 0.5 * sin(_blink * 3.0)
		var a := 1.0 if hot else 0.3 + 0.25 * pulse
		if not halo.is_empty():
			if hot:
				spot.draw_texture(halo[1], Vector2.ZERO)
			spot.draw_texture(halo[0], Vector2(-HALO_PAD, -HALO_PAD), Color(1, 1, 1, a))
			return
		if hot:
			spot.draw_rect(Rect2(Vector2.ZERO, spot.size), Color(AMBER, 0.12))
		for r in 3:
			spot.draw_rect(Rect2(Vector2(-r, -r), spot.size + Vector2(2 * r, 2 * r)), Color(AMBER, a * (0.8 - 0.25 * r)), false, 1.0))
	spot.mouse_entered.connect(func(): _select(index))
	spot.mouse_exited.connect(func():
		if _selected == index:
			_select(-1))
	spot.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("click"):
			spot.accept_event()
			_pick(index))
	return spot


func _show_spot_tag(spot: Control) -> void:
	_spot_label.text = spot.get_meta("spot_label")
	_spot_tag.reset_size()
	var w := _spot_tag.size.x
	var pos := Vector2(spot.position.x + spot.size.x / 2 - w / 2, spot.position.y - _spot_tag.size.y - 3)
	if pos.y < 2:
		pos.y = spot.position.y + spot.size.y + 3
	_spot_tag.position = Vector2(clampf(roundf(pos.x), 2, SIZE.x - w - 2), roundf(pos.y))
	_spot_tag.show()


func _clear_choices() -> void:
	for parent in [_rows, _spots]:
		for child in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	_items.clear()
	_row_labels.clear()
	_spot_tag.hide()


func _pick(index: int) -> void:
	if _menu_open:
		_menu_open = false
		_picked.emit(index)


func _close_menu() -> void:
	_menu_open = false
	_menu.hide()
	_clear_choices()


## The sound icon: a speaker with waves, or with a cross when muted. A click on
## it never reaches the game.
func _sound_icon() -> Control:
	var icon := Control.new()
	icon.mouse_filter = MOUSE_FILTER_STOP
	icon.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	icon.draw.connect(func():
		var c := AMBER if _sound_on else DIM
		icon.draw_rect(Rect2(Vector2.ZERO, icon.size), Color(PANEL, 0.8))
		icon.draw_rect(Rect2(Vector2.ZERO, icon.size), BORDER, false, 1.0)
		icon.draw_rect(Rect2(2, 4, 2, 3), c)
		icon.draw_rect(Rect2(4, 3, 1, 5), c)
		icon.draw_rect(Rect2(5, 2, 1, 7), c)
		if _sound_on:
			icon.draw_rect(Rect2(7, 4, 1, 3), c)
			icon.draw_rect(Rect2(9, 3, 1, 5), c)
		else:
			for i in 3:
				icon.draw_rect(Rect2(7 + i, 4 + i, 1, 1), c)
				icon.draw_rect(Rect2(9 - i, 4 + i, 1, 1), c))
	icon.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("click"):
			icon.accept_event()
			_toggle_sound())
	return icon


func _toggle_sound() -> void:
	_sound_auto = false
	_set_sound(not _sound_on)


## Mutes or unmutes the Master bus.
func _set_sound(on: bool) -> void:
	_sound_on = on
	AudioServer.set_bus_mute(0, not on)
	_sound.queue_redraw()


func _tween_radius(target: float, duration: float, from := -1.0) -> void:
	if from >= 0.0:
		_set_radius(from)
	_tween_light(_set_radius, _radius, target, duration)


## Tweens one light value (the circle's radius or the wash's darkness). Only one
## runs at a time, and play_candle_out awaits it.
func _tween_light(setter: Callable, from: float, target: float, duration: float) -> void:
	if _radius_tween:
		_radius_tween.kill()
	_radius_tween = create_tween()
	# Behind the room transition nobody sees the light change, so it snaps.
	if duration <= 0.0 or _covered:
		setter.call(target)
		_radius_tween.tween_interval(0.0)
		return
	_radius_tween.tween_method(setter, from, target, duration).set_trans(Tween.TRANS_SINE)


func _set_wash_light(phase: String, candle_fraction: float) -> void:
	var target := 1.0
	var tint := CANDLE_TINT
	match phase:
		"candle": target = lerpf(WASH_LOW, WASH_FULL, clampf(candle_fraction, 0.0, 1.0))
		"lamp":
			target = 0.0
			tint = LAMP_TINT
		"lit": target = 0.0
	_mask.material.set_shader_parameter("flicker", 1.0 if phase == "candle" else 0.0)
	_mask.material.set_shader_parameter("tint", tint)
	_tween_light(_set_wash, _wash, target, 0.6)


func _set_wash(darkness: float) -> void:
	_wash = darkness
	_mask.material.set_shader_parameter("wash_dark", darkness)


func _set_radius(radius: float) -> void:
	_radius = radius
	_mask.material.set_shader_parameter("radius", radius)


## The frame art for a panel, or a flat stand-in in the same palette.
func _frame_style(asset_id: String, padding: int) -> StyleBox:
	var texture := Assets.texture(asset_id)
	if texture == null:
		return _flat_box(PANEL, padding, padding - 1)
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.set_texture_margin_all(6)
	style.set_content_margin_all(padding)
	return style


func _flat_box(color: Color, pad_x := 0, pad_y := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = BORDER
	style.set_border_width_all(1)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


## A small amber pixel triangle: pointing down (the "more" arrow) or right (the menu cursor).
func _arrow(down: bool) -> Control:
	var arrow := Control.new()
	arrow.mouse_filter = MOUSE_FILTER_IGNORE
	arrow.draw.connect(func():
		for i in 3:
			if down:
				arrow.draw_rect(Rect2(i, i, 5 - 2 * i, 1), AMBER)
			else:
				arrow.draw_rect(Rect2(i, 2 + i, 1, 5 - 2 * i), AMBER))
	return arrow


func _label(align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	return label


func _add(node: Control, pos: Vector2, node_size: Vector2, parent: Node = self) -> Control:
	node.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(node)
	node.position = pos
	node.size = node_size
	return node


## The mouse cursor: while a lit candle or lamp follows the mouse, a flame on
## a candle stub until the player has taken the lamp and a bare flame after;
## a plain arrow everywhere else (the dark closet, a burnt-out candle, a pinned
## light, wash rooms, the title and pages); and in every mode a pointing hand
## over anything clickable (any Control whose mouse_default_cursor_shape is the
## pointing hand). The cursor isn't scaled with the game, so each 32x32 image
## shows at its own size in screen pixels.
## Each cursor's manifest id and hot spot (in image pixels). A missing file
## leaves the system cursor in its place.
const CURSORS := {
	"candle": ["ui_cursor_candle", Vector2(12, 0)],
	"flame": ["ui_cursor_flame", Vector2(14, 0)],
	"arrow": ["ui_cursor_arrow", Vector2(0, 0)],
	"hand": ["ui_cursor_hand", Vector2(6, 4)],
}


## Each cursor's [texture, hot spot], by the names in CURSORS.
var _cursors := {}
## "arrow", "candle" or "flame": the default cursor now showing.
var _cursor_mode := "arrow"


func _set_cursors() -> void:
	for mode in CURSORS:
		_cursors[mode] = [Assets.texture(CURSORS[mode][0]), CURSORS[mode][1]]
	Input.set_custom_mouse_cursor(_cursors.hand[0], Input.CURSOR_POINTING_HAND, _cursors.hand[1])
	Input.set_custom_mouse_cursor(_cursors.arrow[0], Input.CURSOR_ARROW, _cursors.arrow[1])


## Called every frame: swaps the default cursor when the light starts or stops
## following the mouse, or the lamp is taken.
func _update_cursor() -> void:
	var follows := _style == "circle" and _phase in ["candle", "lamp"] and _radius > 0.0 \
			and not _pinned and not _minigame_light and not _title.visible and not _page.visible
	var mode := "arrow"
	if follows:
		mode = "flame" if GameState.has_lamp else "candle"
	if mode == _cursor_mode:
		return
	_cursor_mode = mode
	Input.set_custom_mouse_cursor(_cursors[mode][0], Input.CURSOR_ARROW, _cursors[mode][1])


## The gear menu, under the sound icon: jumps to any room in data/game.json, or
## to the title, the same way the web build's ?room=<id> does. It writes the
## room into the page's address and reloads the scene, so core/main.gd starts
## it as on a fresh load, while autoloads such as the music keep playing.
## Web only, since a desktop build can't change its command line.
static var _jumped := false
var _gear: Control
var _jump_menu: Control
var _jumping := false
const GEAR_ART := [
	"...##...",
	".######.",
	".######.",
	"###..###",
	"###..###",
	".######.",
	".######.",
	"...##...",
]


func _make_jump_menu() -> void:
	if _jumped:
		# Start covered, so the new room (or the title) opens with the iris.
		_covered = true
		_curtain.show()
		_curtain.mouse_filter = MOUSE_FILTER_STOP
		_curtain.material.set_shader_parameter("radius", 0.0)
	if not OS.has_feature("web"):
		return
	_gear = Control.new()
	_gear.mouse_filter = MOUSE_FILTER_STOP
	_gear.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_gear.draw.connect(func():
		var c := AMBER if _jump_menu.visible else DIM
		_gear.draw_rect(Rect2(Vector2.ZERO, _gear.size), Color(PANEL, 0.8))
		_gear.draw_rect(Rect2(Vector2.ZERO, _gear.size), BORDER, false, 1.0)
		for y in GEAR_ART.size():
			for x in GEAR_ART[y].length():
				if GEAR_ART[y][x] == "#":
					_gear.draw_rect(Rect2(2 + x, 1 + y, 1, 1), c))
	_gear.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("click"):
			_gear.accept_event()
			_jump_menu.visible = not _jump_menu.visible
			_gear.queue_redraw())
	add_child(_gear)
	_gear.position = Vector2(4, 17)
	_gear.size = Vector2(12, 11)

	# The list, over a screen-wide catcher that closes it on a click outside.
	_jump_menu = Control.new()
	_jump_menu.mouse_filter = MOUSE_FILTER_STOP
	_jump_menu.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("click"):
			_jump_menu.accept_event()
			_jump_menu.hide())
	_jump_menu.visibility_changed.connect(_gear.queue_redraw)
	add_child(_jump_menu)
	_jump_menu.size = SIZE
	_jump_menu.hide()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat_box(PANEL, 4, 2))
	_jump_menu.add_child(panel)
	panel.position = Vector2(4, 30)
	var rows := GridContainer.new()
	rows.columns = 2
	rows.add_theme_constant_override("h_separation", 8)
	rows.add_theme_constant_override("v_separation", 0)
	panel.add_child(rows)
	var entries := [["", "Title"]]
	for id in Content.game.rooms:
		entries.append([id, Content.room(id).name])
	for e in entries:
		var row := _label()
		row.text = e[1]
		row.mouse_filter = MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		row.add_theme_color_override("font_color", DIM)
		row.mouse_entered.connect(func(): row.add_theme_color_override("font_color", AMBER))
		row.mouse_exited.connect(func(): row.add_theme_color_override("font_color", DIM))
		row.gui_input.connect(func(event: InputEvent):
			if event.is_action_pressed("click"):
				row.accept_event()
				_jump(e[0]))
		rows.add_child(row)


## Goes to `room` ("" is the title): covers the screen, points the page's
## ?room= at it, and reloads the scene, which drops the room or minigame running now.
func _jump(room: String) -> void:
	if _jumping:
		return
	_jumping = true
	_jump_menu.hide()
	_jumped = true
	var query := "?room=" + room if not room.is_empty() else ""
	JavaScriptBridge.eval("history.replaceState(null, '', location.pathname + '%s')" % query)
	await cover_room()
	if room.is_empty():
		Events.game_ended.emit()  # Brings the title song back.
	get_tree().reload_current_scene()
