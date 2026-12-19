extends ColorRect
## One temporary focus loop, including Tab and the controller D-pad.
signal launch(teams: bool, split: bool, reverse: bool)

var _previous: Control
var _buttons: Array[Button] = []


func _ready() -> void:
	_previous = get_viewport().gui_get_focus_owner()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("030815ed")
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	center.add_child(stack)
	var online := NetworkManager.is_multiplayer_active()
	_line(stack, "PRIVATE HOST    /    NO BOTS    /    NO CAREER" if online else "EXPERIMENTAL    /    PRIVATE OFFLINE    /    NO CAREER", 15, Color("ffc759"))
	_line(stack, "SWITCHYARD 12", 34, Color("e6f2ff"))
	_line(stack, "Classic     •     Both weapons at Dispatch\nSplit Power     •     RPG-7 in Mail Car, Phase-40 in Trench\nAmmo at Dispatch in Split Power. Cache reminders every minute.", 17, Color("b8d8ff"))
	var teams := _choice(stack, "DUEL   /   2 PLAYERS" if online else "DUEL   /   1 BOT", "2v2   /   4 PLAYERS" if online else "2v2   /   3 BOTS")
	var split := _choice(stack, "CLASSIC", "SPLIT POWER")
	var reverse := _choice(stack, "START   /   END A", "START   /   END B")
	if online:
		_line(stack, "Start end for host in Duel or Resistance in 2v2. Ends swap on rematch.", 15, Color("ffc759"))
		if GameConfig.private_yard:
			teams.button_pressed = GameConfig.is_tdm()
			split.button_pressed = GameConfig.split_power
			reverse.button_pressed = GameConfig.reverse_yard
	var deploy := _button(stack, "APPLY TO LOBBY" if online else "DEPLOY")
	deploy.pressed.connect(func():
		launch.emit(teams.button_pressed, split.button_pressed, reverse.button_pressed)
		_close()
	)
	_button(stack, "BACK").pressed.connect(_close)
	for i in _buttons.size():
		var button := _buttons[i]
		button.focus_previous = button.get_path_to(_buttons[i - 1])
		button.focus_next = button.get_path_to(_buttons[(i + 1) % _buttons.size()])
		button.focus_neighbor_top = button.focus_previous
		button.focus_neighbor_bottom = button.focus_next
		button.focus_neighbor_left = NodePath(".")
		button.focus_neighbor_right = NodePath(".")
	teams.grab_focus()


func _line(stack: VBoxContainer, title: String, size_px: int, tint: Color) -> void:
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)
	stack.add_child(label)


func _choice(stack: VBoxContainer, off: String, on: String) -> Button:
	var button := _button(stack, off)
	button.toggle_mode = true
	button.toggled.connect(func(active: bool): button.text = on if active else off)
	return button


func _button(stack: VBoxContainer, title: String) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(520, 46)
	stack.add_child(button)
	_buttons.append(button)
	return button


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if is_instance_valid(_previous) and _previous.is_inside_tree():
		_previous.grab_focus()
	queue_free()
