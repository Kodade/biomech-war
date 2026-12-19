extends ColorRect
## Shared trial picker. The menu owns scene changes and rechecks admission.
signal kit_selected(session: int)
signal weekly_selected
signal pilot_selected
signal switchyard
signal support(map_id: String, choice: int)
signal signal_theft

const Maps := preload("res://scripts/map_registry.gd")
var _previous: Control
var _stack: VBoxContainer
var _controls: Array[Control] = []
var _in_support := false


func _ready() -> void:
	_previous = get_viewport().gui_get_focus_owner()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("030815f5")
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_stack = VBoxContainer.new()
	# Seven single-line entries plus Back fit in the 720p design viewport.
	_stack.custom_minimum_size.x = 780
	_stack.add_theme_constant_override("separation", 6)
	center.add_child(_stack)
	_catalog()


func _page(title: String, note: String) -> void:
	for child in _stack.get_children():
		_stack.remove_child(child)
		child.queue_free()
	_controls.clear()
	_label(title, 32, Color("e6f2ff"))
	_label(note, 15, Color("ffc759"))
	_stack.add_child(HSeparator.new())


func _catalog() -> void:
	_in_support = false
	var online := NetworkManager.is_multiplayer_active()
	_page("FIELD TRIALS", "PRIVATE LOBBY   /   HOST SETTINGS" if online else "EXPERIMENTAL   /   NO CAREER CREDIT")
	if not online:
		_trial("Switchyard", "SWITCHYARD 12    /    SOLO", "Duel or 2v2 in a rail yard. Choose your side and try Split Power.", _open_yard)
		_trial("Support", "CO-OP SUPPORT    /    SOLO", "Face the Splicer, replace frag with an Arc clamp, or try both.", _support_page)
		_trial("Echo", "ECHO PUCK    /    SECTOR 7", "Quick Flash now throws a decoy. Shoot it or wait for the click. Four minutes or 10 kills.", _kit.bind(GameConfig.SoloSession.ECHO))
		_trial("Carbine", "R-6 CARBINE    /    SECTOR 7", "Tap to fire. 12 rounds, 42 damage, four shots per second. Four minutes or 10 kills.", _kit.bind(GameConfig.SoloSession.R6))
		_trial("Weekly", "WEEKLY ROUTE    /    SECTOR 7", "Race five or six gates, share your code and earn a local plate.", _weekly)
		_trial("Pilot", "LAST SIGNAL    /    BIO-VAULT", "Copy iris data, choose a route and carry the core to the relay with your 1911.", _pilot)
	if online and NetworkManager.is_public_room:
		_label("Turn off public listing in the lobby to play private trials.", 17, Color("b8d8ff"))
	else:
		_trial("Signal", "SIGNAL THEFT    /    SOLO OR PRIVATE LOBBY", "Hold the moving signal on Deadlock Bridge. First to 90 in five minutes. Tap to ping, hold for orders.", _select_signal)
		if NetworkManager.can_select_yard():
			_trial("Switchyard", "SWITCHYARD 12    /    PRIVATE", "Duel or 2v2 with friends. No bots or career credit. Ends swap after each round.", _open_yard)
	_finish_page()


func _support_page() -> void:
	_in_support = true
	_page("CO-OP SUPPORT", "SOLO   /   10 WAVES   /   NO CAREER CREDIT")
	_label("Choose an arena, then select a trial to deploy.", 17, Color("b8d8ff"))
	var arena := OptionButton.new()
	arena.name = "Arena"
	for entry in Maps.MAPS:
		arena.add_item(entry.name)
	arena.select(maxi(0, Maps.get_all_ids().find(GameConfig.selected_map_id)))
	_stack.add_child(arena)
	_controls.append(arena)
	_trial("Splicer", "SPLICER", "Wave 4 adds a repair bot. Break its link by cutting line of sight.", _deploy.bind(arena, GameConfig.SupportTrial.SPLICER))
	_trial("Arc", "ARC CLAMP", "Replace frag with a clamp that interrupts attacks and repairs.", _deploy.bind(arena, GameConfig.SupportTrial.ARC))
	_trial("Both", "SPLICER + ARC CLAMP", "Take the clamp into the Splicer encounter.", _deploy.bind(arena, GameConfig.SupportTrial.BOTH))
	_finish_page()


func _label(title: String, pixels: int, tint: Color) -> void:
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", tint)
	_stack.add_child(label)


func _trial(id: String, title: String, detail: String, action: Callable) -> void:
	var button := Button.new()
	button.name = id
	button.text = title
	button.custom_minimum_size.y = 40
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	_stack.add_child(button)
	_controls.append(button)
	if detail != "":
		_label(detail, 15, Color("b8d8ff"))


func _finish_page() -> void:
	_stack.add_child(HSeparator.new())
	_trial("Back", "BACK    /    ESC  ·  B", "", _back)
	for i in _controls.size():
		var control := _controls[i]
		control.focus_previous = control.get_path_to(_controls[i - 1])
		control.focus_next = control.get_path_to(_controls[(i + 1) % _controls.size()])
		control.focus_neighbor_top = control.focus_previous
		control.focus_neighbor_bottom = control.focus_next
		control.focus_neighbor_left = NodePath(".")
		control.focus_neighbor_right = NodePath(".")
	_controls.front().grab_focus()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		_back()


func _back() -> void:
	if _in_support:
		_catalog()
		_stack.get_node("Support").grab_focus()
	else:
		_close()


func _close() -> void:
	hide()
	if is_instance_valid(_previous) and _previous.is_visible_in_tree():
		_previous.grab_focus()
	queue_free()


func _kit(session: int) -> void:
	_close()
	kit_selected.emit(session)


func _weekly() -> void:
	_close()
	weekly_selected.emit()


func _pilot() -> void:
	_close()
	pilot_selected.emit()


func _open_yard() -> void:
	_close()
	switchyard.emit()


func _select_signal() -> void:
	_close()
	signal_theft.emit()


func _deploy(arena: OptionButton, choice: int) -> void:
	_close()
	support.emit(Maps.MAPS[arena.selected].id, choice)
