extends Minigame
## PLACEHOLDER minigame used by every minigame scene until the minigames stream
## replaces it. It shows its settings and three buttons: solve, make a wrong
## move, or step back.


func begin() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	var panel := ColorRect.new()
	panel.color = Color(0.1, 0.1, 0.2, 0.92)
	panel.position = Vector2(40, 16)
	panel.size = Vector2(240, 100)
	add_child(panel)
	var box := VBoxContainer.new()
	box.position = Vector2(8, 4)
	box.size = Vector2(224, 92)
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)
	var info := Label.new()
	info.text = "[stub %s]\n%s" % [scene_file_path.get_file().get_basename(), JSON.stringify(settings)]
	info.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	info.custom_minimum_size = Vector2(224, 0)
	box.add_child(info)
	var first := _button(box, "Solve it", func(): finish(true))
	_button(box, "Make a wrong move", report_wrong)
	_button(box, "Step back", func(): finish(false))
	first.grab_focus()


func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button
