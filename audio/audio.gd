extends Node
## Audio contract (autoload "Audio"). Shared interface: see DESIGN.md "Audio contract".
## The audio stream owns this file and replaces the body; keep the three public
## functions and their meaning. Sounds are looked up by id in core/asset_manifest.json,
## and a missing file plays nothing.
##
## The theme is four stems that loop in sync from the first set_music_layer call:
## music_dark, music_candle, music_lamp, music_lit. Each light phase fades in its
## stem and every stem below it, so the theme builds with the light.
## Each room has its own version, music_<room>_<layer>, which starts when the room
## is entered; a room without one (such as a test room) plays the default stems.
## The title song, music_title, plays from startup until a game starts, and again
## from the end of the game.
## The music and rain loop by their import settings. audio/tools/make_audio.py
## makes every sound file.

const LAYERS: Array[String] = ["dark", "candle", "lamp", "lit"]
## Seconds a music layer takes to fade in or out.
const FADE := 2.0
const RAIN_VOLUME := 0.5
## The ending's birdsong is the moment the rain stops ("The rain has stopped."),
## so playing it fades the rain out. It fades back in with the title song on
## game_ended, since the title screen shows rain.
const RAIN_STOPS_WITH := "end_birdsong"
## Effects that can sound at once, so a candle tick doesn't cut off a thud.
const SFX_VOICES := 4
## Shortest gap between text blips, so a fast typewriter doesn't buzz.
const BLIP_GAP_MS := 50

## Manifest id -> loaded stream, for every audio file in the manifest.
var _sounds: Dictionary = {}
var _sfx: Array[AudioStreamPlayer] = []
var _next_sfx := 0
var _music: Array[AudioStreamPlayer] = []
var _music_fade: Tween
## The room whose version of the theme is loaded, "" for the default.
var _version := ""
var _title: AudioStreamPlayer
var _title_fade: Tween
var _rain: AudioStreamPlayer
var _rain_fade: Tween
var _blip: AudioStreamPlayer
var _layer := ""
var _last_blip_ms := -BLIP_GAP_MS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Decode every sound now. The web build otherwise decodes each one when it
	# first plays, which stalls that frame and starts the music stems out of step.
	for id in Assets.entries:
		if Assets.path(id).begins_with("res://audio/") and Assets.exists(id):
			_sounds[id] = Assets.sound(id)
			AudioServer.register_stream_as_sample(_sounds[id])
	for i in SFX_VOICES:
		_sfx.append(_player(null))
	for layer in LAYERS:
		var p := _player(_sounds.get("music_" + layer))
		p.volume_linear = 0.0
		_music.append(p)
	_rain = _player(_sounds.get("rain"))
	_rain.volume_linear = RAIN_VOLUME
	if _rain.stream:
		_rain.play()
	_blip = _player(_sounds.get("blip"))
	_blip.max_polyphony = 2
	_title = _player(_sounds.get("music_title"))
	_play_title(true)
	Events.game_started.connect(_play_title.bind(false))
	Events.game_started.connect(_set_rain.bind(true))
	Events.game_ended.connect(_play_title.bind(true))
	Events.game_ended.connect(_set_rain.bind(true))
	Events.room_entered.connect(_set_version)


## Plays a sound effect by manifest id, such as "match_strike" or "wrong".
func play_sfx(id: String) -> void:
	var stream: AudioStream = _sounds.get(id)
	if stream == null:
		return
	if id == RAIN_STOPS_WITH:
		_set_rain(false)
	# The same sound fired again while it still plays restarts instead of
	# stacking, so rapid repeats never pile up over the dialogue.
	for playing in _sfx:
		if playing.playing and playing.stream == stream:
			playing.play()
			return
	var p := _sfx[_next_sfx]
	_next_sfx = (_next_sfx + 1) % _sfx.size()
	p.stream = stream
	p.play()


## Sets the music for a light phase: "dark", "candle", "lamp", or "lit".
func set_music_layer(phase: String) -> void:
	if phase == _layer or phase not in LAYERS:
		return
	_layer = phase
	if not _music[0].playing:
		for p in _music:
			if p.stream:
				p.play()
	if _music_fade:
		_music_fade.kill()
	_music_fade = create_tween().set_parallel()
	var level := LAYERS.find(phase)
	for i in _music.size():
		_music_fade.tween_property(_music[i], "volume_linear", 1.0 if i <= level else 0.0, FADE)


## Plays one text blip for a speaker ("" is the narrator). The screen's
## typewriter calls it as letters appear.
func play_blip(speaker: String) -> void:
	var now := Time.get_ticks_msec()
	if _blip.stream == null or now - _last_blip_ms < BLIP_GAP_MS:
		return
	_last_blip_ms = now
	_blip.pitch_scale = Content.character(speaker).blip_pitch
	_blip.play()


## Fades the rain in or out.
func _set_rain(on: bool) -> void:
	if _rain.stream == null:
		return
	if _rain_fade:
		_rain_fade.kill()
	_rain_fade = create_tween()
	if on:
		if not _rain.playing:
			_rain.volume_linear = 0.0
			_rain.play()
		_rain_fade.tween_property(_rain, "volume_linear", RAIN_VOLUME, FADE)
	else:
		_rain_fade.tween_property(_rain, "volume_linear", 0.0, FADE)
		_rain_fade.tween_callback(_rain.stop)


## Fades the title song in and the theme out, or the other way round.
func _play_title(on: bool) -> void:
	if _title_fade:
		_title_fade.kill()
	_title_fade = create_tween().set_parallel()
	if on:
		# The next game's first light phase starts the theme again from the top.
		_layer = ""
		if _music_fade:
			_music_fade.kill()
		for p in _music:
			_title_fade.tween_property(p, "volume_linear", 0.0, FADE)
		_title_fade.chain().tween_callback(func():
			for p in _music:
				p.stop())
		if _title.stream and not _title.playing:
			_title.volume_linear = 1.0
			_title.play()
	elif _title.playing:
		_title_fade.tween_property(_title, "volume_linear", 0.0, FADE)
		_title_fade.chain().tween_callback(_title.stop)


## Loads a room's version of the theme, keeping each layer's current volume.
func _set_version(room_id: String) -> void:
	var version := room_id if _sounds.has("music_%s_dark" % room_id) else ""
	if version == _version:
		return
	_version = version
	var prefix := "music_%s_" % version if version else "music_"
	var playing := _music[0].playing
	for i in _music.size():
		_music[i].stream = _sounds.get(prefix + LAYERS[i], _sounds.get("music_" + LAYERS[i]))
		if playing and _music[i].stream:
			_music[i].play()


func _player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	add_child(p)
	return p

