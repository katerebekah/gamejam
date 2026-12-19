class_name Minigame
extends Control
## Base class for every minigame scene. Shared interface: see DESIGN.md
## "Minigame contract".
##
## A room action starts a minigame with {"type": "sequence", "settings": {...}}.
## The game loads res://minigames/<type>.tscn, whose root extends Minigame, sets
## `settings` and `screen`, adds it to screen.minigame_layer(), then calls begin().
## The minigame calls report_wrong() for each wrong move and finish(true) on
## success. The game burns settings.wrong_cost units (default 1) per wrong move,
## while the room has candle pressure, and ends the minigame with finish(false)
## if the candle runs out. On success the game sets the minigame's flags.

## Fired for each wrong move. Use report_wrong() instead of emitting it.
signal wrong_move
## Fired once when the minigame ends. Use finish() instead of emitting it.
signal finished(success: bool)
## Fired when the minigame sets flags before it ends. Use set_flags() instead.
signal flags_set(sets: Array)

## This minigame's settings from the room file, such as sequence length,
## decoy count, search area, and wrong_cost.
var settings: Dictionary = {}
## The screen, for show_text() lines during the minigame.
var screen: ScreenContract

## True once finish(true) is called.
var succeeded := false

var _done := false


## Override to build the puzzle from `settings`. Called once after the node
## enters the tree.
func begin() -> void:
	pass


func report_wrong() -> void:
	if not _done:
		wrong_move.emit()


## Sets flags right away, before the minigame ends, such as one find in a
## search with several targets. The game applies them and refreshes overlays;
## they stay set if the player backs out or the candle runs out.
func set_flags(sets: Array) -> void:
	if not _done:
		flags_set.emit(sets)


## Ends the minigame. Pass false when the player steps back without solving it;
## the action then stays in the menu.
func finish(success: bool) -> void:
	if _done:
		return
	_done = true
	succeeded = success
	finished.emit(success)


func is_done() -> bool:
	return _done
