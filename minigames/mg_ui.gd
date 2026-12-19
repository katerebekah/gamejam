class_name MinigameUI
## Small helpers the minigame scenes share: buttons and the Back button.

const SCREEN := Vector2(320, 180)


## A button at `pos` with `size` that calls `action` when pressed.
## Pass `b` to set up a Button subclass instead of a new Button.
static func button(parent: Node, text: String, pos: Vector2, size: Vector2, action: Callable, b: Button = null) -> Button:
	if b == null:
		b = Button.new()
	b.text = text
	b.position = pos
	b.size = size
	b.custom_minimum_size = size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(action)
	parent.add_child(b)
	# Sized before it joined the screen, it took the default theme's larger font.
	# Size it again now that it has the screen's 8 px font.
	b.size = size
	return b


## The "Back" button in the top right corner, also on Escape (ui_cancel).
## It steps out of the minigame with finish(false), so the action stays in the menu.
## It never takes keyboard focus, so Enter can't press it by accident.
static func back_button(minigame: Minigame) -> Button:
	var b := button(minigame, "Back", Vector2(SCREEN.x - 34, 2), Vector2(32, 12), func(): minigame.finish(false))
	b.focus_mode = Control.FOCUS_NONE
	return b


## A text label at `pos`.
static func label(parent: Node, text: String, pos: Vector2, size: Vector2, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = size
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## The number key (choose_1 ... choose_9) pressed in `event`, as an index from 0, or -1.
static func chosen_index(event: InputEvent, count: int) -> int:
	for i in mini(count, 9):
		if event.is_action_pressed("choose_%d" % (i + 1)):
			return i
	return -1
