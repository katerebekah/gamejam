## Explores every state a room's choice graph can reach, assuming each
## minigame succeeds. Used by check_data.gd and playtest.gd.


## Returns {
##   solvable: bool,
##   path: Array of action ids, the solution that burns the least candle (then fewest actions),
##   burn: candle units that path burns,
##   stuck: Array of paths (action ids) that reach a state the exit can no longer be reached from,
##   states: number of states explored,
## }
static func solve(full_room: Dictionary, max_states := 20000) -> Dictionary:
	var room := full_room.duplicate()
	room.actions = _relevant(full_room)
	var start := {"flags": {}, "taken": {}, "light": room.light}
	var start_key := _key(start)
	var states := {start_key: start}
	var edges := {start_key: []}  # key -> [next keys]
	var best := {start_key: [0, 0, []]}  # key -> [burn, steps, path]
	var score := func(key): return best[key][0] * 100000 + best[key][1]
	var frontier := [start_key]
	var exits := []
	while not frontier.is_empty() and states.size() < max_states:
		# Dijkstra by (burn, steps). Graphs are small, so a sort is fast enough.
		frontier.sort_custom(func(a, b): return score.call(a) < score.call(b))
		var key: String = frontier.pop_front()
		var state: Dictionary = states[key]
		if state.flags.has(room.exit_flag):
			exits.append(key)
			continue
		for action in RoomLogic.available(room, state.flags, state.taken):
			var next := _take(room, state, action)
			var next_key := _key(next)
			edges[key].append(next_key)
			var cost := [best[key][0] + next.burned, best[key][1] + 1]
			next.erase("burned")
			if not states.has(next_key):
				states[next_key] = next
				edges[next_key] = []
				frontier.append(next_key)
			if not best.has(next_key) or cost[0] * 100000 + cost[1] < score.call(next_key):
				best[next_key] = cost + [best[key][2] + [action.id]]
	var result := {"solvable": not exits.is_empty(), "path": [], "burn": 0, "stuck": [], "states": states.size()}
	if exits.is_empty():
		return result
	exits.sort_custom(func(a, b): return score.call(a) < score.call(b))
	result.burn = best[exits[0]][0]
	result.path = best[exits[0]][2]
	# States the exit can still be reached from, found by walking edges backwards.
	var can_exit := {}
	for e in exits:
		can_exit[e] = true
	var changed := true
	while changed:
		changed = false
		for key in edges:
			if not can_exit.has(key) and edges[key].any(func(n): return can_exit.has(n)):
				can_exit[key] = true
				changed = true
	for key in states:
		if not can_exit.has(key):
			result.stuck.append(best[key][2])
	return result


static func _take(room: Dictionary, state: Dictionary, action: Dictionary) -> Dictionary:
	var next := {"flags": state.flags.duplicate(), "taken": state.taken.duplicate(), "light": state.light}
	# Only non-repeatable actions leave the menu once taken, so only they change the state.
	if not action.repeatable:
		next.taken[action.id] = true
	RoomLogic.apply_flags(action.sets + action.remember, action.retires, next.flags)
	if not action.light.is_empty():
		next.light = action.light
	var pressure: bool = next.light == "candle" and room.candle > 0
	next.burned = action.cost if pressure else 0
	if action.minigame != null:
		# A minigame can need a flag before its right answer counts (name_guess).
		var needs: String = str(action.minigame.settings.get("answer_requires", ""))
		if needs.is_empty() or next.flags.has(needs):
			RoomLogic.apply_flags(action.minigame.sets, action.minigame.retires, next.flags)
			# A search's target spots set their flags as they are found.
			for spot in action.minigame.settings.get("spots", []):
				if spot.get("target", false):
					RoomLogic.apply_flags(spot.get("sets", []), [], next.flags)
				for choice in spot.get("choices", []):
					if choice.get("target", false):
						RoomLogic.apply_flags(choice.get("sets", []), [], next.flags)
		else:
			next.taken.erase(action.id)  # It stays in the menu, as after a failed try.
	return next


## The actions that can matter to reaching the exit or getting stuck: those
## that change a flag the exit depends on (directly or through other such
## actions' requires and forbids), or the light. Optional side
## actions, such as examining things, touch none of these, so leaving them out
## changes no answer and keeps their flags from multiplying the states.
static func _relevant(room: Dictionary) -> Array:
	var flags := {room.exit_flag: true}
	var keep := {}
	var changed := true
	while changed:
		changed = false
		for a in room.actions:
			if keep.has(a.id):
				continue
			# Candle cost alone never matters: an extra action only adds burn.
			if a.light.is_empty() and not _changes(a).any(func(f): return flags.has(f)):
				continue
			keep[a.id] = true
			changed = true
			for f in a.requires + a.forbids:
				flags[f] = true
			if a.minigame != null:
				var needs: String = str(a.minigame.settings.get("answer_requires", ""))
				if not needs.is_empty():
					flags[needs] = true
	return room.actions.filter(func(a): return keep.has(a.id))


## Every flag an action can set or clear, the way _take applies them.
static func _changes(a: Dictionary) -> Array:
	var out: Array = a.sets + a.retires + a.remember
	if a.minigame != null:
		out += a.minigame.sets + a.minigame.retires
		for spot in a.minigame.settings.get("spots", []):
			if spot.get("target", false):
				out += spot.get("sets", [])
			for choice in spot.get("choices", []):
				if choice.get("target", false):
					out += choice.get("sets", [])
	return out


static func _key(state: Dictionary) -> String:
	var flags: Array = state.flags.keys()
	var taken: Array = state.taken.keys()
	flags.sort()
	taken.sort()
	return "%s|%s|%s" % [",".join(flags), ",".join(taken), state.light]
