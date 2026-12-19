class_name ScreenContract
extends Control
## The calls the game makes to draw everything around a room. Shared interface:
## see DESIGN.md "Screen contract". ui/screen.gd extends this and overrides every
## method. Methods marked "coroutine" are awaited by the caller, so they return
## only when the player has finished with them.
## The screen draws at 320x180. The game owns no layout; the screen decides it.


## Coroutine. Shows the title screen and returns when the player starts the game.
func show_title(_title: String) -> void:
	pass


## Shows a background by asset id (core/asset_manifest.json) under the light mask.
## Clears the text box, menu, and portrait. "" shows plain black.
func show_background(_asset_id: String) -> void:
	pass


## Coroutine. Shows one line in the text box and returns when the player
## advances it (click, Enter, or a number key). `speaker` is a character id from
## data/characters.json, "" for the narrator; show their portrait and name.
## `portrait` is the asset id to show, "" for none.
func show_text(_text: String, _speaker: String, _portrait: String) -> void:
	pass


## Hides the text box, name tab and portrait, so a minigame that showed a line
## gets its whole play area back. The next show_text brings them back.
func clear_text() -> void:
	pass


## Ends a pending show_text at once, as if the player advanced it, and hides
## the text box. Does nothing to the text when no line is waiting.
func cancel_text() -> void:
	pass


## Called just before each choose_action with one Rect2 per label, in screen
## pixels (320x180). A label with a nonzero rect is a clickable spot on the
## picture instead of a menu row; Rect2() keeps it in the menu. choose_action
## still returns the index into the full label list. A screen that ignores
## this shows every label in the menu.
## `masks` (optional) holds one manifest id per label, "" for a plain rectangle.
func set_hotspots(_rects: Array[Rect2], _masks: Array = []) -> void:
	pass


## Jolts the whole screen briefly, for a sudden moment such as a mouse leaping
## out. Returns at once; the shake plays while the text starts.
func shake() -> void:
	pass


## Coroutine. Plays the transition between rooms: called after a room's page
## and before the next room's background shows, and before the ending. The
## screen covers the old room, the game swaps rooms underneath, then
## `reveal_room` uncovers the new one.
func cover_room() -> void:
	pass


## Coroutine. Uncovers the room once its background, light and overlays are
## set. Called as every room starts, including the first, so it must return
## at once when nothing is covered. See cover_room.
func reveal_room() -> void:
	pass


## Coroutine. Shows the action menu and returns the index of the chosen label.
## Players click, use up/down and Enter, or press a number key (1 is the first label).
## `escape` is the label Escape picks, or -1 when Escape picks nothing.
func choose_action(_labels: Array[String], _escape: int = -1) -> int:
	return 0


## Shows the candle meter. `max_units` 0 hides it (no candle pressure).
func set_candle(_units: int, _max_units: int) -> void:
	pass


## Shows the lamp icon when the player carries the lamp.
func set_lamp(_has_lamp: bool) -> void:
	pass


## Sets the light circle. `phase` is "dark" (nothing visible), "candle" (a small
## circle that shrinks as `candle_fraction` goes from 1 to 0), "lamp" (wide and
## steady), or "lit" (no mask at all).
func set_light(_phase: String, _candle_fraction: float) -> void:
	pass


## Draws full-screen layers (asset ids of 320x180 images with transparency)
## over the background and under the light mask, in order, replacing any
## shown before. show_background clears them. [] shows none.
func set_overlays(_asset_ids: Array) -> void:
	pass


## How the light is shaped in this room: "circle" (default, a circle around
## the light's center) or "wash" (the whole room shows, dimming across the
## screen as the candle burns). Called when a room starts, before set_light.
func set_light_style(_style: String) -> void:
	pass


## How much of the room shows outside the light, from 0 (black, the default)
## to 1 (fully visible). Inside the light stays fully bright. Called when a room
## starts, with set_light_style.
func set_light_ambient(_amount: float) -> void:
	pass


## Moves the light circle's center to `position` in screen pixels (320x180).
## The light search sweeps it with the mouse or arrows. The screen puts it back
## at its resting spot when the minigame finishes (Events.minigame_finished)
## and on show_background.
func set_light_center(_position: Vector2) -> void:
	pass


## Holds the light circle on `position` in screen pixels, so the mouse no
## longer moves it, until free_light. For light that comes from something in
## the room, such as a book glowing on the floor.
func pin_light(_position: Vector2) -> void:
	pass


## Lets the mouse move the light circle again after pin_light. Also called as
## every room starts.
func free_light() -> void:
	pass


## The light circle's current radius in screen pixels, 0 when nothing is lit
## and a large value in "lit". The light search uses it to tell what the light reveals.
func light_radius() -> float:
	return 0.0


## Coroutine. Plays the candle running out: the light circle shrinks to nothing.
func play_candle_out() -> void:
	pass


## Coroutine. Shows a story page and returns when the player dismisses it.
## `page` is an entry from data/pages.json: {number, title, text, art}.
func show_page(_page: Dictionary) -> void:
	pass


## Coroutine. Shows the end card after the ending text and returns when dismissed.
func show_end() -> void:
	pass


## The node minigames are added to. It covers the screen above the room and
## below the text box, so a minigame can still call show_text.
func minigame_layer() -> Control:
	return self
