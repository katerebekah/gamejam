extends Minigame
## Light search: sweep the light circle over the search area with the mouse or
## arrow keys, and click (or press Enter) on the hidden target. Clicking a decoy
## reports a wrong move. Things only show inside the light circle, fading at its edge.
## Settings: target ("key" or "crumbs"), decoys (count), area ([x, y, w, h]),
## background (asset id to search over, default the room's), speed (arrow-key
## pixels per second, default 90), wrong_cost (read by the game).
## spots: optional fixed places to search, [{rect: [x, y, w, h], name, text,
## target, art}]. When set, they replace target and decoys, and every spot
## looks the same until it is picked. A lit spot has a soft halo that brightens
## under the cursor. Picking a spot moves the light onto it and shows its text
## (for a spot without text, empty_line with {name} filled in). A non-target
## spot is then one wrong move, once per spot; the target spot (target: true)
## succeeds. empty_line defaults to "You look at {name}. Nothing there."
## Several finds (a target spot with `sets`, or more than one target): every
## target must be found, in any order. A target calls set_flags(sets) when first
## found and stays found (by its flags) through Back and relights; the search
## succeeds when the last one is found. Dead ends cost one wrong move once per
## room (kept in GameState.puzzles); revisiting anything is free.
## Per spot, in any mode: text may be a list of lines; lines_if {flag: line}
## adds a line when the flag is set, lines_unless when it is unset; wrong: false
## makes a dead end free; flash: an art id drawn over the screen during its
## lines; sfx: a sound played as its lines appear; art_if {flag: art} replaces art while the flag is set; choices:
## [{label, text, lines_if, lines_unless, flash, sfx, sets, requires, forbids}]
## offered as buttons after its lines (free, repeatable), with a `leave` row
## (default "Step back") that returns to the search. A choice with target: true
## ends the search with success after its lines; a spot holding one is never a
## dead end. again: lines shown on every revisit instead of text, always free.
## Lines anywhere (text, lines_if, lines_unless, again) are strings or
## {text, speaker, mood, sfx, flash, shake}: a line's sfx plays as it appears,
## and its flash replaces the current one until the block ends.

const DEFAULT_AREA := [8, 16, 304, 100]
const DEFAULT_RADIUS := 28.0
const ITEM_SIZE := Vector2(14, 10)
const HALO_CELL := 2.0
const HALO_RINGS := 6.0
const DECOY_COLORS := [Color(0.55, 0.5, 0.42), Color(0.45, 0.38, 0.3), Color(0.6, 0.6, 0.55)]

var _area: Rect2
var _light := Vector2(160, 66)
var _speed := 90.0
var _target := "key"
var _target_rect: Rect2
var _decoys: Array[Rect2] = []
var _layer: Control
## Each spot: {rect: Rect2, text, target, art (Texture2D or null), searched}.
var _spots: Array[Dictionary] = []
## True while a spot's text shows, so the screen gets the clicks and Enter.
var _busy := false
## True when the search needs every target (see the header).
var _hunt := false
var _flash: TextureRect
var _choice_box: VBoxContainer

## A row of the choices was picked.
signal _picked(i: int)
## The spot under the light's center, or -1.
var _hover := -1


func begin() -> void:
	var a: Array = settings.get("area", DEFAULT_AREA)
	_area = Rect2(a[0], a[1], a[2], a[3])
	_target = settings.get("target", "key")
	_speed = float(settings.get("speed", 90))
	_light = _area.get_center()
	_layer = Control.new()
	_layer.set_anchors_preset(PRESET_FULL_RECT)
	_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_layer.draw.connect(_draw_things)
	add_child(_layer)
	var bg := Assets.texture(settings.get("background", ""))
	if bg:
		var rect := TextureRect.new()
		rect.texture = bg
		rect.mouse_filter = MOUSE_FILTER_IGNORE
		# Behind _layer, not in it: a node's children draw over its own draw calls.
		add_child(rect)
		move_child(rect, 0)
	if settings.has("spots"):
		for spot in settings.spots:
			var r: Array = spot.get("rect", [0, 0, 0, 0])
			var art_if := {}
			for flag in spot.get("art_if", {}):
				art_if[flag] = Assets.texture(spot.art_if[flag])
			_spots.append({
				"rect": Rect2(r[0], r[1], r[2], r[3]),
				"name": spot.get("name", ""),
				"text": spot.get("text", ""),
				"target": spot.get("target", false),
				"art": Assets.texture(spot.get("art", "")),
				"art_if": art_if,
				"data": spot,
				"searched": false,
			})
		var targets := _spots.filter(func(sp): return sp.target)
		_hunt = targets.size() > 1 or targets.any(func(sp): return sp.data.has("sets"))
		if _hunt:
			var seen: Array = GameState.puzzles.get(_key(), [])
			for sp in _spots:
				var sets: Array = sp.data.get("sets", [])
				sp.searched = sp.name in seen or (sp.target and not sets.is_empty() and sets.all(func(f): return GameState.has_flag(f)))
	else:
		_place_things(int(settings.get("decoys", 3)))
	MinigameUI.label(self, settings.get("prompt", "Sweep the light. Click what you find."), Vector2(40, 2), Vector2(240, 10))  # Top centre, clear of the shelves.
	MinigameUI.back_button(self)
	mouse_filter = MOUSE_FILTER_STOP
	_move_light(_light)


func _place_things(decoys: int) -> void:
	var taken: Array[Rect2] = []
	_target_rect = _free_rect(taken, Vector2(40, 10) if _target == "crumbs" else ITEM_SIZE)
	taken.append(_target_rect.grow(6))
	for i in decoys:
		var r := _free_rect(taken, ITEM_SIZE)
		taken.append(r.grow(6))
		_decoys.append(r)


func _free_rect(taken: Array[Rect2], size: Vector2) -> Rect2:
	var r := Rect2()
	for attempt in 40:
		r = Rect2(Vector2(randf_range(_area.position.x, _area.end.x - size.x), randf_range(_area.position.y, _area.end.y - size.y)), size)
		if not taken.any(func(t: Rect2): return t.intersects(r)):
			break
	return r


func _draw_things() -> void:
	if not _spots.is_empty():
		_draw_spots()
		return
	for i in _decoys.size():
		var r := _decoys[i]
		var a := _lit(r)
		if a > 0.0:
			_layer.draw_rect(r, Color(DECOY_COLORS[i % DECOY_COLORS.size()], a))
			_layer.draw_rect(r, Color(0.2, 0.17, 0.12, a), false)
	var r := _target_rect
	var alpha := _lit(r)
	if alpha <= 0.0:
		return
	if _target == "crumbs":
		for i in 6:
			_layer.draw_circle(r.position + Vector2(3 + i * 7, 5 + (2 if i % 2 else -2)), 1.5, Color(0.85, 0.7, 0.4, alpha))
	else:
		var c := Color(0.95, 0.8, 0.3, alpha)
		_layer.draw_circle(r.position + Vector2(3, 5), 3, c)
		_layer.draw_line(r.position + Vector2(5, 5), r.position + Vector2(14, 5), c, 2)
		_layer.draw_line(r.position + Vector2(11, 5), r.position + Vector2(11, 8), c, 1)


## Spots are already in the background art: draw their own art if they have
## any, and a soft amber halo where the light reaches. The halo brightens under
## the cursor; searched spots go dim. Every unsearched spot looks the same.
func _draw_spots() -> void:
	for i in _spots.size():
		var spot: Dictionary = _spots[i]
		var a := _lit(spot.rect)
		if a <= 0.0:
			continue
		var art: Texture2D = spot.art
		for flag in spot.art_if:
			if GameState.has_flag(flag) and spot.art_if[flag]:
				art = spot.art_if[flag]
		if art:
			_layer.draw_texture_rect(art, spot.rect, false, Color(1, 1, 1, a))
		var strength := 0.15 if spot.searched else (1.0 if i == _hover else 0.4)
		_draw_halo(spot.rect, strength)


## A glow that fades outward from the rect's edge, with a faint wash inside.
## It is drawn in HALO_CELL squares, each faded by its own distance from the
## light, so nothing shows past the edge of the light circle.
func _draw_halo(r: Rect2, strength: float) -> void:
	var outer := r.grow(HALO_RINGS)
	var radius := _radius()
	var y := outer.position.y
	while y < outer.end.y:
		var x := outer.position.x
		while x < outer.end.x:
			var cell := Rect2(x, y, HALO_CELL, HALO_CELL)
			var centre := cell.get_center()
			var lit := 1.0 - smoothstep(radius * 0.6, radius, centre.distance_to(_light))
			if lit > 0.0:
				var alpha := 0.0
				if r.has_point(centre):
					var edge := minf(minf(centre.x - r.position.x, r.end.x - centre.x), minf(centre.y - r.position.y, r.end.y - centre.y))
					alpha = 0.5 if edge < HALO_CELL else 0.09
				else:
					var fade := 1.0 - centre.distance_to(centre.clamp(r.position, r.end)) / HALO_RINGS
					alpha = 0.45 * fade * fade
				if alpha > 0.0:
					_layer.draw_rect(cell, Color(1.0, 0.8, 0.45, alpha * strength * lit))
			x += HALO_CELL
		y += HALO_CELL


## How much the light shows a thing: 1 near the center, fading to 0 at the edge.
func _lit(r: Rect2) -> float:
	var nearest := _light.clamp(r.position, r.end)
	var radius := _radius()
	return 1.0 - smoothstep(radius * 0.6, radius, nearest.distance_to(_light))


func _radius() -> float:
	var r := screen.light_radius() if screen else 0.0
	if r <= 0.0:
		return DEFAULT_RADIUS
	return minf(r, 1000.0)  # 400 or more already covers the whole screen.


func _move_light(pos: Vector2) -> void:
	_light = pos.clamp(Vector2.ZERO, MinigameUI.SCREEN)
	_hover = _spot_at(_light)
	if screen:
		screen.set_light_center(_light)
	_layer.queue_redraw()


func _process(delta: float) -> void:
	if is_done() or _busy:
		return
	var dir := Input.get_vector("ui_left", "ui_right", "menu_up", "menu_down")
	if dir != Vector2.ZERO:
		_move_light(_light + dir * _speed * delta)


func _gui_input(event: InputEvent) -> void:
	if is_done() or _busy:
		return
	if event is InputEventMouseMotion:
		_move_light(event.position)
	elif event.is_action_pressed("click"):
		accept_event()
		_move_light(event.position)
		_look_at(event.position)


func _unhandled_input(event: InputEvent) -> void:
	if is_done():
		return
	if _choice_box:
		var count := _choice_box.get_child_count()
		var k := MinigameUI.chosen_index(event, count)
		if event.is_action_pressed("ui_cancel"):
			k = count - 1  # Step back.
		if k >= 0:
			get_viewport().set_input_as_handled()
			_picked.emit(k)
		return
	if _busy:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish(false)
	elif event.is_action_pressed("confirm"):
		get_viewport().set_input_as_handled()
		_look_at(_light)


## The player looks at `pos`: only what the light reaches counts.
func _look_at(pos: Vector2) -> void:
	if pos.distance_to(_light) > _radius():
		return
	if not _spots.is_empty():
		_look_at_spot(pos)
		return
	if _target_rect.grow(3).has_point(pos):
		finish(true)
		return
	for r in _decoys:
		if r.grow(2).has_point(pos):
			_decoys.erase(r)  # Turned over: nothing there.
			_layer.queue_redraw()
			report_wrong()
			return


func _spot_at(pos: Vector2) -> int:
	for i in _spots.size():
		if _spots[i].rect.grow(2).has_point(pos):
			return i
	return -1


func _key() -> String:
	return "light_search:%s:%s" % [GameState.room_id, ",".join(_spots.map(func(sp): return sp.name))]


func _all_found() -> bool:
	return _spots.all(func(sp): return not sp.target or sp.searched)


## Picks a spot: the light moves onto it, then its lines show, then its choices.
func _look_at_spot(pos: Vector2) -> void:
	var i := _spot_at(pos)
	if i < 0:
		return
	var spot: Dictionary = _spots[i]
	var has_choices: bool = not spot.data.get("choices", []).is_empty()
	var again: bool = spot.searched and spot.data.has("again")
	if spot.searched and not _hunt and not has_choices and not again:
		return
	_move_light(spot.rect.get_center())
	var first: bool = not spot.searched
	spot.searched = true
	if _hunt:
		var seen: Array = GameState.puzzles.get(_key(), [])
		if not spot.name in seen:
			seen.append(spot.name)
		GameState.puzzles[_key()] = seen
	if spot.target and first:
		set_flags(spot.data.get("sets", []))
	var lines := _as_lines(spot.data.again) if again else _lines(spot.data)
	if lines.is_empty() and not spot.target:
		lines = _as_lines(settings.get("empty_line", "You look at {name}. Nothing there.").format({"name": spot.name}))
	await _say_lines(lines, spot.data.get("flash", ""), spot.data.get("sfx", ""))
	if spot.target and not _hunt:
		finish(true)
		return
	var ends_search: bool = spot.data.get("choices", []).any(func(c): return c.get("target", false))
	if not spot.target and first and spot.data.get("wrong", true) and not ends_search:
		report_wrong()
	if is_done():
		return
	await _offer_choices(spot.data)
	if spot.target and first and _all_found() and not is_done():
		finish(true)


## A spot's or choice's lines: its text, then lines_if and lines_unless by flag.
func _lines(d: Dictionary) -> Array:
	var out: Array = _as_lines(d.get("text", ""))
	var lines_if: Dictionary = d.get("lines_if", {})
	for flag in lines_if:
		if GameState.has_flag(flag):
			out.append_array(_as_lines(lines_if[flag]))
	var lines_unless: Dictionary = d.get("lines_unless", {})
	for flag in lines_unless:
		if not GameState.has_flag(flag):
			out.append_array(_as_lines(lines_unless[flag]))
	return out


## A string, a {text, speaker, mood, sfx, flash, shake} line, or a list of
## either, as a list of line dictionaries.
func _as_lines(value) -> Array:
	var out: Array = []
	for item in (value if value is Array else [value]):
		if item is Dictionary:
			out.append(item)
		elif not str(item).is_empty():
			out.append({"text": str(item)})
	return out


## Offers a spot's choices as buttons until the player steps back.
func _offer_choices(d: Dictionary) -> void:
	if d.get("choices", []).is_empty():
		return
	while not is_done():
		var shown: Array = d.choices.filter(func(c): return c.get("requires", []).all(func(f): return GameState.has_flag(f)) and not c.get("forbids", []).any(func(f): return GameState.has_flag(f)))
		var labels: Array = shown.map(func(c): return c.get("label", "?"))
		labels.append(d.get("leave", "Step back"))
		var pick: int = await _choose(labels)
		if pick < 0 or pick >= shown.size():
			return
		var c: Dictionary = shown[pick]
		set_flags(c.get("sets", []))
		_layer.queue_redraw()  # art_if follows the new flags without waiting for the light to move.
		await _say_lines(_lines(c), c.get("flash", ""), c.get("sfx", ""))
		if c.get("target", false) and not is_done():
			finish(true)


## Shows labeled rows at the top of the screen; returns the picked index.
func _choose(labels: Array) -> int:
	_busy = true
	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 2)
	add_child(_choice_box)
	_choice_box.position = Vector2(100, 16)
	for k in labels.size():
		var b := MinigameUI.button(_choice_box, "%d  %s" % [k + 1, labels[k]], Vector2.ZERO, Vector2(120, 12), func(): _picked.emit(k))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	(_choice_box.get_child(0) as Button).grab_focus()
	var pick: int = await _picked
	_choice_box.queue_free()
	_choice_box = null
	_busy = false
	return pick


## Shows lines one at a time, with `flash` art over the screen meanwhile and
## `sfx` played as they appear. The search ignores input meanwhile, so the
## screen can advance the text.
func _say_lines(lines: Array, flash: String = "", sfx: String = "") -> void:
	if lines.is_empty() or not screen:
		return
	Audio.play_sfx(sfx)
	_busy = true
	mouse_filter = MOUSE_FILTER_IGNORE
	var art := Assets.texture(flash)
	if art:
		_flash = TextureRect.new()
		_flash.texture = art
		_flash.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(_flash)
	for line: Dictionary in lines:
		# A line's own flash replaces the current one until the block ends.
		var line_art := Assets.texture(line.get("flash", ""))
		if line_art:
			if not _flash:
				_flash = TextureRect.new()
				_flash.mouse_filter = MOUSE_FILTER_IGNORE
				add_child(_flash)
			_flash.texture = line_art
		Audio.play_sfx(line.get("sfx", ""))
		if line.get("shake", false):
			screen.shake()
		var speaker: String = line.get("speaker", "")
		await screen.show_text(line.get("text", ""), speaker, Content.portrait(speaker, line.get("mood", "")) if not speaker.is_empty() else "")
		if is_done():
			break
	if _flash:
		_flash.queue_free()
		_flash = null
	if not is_done():
		screen.clear_text()
	mouse_filter = MOUSE_FILTER_STOP
	_busy = false
