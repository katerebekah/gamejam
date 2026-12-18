# Illustro

A retro visual-novel escape game for a one-day game jam: Godot 4.8, GDScript, web export for itch.io.

- Read `DESIGN.md` before writing any code. It is the source of truth: the design, every settled decision, each room's choice graph as text, the shared interfaces and the files that define them, and who owns which folder.
- Follow Kate's working rules, the how-you-work skill: https://ampcode.com/artifacts/skills/how-you-work-8d96f969-fb76-4001-bd72-9cc1822dd69f. Edit only the files your brief owns, propose interface changes instead of making them, build the smallest version first, run the game before saying done, and end with a status note.
- Godot is on the PATH in every orb (`.agents/setup` installs it with the web export templates).

## Commands

- Check data and room graphs: `godot --headless --path . -s core/tools/check_data.gd`
- Play the whole game headless: `godot --headless --path . -s core/tools/playtest.gd`
- Export the web build: `tools/export_web.sh`, then serve it with `amp orb service start web --command 'python3 -m http.server $PORT --directory build/web' --portal` and open the portal URL. Add `?room=<id>` to start at one room.
- After adding art or audio files, run `godot --headless --path . --import` and commit the `.import` files.

## Conventions

- GDScript with tabs and static types where they help. Autoloads: `Events`, `GameState`, `Assets`, `Content`, `Audio`.
- Refer to art and audio by manifest id (`core/asset_manifest.json`), never by path.
- Game content lives in `data/` as JSON. Difficulty (candle costs, minigame settings) belongs in room files, not code.
- Commit `.uid` and `.import` files. Don't commit `.godot/` or `build/`.
