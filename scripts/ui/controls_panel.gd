extends VBoxContainer
## Fixed pages keep binding buttons visible at 720p without mouse scrolling.
signal closed
const PAGES := ["Movement", "Combat", "Equipment", "Weapon slots"]
const ROWS := 7
const HELP := "Choose a binding to change it.   •   Left stick moves, right stick looks.   •   Esc / Start pauses."
const SHORT_NAMES := {
	"On-screen keyboard": "Screen kbd", "MediaPrevious": "Media prev",
	"MediaRecord": "Media rec", "LaunchMedia": "Media app",
	"VolumeMute": "Mute", "VolumeDown": "Volume −", "VolumeUp": "Volume +",
}
var settings := GameConfig.controls
var page := 0
var cells: Array[Button] = []
var names: Array[Label] = []
var title := Label.new()
var status := Label.new()
var options := {}
var confirm := Button.new()
var cancel := Button.new()
var back := Button.new()
var header := HBoxContainer.new()
var pages: Array[Button] = []
var content := HBoxContainer.new()
var target := -1
var pending := ""
var resetting := false
var previous_focus: Control


func _ready() -> void:
	custom_minimum_size.x = 930
	add_theme_constant_override("separation", 14)
	add_child(header)
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.modulate = Color("8cd9ff")
	header.add_child(title)
	for direction in [-1, 1]:
		var button := Button.new()
		button.text = "‹  Previous" if direction < 0 else "Next  ›"
		button.custom_minimum_size = Vector2(125, 38)
		button.pressed.connect(_page.bind(direction))
		header.add_child(button)
		pages.append(button)
	add_child(HSeparator.new())
	add_child(content)
	content.add_theme_constant_override("separation", 20)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	for heading in ["Action", "Key / mouse", "Alternate", "Controller"]:
		var caption := Label.new()
		caption.text = heading
		caption.modulate = Color("8cd9ff")
		grid.add_child(caption)
	for row in ROWS + 1:
		var caption := Label.new()
		caption.custom_minimum_size.x = 160
		names.append(caption)
		grid.add_child(caption)
		for col in 3:
			var button := Button.new()
			button.custom_minimum_size = Vector2(127, 36)
			button.clip_text = true
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.focus_entered.connect(_describe_binding.bind(cells.size()))
			button.focus_exited.connect(_clear_description)
			button.pressed.connect(_capture.bind(cells.size()))
			cells.append(button)
			grid.add_child(button)
	# Page controls sit over the tuning column. Make them reachable directly
	# from the first binding row without navigating through the sliders.
	for i in 3:
		cells[i].focus_neighbor_top = cells[i].get_path_to(pages[0 if i == 0 else 1])
	for button in pages:
		button.focus_neighbor_bottom = button.get_path_to(cells[0])
	content.add_child(VSeparator.new())
	var tuning := VBoxContainer.new()
	tuning.size_flags_horizontal = SIZE_EXPAND_FILL
	content.add_child(tuning)
	for key in ["mouse_ads", "mouse_scope", "stick_ads", "stick_scope"]:
		var label := Label.new()
		tuning.add_child(label)
		var slider := HSlider.new()
		slider.custom_minimum_size.y = 24
		slider.min_value = 0.1
		slider.max_value = 2.0
		slider.step = 0.05
		slider.value_changed.connect(func(value: float):
			settings.options[key] = value
			label.text = "%s    %d%%" % [key.capitalize().replace("Ads", "ADS"), roundi(value * 100)]
		)
		options[key] = slider
		tuning.add_child(slider)
	tuning.add_child(HSeparator.new())
	var checks := {"toggle_ads":"Toggle aim", "toggle_crouch":"Toggle crouch", "guns_only":"Controller cycling • firearms only"}
	for key in checks:
		var check := CheckBox.new()
		check.text = checks[key]
		check.toggled.connect(func(enabled: bool): settings.options[key] = enabled)
		options[key] = check
		tuning.add_child(check)
	add_child(HSeparator.new())
	status.modulate = Color("ffc759")
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(status)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(footer)
	for button in [confirm, cancel, back]:
		button.custom_minimum_size = Vector2(190, 40)
		footer.add_child(button)
	confirm.pressed.connect(_confirm)
	cancel.text = "Cancel"
	cancel.pressed.connect(_finish)
	back.text = "Back to settings"
	back.pressed.connect(func(): closed.emit())
	_refresh()


func open() -> void:
	show()
	page = 0
	_refresh()
	cells[0].grab_focus()


func _page(direction: int) -> void:
	page = posmod(page + direction, PAGES.size())
	_refresh()


func _action(index: int) -> String:
	if index >= ROWS * 3:
		return "team_ping"
	return settings.ACTIONS.keys()[page * ROWS + floori(index / 3.0)]


func _refresh() -> void:
	title.text = "CONTROLS   /   %d of 4    •    %s" % [page + 1, PAGES[page]]
	for i in cells.size():
		cells[i].visible = i < ROWS * 3 or page == 2
		names[floori(i / 3.0)].visible = cells[i].visible
		var action := _action(i)
		names[floori(i / 3.0)].text = settings.ACTIONS[action]
		var full_name := settings.display(settings.bindings[action][i % 3])
		cells[i].tooltip_text = full_name
		cells[i].text = SHORT_NAMES.get(full_name, full_name)
	for key in options:
		if options[key] is HSlider:
			options[key].value = settings.options[key]
		else:
			options[key].set_pressed_no_signal(settings.options[key])
	status.text = HELP
	if is_inside_tree():
		var focused := cells.find(get_viewport().gui_get_focus_owner())
		if focused >= 0:
			_describe_binding(focused)
	confirm.text = "Reset controls"
	confirm.show()
	cancel.hide()
	back.show()


# Keep the grid fixed while giving keyboard and pad users the same full
# binding name as the mouse tooltip, including unfamiliar platform keys.
func _describe_binding(index: int) -> void:
	var full_name := cells[index].tooltip_text
	if full_name.length() > 9 or full_name != cells[index].text:
		status.text = "%s   /   %s     •     Enter or A to change" % [settings.ACTIONS[_action(index)], full_name]
	else:
		status.text = HELP


func _clear_description() -> void:
	if target < 0 and not resetting:
		status.text = HELP


func _capture(index: int) -> void:
	_lock_layout(true)
	target = index
	previous_focus = cells[index]
	status.text = "Press %s for %s   •   Esc / Start cancels" % [
		"a controller button or trigger" if index % 3 == 2 else "a key or mouse button",
		settings.ACTIONS[_action(index)]]
	confirm.hide()
	back.hide()
	cancel.show()
	cancel.grab_focus()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var listening := target >= 0 and pending == ""
	var start: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed
	# B is a valid gameplay binding, so use Start to cancel pad capture.
	var escape: bool = event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed
	var capture_pad := listening and target % 3 == 2
	var back_pressed: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed
	if start or escape or (not capture_pad and (back_pressed or event.is_action_pressed("ui_cancel"))):
		get_viewport().set_input_as_handled()
		if target >= 0 or resetting:
			_finish()
		else:
			closed.emit()
		return
	if not listening:
		return
	if event is InputEventMouseButton and cancel.get_global_rect().has_point(event.position):
		return
	get_viewport().set_input_as_handled()
	if not event is InputEventJoypadMotion and (not event.is_pressed() or event.is_echo()):
		return
	var code := settings.encode(event)
	if code == "" or settings.is_pad(code) != capture_pad:
		return
	if not settings.can_assign(_action(target), target % 3, code):
		status.text = "Choose another input. Wheel scrolling cannot hold an action.   •   Esc / Start cancels"
		return
	pending = code
	var other := settings.conflict(code)
	var old: String = settings.bindings[_action(target)][target % 3]
	if other == "" or old == code:
		_confirm()
		return
	confirm.text = "Move" if old == "" else "Swap"
	status.text = "%s uses %s. Swap with %s (%s)?" % [
		settings.ACTIONS[other], settings.display(code), settings.ACTIONS[_action(target)], settings.display(old)]
	if old == "":
		status.text = "Move %s to %s? %s will lose this binding." % [
			settings.display(code), settings.ACTIONS[_action(target)], settings.ACTIONS[other]]
	confirm.show()
	cancel.grab_focus()


func _confirm() -> void:
	if target >= 0:
		if not settings.assign(_action(target), target % 3, pending):
			pending = ""
			status.text = "Unsupported input. Try another or press Esc / Start to cancel."
			return
	elif resetting:
		settings.reset()
	else:
		_lock_layout(true)
		resetting = true
		previous_focus = confirm
		status.text = "Restore all bindings, aim speeds, toggles and controller cycling?"
		confirm.text = "Restore defaults"
		back.hide()
		cancel.show()
		cancel.grab_focus()
		return
	_finish()


func _lock_layout(locked: bool) -> void:
	for section in [header, content]:
		section.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if locked else FOCUS_BEHAVIOR_INHERITED
		section.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED if locked else MOUSE_BEHAVIOR_INHERITED
		section.modulate.a = 0.6 if locked else 1.0


func _finish() -> void:
	_lock_layout(false)
	target = -1
	resetting = false
	pending = ""
	_refresh()
	previous_focus.grab_focus()
