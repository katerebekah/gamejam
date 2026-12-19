extends Node
## The run's state (autoload "GameState"). Shared interface: see DESIGN.md.
## Only core/ writes it. Every stream may read it.
## Room fields (flags, taken, candle) reset when a room starts or restarts.

const PHASES: Array[String] = ["dark", "candle", "lamp", "lit"]

## Id of the current room, the name of its file in data/rooms/.
var room_id := ""
## Flags set in this room: flag name -> true. Cleared when you leave the room.
var flags: Dictionary = {}
## Actions taken in this room: action id -> true. Taken actions leave the menu unless repeatable.
var taken: Dictionary = {}
## Candle units left in this room.
var candle := 0
## This room's candle budget. 0 means the room has no candle pressure.
var candle_max := 0
## "dark", "candle", "lamp", or "lit".
var light_phase := "dark"
## Page numbers found this run, in the order found. Pages stay found through restarts.
var pages_found: Array[int] = []
## True once the player takes the lamp. It stays for the rest of the run.
var has_lamp := false
## Saved progress inside minigames, such as a half-solved board: key -> any value.
## The one field minigames may write. Cleared by new_game, kept through room restarts.
var puzzles: Dictionary = {}
## Flags remembered for the rest of the run (an action's `remember`): flag -> true.
## Every later room starts with them set, so one room can call back to another.
var memory: Dictionary = {}


func new_game() -> void:
	room_id = ""
	flags.clear()
	taken.clear()
	candle = 0
	candle_max = 0
	pages_found.clear()
	has_lamp = false
	puzzles.clear()
	memory.clear()
	light_phase = ""  # So set_light always announces "dark", even on the first run.
	set_light("dark")


## Starts (or restarts) a room: clears its flags, refills the candle, sets its light.
func enter_room(room: Dictionary) -> void:
	room_id = room.id
	flags = memory.duplicate()
	taken.clear()
	Events.flags_changed.emit(flags.keys())
	candle_max = room.candle
	set_light(room.light)
	set_candle(candle_max)


## Sets flags now and keeps them for every later room this run.
func remember(names: Array) -> void:
	for f in names:
		memory[f] = true
	apply_flags(names, [])


func has_flag(flag: String) -> bool:
	return flags.has(flag)


func apply_flags(sets: Array, retires: Array) -> void:
	if sets.is_empty() and retires.is_empty():
		return
	RoomLogic.apply_flags(sets, retires, flags)
	Events.flags_changed.emit(flags.keys())


## True when actions and wrong moves burn candle right now.
func candle_pressure() -> bool:
	return light_phase == "candle" and candle_max > 0


## Candle left as 0..1. 1 when the room has no candle pressure.
func candle_fraction() -> float:
	return float(candle) / candle_max if candle_max > 0 else 1.0


func set_candle(units: int) -> void:
	candle = clampi(units, 0, candle_max)
	Events.candle_changed.emit(candle, candle_max if candle_pressure() else 0)


## Burns candle if the room has candle pressure. Returns the units burned.
func burn(units: int) -> int:
	if not candle_pressure() or units <= 0:
		return 0
	var before := candle
	set_candle(candle - units)
	return before - candle


## True when the candle has run out and the room must restart.
func candle_is_out() -> bool:
	return candle_pressure() and candle == 0


func set_light(phase: String) -> void:
	assert(phase in PHASES, "unknown light phase: %s" % phase)
	if phase == light_phase:
		return
	light_phase = phase
	Events.light_changed.emit(phase)
	# Candle pressure can start or stop with the phase, so refresh the meter.
	Events.candle_changed.emit(candle, candle_max if candle_pressure() else 0)


func take_lamp() -> void:
	if has_lamp:
		return
	has_lamp = true
	Events.lamp_taken.emit()


func add_page(number: int) -> void:
	if number not in pages_found:
		pages_found.append(number)
