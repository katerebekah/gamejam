extends Node
## Loads the game's data files (autoload "Content") and fills every optional
## field with its default, so the rest of the code can rely on all fields.
## The file formats are a shared interface: see DESIGN.md "Data files".

const GAME_PATH := "res://data/game.json"
const PAGES_PATH := "res://data/pages.json"
const CHARACTERS_PATH := "res://data/characters.json"
const ROOMS_DIR := "res://data/rooms/"
const MINIGAMES_DIR := "res://minigames/"

const GAME_DEFAULTS := {
	"title": "Illustro",
	"rooms": [],
	"candle_out_text": [],
	"ending": {},
}
const ENDING_DEFAULTS := {"background": "", "light": "lit", "text": []}
const ROOM_DEFAULTS := {
	"id": "",
	"name": "",
	"background": "",
	"light": "dark",
	"candle": 0,
	"opening": [],
	"exit_flag": "",
	"page": 0,
	"candle_out": "restart",
	"light_style": "circle",
	"light_ambient": 0.0,
	"overlays": [],
	"candle_out_text": [],
	"actions": [],
}
const ACTION_DEFAULTS := {
	"id": "",
	"label": "",
	"requires": [],
	"forbids": [],
	"sets": [],
	"retires": [],
	"remember": [],
	"cost": 1,
	"repeatable": false,
	"text": [],
	"speaker": "",
	"mood": "",
	"sfx": "",
	"light": "",
	"lamp": false,
	"page": 0,
	"refill": false,
	"hotspot": [],
	"hotspot_mask": "",
	"flash": "",
	"flash_lines": 0,
	"shake": false,
	"escape": false,
	"minigame": null,
}
const MINIGAME_DEFAULTS := {"type": "", "settings": {}, "sets": [], "retires": [], "text": [], "sfx": "", "flash": ""}
const OVERLAY_DEFAULTS := {"art": "", "requires": [], "forbids": []}
const LINE_DEFAULTS := {"text": "", "speaker": "", "mood": "", "light": "", "sfx": "", "shake": false, "light_at": [], "light_free": false, "art": "", "flash": ""}
const PAGE_DEFAULTS := {"number": 0, "title": "", "text": "", "art": ""}
const CHARACTER_DEFAULTS := {"name": "", "portraits": {}, "blip_pitch": 1.0}

var game: Dictionary = {}
## Page number -> page.
var pages: Dictionary = {}
## Character id -> character.
var characters: Dictionary = {}
## Problems found while loading, as readable sentences. core/tools/check_data.gd prints them.
var problems: Array[String] = []


func _ready() -> void:
	load_all()


func load_all() -> void:
	problems.clear()
	game = _fill(_read(GAME_PATH, {}), GAME_DEFAULTS, "game.json")
	game.ending = _fill(game.ending, ENDING_DEFAULTS, "game.json ending")
	game.ending.text = lines(game.ending.text, "", "", "game.json ending")
	game.candle_out_text = lines(game.candle_out_text, "", "", "game.json candle_out_text")
	pages.clear()
	for p in _read(PAGES_PATH, {"pages": []}).get("pages", []):
		var page := _fill(p, PAGE_DEFAULTS, "pages.json")
		page.number = int(page.number)
		pages[page.number] = page
	characters.clear()
	var chars: Dictionary = _read(CHARACTERS_PATH, {})
	for id in chars:
		characters[id] = _fill(chars[id], CHARACTER_DEFAULTS, "characters.json %s" % id)


func room_ids_on_disk() -> Array[String]:
	var ids: Array[String] = []
	for f in DirAccess.get_files_at(ROOMS_DIR):
		if f.ends_with(".json"):
			ids.append(f.get_basename())
	return ids


func has_room(id: String) -> bool:
	return FileAccess.file_exists(ROOMS_DIR + id + ".json")


## Loads data/rooms/<id>.json with every default filled in.
func room(id: String) -> Dictionary:
	var where := "rooms/%s.json" % id
	var r := _fill(_read(ROOMS_DIR + id + ".json", {}), ROOM_DEFAULTS, where)
	r.id = id
	r.candle = int(r.candle)
	r.page = int(r.page)
	r.opening = lines(r.opening, "", "", where + " opening")
	r.overlays = r.overlays.map(func(o): return _fill(o, OVERLAY_DEFAULTS, where + " overlay"))
	r.candle_out_text = lines(r.candle_out_text, "", "", where + " candle_out_text")
	var actions := []
	for a in r.actions:
		var action := _fill(a, ACTION_DEFAULTS, where + " action")
		var at := "%s action %s" % [where, action.id]
		action.cost = int(action.cost)
		action.page = int(action.page)
		action.text = lines(action.text, action.speaker, action.mood, at)
		if action.minigame != null:
			action.minigame = _fill(action.minigame, MINIGAME_DEFAULTS, at + " minigame")
			action.minigame.settings = _ints(action.minigame.settings)
			action.minigame.text = lines(action.minigame.text, "", "", at + " minigame")
		actions.append(action)
	r.actions = actions
	return r


func page(number: int) -> Dictionary:
	return pages.get(number, PAGE_DEFAULTS.duplicate())


func character(id: String) -> Dictionary:
	if id.is_empty():
		return CHARACTER_DEFAULTS.duplicate()
	if not characters.has(id):
		_problem("unknown speaker '%s' (add it to characters.json)" % id)
		return CHARACTER_DEFAULTS.duplicate()
	return characters[id]


## Asset id of a speaker's portrait for a mood, or "" when there is none.
func portrait(speaker: String, mood: String = "") -> String:
	var portraits: Dictionary = character(speaker).portraits
	if portraits.has(mood):
		return portraits[mood]
	return portraits.get("neutral", "")


func minigame_scene_path(type: String) -> String:
	return MINIGAMES_DIR + type + ".tscn"


## Turns a text field into a list of {text, speaker, mood} lines.
## A text field is one string, or a list of strings and {text, speaker, mood} objects.
## Plain strings take the default speaker and mood.
func lines(value, speaker: String, mood: String, where: String) -> Array:
	var items: Array = value if value is Array else [value]
	var out := []
	for item in items:
		if item is String:
			if not item.is_empty():
				out.append({"text": item, "speaker": speaker, "mood": mood, "light": "", "sfx": "", "shake": false, "light_at": [], "light_free": false, "art": "", "flash": ""})
		elif item is Dictionary:
			out.append(_fill(item, LINE_DEFAULTS, where + " text"))
		else:
			_problem("%s: text must be a string or {text, speaker, mood}" % where)
	return out


## JSON numbers load as floats. Turns whole numbers back into ints, so a
## minigame can use settings such as "decoys": 3 directly as counts.
func _ints(value):
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(_ints)
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _ints(value[key])
		return out
	return value


func _read(path: String, fallback: Dictionary) -> Dictionary:
	if not FileAccess.file_exists(path):
		_problem("missing file %s" % path)
		return fallback.duplicate(true)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		_problem("%s is not a JSON object (check for a syntax error)" % path)
		return fallback.duplicate(true)
	return parsed


## Returns a copy of `value` with missing keys taken from `defaults`.
## Unknown keys are kept but reported, which catches typos such as "requries".
func _fill(value, defaults: Dictionary, where: String) -> Dictionary:
	var out: Dictionary = defaults.duplicate(true)
	if not value is Dictionary:
		_problem("%s: expected an object" % where)
		return out
	for key in value:
		if not defaults.has(key):
			_problem("%s: unknown field '%s'" % [where, key])
		out[key] = value[key]
	return out


func _problem(message: String) -> void:
	if message not in problems:
		problems.append(message)
		push_warning(message)
