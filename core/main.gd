extends Node
## Runs the game: title, each room in data/game.json in order (with its page),
## then the ending, then back to the title.
##
## To start at one room for testing, pass --room=<id> after "--" on the command
## line (godot --path . -- --room=closet), or add ?room=<id> to the web build's URL.
## That skips the title screen once. A room outside the game order, such as a
## minigame test room, plays alone and then returns to the title.

@onready var screen: ScreenContract = $Screen


func _ready() -> void:
	Events.candle_changed.connect(func(units, max_units):
		screen.set_candle(units, max_units)
		screen.set_light(GameState.light_phase, GameState.candle_fraction()))
	Events.light_changed.connect(func(phase):
		screen.set_light(phase, GameState.candle_fraction())
		Audio.set_music_layer(phase))
	Events.lamp_taken.connect(func(): screen.set_lamp(true))
	_run(_start_room())


func _run(start_room: String) -> void:
	while true:
		if start_room.is_empty():
			screen.show_background("bg_title")
			screen.set_light("lit", 1.0)
			await screen.show_title(Content.game.title)
		await play_game(start_room)
		start_room = ""


## Coroutine. Plays from `start_room` ("" is the first room) through the ending.
func play_game(start_room: String = "") -> void:
	GameState.new_game()
	screen.set_lamp(false)
	Events.game_started.emit()
	# The light goes out on the screen we came from, so the first room is never
	# glimpsed lit before its own light phase starts.
	await screen.play_candle_out()
	var rooms: Array = Content.game.rooms
	if start_room in rooms:
		rooms = rooms.slice(rooms.find(start_room))
	elif not start_room.is_empty():
		rooms = [start_room]  # A test room outside the game order: play it alone.
	for i in rooms.size():
		if i > 0:
			await screen.cover_room()
		var runner := RoomRunner.new(screen)
		await runner.play(Content.room(rooms[i]))
	if rooms.back() == Content.game.rooms.back():
		await screen.cover_room()
		await play_ending()


func play_ending() -> void:
	var ending: Dictionary = Content.game.ending
	screen.set_light_style("circle")
	screen.show_background(ending.background)
	GameState.set_light(ending.light)
	await screen.reveal_room()
	await RoomRunner.say(screen, ending.text)
	Events.game_ended.emit()
	await screen.show_end()


func _start_room() -> String:
	var room := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--room="):
			room = arg.trim_prefix("--room=")
	if OS.has_feature("web"):
		var query = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('room') || ''")
		if query is String and not query.is_empty():
			room = query
	if not room.is_empty() and not Content.has_room(room):
		push_warning("no room file data/rooms/%s.json; starting from the title" % room)
		return ""
	return room
