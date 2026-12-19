class_name RoomRunner
extends RefCounted
## Plays one room from its data file until its exit flag is set: shows the
## menu, applies each action, runs minigames, burns candle, and restarts the
## room when the candle runs out.

## Flag a "candle_out": "dark" room sets when its candle runs out.
const CANDLE_OUT_FLAG := "candle_out"

var screen: ScreenContract
var room: Dictionary
## The overlay ids on screen now, so a refresh that changes nothing doesn't
## restart their animations.
var _shown: Array = []


func _init(target_screen: ScreenContract) -> void:
	screen = target_screen


## Coroutine. Returns after the exit flag is set and the room's page is shown.
func play(room_data: Dictionary) -> void:
	room = room_data
	_enter()
	await screen.reveal_room()
	Events.room_entered.emit(room.id)
	await _say(room.opening)
	while not _exited():
		var actions := RoomLogic.available(room, GameState.flags, GameState.taken)
		if actions.is_empty():
			push_error("%s: no actions left and the exit flag is not set" % room.id)
			return
		var labels: Array[String] = []
		var rects: Array[Rect2] = []
		var masks: Array = []
		var escape := -1
		for a in actions:
			if a.escape:
				escape = labels.size()
			labels.append(a.label)
			var h: Array = a.hotspot
			rects.append(Rect2(h[0], h[1], h[2], h[3]) if h.size() == 4 else Rect2())
			masks.append(a.hotspot_mask)
		screen.set_hotspots(rects, masks)
		var chosen: int = await screen.choose_action(labels, escape)
		await _take(actions[chosen])
		if not _exited() and GameState.candle_is_out():
			await _candle_out()
	if room.page > 0:
		await show_page(screen, room.page)
	Events.room_exited.emit(room.id)


func _enter() -> void:
	screen.set_light_style(room.light_style)
	screen.set_light_ambient(room.light_ambient)
	screen.free_light()
	GameState.enter_room(room)
	screen.show_background(room.background)
	_shown = []
	_refresh_overlays()


## Shows the room's overlays whose flags match right now, plus `flash` (an
## action's momentary overlay, shown on top while its text plays).
func _refresh_overlays(flash: String = "") -> void:
	var ids := []
	for o in room.overlays:
		if o.requires.all(func(f): return GameState.has_flag(f)) and not o.forbids.any(func(f): return GameState.has_flag(f)):
			ids.append(o.art)
	if not flash.is_empty():
		ids.append(flash)
	if ids == _shown:
		return
	_shown = ids
	screen.set_overlays(ids)


func _exited() -> bool:
	return GameState.has_flag(room.exit_flag)


func _take(action: Dictionary) -> void:
	if RoomLogic.taken_on_choose(action):
		GameState.taken[action.id] = true
	# A flash shows over the room as it was before the action, so the lasting
	# overlays its flags turn on appear only after its text.
	if not action.flash.is_empty():
		_refresh_overlays(action.flash)
	GameState.apply_flags(action.sets, action.retires)
	GameState.remember(action.remember)
	if action.flash.is_empty():
		_refresh_overlays()
	if not action.light.is_empty():
		GameState.set_light(action.light)
	if action.refill:
		GameState.set_candle(GameState.candle_max)
	if action.lamp:
		GameState.take_lamp()
	Events.action_taken.emit(room.id, action.id)
	if not action.sfx.is_empty():
		Audio.play_sfx(action.sfx)
	if action.shake:
		screen.shake()
	var flash_lines: int = action.flash_lines if action.flash_lines > 0 else action.text.size()
	await _say(action.text.slice(0, flash_lines), action.flash)
	# The action that exits the room keeps its flash up through the page and
	# the transition, so the room never snaps back to how it looked before.
	if not action.flash.is_empty() and not _exited():
		_refresh_overlays()
	await _say(action.text.slice(flash_lines))
	if action.page > 0:
		await show_page(screen, action.page)
	_burn(action.cost)
	if action.minigame != null and not _exited() and not GameState.candle_is_out():
		await _run_minigame(action)


func _burn(units: int) -> int:
	var burned := GameState.burn(units)
	if burned > 0:
		Audio.play_sfx("candle_tick")
	return burned


func _run_minigame(action: Dictionary) -> void:
	var mg: Dictionary = action.minigame
	var path := Content.minigame_scene_path(mg.type)
	if not ResourceLoader.exists(path):
		push_error("%s: no minigame scene at %s" % [room.id, path])
		return
	var node: Minigame = load(path).instantiate()
	node.settings = mg.settings
	node.screen = screen
	var wrong_cost := int(mg.settings.get("wrong_cost", 1))
	node.wrong_move.connect(func():
		Audio.play_sfx("wrong")
		Events.wrong_move.emit(_burn(wrong_cost))
		if GameState.candle_is_out():
			node.finish(false))
	node.flags_set.connect(func(sets: Array):
		GameState.apply_flags(sets, [])
		_refresh_overlays())
	screen.minigame_layer().add_child(node)
	Events.minigame_started.emit(mg.type)
	node.begin()
	if not node.is_done():
		await node.finished
	var success := node.succeeded
	var hold: bool = success and mg.settings.get("hold_on_success", false)
	if not hold:
		node.queue_free()
	Events.minigame_finished.emit(mg.type, success)
	if not success:
		return
	GameState.taken[action.id] = true
	GameState.apply_flags(mg.sets, mg.retires)
	_refresh_overlays(mg.flash)
	if not mg.sfx.is_empty():
		Audio.play_sfx(mg.sfx)
	await _say(mg.text, mg.flash)
	if hold:
		node.queue_free()
	if not mg.flash.is_empty() and not _exited():
		_refresh_overlays()


## The candle ran out. By default the room starts over. A room with
## "candle_out": "dark" goes dark instead, keeps its flags, and sets the flag
## `candle_out`, so an action such as Light another candle can take over.
func _candle_out() -> void:
	Events.candle_out.emit(room.id)
	Audio.play_sfx("wrong")
	await screen.play_candle_out()
	var text: Array = room.candle_out_text if not room.candle_out_text.is_empty() else Content.game.candle_out_text
	if room.candle_out == "dark":
		GameState.set_light("dark")
		GameState.apply_flags([CANDLE_OUT_FLAG], [])
		_refresh_overlays()
		await say(screen, text)
		return
	await say(screen, text)
	_enter()
	Events.room_restarted.emit(room.id)


## Coroutine. Shows lines like say(), drawing a line's own `flash` over the
## room while it shows; afterwards the room returns to `flash` (the action's
## flash, or none). Consecutive lines with the same flash keep it running.
func _say(lines: Array, flash: String = "") -> void:
	for i in lines.size():
		var line: Dictionary = lines[i]
		if not line.flash.is_empty():
			_refresh_overlays(line.flash)
		await say(screen, [line])
		var next: String = lines[i + 1].flash if i + 1 < lines.size() else ""
		if not line.flash.is_empty() and next != line.flash:
			_refresh_overlays(flash)


## Coroutine. Shows lines from Content.lines() in the text box, one at a time.
static func say(target: ScreenContract, lines: Array) -> void:
	for line in lines:
		if not line.art.is_empty():
			target.show_background(line.art)
		if not line.light.is_empty():
			GameState.set_light(line.light)
		if line.light_at.size() == 2:
			target.pin_light(Vector2(line.light_at[0], line.light_at[1]))
		elif line.light_free:
			target.free_light()
		if not line.sfx.is_empty():
			Audio.play_sfx(line.sfx)
		if line.shake:
			target.shake()
		Events.character_speaking.emit(line.speaker, line.text)
		await target.show_text(line.text, line.speaker, Content.portrait(line.speaker, line.mood))


## Coroutine. Records a page as found and shows it.
static func show_page(target: ScreenContract, number: int) -> void:
	GameState.add_page(number)
	Events.page_shown.emit(number)
	Audio.play_sfx("page_rustle")
	await target.show_page(Content.page(number))
