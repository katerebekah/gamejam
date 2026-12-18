extends Node
## Global event bus (autoload "Events"). Shared interface: see DESIGN.md.
## core/ emits every signal. Any stream may connect to them.
## Adding, renaming, or removing a signal needs Kate's approval.

## A new run started from the title screen.
signal game_started
## A room loaded, before its opening text.
signal room_entered(room_id: String)
## The player took a menu action. Fired after its flags change, before its text.
signal action_taken(room_id: String, action_id: String)
## The room's flags changed. `flags` is the full list of flags now set.
signal flags_changed(flags: Array)
## Candle units left changed. `max_units` is 0 when the room has no candle pressure.
signal candle_changed(units: int, max_units: int)
## The light phase changed: "dark", "candle", "lamp", or "lit".
signal light_changed(phase: String)
## The player picked up the lamp. It stays for the rest of the run.
signal lamp_taken
## A minigame scene started. `type` is its file name in minigames/.
signal minigame_started(type: String)
## A minigame reported a wrong move, which burned `units` of candle (0 when no candle pressure).
signal wrong_move(units: int)
## A minigame closed. `success` is false when the player stepped back or the candle ran out.
signal minigame_finished(type: String, success: bool)
## The candle reached zero. The room restarts right after.
signal candle_out(room_id: String)
## The room restarted with a full candle and cleared flags.
signal room_restarted(room_id: String)
## A line is about to show in the text box with a speaker ("" is the narrator).
signal character_speaking(speaker: String, text: String)
## A story page is about to show.
signal page_shown(number: int)
## The room's exit flag was set and its page (if any) was shown.
signal room_exited(room_id: String)
## The ending finished playing.
signal game_ended
