extends Node
## Audio contract (autoload "Audio"). Shared interface: see DESIGN.md "Audio contract".
## The audio stream owns this file and replaces the body; keep the three public
## functions and their meaning. Sounds are looked up by id in core/asset_manifest.json,
## and a missing file plays nothing.
##
## PLACEHOLDER: plays whatever files exist, with no layering or crossfades.

var _sfx: AudioStreamPlayer
var _music: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _blip: AudioStreamPlayer
var _layer := ""


func _ready() -> void:
	_sfx = _player()
	_music = _player()
	_rain = _player()
	_blip = _player()
	_rain.stream = Assets.sound("rain")
	if _rain.stream:
		_rain.play()


## Plays a sound effect by manifest id, such as "match_strike" or "wrong".
func play_sfx(id: String) -> void:
	var stream := Assets.sound(id)
	if stream:
		_sfx.stream = stream
		_sfx.play()


## Sets the music for a light phase: "dark", "candle", "lamp", or "lit".
func set_music_layer(phase: String) -> void:
	if phase == _layer:
		return
	_layer = phase
	_music.stream = Assets.sound("music_" + phase)
	if _music.stream:
		_music.play()
	else:
		_music.stop()


## Plays one text blip for a speaker ("" is the narrator). The screen's
## typewriter calls it as letters appear.
func play_blip(speaker: String) -> void:
	var stream := Assets.sound("blip")
	if stream:
		_blip.stream = stream
		_blip.pitch_scale = Content.character(speaker).blip_pitch
		_blip.play()


func _player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	return p
