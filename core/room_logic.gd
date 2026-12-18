class_name RoomLogic
## The rules of the choice graph, as pure functions over a room and its flags.
## The room runner and the data checker both use these, so they always agree.


## Actions the menu shows right now, in file order.
static func available(room: Dictionary, flags: Dictionary, taken: Dictionary) -> Array:
	var result := []
	for action in room.actions:
		if taken.has(action.id) and not action.repeatable:
			continue
		if not action.requires.all(func(f): return flags.has(f)):
			continue
		if action.forbids.any(func(f): return flags.has(f)):
			continue
		result.append(action)
	return result


## Applies an action's flag changes: sets first, then retires.
static func apply_flags(sets: Array, retires: Array, flags: Dictionary) -> void:
	for f in sets:
		flags[f] = true
	for f in retires:
		flags.erase(f)


## True when the action counts as taken right away. Actions that start a
## minigame count as taken only when the minigame succeeds.
static func taken_on_choose(action: Dictionary) -> bool:
	return action.minigame == null
