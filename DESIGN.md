# Illustro: design

Illustro is a retro 2D visual-novel escape game for a one-day game jam, built in Godot 4.8 with a web export published on itch.io. This file is the source of truth: Kate's design doc, every decision settled since, each room's choice graph as text, and the shared interfaces every thread builds against. If something you need isn't here, ask Kate one specific question with a suggested default answer.

Kate's working rules for every thread are the how-you-work skill: https://ampcode.com/artifacts/skills/how-you-work-8d96f969-fb76-4001-bd72-9cc1822dd69f

Contents: [Interface files](#interface-files) · [Schedule](#schedule) · [Streams and ownership](#streams-and-ownership) · [Settled decisions](#settled-decisions) · [Game design](#game-design) · [Choice graphs](#choice-graphs) · [Shared interfaces](#shared-interfaces) · [Running, checking, and exporting](#running-checking-and-exporting)

## Interface files

These files define the shared interfaces. Use them as written. To change one, propose the change to the integration thread and wait for approval.

| File | Defines |
| --- | --- |
| `core/game_state.gd` | Game state (autoload `GameState`): room, flags, candle, light phase, pages found, lamp |
| `core/events.gd` | Event names (autoload `Events`) |
| `core/content.gd` | Data file loading and every field's default (autoload `Content`) |
| `core/room_logic.gd` | The choice-graph rules: which actions the menu shows |
| `core/screen_contract.gd` | Screen contract: the calls the game makes to draw (base class `ScreenContract`) |
| `core/minigame.gd` | Minigame contract (base class `Minigame`) |
| `audio/audio.gd` | Audio contract (autoload `Audio`); the audio stream owns the body, not the three function signatures |
| `core/assets.gd`, `core/asset_manifest.json` | Asset manifest: every art and audio file by id, path, and size (autoload `Assets`) |
| `data/` file formats | Room files, `game.json`, `pages.json`, `characters.json` (see [Data files](#data-files)) |
| `project.godot` | Input map, autoloads, 320×180 display |

Which streams use which files:

| Stream | Interface files it uses |
| --- | --- |
| Screen and UI | `core/screen_contract.gd`, `core/events.gd`, `core/game_state.gd` (read), `core/assets.gd` + `core/asset_manifest.json`, `core/content.gd` (character names), `audio/audio.gd` (`play_blip`), input map in `project.godot` |
| Minigames | `core/minigame.gd`, `core/screen_contract.gd` (`show_text`, `minigame_layer`), `core/game_state.gd` (read), `core/assets.gd`, `audio/audio.gd` (`play_sfx`), [Minigame settings](#minigame-settings), input map |
| Rooms and story | [Data files](#data-files), `core/content.gd`, `core/room_logic.gd`, [Minigame settings](#minigame-settings), asset and sound ids in `core/asset_manifest.json`, `core/tools/check_data.gd`, `core/tools/playtest.gd` |
| Art | `core/asset_manifest.json` (ids, paths, sizes), [Art and audio](#art-and-audio) style notes |
| Audio | `audio/audio.gd`, `core/asset_manifest.json` (audio ids and paths), `core/events.gd`, `blip_pitch` in `data/characters.json` |

## Schedule

- Kate's work day ends at 6 pm her time.
- The polish phase starts at 3 pm: no new features after that, only bugs, feel, and a full playthrough.

## Streams and ownership

One skeleton thread built the playable frame and every shared interface. Five piece threads build in parallel, each on its own branch, and the skeleton thread stays on as the integration thread that merges them into main. Every push and merge waits for Kate's okay.

| Stream | Goal | Owns | Done when |
| --- | --- | --- | --- |
| Skeleton and integration | The Godot project, shared interfaces, merging | `project.godot`, `export_presets.cfg`, `core/`, `tools/`, `.agents/`, `AGENTS.md`, `DESIGN.md`, `docs/` | The web build opens, a placeholder room finishes through menu actions and a stub minigame, an empty candle restarts the room, and a fresh thread can run and export the game |
| Screen and UI | Everything around the room: typewriter text box, action menu, portrait, candle meter, lamp icon, light mask, page and ending screens, title screen | `ui/`, `shaders/` | The placeholder room shows each element at 320×180 scaled up, and the light circle follows the phase and the candle |
| Minigames | Light search, sequence, and correct the story, each a scene a room can start | `minigames/`, plus test rooms `data/rooms/test_*.json` | Each minigame starts from a test room, reports wrong moves and success, and hands control back to the room |
| Rooms and story | Rooms 1, 2, 3, and 7 as data files, plus page text, ending beats, and the character list | `data/` (except `data/rooms/test_*.json`) | The core game plays start to finish with placeholder art, and each room matches its choice graph |
| Art | The core asset list in pixel art at 320×180 | `assets/art/` | Every core asset exists under its manifest name and looks right in the build |
| Audio | Layered theme, rain ambience, the eight sound effects, and per-character text blips | `audio/` | Each sound plays at its moment in the build, and the music layer changes with the light |

### Room threads

From the second build on, each room has its own thread on branch `room/<id>`, which owns everything only that room uses:

- `data/rooms/<id>.json` and the room's graph section in DESIGN.md;
- the room's art: `bg_<id>`, `ov_<id>_*`, its story page woodcut, and any other art only that room shows (for example the children's Rumpelstiltskin portraits, or the gallery pictures and silhouettes);
- the room's text in `data/pages.json` (its own page only);
- the room's entries in `core/asset_manifest.json`. Edit only those lines; the integration thread resolves manifest merges.

Shared files keep their owners. The minigames thread owns `minigames/` and every puzzle's code, and a room thread asks it for puzzle changes. The UI thread owns `ui/` and `shaders/`, and the audio thread owns `audio/` and the music and sound ids. Core interfaces, `data/game.json`, `data/characters.json` and art shared across rooms go through the integration thread. The reference desk thread also owns the ending (`bg_steps_dawn` and the ending text in `data/game.json`).

Room threads match the existing art style; the art thread's history shows how the art was made.

The skeleton shipped a plain placeholder in each stream's folder (`ui/screen.gd`, `shaders/light_mask.gdshader`, `minigames/*.tscn`, `data/`, `audio/audio.gd`). The owning stream takes over that file and replaces it. Stretch rooms (4–6) stay out until the core game plays start to finish, then arrive as room files from the rooms and story stream.

## Settled decisions

From the design interview with Kate:

- Each core room follows Kate's choice graph (below, and as images in `docs/graphs/`).
- Every room also offers **Try the door**, which stays locked until the room's exit. Trying and unlocking the door are the same action: once you have the key, Try the door opens it, and the menu never shows a separate Unlock the door.
- An action leaves the menu once taken, except Try the door and Guess his name, which stay until they work. This keeps the menu at 3 to 5 actions.
- When the candle runs out, the light circle shrinks to nothing and the soft "wrong" thud plays. One line reads "The flame drowns. You feel your way back to where you came in," and the room starts over with a full candle. The supply closet is the exception: it holds a stack of candles, so when one burns out the room goes dark and you light another, keeping your progress.
- The game opens by letting the light go out on the title screen; the closet is never seen lit before its own light phase starts.
- The closet's light search uses real objects drawn in the background (boxes, bottles, a stack of papers, a pile of paper clips, a card catalog drawer unit), and the key is found by opening a box.
- The children's section never says outright that you're in a library; the shelves, books, and characters make it obvious.
- Wherever there's a light circle, it follows the mouse all the time, not only during a light search, so the player can look around while reading.
- The closet's darkness has a quiet lo-fi music layer, and the rain stays faint and soft rather than staticky.
- Difficulty lives in the room files, so harder rooms and higher stakes come later by editing data, not code: each action's candle cost, flags an action must not have (actions that close off others), and each minigame's settings, such as sequence length, decoy count, search area, and how many units a wrong move burns.
- Players click, or use the up and down arrows, number keys or number pad, and Enter. Progress doesn't save, since a full run takes 15 to 20 minutes.
- The art thread generates the pixel art with Amp's image tool, in the style below, and Kate approves each piece. The jam allows and encourages AI art.
- The audio thread makes the sound effects and text blips with a retro sound generator and writes a short chiptune theme in four layers itself. The rain comes from a free recording that needs no credit.
- The finished game is published on itch.io, playable in the browser, so the web export targets itch.io's browser player.
- GDScript on Godot 4.8 (latest stable). Room files are JSON, so stretch rooms slot in as files without new code.

Decided by the skeleton thread (Kate can change any of these):

- **Renderer and stretch.** Compatibility renderer (required for web). The game draws at 320×180 with `viewport` stretch and integer scaling, so pixels stay square; the window opens at 1280×720. Textures use nearest filtering.
- **Web template.** The export uses the no-threads web template, so itch.io needs no SharedArrayBuffer setting and the build runs in any browser frame.
- **Candle pressure** applies only while the light phase is `candle` and the room has a candle budget above 0. A room with budget 0 never burns, even after a candle is lit. When the candle gutters out in the children's section (light becomes `dark`), burning stops.
- **Order of a turn.** Taking an action sets and retires its flags, changes the light, plays its sound, shows its text, shows its page, then burns its cost, then starts its minigame. If the exit flag is set, the room ends even if that last action burned the final unit.
- **Minigame actions** count as taken only when the minigame succeeds. If the player steps back, the action stays in the menu.
- **A restart** clears the room's flags and taken actions, refills the candle, and resets the light to the room's starting phase. It does not replay the opening text. Pages already found stay found.
- **Pages** show at the room's exit (`page` on the room) or mid-room (`page` on an action, for the last page on the reference desk).
- **Guess his name** needs no minigame: it is a repeatable action that sets a `guessing` flag, and each name is an action that requires `guessing` and retires it. The real name works from the start; the crumb trail is where the player hears it. See the children's section graph.
- **The bodiless Librarian** in the computer bank speaks as the character `voice` ("A voice") so the player recognizes her later; she is `librarian` at the reference desk. **Rumpelstiltskin** shows as "The little man" so the name stays a secret. Both are suggestions for the rooms and story stream.

## Game design

This is Kate's design doc (Dec 18, 2026), unchanged except that the choice diagrams are written out in [Choice graphs](#choice-graphs).

### Overview

Illustro is a retro 2D visual-novel escape game. You wake in total darkness with no memory and escape room by room by choosing actions from a menu and solving one hands-on minigame per room. Each room you escape gives you the next page of a fairy tale about why the lights went out. You eventually realize you're in a library. The final reveal is that it's your own public library and you dreamed the whole thing on its front steps.

**Pillars**

- **Mystery and wonder.** Withhold, then reveal. Darkness hides the setting, and the story arrives one page at a time.
- **Nostalgia.** Fairy-tale and classic book characters step out of their books to talk to you.
- **Light is progress.** The screen gets brighter as you advance: darkness, then candle, then lamp, then the lights coming on. Light is both a resource and the reward.
- **Diagrammable, not open world.** Every room is a small graph of choices. Actions unlock other actions, and there's no inventory.

**Scope.** This is a solo build in one work day, with the weekend as a possible bonus. The core game is four rooms and an ending, roughly 15–20 minutes of play. Three stretch rooms slot in as data files without new code. The engine is Godot 4 with a web export.

### Story

**The tale: "The Book of Lamps".** The library once kept a book whose pages held light. Long ago the book was lent and never returned, and the library has dimmed every year since. When the last lamp went out, the Librarian tried to write the book from memory, and the library locked its doors to keep the stories from wandering out into the dark. The doors open only when someone can tell the lost story whole.

**Pages.** The Librarian wrote the story down from memory and hid the pages among the other stories so it could never be lost completely. This explains why you find pages room by room. Pages arrive in story order, and each one plays as narration on the screen between rooms.

| Page | Found in | Summary |
| --- | --- | --- |
| 1 | Supply closet | Once, there was a place that kept a book unlike any other. Its pages held light. |
| 2 | Computer bank | The Librarian reads aloud each evening, and every word lights a lamp. |
| 3 | Children's section | The light reaches the worlds inside the books. |
| 4 | Non-fiction | A library is not a vault; only one book was never borrowed. |
| 5 | Exhibition gallery | A visitor borrows the book one rainy evening; "I'll leave a light on for you." |
| 6 | Fiction | The due date passes and the lamps dim; stars vanish from the stories. |
| 7 | Librarian's office (mid-room, from the developed ink) | The last lamp goes out; she writes the book from memory and finds how much she forgot. |
| 8 | Conference room | A hundred unanswered overdue notices. |
| 9 | Archives | She entrusts what she remembers to the other stories. |
| 10 | Reference desk (before the retelling) | The doors lock to keep the stories in; she waits for someone to tell it whole. |

This table summarizes each page; the exact copy is in `data/pages.json`, from Kate's approved story plan. Pages 2, 3 and 6 borrow other woodcuts until their room threads draw `page_computer_bank`, `page_childrens` and `page_fiction`. The retelling at the reference desk ends with the Librarian asking what she promised; the answer is "I'll leave a light on for you."

**The frame.** You came after closing to drop your returns in the book slot. You sat on the front steps to wait out the rain and fell asleep. The game is the dream.

**Ending.** The lights come up, the doors open, and you step into... daylight. You wake on the steps at dawn as the real Librarian, the same face from the dream, unlocks the door. Final beat: in your returns stack is a thin, old book you don't remember borrowing, *The Book of Lamps*, with a due-date stamp from 1926. It's sort of real, and the game leaves it unexplained.

### Core mechanics

**Screen.** The screen has a room background under a light mask, a text box for narration, a portrait when someone speaks, and a menu of 3–5 actions.

**Choices.** Each action has *requires* flags and *sets* flags. Taking an action can unlock new actions, retire old ones or start the room's minigame. A room is finished when its exit flag is set. Flags reset when you leave a room.

**No inventory.** The lamp is the only thing you keep. Anything else you find, like a match or a word on a sticky note, exists only inside its room or minigame. Pages are narration, not items. The finale draws on what the *player* remembers, not anything they hold.

**Light phases**

| Phase | Rooms | Light | Pressure |
| --- | --- | --- | --- |
| Dark | Supply closet | None: black screen, text only, described by touch | None. This is the tutorial. |
| Candle | Computer bank, Children's | A small circle that shrinks as the candle burns | Every action burns one unit. At zero, the room restarts. |
| Lamp | Stretch rooms, Reference desk | A wide, steady circle | None. Puzzles get harder instead. |
| Lit | Ending | Full lights, art shown fully lit for the first time | None |

**Candle rules.** Each candle room's budget is the shortest solution plus 4 actions. Actions in the menu burn one unit each. Inside a minigame, only wrong moves burn. A room restart refills the candle and clears the room's flags. Pages already found stay found.

**Minigames.** Each room has at least one hands-on minigame. Types in the core game:

- **Light search:** sweep your light circle across a scene to find something hidden (closet, children's).
- **Sequence:** wake the screens in the right order (computer bank).
- **Correct the story:** the Librarian retells the tale with one wrong detail per page, and you pick the right one (finale).

**Text voice.** Second person, present tense: "You feel a shelf. Something papery." Never name the library before the children's section. Up to that point, describe it only by touch and shape.

### Rooms

The order in `data/game.json` is the supply closet, computer bank, children's section, non-fiction, exhibition gallery, fiction, Librarian's office, conference room, archives, then the reference desk: ten rooms, each with a real puzzle. Each room shows the page of The Book of Lamps with its number (the office's page 7 appears mid-room, from the developed ink). The page copy in `data/pages.json`, the final exchange and the ending in `data/game.json` follow Kate's approved story plan (https://ampcode.com/artifacts/illustro-story-plan-e8e48f51-a55b-44a4-b072-b25ed2388176?version=2) word for word.

**1. Supply closet (core).** Light: dark. Teaches: the action menu, unlocking actions, light search. Opens: "Cold floor. Total dark. You don't remember lying down." Goal: find the candle and a match by touch. Then sweep the candlelight over the cluttered shelves to find the key. Page 1 is folded around the key. The first puzzle has two halves: the candle is on the shelf, and the match is on a top shelf you can only reach from the bucket.

**2. Computer bank (core).** Light: candle. Teaches: the candle budget and sequence puzzles. Opens: "A long table of cold glass faces, each one blank." Goal: follow a cord to a power strip. One screen flickers on, and the Librarian speaks through it as a voice without a body. She remembers little, but she tells you the door obeys the catalog: "Wake the screens the way a story wakes." Each screen has a word on a sticky note. Minigame: click the five screens in the order *Once / upon / a / time / there*. A wrong click turns them all dark and burns one unit of candle. Exit: the lock clicks green, and a printer whirs out page 2. The screens need two separate finds: the order comes from the Librarian's hint, and the words come from the sticky notes.

**3. Children's section (core).** Light: candle, then lamp. This is where the player realizes the building is a library, and the text names it for the first time. Opens: "Everything here is shorter than you. Low shelves. Tiny chairs. The smell of crayons." Goal: Rumpelstiltskin holds the door key and will trade it for his name. Gretel mentions a trail of crumbs, and following them leads you to where he's singing his name to himself. Minigame: a light search for the crumb trail, then the name guess. Exit: as the key turns, the candle gutters out. In the last light, one book falls open by itself. Aladdin gives you his lamp, an ancient terracotta one, and page 3 is tucked inside his book. The name guess is always available, and the right name counts from the start. The crumb trail is where the player hears it.

**4–6. Stretch rooms (lamp).**

| Room | Mechanic | Bonus page |
| --- | --- | --- |
| Conference room (room 8) | Wall of clues: the Librarian's corkboard of a century of overdue notices. Find the notices that share a detail to get the door code. | Page 8: a hundred unanswered notices |
| Fiction (room 6) | Character dialogue, with harder logic. Characters give clues of different reliability toward one word. | Page 6: the stars disappear from the stories |
| Non-fiction (room 4) | Real authors speak from their own books, and facts from their books form the lock combination. | Page 4: a library is not a vault |

**7. Reference desk (core finale).** Light: lamp. Opens: "A ceiling too high for your lamp to find. A long desk. A bell." Goal: ring the bell, and the Librarian appears in person for the first time. You recognize her voice from the computer bank. The last page (page 10) is lying on the desk. She has lost the story and asks you to help her tell it. Minigame (correct the story): she retells each page with one wrong detail. You say "That's not right" and choose the correct detail from three options. A wrong pick costs nothing; she just says "Hm, no..." and goes on. Exit: the story is whole, so the lights come up, the doors open and you walk out into the waking scene. The retelling only opens once you've rung the bell and read the last page, so the player has the whole story fresh before she gets it wrong.

| Page | She says | Correct detail |
| --- | --- | --- |
| 1 | One sunny morning, a visitor *stole* the book | borrowed it one rainy evening |
| 2 | Every lamp went out *at once* | grew a little dimmer each year |
| 3 | She *locked the pages away in her desk* | entrusted them to the other stories |
| 4 | The doors locked *to keep thieves out* | to keep the stories from wandering into the dark |
| 5 | "What was it I said?" | I'll leave a light on for you. |

### Characters

Every character is public domain in the US (published in 1930 or earlier). Characters appear when you open their book: a portrait and dialogue, never a sprite walking around the room.

**The Librarian.** She's a voice without a body in the computer bank, appears in person at the reference desk, and is the real librarian who unlocks the door at dawn. She's kind and tired and has forgotten the story she wrote down. She's the only character who appears in more than one room. She has no name beyond "the Librarian."

**Children's section: core cast**

| Character | Tale | Role |
| --- | --- | --- |
| Gretel (with Hansel) | Hansel and Gretel (Grimm) | Points out the crumb trail |
| Rumpelstiltskin | Rumpelstiltskin (Grimm) | Holds the key and trades it for his name. Decoy names come from the tale: Ribs-of-Beef, Sheepshanks, Laceleg. |
| Nancy Drew | The Secret of the Old Clock (Carolyn Keene, 1930) | Hint-giver for stuck players: "A good detective follows every clue, even the small ones." Hints only at the very next step; never names the book that holds the answer or anything about his name. |
| Aladdin | Aladdin and the Wonderful Lamp (Arabian Nights) | Gives you the lamp |

Bench (for flavor books or a weekend second pass): the troll from Three Billy Goats Gruff, the Bremen Town Musicians, the Elves and the Shoemaker, the Gingerbread Man, the Princess and the Pea, Old Mother Hubbard, the Nightingale.

**Fiction (stretch).** Nobody tells you whom to trust; you weigh the clues yourself. Each of the six books gives one partial clue to the lock, and Dracula also wants you to put your lamp down. Captain Nemo and Frankenstein's creature are bench characters.

**Non-fiction (stretch).** Benjamin Franklin (founded one of the first American lending libraries in 1731), Charles Darwin and John James Audubon.

**Design cautions.** Draw from the book versions, not the film versions. Avoid Universal's flat-headed, bolted Frankenstein and the high-collared Lugosi-style Dracula (the book's Dracula is an old man with a white mustache), and avoid Shrek's Rumpelstiltskin.

### Art and audio

**Look.** Retro 2D visual-novel adventure in pixel art, drawn at 320×180 and scaled up. The layout is a background, a character portrait, a text box and an action menu. In prompts, describe the style this way instead of naming any existing game.

**Palette.** The darkness is blue-black, candlelight is amber and the lamp is warm white. Only the ending shows the full daylight palette. The story pages get their own look, a storybook woodcut, so they read as a different voice from the rooms.

**Light mask.** Each room is one background drawn fully lit, shown through a shader circle whose radius is set by the light phase. Revealing more light costs no extra art.

**Core asset list** (file names, paths, and sizes are in `core/asset_manifest.json`)

- Backgrounds: the closet, computer bank, children's section, reference desk, the waking scene on the steps at dawn and a title screen
- Portraits: the Librarian (neutral and smiling), Gretel, Rumpelstiltskin, Nancy Drew and Aladdin
- Page illustrations: 4 woodcuts
- UI: the text box, the action menu, the candle meter and the lamp icon

**Audio**

- **Music:** one theme in layers that build as the light grows. It's near silent in the dark, a single instrument by candlelight, warmer with the lamp, and the full theme when the lights come on. Each room plays its own version of the theme, in a different key, tempo, and lead instrument, and the title screen and end card have a short title song.
- **Ambience:** rain on the windows all game, faint and muffled. It's the rain from the front steps, bleeding into the dream.
- **SFX:** match strike, candle tick, book opening (a chime when a character arrives), page rustle, screen power-on, a soft "wrong" thud, lock click and the desk bell.
- **Voices:** text blips in the visual-novel style, with a different pitch for each character. There's no recorded dialogue.

## Choice graphs

Kate drew one graph per core room; the images are in `docs/graphs/`. An arrow means *unlocks*, and an action with two arrows coming in needs both. Flavor actions unlock nothing, but in candle rooms they still burn a unit. Every room also has Try the door (repeatable, stays locked until the exit). The stretch rooms' graphs are written out below from the rooms stream's room files.

Each table lists the menu actions in the graph. **Requires** and **Sets** use suggested flag names; the rooms and story stream may rename them. The gist is the graph's own wording; the stream writes the full text.

### Room 1: Supply closet

Everything is found by touch until the candle is lit, and every action stays a menu row. Dark until the first match is struck; then a 4-unit candle where each menu action costs 1 unless it says 0, and the search charges 1 only for a dead end's first look. The closet holds a bundle of candles, so a burnt-out candle (`candle_out: "dark"`) keeps progress, including both finds, the searched spots and the maze ring, and offers Light another candle, which opens the match strike again.

![Closet choice graph](docs/graphs/room1_closet.png)

Opening: "You wake in the dark": no memory, no light.

Menu order is the room file's action order: Try the door (with the key) first, then Investigate the maze (once both finds are made, until the key is out), then Search by candlelight, then Call out; in the dark, Feel the floor, Call out, Stand up.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Feel the floor | | `found_bucket` | a bucket |
| Stand up | | `standing` | your head brushes a shelf |
| Call out (flavor) | forbids `has_key` | | the echo says: small room |
| Stand on the bucket | `found_bucket`, `standing` | `has_match` | top shelf: a matchbox |
| Feel the walls | `standing` | `found_shelf`, `found_door` | a locked door, a shelf |
| Search the shelf | `found_shelf` | `has_candle` | the candle bundle |
| Light the candle (minigame `strike_match`, cost 0) | `has_candle`, `has_match` | on success `candle_lit`; its first success line turns the light to `candle` | strike the match, carry the flame to the wick; Back keeps everything |
| Search by candlelight (minigame `light_search`, repeatable, cost 0, dead ends 1) | `candle_lit`; forbids `candle_out` | small box spot `found_maze` (the close-up `closet_maze_closeup` of the maze in its box while its lines show), paper-clip spot `found_magnet` (the magnet is buried in the heap), each set as found | either order; the large box is a dead end with a flashlight and rubber bands; follow-ups: Shake the maze (small box; `closet_maze_shake` plays once with a screen shake and `piece_rattle`, the key stays caught, and the last line points at a tool that could draw the ring from outside the glass, worded by `found_magnet`), Lift clips with the magnet (clips), Squeeze the trigger (`ov_closet_mist`), Try the flashlight (`ov_closet_flashlight`, sets `large_box_open`), Fan the papers, three catalog drawers and Close the cabinet. Stays in the menu after both finds |
| Investigate the maze (action `guide_key`, minigame `magnet_maze`, cost 0) | `found_maze`, `found_magnet`; forbids `candle_out`, `has_key` | on success `has_key` | the harder 9×9 tilting tray (`cell` 11, `frame` 6, art `closet_maze_tray9`, `closet_maze_glass9`, `closet_maze_drawer9`, `closet_maze_snag`): free the ring with the magnet, then tilt it to the slot past five visible snags, 13 tilts on the shortest route, wedging in the snags at (4, 0) and (7, 7); the false bottom gives the folded page (`page_unfold`) |
| Tip the bucket over (cost 0) | `has_match`, `candle_lit`; forbids `candle_out`, `bucket_tipped` | `bucket_tipped` | the pail lies on its side on the floor (`ov_closet_bucket_tipped`); the plate line shows the close-up `closet_bucket_plate`: "HOLLOWAY METALWORKS · NOT A STEP." |
| Set the bucket upright (cost 0) | `bucket_tipped` | retires `bucket_tipped` | back on its bottom |
| Count the candles (cost 0) | `candle_lit`; forbids `candle_out` | | four more, another bundle behind them |
| Light another candle (minigame `strike_match`, repeatable, cost 0) | `candle_out` | refills the candle; on success retires `candle_out` and its first success line turns the light to `candle` | strike a fresh match each time; the room stays dark until the wick catches, and Back leaves it dark with this row still offered |
| Try the door (repeatable) | `found_door`; forbids `has_key` | | locked; offered only once you've felt the door |
| Try the door, with the key (exit) | `has_key` | `door_open` (exit flag); sound `lock_click`; the light moves to the door while `ov_closet_door_open` flashes | you unfold the page; room `page` is 1 |

Overlays: `ov_closet_bucket_upright` on `has_match`, `ov_closet_box_open` (the maze inside) on `found_maze`, `ov_closet_large_box_open` on `large_box_open`, `ov_closet_bucket_tipped` on `bucket_tipped`.

### Room 2: Computer bank

The Librarian's voice tells you how the door wakes. Candle room with the `wash` light style: the whole room shows and dims as the candle burns. Every action and every wrong screen burns a unit; the power panel's tests, switch moves and hints are free. At zero, the room restarts. Shortest solution: 6 actions; the budget is 11, one over the rule.

![Computer bank choice graph](docs/graphs/room2_computer_bank.png)

Opening: "Cold glass faces": a long table of dead screens.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Check the drawer (flavor, spot) | | `drawer_open` (shows the mouse overlay) | a mouse leaps out: flash `ov_computer_bank_mouse_leap` for 2 lines, shake, sound `mouse_squeak` |
| Read the sticky notes (spot) | | `read_notes` | four words, left to right: upon, Once, time, a |
| Follow a cord (spot) | | `found_strip` | every cord runs into a metal box under the desk: three needles at zero, a note taped across the switch, "DO NOT ATTEMPT TO REPAIR. Again." |
| Balance the power (spot on the box; minigame `balance_power`, no wrong moves) | `found_strip` | on success `cords_in` (shows `ov_computer_bank_panel_ready`: needles on their marks, catch lifted) | put five selectors on circuits A 6, B 7, C 5. Loads: monitors 1 + 2 bridged 5, monitor 3 2, monitor 4 4, monitor 5 3, printer 4 with no A contact. The one answer: A = monitors 3 + 4, B = monitor 5 + printer, C = monitors 1 + 2 |
| Flip the master switch (spot on the box) | `cords_in` | `voice_on`; sound `screen_on` | the power buttons light, the last screen wakes: a voice (speaker `voice`) |
| Ask who she is (flavor) | `voice_on` | | the Librarian, she thinks |
| Ask how to get out | `voice_on` | `knows_order` | wake them as a story wakes |
| Wake the screens (spot; minigame `sequence`, wrong click costs 1) | `knows_order`, `read_notes` | on success `screens_awake` (exit flag); sound `lock_click` | Once, upon, a, time; hovering a screen shows its sticky note |
| Try the door (spot, repeatable) | | | locked: flash `ov_computer_bank_door_red`, sound `door_buzz` |

Exit: the lock clicks green, and the printer prints page 2 (minigame success text; room `page` is 2).

### Room 3: Children's section

Two books together open the door. Candle room. The lamp at the end ends candle pressure for the rest of the game. Shortest solution: 5 burning actions (Unlock the door puts the candle out before it would burn), so the budget is 9.

![Children's section choice graph](docs/graphs/room3_childrens.png)

Opening: "Low shelves, tiny chairs": it's a library. This is the first time the text names the library.

Nancy Drew is the room's guide. Her book lies open from the start, and she speaks in the opening: the characters can't wake until every story is home on its shelf, and the storytime shelf goes A to Z by title. After each key step she adds one unprompted line that hints only at the very next step, never at the little man's name.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Shelve the books (minigame `sequence`, `shelf`, wrong moves cost 1) | forbids `shelved` | on success `shelved` | five floor books A to Z by title; Nancy: look around, the big book by the door |
| Open Hansel and Gretel | `shelved` | `met_gretel`; sound `book_open` | Gretel: follow the crumbs (speaker `gretel`); Nancy: candle low to the floor |
| Open the straw book | `shelved` | `met_rumpel`; sound `straw_rustle` | the key, for his name (speaker `rumpelstiltskin`); Nancy: the gingerbread girl may have seen him |
| Follow the crumbs (minigame `light_search`, a dead end's first visit costs 1) | `met_gretel` | on success `heard_name` | five spots with follow-ups: toy chest (duck, bear's sawdust), puppet theater (three strings; the Wolf drops gingerbread), beanbag (another line on revisit), rug (sock, then footprints under Nancy's lens); the low book shelf offers the misplaced guide or Look beneath the shelf, which alone ends the search: hear him sing his name; Nancy: a song with a name in it, must be a clue |
| Follow the crumbs again (minigame `light_search`, repeatable, dead ends free) | `heard_name`; forbids `has_key` | | the same search, spots and sounds; finding him again replays his song with his name, for a player who clicked past it |
| Guess his name (click the straw book again, no menu row; minigame `name_guess`, wrong moves cost 1, `wrong_mood` gloat, `right_mood` furious) | `met_rumpel` | on success `has_key` | he flings the key; Nancy: a little key for a little door |
| Unlock the door | `has_key` | `door_unlocked`, `lamp_offered`; sound `door_unlock` | the candle goes out on its own line; Aladdin's book lights the room and he offers his lamp (speaker `aladdin`) |
| Take the lamp (exit; hover shape `mask_childrens_lamp`) | `lamp_offered` | `took_lamp` (exit flag); `lamp`: true; light becomes `lamp` | yours to keep; page 3 inside (room `page` is 3) |
| Try the door (repeatable) | forbids `door_unlocked`, `has_key` | | locked |

### Room 4: Conference room

Room id `conference`. Lamp, no candle cost. The corkboard holds a century of overdue notices. The red-stamped ones share a due date, and its year is the door code. No notice prints the year: each gives the year it was sent and how many years overdue it was, so the player works out 1926 by subtraction. Page 8 (`page_overdue`).

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Read the corkboard | | `read_board` | notices a century deep; some stamped THE BOOK OF LAMPS |
| The yellowed notice (repeatable) | `read_board` | | red stamp: sent 1951, twenty-five years overdue, due the last day of October |
| The plain notice (repeatable, flavor) | `read_board` | | a bird guide, due 1963 |
| The cream notice (repeatable) | `read_board` | | red stamp: sent 1987, sixty-one years overdue, due the last day of October |
| The torn notice (repeatable, flavor) | `read_board` | | Treasure Island, due 2002 |
| The white notice (repeatable) | `read_board` | | red stamp: sent 2019, ninety-three years overdue |
| Open the filing cabinet (flavor) | | `cabinet_open` (shows the open drawer); sound `cabinet_open` | carbon copies of every notice |
| Use the keypad (minigame `code_lock`, digits, answer 1926, wrong moves cost 0) | | on success `door_open` (exit flag); sound `keypad_beep`; flashes the keypad green | "When was it due?"; the page was pinned under the newest notice |
| Try the door (repeatable) | forbids `door_open` | | locked |

### Room 6: Fiction

Room id `fiction`. Lamp, no candle cost. Nobody says whom to trust; the player weighs the clues. Each book gives one kind of clue, and none is the whole answer: Jo says it begins with F, Holmes says the second dial is worn to L, Anne says it ends with an E, Quixote says it rhymes with NAME, Silver says FIRE (a word that means nearly the same, one letter short), and Dracula says it's what his kind fears most. The answer is FLAME. Page 6 (art `page_fiction`). Every book can be reopened to reread its clue. Set the lamp down is offered only right after Dracula asks for it: opening Dracula sets `at_dracula`, and every other action in the room retires it.

Dewey, Head of Circulation (Kate's spec: https://ampcode.com/artifacts/dewey-head-of-circulation-14887144-6379-4ffa-aa01-81ee8bada037?version=1), is an optional orange library cat on the top shelf by the rolling ladder. He gives no clues and changes no progress; skipping him changes nothing. The first climb plays the scare once: the dark shelf with Dewey out of the light (flash `ov_fiction_dewey_climb`, the lamp pinned low), total dark and two eyes opening (`ov_fiction_dewey_eyes`, drawn above the light), the lunge with `dewey_yowl`, a shake and a jolt in the art (`ov_fiction_dewey_lunge`, above the light, ending on black), then the lamplit close-up and his settling yawn, stretch and turn (`ov_fiction_dewey_settle`). While `on_ladder` is set, the close-up shows four layered loops (body breathing and tail, blinks, ear twitch, yawn), and his eyes follow the light (manifest `watch` on `ov_fiction_dewey_yawn`); every other room action forbids `on_ladder`. Each reaction is a one-shot flash that ends back on the idle loop. Afterwards the small napping Dewey (`ov_fiction_dewey_nap`, eyes open under the lamp with its `watch`) lies beside the ladder. With Dewey met, Set the lamp down goes fully dark as before, but his two eyes (`ov_fiction_dewey_blackout`, drawn above the light) stay on the top shelf, and its last line plays one `dewey_meow_quiet`. The meow is on a text line, so nothing is left pending to cancel.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Open Sherlock Holmes (repeatable) | forbids `lamp_down` | `met_holmes` | second letter L |
| Open Little Women (repeatable) | forbids `lamp_down` | `met_jo` | it begins with F |
| Open Anne of Green Gables (repeatable) | forbids `lamp_down` | `met_anne` | ends with an E |
| Open Treasure Island (repeatable) | forbids `lamp_down` | `met_silver` | FIRE: means nearly the same, one letter short |
| Open Dracula (repeatable) | forbids `lamp_down` | `at_dracula` | what his kind fears most; put the lamp down |
| Open Don Quixote (repeatable) | forbids `lamp_down` | | rhymes with NAME |
| Close the book (repeatable; listed first so Enter after Dracula's text closes it) | `at_dracula` | retires `at_dracula` | he folds back into the pages |
| Set the lamp down (repeatable) | `at_dracula`; forbids `lamp_down`, `met_dewey` | `lamp_down`; retires `at_dracula`; light becomes `dark` | Dracula's trap |
| Set the lamp down, Dewey met (repeatable) | `at_dracula`, `met_dewey`; forbids `lamp_down` | `lamp_down`; retires `at_dracula`; light becomes `dark` | only his eyes in the dark; one quiet meow |
| Pick up the lamp (repeatable) | `lamp_down` | retires `lamp_down` and `at_dracula`; light becomes `lamp` | light back |
| Turn the dials (minigame `code_lock`, letters, answer FLAME, wrong moves cost 0; open from the start, no clues needed) | forbids `lamp_down` | on success `door_open` (exit flag); sound `dial_lock` | five letters |
| Climb the ladder (ladder hotspot, first time) | forbids `met_dewey`, `lamp_down` | `met_dewey`, `on_ladder` | the scare, then the close-up |
| Climb the ladder (ladder hotspot, repeatable) | `met_dewey`; forbids `lamp_down`, `on_ladder` | `on_ladder` | "Dewey has moved approximately three inches." |
| Pet the cat (repeatable) | `on_ladder` | | purrs; chin up, kneading (`dewey_purr`) |
| Examine his collar (repeatable) | `on_ladder` | | the tag swings (`tag_jingle`): DEWEY / Head of Circulation |
| Ask him how to get out (repeatable) | `on_ladder` | | a long meow (`dewey_meow`); "If only you understood." |
| Scratch behind his ears (repeatable) | `on_ladder` | | his head tips over into your hand (`dewey_purr_soft`) |
| Climb back down (repeatable, Escape) | `on_ladder` | retires `on_ladder` | back to the room |
| Try the door (repeatable) | forbids `door_open` | | locked |

The books, the dials and the door also forbid `on_ladder`.

### Librarian's office

Room id `office`. Lamp, no candle cost. Temporary story text. One logic puzzle: a scale model of the library on the office table, solved as a 5×5 Akari (see the Akari puzzle brief). Solving it opens the model's drawer, which holds the blank sheet; a short `develop_ink` reveal turns it into the room's story page (page 7): an unfinished first page, its writing breaking off partway down.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Look at the model (minigame `akari`, the brief's board, no lid text, the rules as a rereadable `card`, `lamps` 6, the first hint in `hints`) | forbids `model_open`, `saw_model` | `saw_model`; on success `model_open`; sound `lock_click` | the drawer catches; a card tucked in the lid gives the rules; light every aisle; the drawer opens on a blank sheet |
| Look at the model, again (the same minigame, no intro lines) | `saw_model`; forbids `model_open` | on success `model_open`; sound `lock_click` | straight back to the board |
| Hold your lamp over the sheet (minigame `develop_ink`, three regions) | `model_open`; forbids `sheet_developed` | on success `sheet_developed` | ink develops where the glow rests |
| Read the page | `sheet_developed` | `read_page`; action `page`: 7 | it stops mid-sentence |
| Lift the sheet | `read_page` | `lifted_sheet` | a flat brass key in a cutout in the blotter |
| Take the key | `lifted_sheet` | `has_key` | |
| Try the door, with the key (exit; action `unlock_door`; hover shape `mask_office_door`) | `has_key` | `door_open` (exit flag); sound `door_unlock` | the flat key fits; the door swings open |
| Try the door (repeatable; hover shape `mask_office_door`) | forbids `has_key` | | locked; a narrow keyhole |

Five optional discoveries (Kate's brief: https://ampcode.com/artifacts/office-discoveries-9cf58432-acaf-478f-a925-5b72132f6d62?version=1). None is needed for the key and none costs candle. Each verb is its own click spot on part of the object. The room always shows the mouse's ears (`ov_office_ears`), the stamp (`ov_office_stamp`) and Gerald's label and watering can (`ov_office_gerald`), plus `ov_office_flower` once `gerald_watered` and `ov_office_glow` (the model's windows) once `model_open`. The two close-ups are `light_search` scenes with a `background`, no target, every spot `wrong: false`; Back leaves them, and a choice with `target: true` ends them.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Look at the cardigan, then Try on the cardigan (shoulders) | then `saw_cardigan` | `saw_cardigan`; sound `cloth_rustle` | patched elbows; old paper and peppermint |
| Check the left pocket | | `found_sweet`; sound `clips_rummage` | paper clips, a butterscotch, a pencil stub |
| Check the right pocket, then Try on the glasses (repeatable) | then `found_glasses` | `found_glasses`; flash `ov_office_blur` for one line; sound `glasses_unfold` | "Good heavens."; the room blurs, then sharpens |
| Look at the plant, then Talk to Gerald (repeatable; leaves) | then `met_gerald` | `met_gerald`; sound `leaf_rustle` | the GERALD label; an excellent listener; after watering, "looking much better" |
| Feel the soil (pot) | forbids `gerald_watered` | `felt_soil` | "Dry as dust." |
| Look at the watering can (can; repeatable) | forbids `felt_soil` | | half full; check whether Gerald needs it first |
| Water the plant (can) | `felt_soil`; forbids `gerald_watered` | `gerald_watered`; sounds `water_trickle`, `bloom_flourish` | the flower opens on the second line; again: "Let's not drown Gerald." |
| Press the stamp (`stamp_1` … `stamp_10`, then `stamp_more`, repeatable) | the previous press | `stamp_N`; sound `stamp_kachunk` | three remarks, six quiet presses, the cross mouse (flash `ov_office_mouse_cross`) on the tenth, then quiet. The tenth press overall, not ten in a row |
| Move the envelopes (close-up `office_mouse_home`, or `office_mouse_home_sweet` once fed) | forbids / requires `fed_mouse` | the Offer choice sets `fed_mouse` | The Daily Squeak (`run_cb_drawer_opened` from the Computer Bank drawer gives LOCAL MOUSE STARTLED BY GIANT HAND, otherwise CHEESE PRICES CONTINUE TO RISE); Knock politely; Offer the butterscotch (needs `found_sweet`, hidden once `fed_mouse`; the player stays in the close-up and the sweet stays on his table, `office_mouse_sweet` as the table spot's `art_if`) |
| Look inside the model (close-up `office_mini`; first visit adds "Every room is here") | `model_open` | `looked_inside`; the Wave choice sets `mini_waved` | tiny desk; tiny plant with `office_mini_flower` once watered; tiny pigeonholes with `office_mini_speck` once fed; the tiny figure of us beside the desk: Wave (music box `music_box_wave`, flash `office_mini_wave`), later "This time, it waves first" and Wave back |

### Gallery

Room id `gallery`. Lamp, no candle cost. Temporary story text. Page 5.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Read the first, second, third label | | `saw_saucer`, `saw_comb`, `saw_key` | a saucer, a comb, a key |
| Lift a glass cover | | `tried_glass` | sealed; the case lamps slide |
| Look at the picture (flavor) | forbids `picture_finished` | | three empty arches: a pond, stumps, a gate; the brass plate names the moon, the wood, the cottage |
| Slide the case lamps (minigame `shadow_cast`) | `saw_saucer`, `saw_comb`, `saw_key`, `tried_glass` | on success `picture_finished` | the picture lights up and settles into its detailed version (`gallery_finished`); a seam opens along the frame. The room then shows the finished picture (`ov_gallery_picture_finished`) |
| Open the picture | `picture_finished` | `gallery_open`; sounds `cabinet_open`, `door_unlock` | the frame swings out; the door across the room opens |
| Look behind the frame (exit) | `gallery_open` | `took_page` (exit flag) | the page |
| Try the door (repeatable) | forbids `gallery_open` | | locked |

### Archives

Room id `archives`, room 9, just before the reference desk. Lamp, no candle cost. Page 9 (art `page_3`, her shelving pages): the manuscript box by the door holds it.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Turn the nearest crank (flavor) | | `tried_crank` | one notch, clunk; the floor plan would show which banks to move |
| Look at the cart | | `saw_brake` | the brake is on |
| Release the brake | `saw_brake` | `cart_unbraked` | the cart rolls |
| Read the maintenance note (spot under the floor plan) | | `read_note` | bank 6's crank is seized; oil can on the cart |
| Turn crank 6 (repeatable, same spot as oiling) | forbids `read_note` | | seized: rust and a red tag, SEE NOTE; it does not oil it. The tag overlay `ov_archives_crank_seized` (forbids `crank_oiled`) shows bank 6 is stuck from the start |
| Oil the seized crank (spot on the crank under plate 6; the stacks carry plates 1–4 and 6–9 matching the floor plan, the cart is 5) | `read_note` | `crank_oiled` | it grinds, then turns |
| Study the floor plan (minigame `slide_shelves`; cart `axis` `xy` (once unbraked it rolls one cell up, down, left or right) and `locked_until` `cart_unbraked`, bank 6 `locked_until` `crank_oiled`) | | on success `aisle_open` | let the light reach the door: lamplight spreads from the entrance over the open floor; no shelf or cart can roll onto the door or the entrance; both the cart and bank 6 must move, so the brake and the oil are needed; shortest solve 20 one-cell moves |
| Open the manuscript box | `aisle_open` | `opened_box` | the page |
| Try the door (exit, action `open_door`) | `opened_box` | `door_open` (exit flag) | light |
| Try the door (repeatable) | forbids `aisle_open` | | a bank of shelving in the way |

### Room 4: Non-fiction

Room id `nonfiction`. Lamp, no candle cost. Facts from three books form the combination, in nameplate order: Franklin's library year 1731, Darwin's five years on the Beagle, and Audubon's four volumes. The answer is 173154. Page 4. Audubon won't talk until the player restores the Whitmore Collection, his specimen cabinet (Kate's spec: https://ampcode.com/artifacts/the-whitmore-collection-3140aaa0-a780-450a-8e00-86de8dd05254). Either the folio or the case can come first. Only his answer about the volumes gives the last digit; the note, the refusal and the cabinet never say four. The dials can be tried from the start, so a player who knows the code can skip the books. Franklin's and Darwin's books, the volumes question and the solved case are repeatable, so a player can reread a clue.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Read the nameplates | | `read_plates` | one brass plate beside the dials, top to bottom FRANKLIN · DARWIN · AUDUBON; "how long, and how many" |
| Open Franklin's Autobiography (repeatable) | | `met_franklin` | "In 1731 I set on foot ... a subscription library"; set on foot means started; four of the dials are his year |
| Open The Voyage of the Beagle (repeatable) | | `met_darwin` | FIVE years at sea; "if anyone asks how long" |
| Open Birds of America: the note (repeatable, folio hotspot) | forbids `collection_sorted` | | a hand pins J.J.A.'s note: no questions until the collection is set right; the case glows (flash `ov_nonfiction_case_glow`). No portrait, folio stays shut |
| Look in the specimen case (case hotspot) | forbids `seen_case`, `collection_sorted` | `seen_case` | velvet trays, THE WHITMORE COLLECTION, the gears, the feather and the sigh; then the sorting puzzle |
| Sort the specimens (case hotspot) | `seen_case`; forbids `collection_sorted` | | the sorting puzzle again, placements kept |
| Sorting puzzle (minigame `place_items`, no cost) | | on success `collection_sorted`; sound `lock_click` | six specimens into two rows of three trays from five field notes; answer fern, feather, shell / beetle, egg, fossil. Success: six clicks, and the thank-you slip on the folio (overlay `ov_nonfiction_folio_slip` until Audubon appears) |
| Look in the specimen case: solved (repeatable, case hotspot) | `collection_sorted` | | the sorted collection under glass (flash `ov_nonfiction_case_solved`) |
| Open Birds of America: Audubon (folio hotspot) | `collection_sorted` | `audubon_here` | the folio opens on the heron (overlay `ov_nonfiction_folio_heron`), Audubon steps out: "Every barb in its place" |
| How many volumes did it take? (repeatable) | `audubon_here` | `met_audubon` | FOUR volumes, every bird life-size; "if anyone asks how many" |
| Turn the dials (minigame `code_lock`, digits, answer 173154, wrong moves cost 0; open from the start) | | on success `door_open` (exit flag); sound `dial_lock` | six dials |
| Try the door (repeatable) | forbids `door_open` | | locked |

### Room 7: Reference desk

You help the Librarian tell the story whole. Lamplight, no cost. A wrong pick in the retelling costs nothing; she just tries again.

![Reference desk choice graph](docs/graphs/room7_reference_desk.png)

Opening: "A long desk, a bell": the ceiling is out of sight, and a storm through an open window has wrecked the hall. The room must be put right before the bell will ring: close the window first, or every cleanup action blows back.

| Action | Requires | Sets | Gist |
| --- | --- | --- | --- |
| Close the window | | `window_closed`; sound `window_close` | the wind stops |
| Shelve the books, Pick up the chairs, Stack the papers, Lift the card catalog (each repeatable while the window is open) | forbids `window_closed` | retires all four cleanup flags; sound `wind_gust` | a gust undoes everything |
| The same four, once the window is shut | `window_closed` | `books_shelved_rd`, `chairs_up`, `papers_stacked`, `catalog_up` | each mess is put right |
| Ring the bell | `window_closed` and all four cleanup flags | `rang_bell`; sound `desk_bell` | the Librarian answers from among the shelves (speaker `librarian`); she is never drawn in the room, only her portrait beside her lines; "You know that voice. It's the voice from the screens." |
| Look at the desk | | `read_page_4`; action `page`: 10 | the last page is propped against the bell |
| Read the sign (flavor) | | | RETURNS |
| Talk to the Librarian | `rang_bell`, `read_page_4` | `asked_to_help` | she has lost the story |
| Correct the story (minigame `correct_story`, wrong picks cost 0) | `asked_to_help` | on success `story_whole` (exit flag) | four wrong details, each twisting a fact from the new pages: stolen one sunny morning (borrowed one rainy evening), went out at once (grew a little dimmer each year), locked in her desk (entrusted to the other stories), to keep thieves out (to keep the stories from wandering into the dark). Then the final exchange: "And the visitor asked me how they would find their way back in the dark." / "What was it I said?"; only "I'll leave a light on for you." works; "Yes." / "I did promise you that, didn't I?" and the lights come on. No right answer sits in the first slot |
| Try the door (repeatable) | | | locked |

Exit: the lights come up, the doors open, and you wake at dawn: the ending plays (`ending` in `data/game.json`, light `lit`, background `bg_steps_dawn`).

## Shared interfaces

### How the game runs

`core/main.tscn` is the main scene. `core/main.gd` shows the title, plays each room in `data/game.json` `rooms` in order with `core/room_runner.gd`, then plays the ending and returns to the title. The room runner shows the room's opening text, then loops: show the menu of available actions, take the chosen one, restart the room if the candle is out, until the exit flag is set. Then it shows the room's page.

### Game state

`core/game_state.gd`, autoload `GameState`. Only `core/` writes it; everyone reads it.

| Field | Meaning |
| --- | --- |
| `room_id` | Current room, the name of its file in `data/rooms/` |
| `flags` | Flags set in this room (flag → true). Cleared on entering, leaving, or restarting a room |
| `taken` | Actions taken in this room (action id → true) |
| `candle`, `candle_max` | Candle units left, and the room's budget (0 means no candle pressure) |
| `light_phase` | `"dark"`, `"candle"`, `"lamp"`, or `"lit"` |
| `pages_found` | Page numbers found this run; they stay found through restarts |
| `has_lamp` | True once the lamp is taken; it stays for the rest of the run |
| `puzzles` | Saved progress inside minigames, such as a half-solved board, by a key the minigame picks. The one field minigames may write. Kept through room restarts, cleared by a new game |

Helpers: `has_flag(flag)`, `candle_pressure()` (true while actions burn), `candle_fraction()` (0..1, 1 without pressure), `candle_is_out()`.

### Events

`core/events.gd`, autoload `Events`. `core/` emits every signal; any stream may connect. Each signal's comment in the file says exactly when it fires.

`game_started`, `room_entered(room_id)`, `action_taken(room_id, action_id)`, `flags_changed(flags)`, `candle_changed(units, max_units)`, `light_changed(phase)`, `lamp_taken`, `minigame_started(type)`, `wrong_move(units)`, `minigame_finished(type, success)`, `candle_out(room_id)`, `room_restarted(room_id)`, `character_speaking(speaker, text)`, `page_shown(number)`, `room_exited(room_id)`, `game_ended`.

### Data files

All game content is JSON in `data/`, loaded by `core/content.gd` (autoload `Content`), which fills every optional field with its default. Unknown fields are reported, which catches typos. Run the [data checker](#running-checking-and-exporting) after every edit.

**`data/game.json`**

| Field | Meaning |
| --- | --- |
| `title` | Shown on the title screen |
| `rooms` | Room ids in play order. The finale `reference_desk` comes last |
| `candle_out_text` | Text shown when the candle runs out |
| `ending` | `{background, light, text}`: the ending scene, played after the last room |

**`data/rooms/<id>.json`**, one file per room. The file name is the room id.

| Field | Default | Meaning |
| --- | --- | --- |
| `name` | `""` | Room name, for people reading the file |
| `background` | `""` | Background asset id from the manifest, such as `bg_closet` |
| `light` | `"dark"` | Starting light phase: `dark`, `candle`, `lamp`, or `lit` |
| `candle` | `0` | Candle budget in units (shortest solution + 4). 0 means no candle pressure |
| `opening` | `[]` | Text shown when the room starts |
| `exit_flag` | `""` | The room ends when this flag is set |
| `page` | `0` | Page number shown at the exit, 0 for none |
| `light_style` | `"circle"` | How the light is drawn: `"circle"` around the light's center, or `"wash"`, where the whole room shows and dims across the screen as the candle burns (the computer bank) |
| `light_ambient` | `0` | How much of the room shows outside the light, from `0` (black) to `1` (fully visible). Inside the light stays fully bright. About `0.15` leaves the room barely visible around a candle |
| `overlays` | `[]` | Layers drawn over the background once their flags match: a list of `{"art", "requires", "forbids"}`, where `art` is a transparent 320×180 image that lines up with the background. They update as flags change and clear on a restart, so a room can show things change (the computer bank's screens powering on, the mouse on the desk) without a new background for every combination |
| `candle_out` | `"restart"` | What happens when the candle runs out: `"restart"` starts the room over; `"dark"` keeps the room's flags, sets the light to `dark`, and sets the flag `candle_out`, so an action such as Light another candle can take over |
| `candle_out_text` | `[]` | Text shown when the candle runs out, instead of `game.json`'s `candle_out_text` |
| `actions` | `[]` | Menu actions, in menu order |

Each action:

| Field | Default | Meaning |
| --- | --- | --- |
| `id` | required | Unique within the room |
| `label` | required | Menu text |
| `requires` | `[]` | Flags that must all be set for the action to show |
| `forbids` | `[]` | Flags that must all be unset for the action to show (closes it off) |
| `sets` | `[]` | Flags set when taken |
| `retires` | `[]` | Flags cleared when taken (after `sets`) |
| `remember` | `[]` | Flags to set now and keep for the rest of the run: every later room starts with them set, so a room can call back to something the player did earlier (Office's newspaper reads the Computer Bank drawer). Name them so they can't clash with another room's flags, such as `run_opened_cb_drawer`. A restart keeps them |
| `cost` | `1` | Candle units burned, only under candle pressure |
| `repeatable` | `false` | Stays in the menu after it's taken (Try the door, Guess his name) |
| `text` | `[]` | Text shown when taken |
| `speaker` | `""` | Default speaker for this action's text lines: a character id |
| `mood` | `""` | Default portrait mood, such as `smiling` |
| `sfx` | `""` | Sound id played when taken |
| `light` | `""` | New light phase when taken, `""` for no change |
| `lamp` | `false` | Gives the player the lamp |
| `page` | `0` | Page number shown after the text, 0 for none |
| `refill` | `false` | Refills the candle to the room's budget (Light another candle) |
| `flash` | `""` | A transparent 320×180 overlay id shown on top only while this action's text plays, for brief moments such as a gust or a flicker. It shows over the room's overlays as they were before the action; overlays the action's flags turn on appear after its text. A minigame object takes `flash` too, shown during its success `text`. Lasting changes use room `overlays` tied to flags |
| `flash_lines` | `0` | How many of the action's text lines the `flash` stays up for; then the lasting overlays take over for the rest of the text. `0` keeps it for every line |
| `shake` | `false` | Jolts the screen as the action's text starts, for sudden moments. Pair it with `flash` and `sfx` |
| `hotspot` | `[]` | `[x, y, width, height]` in screen pixels (320×180). The action becomes a clickable spot on the picture instead of a menu row, shown and hidden by its flags like any action. Leave it empty for actions with nothing to point at, such as talking |
| `hotspot_mask` | `""` | Manifest art id of a transparent 320×180 layer lined up with the background. Its opaque pixels inside `hotspot` are the spot's true shape: the halo traces them, and hover and clicks count only there. Use it for shapes a rectangle can't follow, such as an arched door. Needs `hotspot` |
| `escape` | `false` | Escape picks this action while it is in the menu, such as Climb back down |
| `minigame` | `null` | `{type, settings, sets, retires, text, sfx, flash}`: starts `minigames/<type>.tscn` with `settings`; on success sets `sets` and clears `retires`, plays `sfx`, shows `text` with `flash` on top. On the action that exits the room, an action's or minigame's `flash` stays up through the page and the transition |

An overlay entry can also watch the light. `"watch": {"art", "area", "seconds"}` adds a layer over that overlay that shows while the light (which follows the mouse) moves inside `area` (`[x, y, w, h]`, default the whole screen), for up to `seconds` (default 2); then it looks away until the light rests for a second or leaves the area. `art` is a 320×180 strip of 1 frame, or of 3 frames (looking left, ahead and right) picked by where the light is across the area. Fiction's Dewey uses it for eyes that follow the cursor and open under the lamp.

A **text** field is one string or a list. Each list item is a string (shown with the action's `speaker` and `mood`) or an object `{"text", "speaker", "mood", "light", "sfx", "shake", "light_at", "light_free", "art", "flash"}` for one line by someone else. Each item is one text box the player advances. A line's optional `light` (`dark`, `candle`, `lamp`, or `lit`) changes the light as that line appears, so a room can go dark or light up partway through an action's text. A line's `sfx` plays a sound id and `shake: true` jolts the screen as that line appears, for moments inside an action's or minigame's text. A line's `light_at: [x, y]` holds the light circle on that spot, so the mouse stops moving it, for light that comes from something in the room; a later line with `light_free: true` lets the mouse move it again, and every room starts free. A line's `flash` shows that overlay over the room while that line is up (actions' and minigames' text only), so beats inside one action land on their own lines. A line's `art` swaps the full-screen picture to that asset id as the line appears and clears overlays. The ending uses it to play the finale beat by beat; a strip with `"loop": false` plays once and holds its last frame.

```json
"text": [
  "You open the book. A girl steps out of the oven's glow.",
  {"speaker": "gretel", "text": "Follow the crumbs. They always lead somewhere."}
]
```

**`data/pages.json`**: `{"pages": [{"number", "title", "text", "art"}]}`; `art` is a manifest id such as `page_1`.

**`data/characters.json`**: character id → `{"name", "portraits", "blip_pitch"}`. `portraits` maps a mood to a manifest id; `neutral` is the default. `blip_pitch` scales the text blip (1.0 is normal). The narrator is speaker `""` and has no portrait.

### Minigame contract

`core/minigame.gd`, base class `Minigame`. A room action with `"minigame": {"type": "sequence", "settings": {...}}` makes the game:

1. load `res://minigames/<type>.tscn`, whose root node's script extends `Minigame`;
2. set its `settings` (from the room file, whole numbers as ints) and `screen` (for `screen.show_text()` lines);
3. add it to `screen.minigame_layer()`, which covers the room above the light mask and below the text box, and call `begin()`.

The minigame calls `report_wrong()` for each wrong move and `finish(true)` on success, or `finish(false)` when the player steps back. The game burns `settings.wrong_cost` units (default 1) per wrong move while the room has candle pressure, plays the `wrong` sound, and ends the minigame with `finish(false)` if the candle runs out. On success it sets the minigame's flags. A minigame may also call `set_flags(sets)` before it ends, for a find that must stick even if the player backs out or the candle runs out (such as one target in a two-find search); the game applies those flags and refreshes overlays at once. With `settings.hold_on_success: true`, the game keeps the minigame on screen until its success text has played, then frees it; such a minigame must ignore input after `finish(true)` so clicks reach the text box. A minigame reads `GameState` for the light phase and candle, handles its own mouse and keyboard input, and plays its own sounds with `Audio.play_sfx`.

#### Minigame settings

Difficulty lives in these settings. The minigames stream may add settings; document each one here (through the integration thread) so room files can use it.

| Type | Settings |
| --- | --- |
| all | `wrong_cost`: candle units a wrong move burns (default 1). Every minigame has a Back button (top right), and Escape also steps out with `finish(false)` |
| `light_search` | The hint line sits at the top of the screen. `prompt` sets it (default "Sweep the light. Click what you find."). `target`: `"key"` (default) or `"crumbs"`. `decoys`: how many decoy things hide in the clutter (default 3). `area`: `[x, y, width, height]` of the search area in screen pixels (default `[8, 16, 304, 100]`). `background`: asset id to search over (default none). `speed`: how fast the arrow keys move the light, in pixels per second (default 90). `spots`: fixed places to search instead of random decoys, a list of `{"rect": [x, y, w, h], "name", "text", "target", "art"}`. Exactly one spot has `"target": true`. Every unpicked spot looks the same: a soft halo that brightens while the light is on it. Picking a spot moves the light onto it. A non-target spot shows its `text`, or `empty_line` if it has none, reports one wrong move (once per spot), and dims as searched. The target shows its `text`, if any, then succeeds. `empty_line`: the line for a picked spot without `text`, with `{name}` replaced by the spot's name (default "You look at {name}. Nothing there."), so write `name` the way it reads in a sentence, such as "the toy chest". `art` is an optional manifest id drawn at the rect, for objects not already in the background. With `spots`, `decoys` and random placement are ignored. **Several finds:** a spot with `"sets": [flags]` (or more than one `target`) makes the search a hunt for every target, in any order. Each target sets its own `sets` the moment it is found (through the minigame's `set_flags`), stays found through Back, a dead candle and reopening the search, and costs nothing to revisit; the search succeeds once every target is found. Dead ends still cost one wrong move each, once per room, remembered in `GameState.puzzles`. Per spot: `wrong: false` makes a non-target spot free (such as the paper clips); `lines_unless: {flag: line}` adds a line when that flag is unset and `lines_if: {flag: line}` when it is set, so a spot's text can depend on the other find; `flash`: an art id drawn over the whole screen while that spot's lines show (animated art plays); `sfx`: a sound played as its lines appear; `text` may be a list of lines; every line in `text`, `lines_if`, `lines_unless` and `again` is a string or a room-format line `{text, speaker, mood, sfx, flash, shake}`, where a line's `sfx` plays as it appears and its `flash` replaces the current flash until the block ends; `again`: lines shown on every revisit instead of `text`, always free (the spot stays clickable even without choices); `art_if: {flag: art}` draws other art on the spot while the flag is set. **Follow-ups:** `choices: [{label, text, lines_if, lines_unless, flash, sfx, sets, requires, forbids}]` show as numbered buttons after the spot's lines, picked by click or number key, with a last row `leave` (default "Step back"; Esc also steps back). A choice with `"target": true` ends the search with success after its lines (its `sets` apply first), and a spot holding one is never a dead end. Choices, revisits and repeat picks are always free; only a dead end's first search costs. A choice's `requires`/`forbids` hide it by flag. If a dead end empties the candle, its lines finish first, then the room goes dark. check_data counts spots' and choices' `sets` as set, and its solver applies the target spots' `sets` when it assumes the search succeeds. Keep the action `repeatable` to leave the search in the menu after every target is found (success, with the minigame's `sets` and `text`, comes once, when the last target is found) |
| `strike_match` | A close-up against black: a matchbox with a striker on its bottom edge and a short candle. Take a match (click the box, or Enter), strike it along the striker (drag at least half the strip either way, or click one end then the other; a shorter stroke scratches and keeps the match; near misses snap to the strip), then bring the flame to the wick (touch or click it, or Enter). The wick glows as the flame nears. A lit match burns only while the pointer moves, `burn` seconds in all (default 8), and fizzles; after every `box` spent matches (default 3) a fresh box slides in. No cost, no wrong moves; Back or Esc before the wick catches ends with nothing changed. A cue line under the prompt shows the next step for pointer and keys. Sounds, each with a visual cue: `match_scratch` (short stroke, sparks), `match_strike` (good stroke, flare), `match_fizzle` (the match goes out), `matchbox_slide` (fresh box), `wick_catch`. `prompt` (default "Draw the match along the rough edge."). Layout in screen pixels: `box_at` `[x, y]` (default `[48, 60]`), `striker` `[x, y, w, h]` (default `[87, 89, 54, 8]`, the striker in `closet_matchbox` at `box_at`), `candle_at` `[x, y]` (default `[236, 52]`), `wick` `[x, y]` (default `[244, 54]`, the wick tip in `closet_wick_candle` at `candle_at`), `glint` (optional `[x, y]`: a quick glint on the flare, such as the small box's glass). Art, each drawn as a placeholder when missing: `box_art` (`closet_matchbox`, 96×40: with `tray_art` the sleeve alone, drawn over the tray and matches; without it the whole box with an empty tray), `tray_art` (`closet_matchbox_tray`, 56×32, the drawer with an empty floor, drawn under the sleeve; optional). With `tray_art` the box starts shut and, 0.4 s in, the tray slides from `tray_closed` to `tray_open` (`[x, y]` from the sleeve's top-left; the closet uses `[38, 5]` and `[2, 5]`) in 0.5 s with `matchbox_slide`, carrying the matches; each fresh box opens the same way, and a match can be taken only once the tray is open. `match_spots` `[[x, y], ...]`: the top-left of each match, flipped head-left, from the tray's top-left (or the box's without a tray), the first one emptying first (default `[[6, 19], [6, 14], [6, 9]]`; the closet uses `[[3, 17], [5, 12], [4, 7]]` with `striker` `[87, 88, 54, 8]`); one is drawn per match left, so the empty tray reads as empty, `match_art` (`closet_match`, 32×5, head right), `spent_art` (`closet_match_spent`), `flame_art` (`closet_match_flame`, 10×14), `candle_art` (`closet_wick_candle`, 16×48), `glint_art` (`closet_glint`, 9×9). On success the room should turn the light on in its success `text` (a line with `"light": "candle"`) |
| `magnet_maze` | A tilting tray: a glass-topped wooden tray with a steel ring (the key hanging from it) wedged in a groove. Tilting does nothing while the ring is wedged; the magnet under the tray pulls it free (a click on the ring, or Enter; a shudder, then a flash). Once free, each tilt (arrow keys, a click on the tray toward a side of the ring, or a drag in a direction) tips the whole tray that way (it shifts toward the low side, its raised edge shows and its shadow slides there) and the ring rolls through the grooves, gathering speed, until wood stops it with a bounce. `snags` are splintered gouges in the groove floor, visible from the start so the player can plan around them: a ring sliding into one drops in and tips over, wedged, and only the magnet lifts it out. `grid`: row strings, `S` start, `E` exit (the slot is on its right), `#` wood, `.` groove (default the old 7×7). `snags`: `[[x, y], ...]` (default `[[2, 3]]`, which the 7×7 needs; `sticky` is the old name). The closet's harder 9×9 (`cell` 11, `frame` 6) is in `test_magnet_maze.json`: 13 tilts on the shortest route, which must stop in the snag at (4, 0) (without it the maze has no solution) and drops into a second at (7, 7); no position traps the ring. `wrong_tilt` (default false): a tilt that moves nothing (wedged, or against a wall) is a wrong move costing the room's `wrong_cost`. No timer. Back keeps the ring's cell and whether it is free in `GameState.puzzles`. Reaching `E` slides the key out through the slot, shows the false bottom open and succeeds. Sounds, each with a visual cue: `magnet_tick` and `magnet_pull` (the pull, a shudder and flash), `tray_tilt` (each tilt, the tray tips), `ring_roll` (the ring rolls), `ring_stop` (wood stops it with a bounce, it drops into a snag, or a tilt moves nothing and the ring rattles), `key_slide`, `false_bottom`. `prompt` (default "Free the ring with the magnet, then tilt the tray to the slot."). `tray_at` `[x, y]` (default `[104, 4]`), `cell` px (default 14), `frame` px (default 7); the tray is `cell` × grid size + 2 × `frame` px square, and the ring and key scale with `cell`. Art, each a placeholder when missing: `tray_art` (the tray with grooves cut to the grid and no snags; `closet_maze_tray`, 112×112, for the 7×7), `snag_art` (one gouge, `cell` px square, drawn on each snag), `glass_art` (`closet_maze_glass`, tray size), `ring_art` (`closet_maze_ring`, 12×12), `key_art` (`closet_maze_key`, 14×8, pointing left), `magnet_art` (`closet_magnet`, 16×32, tip at (8, 31)), `glint_art` (`closet_glint`, on a wedged ring), `open_art` (`closet_maze_drawer`, tray size, drawn on success) |
| `place_items` | A close-up (the Whitmore cabinet): put each item from a rack into its tray. Select an item (click, or arrows and Enter), then a tray or an empty rack hole; an occupied place swaps, so a wrong guess never needs undoing. The focused item's `name` shows under the rack. Once every tray is full, a "Close the lid" button appears: the right arrangement latches the lid and succeeds; a wrong one springs the lid back with `wrong_line` and keeps every placement. The `notes` show in the text box, one per box, from the card (`notes_rect`), a Notes button or N, at any time without touching placements; the optional `hint` from a Hint button or H. Back and Esc go one level at a time: from the notes or hint back to the case with every placement kept (`cancel_text`), with an item picked up Esc puts it down, otherwise out to the room. Esc cancels a selection, then backs out. No timer, cost or wrong moves. Placements are kept in `GameState.puzzles` across Back. Checked against `answer` (item id per tray, row-major). Settings: `items` [{id, name, art}] (rack order, 32×32 sprites drawn centred), `answer`, `trays` [[x, y, w, h]] (default a `grid` [cols, rows] of 46×42 trays), `rack` [[x, y]] hole centres, `notes`, `notes_rect` [x, y, w, h], `hint`, `wrong_line`, `title`, `prompt`, `background` (320×180 art, such as `nonfiction_cabinet`) and `lid` (320×180 art drawn over everything when the lid closes, such as `nonfiction_cabinet_lid`), each a placeholder when missing. Sounds: `specimen_tick` (each placement; the velvet dips), `lid_latch`, `lid_spring` (the lid flashes shut, then opens) |
| `balance_power` | A power panel (the Computer Bank): put every machine on a circuit without overloading one. Three gauges show each circuit's load against its limit as switches move (needle, "A 3/6"; a check when full; red "A +2" when over). Each row is a selector: OFF, then one position per circuit. Click a position, or Up/Down for a row and Left/Right for its setting (broken contacts are skipped); a row with `parts` is linked machines whose handles share a metal bridge and move together. Clicking a broken contact gives a dry click and `broken_line`. Test (the lever, or Enter): OFF rows blink, then `off_line`; or the breaker trips (the needles drop, the screen shakes) and `overload_line` names the circuit (`{circuit}`); or the panel succeeds. Settings stay as they were after every test and across Back (`GameState.puzzles`). No cost or wrong moves. Checked by the rules (all on, no broken contact, no circuit over its limit), never against a stored answer. Hints from a Hint button or H, in order, the last repeating. Settings: `circuits` [{id, limit}], `rows` [{id, name, load, broken: [circuit ids], parts: [{name, load}]}], `prompt`, `hints`, `broken_line`, `off_line`, `overload_line`, and art, each a placeholder when missing: `panel_art` (`power_panel`, 256×152 at (32, 8)), `gauge_art` (`power_gauge`, 44×30, needle pivot at (22, 26), limit at two thirds of the sweep), `handle_art` (`power_handle`, 12×12), `bridge_art` (`power_bridge`, 12×10), `contact_art` (`power_contact`, 8×8), `broken_art` (`power_contact_broken`, 8×8), `lever_up_art` and `lever_down_art` (`power_lever_up`/`_down`, 16×24 at (266, 96)). Sounds: `selector_click`, `contact_dry`, `breaker_trip`, `panel_hum` (success) |
| `sequence` | `items`: the words in the right order, such as `["Once", "upon", "a", "time", "there"]`; its length is the sequence length. `shuffle`: show them in random order (default true). `layout`: the same words in the order the screens appear left to right, used instead of shuffling (the computer bank puts "Once" second). `screens`: optional list of `[x, y, w, h]` rects, one per `layout` entry, left to right, over the monitors in the background art. When set, the box row is not drawn and no words are drawn on the monitors: each rect is a clickable screen, and hovering or focusing it shows a close-up above it with that monitor's word from `layout`. `closeup`: `"note"` (default, a yellow sticky note) or `"spine"` (a cloth book spine with the title in gold, for the children's bookshelf). Woken screens glow; a wrong pick darkens them all. Its length must equal `items`, or the boxes are drawn instead. `prompt`: the line above the screens (default "Wake the screens the way a story wakes."). `shelf`: true (with `screens`) shows a close-up shelf with one empty slot per item above the floor books. Any pick slides that book into the next slot as an upright spine about 10 px wide, in its cover color, with its full title running down it, with no wrong move per pick. Clicking a shelved book, or picking its floor spot again (also by number key), slides it back to the floor with no wrong move, and the books to its right close the gap. When the shelf is full it is checked: in order, it holds for a beat and succeeds; out of order, it is one wrong move, every book slides back to the floor, and a line shows. `wrong_line`: that line. `wrong_lines_by_item`: `{item: line}`, used instead only when that item is the one fix: moving just it to its correct slot, with the others keeping their order, would make the whole shelf right (a jumble gets `wrong_line`), such as Nancy's "we skip words like A, An and The" for The Velveteen Rabbit. `speaker` and `mood`: who says the line (default the narrator). `mask`: optional art id, screen-sized, whose opaque pixels inside each `screens` rect give that item's shape (the children's room uses `ov_childrens_books_scattered`). The item then glows softly along its outline, brighter on hover and focus, only the shape takes clicks, and its shelved spine takes the shape's cover color. Without it, the rect is used |
| `correct_story` | `speaker`: who tells it (`librarian`). `prompt`: the line above the options (default "That's not right. It was..."); a page's own `prompt` replaces it for that page, such as a closing question. `pages`: a list of `{"says", "options", "answer", "wrong_line", "right_line"}`, where `says` is her line with the wrong detail, `options` the three choices, `answer` the right one, `wrong_line` her reply to a wrong pick (default "Hm, no..."), and `right_line` her optional reply to a right pick. A "Read the pages" button opens a book of the pages found so far (`GameState.pages_found`, by number), with each page's art and text from `pages.json`; turn pages with Prev/Next, the arrows, or a click, and close it with Close, Enter, or Escape |
| `plug_cords` | A close-up of the power strip with `sockets` sockets (default 4) and dangling plugs. `cords`: a list of `{"name", "rect", "needed", "text"}`, where `rect` is the device in the background art (outlined in amber while you point at or pick its plug), `needed` (default false) marks the cords that must go in, and `text` is the line when an unneeded cord is tried (default "Nothing happens. You pull it back out."). Click a plug, then a free socket, or press its number. An unneeded cord pops back out and is one wrong move. A cord's optional `lit` asset is drawn over the scene while it's plugged in (an unneeded one goes dark again as it pops out). It succeeds when every needed cord is in. `prompt` (default "Plug in the cords that matter."), `background` (optional) |
| `shadow_cast` | Glass cases, each with a lamp whose shadow falls on a framed picture. Each case has a slider: drag its handle (or pick a slider with up/down or 1–3 and move it with left/right) and the shadow slides the same way across the picture, following the handle between stops while dragged and snapping to the nearest stop on release (`selector_click` at each stop). The stops run left to right by where each shadow falls, whatever the order of `shadow_rects`. A click on a case (not its slider), or Enter, shows its plaque `label` in the text box. When every case is at its `answer`, the shadows light up warm and the `finished` art fades in over them and settles (about 2 s, `lock_click`), then it succeeds; set `hold_on_success: true` to keep the picture up through the success text. No wrong moves. Settings: `picture`, `picture_rect` `[x, y, w, h]`, `finished`, `prompt` (default "Slide each lamp until its shadow fills an arch."), `cases`: `[{name, label, silhouette, rect, shadow_rects (three rects), answer (0–2, an index into shadow_rects), start (0–2, default 1)}]`. `closeup: true` shows the picture over a dark wall with the cases as a column of cards on the left, each with its silhouette, name and slider (case `rect` is then ignored); without it each slider sits under its case `rect`. Missing art is drawn as placeholders picked by words in the asset ids: "moon", "tree"/"forest", "cottage"/"house". |
| `slide_shelves` | A top-down plan of shelving banks and a cart. Each shelf shows its number and chevrons for its one `axis`; a cart with `axis` "xy" shows wheels and four-way arrows and rolls one cell up, down, left or right into any free cell. No rails are drawn. Press a piece and drag it: it moves one notch each time the pointer passes a notch (a cart along either axis, the farther first) and stops at anything in its way (one drag is one Undo step). Selecting a piece outlines it in amber and puts clickable gold arrows on the cells it can move into right now. By keyboard: pick a piece with Tab, its number or an arrow, then move it with the arrows. A locked piece wears a red padlock; picking or pushing it rattles it and shows `locked_line` in the text box. A piece blocked by walls or other pieces only bumps softly. Undo (Backspace) and Reset, no move limit, no wrong moves. Sounds: `shelf_roll` (each shelf notch) and `shelf_clunk` (it comes to rest), `cart_roll` with now and then `cart_squeak` (each cart notch), `piece_bump` (blocked), `piece_rattle` (locked). Light spreads from `start` (the player's lamp) over every open cell it can reach and grows as the plan opens up; the closed door at `exit` stays dark, and no piece can roll onto `start` or `exit`. Succeeds when the light reaches the door, which then opens. `grid` [w, h], `walls` (fixed blocked cells), `start`, `exit`, `pieces`: [{`id`, `kind` "shelf" or "cart", `cells`, `axis` "x", "y" or "xy", `locked_until` (optional flag)}], `prompt` (default "Let the light reach the door."), `locked_line` (default "The brake is on."). Pieces are numbered in list order, 1 up. 14 px cells, up to about 14×6 |
| `develop_ink` | A blank sheet in close-up. The player moves a lamp glow over it with the mouse or the arrows; ink develops wherever the glow rests and stays. No timer, no scorching, no wrong moves; succeeds once every region is developed. `blank` and `full`: art ids of the sheet before and after (`office_sheet_blank`, `office_sheet_full`; placeholders are drawn while they are missing). `sheet_rect`: `[x, y, w, h]` where the sheet sits on screen (default `[80, 16, 160, 100]`). `regions`: `[x, y, w, h]` screen rects (heading, lines, picture) that must develop; each fills completely once the glow has rested on it for `dwell` seconds (default 1.5). `hint_curl`: one `[x, y]` per region, where a faint ink curl shows when that region is the last one left (default its top-right corner). `prompt`: the line above the sheet (default "Hold the lamp over the sheet.") |
| `akari` | A scale model of the library: an Akari logic board. Click a floor tile, or move with the arrows and press Enter, to place or remove a lamp; Mark mode or X toggles a pencil cross (a reminder only). Light spreads along rows and columns to the first bookcase or edge. A numbered bookcase shows a brass check when its quota is met and "!" when it is over; two lamps that see each other both show a broken halo with the line between them highlighted. Undo (Backspace), Reset, Back; Back keeps the arrangement for the next visit (in `GameState.puzzles`, cleared by a New Game). No wrong moves, cost or timer. Succeeds when every floor tile is lit, every number is exact and no lamps conflict, checked by the rules, never against a stored answer. `board`: row strings, `.` floor, `#` blank bookcase, `0`–`4` numbered bookcase (the office: `["2....", "...1.", ".....", ".1...", "..#.0"]`). `rules`: the text inside the lid; omit or `""` to hide the lid. `card`: a line or list of lines that a "Read the card" button (or C) shows in the text box, as often as the player likes. `lamps`: optional count for a "Lamps to set: N" tag that counts down as lamps are placed (the office board needs 6; over the count it reads "0 (N too many)"). H also shows the next hint. `hints`: lines shown in order from a Hint button, the last repeating. `speaker`: who says them (default the narrator). `prompt`: the line above the board. Art ids, each drawn as a placeholder when missing: `frame_art` (board plus 6 px each side, 102×102 at (110, 14) for 5×5), and 18×18 `tile_art`, `lit_art`, `case_art`, `lamp_art`, `cross_art`, `conflict_art`, `check_art`, plus `plate_art`, a prefix the digit is added to (`akari_plate_` gives `akari_plate_2`) |
| `code_lock` | A row of dials, one per character of `answer` (string; letters compare uppercase). `charset`: `"digits"` (default) or `"letters"` (A–Z). `prompt`: the line above the dials. `wrong_lines`: replies to wrong codes, in order and cycling (default "The lock doesn't budge."). `right_line`: reply to the right code ("" for none). `speaker`: who replies ("" for the narrator). Click a dial's bottom half or press down to move it forward (A→B, 1→2), its top half or up to move it back; left/right, and type a digit or letter to set the selected dial and move right; Enter or Try checks the code. Dials keep their values after a wrong code. The prompt sits on a dark strip. Look (Tab) hides the dials so the room can be reread, and Dials (Tab) brings them back |

| `name_guess` | The player types a name and presses Enter. `answers`: accepted spellings, compared ignoring case, spaces, hyphens, and punctuation. `typos`: letters a guess may be off by (default 2). `answer_requires`: a flag that must be set for the right name to count (the crumbs' `heard_name`); before that the right name is a wrong guess and shows `early_line`. `speaker`: who replies. `prompt`: the line above the field. `wrong_lines`: replies to wrong guesses, shown in order and cycling, written as clues toward the other hints. `right_line`: reply to the right name (optional). `wrong_mood`: the speaker's portrait mood for `wrong_lines` and `early_line` (default "", neutral). `right_mood`: the mood for `right_line` (default ""). The guess stays available from the start, so don't add `requires` for the answer's flag; the checker reads `answer_requires` |

Each minigame has a test room, `data/rooms/test_<type>.json`, owned by the minigames stream. Open one with `?room=test_<type>`.

### Screen contract

`core/screen_contract.gd`, base class `ScreenContract`. `ui/screen.tscn` is the screen; its script extends the contract and overrides every method. Methods marked coroutine are awaited, so they return when the player has finished with them.

| Method | Does |
| --- | --- |
| `show_title(title)` coroutine | Title screen; returns when the player starts |
| `show_background(asset_id)` | Shows a background under the light mask; clears text, menu, and portrait |
| `show_text(text, speaker, portrait)` coroutine | One text box line, with the speaker's name and portrait asset; returns when the player advances (click, Enter). Plays `Audio.play_blip(speaker)` as letters appear |
| `cancel_text()` | Ends a pending `show_text` at once, as if the player advanced it, and hides the text box, so a minigame can stop lines it started (place_items: Back from the notes returns to the case) |
| `shake()` | Jolts the whole screen briefly; returns at once |
| `cover_room()` coroutine | Covers the screen between rooms: after a room's page, and before the ending |
| `reveal_room()` coroutine | Uncovers the room once its background, light and overlays are set. Called as every room starts, so it returns at once when nothing is covered |
| `set_hotspots(rects, masks)` | Called before each `choose_action` with one `Rect2` per label; `masks` optionally gives one mask id per label. A nonzero rect makes that label a clickable spot on the picture: a soft halo like the light search's, brighter on hover, with the label shown near it. `Rect2()` keeps it in the menu, and the menu hides when it has no rows. Keyboard players can still reach every spot |
| `choose_action(labels, escape)` coroutine | Shows the menu and returns the chosen index. Click, up/down and Enter, or number keys (1 is the first label). Escape picks label `escape` (the action with `escape: true`), or does nothing when it is -1 |
| `set_candle(units, max_units)` | Candle meter; `max_units` 0 hides it |
| `set_lamp(has_lamp)` | Lamp icon |
| `set_light(phase, candle_fraction)` | Light circle: none in `dark`, a small circle shrinking with `candle_fraction` in `candle`, wide in `lamp`, no mask in `lit` |
| `set_overlays(asset_ids)` | Draws these transparent full-screen layers over the background and under the light mask, in order, replacing the last set; `show_background` clears them |
| `pin_light(position)` / `free_light()` | Holds the light circle on a spot so the mouse doesn't move it, then lets it go; every room starts free |
| `set_light_ambient(amount)` | How much of the room shows outside the light, 0 to 1; called with `set_light_style` when a room starts |
| `set_light_style(style)` | `"circle"` or `"wash"`, from the room's `light_style`; called as each room starts, before `set_light` |
| `set_light_center(position)` | Moves the light circle's center, in screen pixels; the light search sweeps it. The screen puts it back at rest on `Events.minigame_finished` and `show_background` |
| `light_radius()` | The light circle's current radius in pixels: 0 when nothing is lit, large in `lit` |
| `play_candle_out()` coroutine | The light circle shrinks to nothing |
| `show_page(page)` coroutine | A story page `{number, title, text, art}`; returns when dismissed |
| `show_end()` coroutine | End card after the ending text |
| `minigame_layer()` | The node minigames are added to |

### Audio contract

`audio/audio.gd`, autoload `Audio`. The audio stream owns the file; keep these three functions and their meaning.

| Function | Called by | When |
| --- | --- | --- |
| `play_sfx(id)` | Room runner, minigames | An action's or minigame's `sfx`; `candle_tick` each time candle burns; `wrong` on each wrong move and when the candle runs out; `page_rustle` when a page shows |
| `set_music_layer(phase)` | `core/main.gd` | Every light phase change: `dark`, `candle`, `lamp`, `lit` |
| `play_blip(speaker)` | The screen's typewriter | As letters appear; `speaker` is a character id, `""` for the narrator |

The rain ambience starts by itself and loops all game, until a line plays `end_birdsong` (the ending's "The rain has stopped."), which fades it out over 2 s; `game_ended` fades it back in with the title song, since the title screen shows rain. Browsers start audio only after the first click or key press, which the title screen provides. The audio stream may also connect to `Events`. It plays `music_title` from startup until `game_started` and again from `game_ended`, and swaps in a room's music version on `room_entered`. `play_sfx` restarts a sound that is still playing instead of layering a second copy, so rapid repeats never stack.

### Asset manifest

`core/asset_manifest.json` lists every art and audio file by id, with its path and, for art, its size in pixels. Code and room files refer only to ids; `Assets.texture(id)` and `Assets.sound(id)` load them and return null while a file is missing, so the screen shows a placeholder and audio stays silent. Art and audio drop in at their paths without code changes. New ids go through the integration thread.

An art entry can animate. Add `"frames": N` and draw the file as a horizontal strip of N frames, each `size` wide, side by side. `fps` sets the speed (default 6). Anything that draws the id, such as a portrait, background, overlay, or click-spot art, then loops the frames. Add `"loop": false` to play the frames once and hold the last one, such as the Wolf dropping his gingerbread. A character mood that points at an animated id gives an animated portrait. An overlay entry with `"above_light": true` draws over the light mask, so it shows in the dark, such as eyes in a blackout.

| Kind | Path | Size | Ids |
| --- | --- | --- | --- |
| Backgrounds | `assets/art/backgrounds/<id>.png` | 320×180 | `bg_title`, `bg_closet`, `bg_computer_bank`, `bg_childrens`, `bg_reference_desk`, `bg_steps_dawn` |
| Overlays (transparent) | `assets/art/overlays/<id>.png` | 320×180 | `ov_computer_bank_power`, `ov_computer_bank_paper`, `ov_computer_bank_mouse` |
| Portraits | `assets/art/portraits/<id>.png` | 64×64 | `portrait_librarian`, `portrait_librarian_smiling`, `portrait_gretel`, `portrait_rumpelstiltskin`, `portrait_nancy_drew`, `portrait_aladdin` |
| Page woodcuts | `assets/art/pages/<id>.png` | 128×96 | `page_1` … `page_4` |
| UI | `assets/art/ui/<id>.png` | text box 312×56, menu 112×96, candle 16×48, lamp 16×16 | `ui_textbox`, `ui_menu`, `ui_candle`, `ui_lamp` |
| Music (looping .ogg) | `audio/music/<id>.ogg` | | `music_title`; `music_<room>_<layer>` for room `closet`, `computer_bank`, `childrens`, `reference_desk` and layer `dark`, `candle`, `lamp`, `lit`; `music_<room>_<layer>` for the lamp-lit stretch rooms `conference`, `fiction`, `nonfiction`, `gallery`, `office`, `archives` and layer `dark`, `candle`, `lamp` (their lit layer falls back to `music_lit`); `music_dark`, `music_candle`, `music_lamp`, `music_lit` as the fallback for rooms without their own version |
| Ambience (looping .ogg) | `audio/ambience/rain.ogg` | | `rain` |
| Effects (.wav) | `audio/sfx/<id>.wav` | | `match_strike`, `candle_tick`, `book_open`, `page_rustle`, `screen_on`, `wrong`, `lock_click`, `desk_bell`, `wind_gust`, `window_close`, `librarian_steps`, `lights_up`, `book_fall`, `crumbs`, `door_unlock`, `box_open`, `bucket`, `straw_rustle`, `key_toss`, `cabinet_open`, `keypad_beep`, `dial_lock`, `folio_open`, `door_buzz`, `plug_in`, `books_shelve`, `mouse_squeak`, `shelf_rattle`; supply closet: `match_scratch`, `match_fizzle`, `matchbox_slide`, `wick_catch`, `clips_scatter`, `clips_snap`, `spray_mist`, `bucket_tip`, `candles_knock`, `flashlight_click`, `papers_fan`, `drawer_slide`, `magnet_tick`, `ring_stop`, `key_slide`, `false_bottom`, `page_unfold`, `specimen_tick`, `lid_latch`, `lid_spring`, `chest_creak`, `duck_squeak`, `sawdust_patter`, `curtain_swish`, `puppet_clack_wolf`, `puppet_clack_red`, `puppet_clack_grandma`, `gingerbread_plink`, `beanbag_whump`, `beanbag_settle`, `rug_scrape`, `lens_glint`, `selector_click`, `contact_dry`, `breaker_trip`, `panel_hum`, `clips_rummage`, `magnet_pull`, `tray_tilt`, `ring_roll`, `ladder_rattle`, `ladder_creak`, `dewey_yowl`, `dewey_meow`, `dewey_meow_quiet`, `dewey_purr`, `dewey_purr_soft`, `tag_jingle`, `end_birdsong`, `end_keys`, `end_books_gather`, `end_cover_open`, `end_stamp`, `shelf_roll`, `shelf_clunk`, `cart_roll`, `cart_squeak`, `piece_bump`, `piece_rattle`, `stamp_kachunk`, `cloth_rustle`, `glasses_unfold`, `wood_knock`, `wrapper_crinkle`, `mouse_scurry`, `leaf_rustle`, `water_trickle`, `bloom_flourish`, `music_box_wave` |
| Text blip (.wav) | `audio/blips/blip.wav` | | `blip`, pitched per character |

Commit the `.import` file Godot writes next to each new asset.

### Input map

Defined in `project.godot`: `click` (left mouse), `menu_up` and `menu_down` (arrow keys), `confirm` (Enter and keypad Enter), and `choose_1` … `choose_9` (number keys and number pad). Godot's built-in `ui_up`, `ui_down`, and `ui_accept` also move focus between buttons.

## Running, checking, and exporting

New orbs install Godot 4.8 and the web export templates from `.agents/setup`; `godot` is on the PATH.

| Task | Command |
| --- | --- |
| Check the data files and every room's graph | `godot --headless --path . -s core/tools/check_data.gd` |
| Play the whole game headless with a bot | `godot --headless --path . -s core/tools/playtest.gd` |
| Export the web build | `tools/export_web.sh` (writes `build/web/` and `build/illustro-web.zip`) |
| Serve the web build to play it | `amp orb service start web --command 'python3 -m http.server $PORT --directory build/web' --portal` |
| Start at one room | add `?room=<id>` to the web build's URL, or `-- --room=<id>` to a `godot` run |

The data checker reports typos, missing assets, speakers, pages, and minigame scenes, flags nothing sets, rooms the player can't finish or can get stuck in, and each room's shortest solution against its candle budget. The playtest follows each room's shortest solution through the real game flow, burns each candle room out once to check the restart, makes one wrong move in each minigame, and fails unless every room finishes and the ending plays.

To publish on itch.io, upload `build/illustro-web.zip` as an HTML project and tick "This file will be played in the browser". The no-threads build needs no SharedArrayBuffer option.
