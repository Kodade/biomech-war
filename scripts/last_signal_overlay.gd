extends CanvasLayer
## Own pause and results locally. Never open the match recap or save a temporary setup.
signal use_requested
var banner := Label.new()
var objective := Label.new()
var shade := ColorRect.new()
var headline := Label.new()
var detail := Label.new()
var resume := Button.new()
var retry := Button.new()
var finished := false
var use_key: Key = KEY_NONE
var use_pad: JoyButton = JOY_BUTTON_Y
var use_hint := ""
var _pause_use := Button.new()


## Marking a GUI event handled does not suppress actions polled by weapons.
## Pick unused inputs once per pilot without changing the player's bindings.
func _choose_inputs() -> void:
	var keys := []
	var buttons := []
	for action in InputMap.get_actions():
		if action.begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				keys.append(event.keycode)
				keys.append(event.physical_keycode)
			elif event is InputEventJoypadButton:
				buttons.append(event.button_index)
	for key in [KEY_E, KEY_H] + range(KEY_A, KEY_Z + 1) + range(KEY_F1, KEY_F12 + 1):
		if key not in keys:
			use_key = key
			break
	var names := {JOY_BUTTON_Y: "Y", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_STICK: "L3",
		JOY_BUTTON_X: "X", JOY_BUTTON_BACK: "Select", JOY_BUTTON_LEFT_SHOULDER: "LB",
		JOY_BUTTON_RIGHT_SHOULDER: "RB"}
	use_pad = JOY_BUTTON_INVALID
	for button in names:
		if button not in buttons:
			use_pad = button
			break
	var keyboard := OS.get_keycode_string(use_key) if use_key != KEY_NONE else "Esc > Use"
	use_hint = "[ %s / %s ]" % [keyboard, names.get(use_pad, "Start > Use")]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 90
	_choose_inputs()
	var strip := ColorRect.new()
	strip.color = Color("071422ed")
	strip.size = Vector2(700, 73)
	strip.position = Vector2(290, 10)
	add_child(strip)
	var rule := ColorRect.new()
	rule.color = Color("ffbf64")
	rule.size = Vector2(700, 2)
	strip.add_child(rule)
	_label(strip, banner, 6, 15, Color("91dfff"))
	_label(strip, objective, 31, 20, Color.WHITE)
	shade.color = Color("050e1bf2")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_label(shade, headline, 215, 40, Color("ffbf64"))
	_label(shade, detail, 290, 20, Color.WHITE)
	_button(_pause_use, "USE STATION", 360, _use_from_pause)
	_button(resume, "RESUME", 360, _resume)
	_button(retry, "RETRY PILOT", 420, _restart)
	_button(Button.new(), "MAIN MENU", 480, _leave)
	shade.hide()


func _label(parent: Control, label: Label, y: int, size_px: int, tint: Color) -> void:
	parent.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.position.y = y
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)


func _button(button: Button, title: String, y: int, action: Callable) -> void:
	button.text = title
	button.position = Vector2(490, y)
	button.size = Vector2(300, 48)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("132438") if state == "normal" else Color("255079")
		box.border_width_left = 4
		box.border_color = Color("5b7890") if state == "normal" else Color("ffbf64")
		button.add_theme_stylebox_override(state, box)
	button.pressed.connect(action)
	shade.add_child(button)


func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	var key: int = event.keycode if event is InputEventKey else KEY_NONE
	var pad: int = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	if key == KEY_ESCAPE or pad == JOY_BUTTON_START or (shade.visible and pad == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		if finished:
			_leave()
		elif shade.visible:
			_resume()
		else:
			show_panel("LAST SIGNAL   /   PAUSED", objective.text, false)
	elif not shade.visible and ((key != KEY_NONE and key == use_key)
			or (pad != JOY_BUTTON_INVALID and pad == use_pad)):
		get_viewport().set_input_as_handled()
		use_requested.emit()


func show_panel(title: String, report: String, ended := true) -> void:
	finished = ended
	headline.text = title
	detail.text = report
	_pause_use.visible = not ended and (use_pad == JOY_BUTTON_INVALID or use_key == KEY_NONE)
	resume.position.y = 300 if _pause_use.visible else 360
	detail.position.y = 266 if _pause_use.visible else 290
	resume.visible = not ended
	shade.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	(retry if ended else resume).grab_focus()


func _use_from_pause() -> void:
	_resume()
	use_requested.emit()


func _resume() -> void:
	shade.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false


func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _leave() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main.tscn")
