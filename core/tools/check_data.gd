extends SceneTree
## Checks every data file and room. Run it after editing data/:
##   godot --headless --path . -s core/tools/check_data.gd
## It reports typos and unknown fields, references to missing assets, speakers,
## pages, and minigames, flags nothing sets, rooms that can't be finished, states
## the player can get stuck in, and each room's shortest solution against its
## candle budget (budget = least candle the solution burns + 4). Exits 1 on problems.

const Solver := preload("res://core/tools/solver.gd")
const PHASES := ["dark", "candle", "lamp", "lit"]

var problems: Array[String] = []
## Flags some action remembers for the rest of the run: later rooms may use them.
var remembered := {}


func _initialize() -> void:
	# Autoloads are ready on the first frame.
	await process_frame
	var content: Node = root.get_node("Content")
	var assets: Node = root.get_node("Assets")
	content.load_all()
	for id in content.game.rooms:
		if not content.has_room(id):
			problems.append("game.json: room '%s' has no file data/rooms/%s.json" % [id, id])
	_check_asset(assets, content.game.ending.background, "game.json ending background")
	_check_lines(content, assets, content.game.ending.text, "game.json ending")
	for page in content.pages.values():
		_check_asset(assets, page.art, "pages.json page %d art" % page.number)
	for id in content.characters:
		for mood in content.characters[id].portraits:
			_check_asset(assets, content.characters[id].portraits[mood], "characters.json %s %s" % [id, mood])
	for id in content.room_ids_on_disk():
		for a in content.room(id).actions:
			for f in a.remember:
				remembered[f] = true
	for id in content.room_ids_on_disk():
		_check_room(content, assets, content.room(id))
	problems.append_array(content.problems)
	if problems.is_empty():
		print("OK: no problems found.")
	else:
		print("\n%d problem(s):" % problems.size())
		for p in problems:
			print("  - " + p)
	quit(0 if problems.is_empty() else 1)


func _check_room(content: Node, assets: Node, room: Dictionary) -> void:
	var where := "rooms/%s.json" % room.id
	_check_asset(assets, room.background, where + " background")
	if room.light not in PHASES:
		problems.append("%s: light '%s' is not one of %s" % [where, room.light, PHASES])
	if room.exit_flag.is_empty():
		problems.append("%s: exit_flag is missing" % where)
	_check_page(content, room.page, where)
	_check_lines(content, assets, room.opening, where + " opening")
	for o in room.overlays:
		_check_asset(assets, o.art, where + " overlay")
	_check_lines(content, assets, room.candle_out_text, where + " candle_out_text")
	if room.light_style not in ["circle", "wash"]:
		problems.append("%s: light_style '%s' must be \"circle\" or \"wash\"" % [where, room.light_style])
	if room.candle_out not in ["restart", "dark"]:
		problems.append("%s: candle_out '%s' must be \"restart\" or \"dark\"" % [where, room.candle_out])
	var set_somewhere := {}
	if room.candle_out == "dark":
		set_somewhere["candle_out"] = true  # The game sets it when the candle runs out.
	var ids := {}
	set_somewhere.merge(remembered)
	for a in room.actions:
		for f in a.sets:
			set_somewhere[f] = true
		if a.minigame != null:
			for f in a.minigame.sets:
				set_somewhere[f] = true
			# A search's spots and their follow-up choices can set flags too.
			for spot in a.minigame.settings.get("spots", []):
				for f in spot.get("sets", []):
					set_somewhere[f] = true
				for choice in spot.get("choices", []):
					for f in choice.get("sets", []):
						set_somewhere[f] = true
	for o in room.overlays:
		for f in o.requires + o.forbids:
			if not set_somewhere.has(f):
				problems.append("%s overlay '%s': flag '%s' is never set" % [where, o.art, f])
	for a in room.actions:
		var at := "%s action '%s'" % [where, a.id]
		if a.id.is_empty() or a.label.is_empty():
			problems.append("%s: every action needs an id and a label" % where)
		if ids.has(a.id):
			problems.append("%s: two actions share the id" % at)
		ids[a.id] = true
		for f in a.requires + a.forbids:
			if not set_somewhere.has(f):
				problems.append("%s: flag '%s' is never set by any action or minigame" % [at, f])
		if not a.light.is_empty() and a.light not in PHASES:
			problems.append("%s: light '%s' is not one of %s" % [at, a.light, PHASES])
		var h: Array = a.hotspot
		if not h.is_empty() and (h.size() != 4 or h[2] <= 0 or h[3] <= 0 or h[0] < 0 or h[1] < 0 or h[0] + h[2] > 320 or h[1] + h[3] > 180):
			problems.append("%s: hotspot %s must be [x, y, width, height] inside the 320x180 screen" % [at, h])
		if not a.hotspot_mask.is_empty():
			_check_asset(assets, a.hotspot_mask, at + " hotspot_mask")
			if h.is_empty():
				problems.append("%s: hotspot_mask needs a hotspot" % at)
		if not a.flash.is_empty():
			_check_asset(assets, a.flash, at + " flash")
		_check_sound(assets, a.sfx, at)
		_check_page(content, a.page, at)
		_check_lines(content, assets, a.text, at)
		if a.minigame != null:
			var path: String = content.minigame_scene_path(a.minigame.type)
			if not ResourceLoader.exists(path):
				problems.append("%s: minigame type '%s' has no scene at %s" % [at, a.minigame.type, path])
			_check_sound(assets, a.minigame.sfx, at + " minigame")
			if not a.minigame.flash.is_empty():
				_check_asset(assets, a.minigame.flash, at + " minigame flash")
			_check_lines(content, assets, a.minigame.text, at + " minigame")
	if not set_somewhere.has(room.exit_flag):
		problems.append("%s: no action or minigame sets the exit flag '%s'" % [where, room.exit_flag])
	var result: Dictionary = Solver.solve(room)
	if not result.solvable:
		problems.append("%s: the exit can't be reached (explored %d states)" % [where, result.states])
		return
	print("%s: shortest solution burns %d candle in %d actions: %s" % [
		room.id, result.burn, result.path.size(), " > ".join(result.path)])
	if room.candle_out == "dark":
		if not room.actions.any(func(a): return "candle_out" in a.requires and a.refill):
			problems.append("%s: candle_out is \"dark\" but no action requires the flag candle_out and refills the candle, so the player is stuck in the dark" % where)
		print("   candle budget %d, relit from a stack when it runs out" % room.candle)
	elif room.candle > 0:
		var advised: int = result.burn + 4
		var note := "" if room.candle == advised else "  (design rule says %d)" % advised
		print("   candle budget %d%s" % [room.candle, note])
		if room.candle < result.burn:
			problems.append("%s: candle budget %d is less than the shortest solution's %d" % [where, room.candle, result.burn])
	for path in result.stuck.slice(0, 3):
		problems.append("%s: the player gets stuck after: %s" % [where, " > ".join(path)])


func _check_lines(content: Node, assets: Node, lines: Array, where: String) -> void:
	for line in lines:
		if not line.speaker.is_empty() and not content.characters.has(line.speaker):
			problems.append("%s: speaker '%s' is not in characters.json" % [where, line.speaker])
		elif not line.mood.is_empty() and not content.characters[line.speaker].portraits.has(line.mood):
			problems.append("%s: %s has no '%s' portrait" % [where, line.speaker, line.mood])
		if not line.light.is_empty() and line.light not in PHASES:
			problems.append("%s: line light '%s' is not one of %s" % [where, line.light, PHASES])
		if not line.sfx.is_empty():
			_check_sound(assets, line.sfx, where)
		_check_asset(assets, line.art, where + " art")
		if not line.flash.is_empty():
			_check_asset(assets, line.flash, where + " line flash")
		if not line.light_at.is_empty() and line.light_at.size() != 2:
			problems.append("%s: light_at must be [x, y]" % where)


func _check_page(content: Node, number: int, where: String) -> void:
	if number > 0 and not content.pages.has(number):
		problems.append("%s: page %d is not in pages.json" % [where, number])


func _check_asset(assets: Node, id: String, where: String) -> void:
	if not id.is_empty() and not assets.entries.has(id):
		problems.append("%s: asset '%s' is not in core/asset_manifest.json" % [where, id])


func _check_sound(assets: Node, id: String, where: String) -> void:
	_check_asset(assets, id, where + " sfx")
