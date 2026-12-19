extends SceneTree
## Plays the whole game headless through the real game flow (core/main.gd) with
## a bot in place of the screen, and prints what the player would see:
##   godot --headless --path . -s core/tools/playtest.gd
## In each room the bot follows the shortest solution from the solver. In rooms
## with candle pressure it first burns the candle with a repeatable action (such
## as Try the door) until the room restarts, or, in a "candle_out": "dark" room,
## until it goes dark and the bot relights. Each minigame gets one wrong move,
## then succeeds. Exits 1 unless every room is exited in order, every candle
## room burns out once, and the ending plays.

const Solver := preload("res://core/tools/solver.gd")
const MAX_FRAMES := 20000


class Bot extends ScreenContract:
	var state: Node  # The GameState autoload. -s scripts can't name autoloads directly.
	var room: Dictionary
	var plan: Array = []
	var step := 0
	var burn_first := true
	var layer := Control.new()

	func _ready() -> void:
		add_child(layer)
		layer.child_entered_tree.connect(func(node: Node):
			print("    [minigame %s: one wrong move, then success]" % node.scene_file_path.get_file())
			node.report_wrong.call_deferred()
			# A search's target spots set their flags as they are found.
			for spot in node.settings.get("spots", []):
				if spot.get("target", false):
					node.set_flags.call_deferred(spot.get("sets", []))
				for choice in spot.get("choices", []):
					if choice.get("target", false):
						node.set_flags.call_deferred(choice.get("sets", []))
			node.finish.call_deferred(true))

	func show_title(title: String) -> void:
		print("TITLE  " + title)
		await get_tree().process_frame

	func show_background(asset_id: String) -> void:
		print("BACKGROUND  " + asset_id)

	func show_text(text: String, speaker: String, _portrait: String) -> void:
		print("    %s%s" % ["" if speaker.is_empty() else speaker + ": ", text])
		await get_tree().process_frame

	func choose_action(labels: Array[String], _escape: int = -1) -> int:
		await get_tree().process_frame
		var actions := RoomLogic.available(room, state.flags, state.taken)
		var index := -1
		if burn_first and state.candle_pressure():
			index = actions.find_custom(func(a): return a.repeatable and room.exit_flag not in a.sets)
		if index == -1:
			index = actions.find_custom(func(a): return a.id == plan[step])
			if index == -1:
				# The room went dark ("candle_out": "dark"): relight before going on.
				index = actions.find_custom(func(a): return "candle_out" in a.requires and a.refill)
			else:
				step += 1
		print("  > %s   (candle %d/%d, %s)" % [labels[index], state.candle, state.candle_max, state.light_phase])
		return index

	func show_page(page: Dictionary) -> void:
		print("PAGE %d  %s" % [page.number, page.text])
		await get_tree().process_frame

	func show_end() -> void:
		print("THE END")
		await get_tree().process_frame

	func minigame_layer() -> Control:
		return layer


var events: Array[String] = []
var frames := 0


func _initialize() -> void:
	await process_frame
	var content: Node = root.get_node("Content")
	var events_bus: Node = root.get_node("Events")
	var bot := Bot.new()
	bot.name = "Screen"
	bot.state = root.get_node("GameState")
	events_bus.room_entered.connect(func(id):
		events.append("entered " + id)
		bot.room = content.room(id)
		bot.plan = Solver.solve(bot.room).path
		bot.step = 0
		bot.burn_first = true)
	events_bus.candle_out.connect(func(id):
		events.append("candle_out " + id)
		if bot.room.candle_out == "dark":
			print("  -- candle out: room went dark --")
			bot.burn_first = false)
	events_bus.room_restarted.connect(func(id):
		events.append("restarted " + id)
		print("  -- candle out: room restarted --")
		bot.step = 0
		bot.burn_first = false)
	events_bus.room_exited.connect(func(id): events.append("exited " + id))
	events_bus.game_ended.connect(func(): events.append("ended"))
	var main := Node.new()
	main.set_script(load("res://core/main.gd"))
	main.add_child(bot)
	root.add_child(main)
	while "ended" not in events and frames < MAX_FRAMES:
		frames += 1
		await process_frame
	quit(_verdict(content))


func _verdict(content: Node) -> int:
	var expected: Array[String] = []
	for id in content.game.rooms:
		expected.append("entered " + id)
		var room: Dictionary = content.room(id)
		if _burns(room):
			expected.append("candle_out " + id)
			if room.candle_out != "dark":
				expected.append("restarted " + id)
		expected.append("exited " + id)
	expected.append("ended")
	print("\nEvents: " + ", ".join(events))
	if events == expected:
		print("PASS: every room finished, every candle room burned out once, the ending played.")
		return 0
	print("FAIL: expected " + ", ".join(expected))
	return 1


## True when the bot will burn this room's candle out: the room has a budget
## and a repeatable action that stays offered under candle pressure.
func _burns(room: Dictionary) -> bool:
	return room.candle > 0 and room.actions.any(func(a): return a.repeatable)
