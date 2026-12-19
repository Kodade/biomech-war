extends ColorRect
## A single focus loop covers the current page. Rebuilding a page discards
## unconfirmed edits, so Cancel never writes a name or replaces a slot.
var _menu: Control
var _origin: Button
var _body := VBoxContainer.new()
var _rows: Array = []
var _options := ProfileManager.deployment_options
var _slot := 0
var _return_row := -1


func open(menu: Control, origin: Button, practice: bool) -> void:
	_menu = menu
	_origin = origin
	color = Color("060e1cec")
	menu.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", menu._make_box(Color("101e30"), Color("516880"), 1, 6))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	_body.custom_minimum_size.x = 740
	_body.add_theme_constant_override("separation", 12)
	margin.add_child(_body)
	if practice:
		_practice()
	else:
		_kits()


func _page(title: String) -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_rows.clear()
	var heading := _label(title)
	_menu._apply_heading_font(heading, 24)
	heading.add_theme_color_override("font_color", Color("8cd9ff"))


func _label(value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(label)
	return label


func _button(title: String, action: Callable, parent: Control = _body) -> Button:
	var button := Button.new()
	button.text = title
	button.clip_text = true
	button.custom_minimum_size.y = 40
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(button)
	button.pressed.connect(action)
	if parent == _body:
		_rows.append([button])
	return button


func _focus(first: Control) -> void:
	_menu._wire_column_rows(_rows, null, null)
	var flat: Array = []
	for row in _rows:
		flat.append_array(row)
	for i in flat.size():
		var field: Control = flat[i]
		field.focus_previous = field.get_path_to(flat[i - 1])
		field.focus_next = field.get_path_to(flat[(i + 1) % flat.size()])
		if field.focus_neighbor_left.is_empty():
			field.focus_neighbor_left = field.get_path_to(field)
		if field.focus_neighbor_right.is_empty():
			field.focus_neighbor_right = field.get_path_to(field)
	first.grab_focus()


func _practice() -> void:
	_page("PRACTICE   /   SECTOR 7")
	var timer := CheckBox.new()
	timer.text = "Show elapsed time and target"
	timer.button_pressed = _options.show_timer
	timer.toggled.connect(func(enabled: bool):
		_options.show_timer = enabled
		ProfileManager.save_profile())
	_body.add_child(timer)
	_rows.append([timer])
	_label("Guided   /   Follow the markers, then try both power weapons against a Recruit.")
	_button("Start guided practice", _start.bind(false))
	_label("Unguided   /   Find the power crate from a different start. No markers or combat.\nYour latest time is saved locally, even with the timer hidden.")
	if _options.last_crate_seconds >= 0:
		_label("Last unguided run   /   %.2f seconds" % _options.last_crate_seconds)
	_button("Start unguided run", _start.bind(true))
	_button("Back", _close)
	_focus(timer)


func _start(unguided: bool) -> void:
	_close()
	_menu._on_practice_pressed(unguided)


func _kits() -> void:
	var focus_row := maxi(0, _return_row)
	_return_row = -1
	_page("CUSTOMIZE   /   SAVED KITS")
	var selector := OptionButton.new()
	selector.fit_to_longest_item = false
	for i in _options.kits.size():
		selector.add_item("%d    /    %s" % [i + 1, _options.kits[i].title])
	selector.select(_slot)
	_body.add_child(selector)
	_rows.append([selector])
	var preview := _label(_options.preview(_slot))
	selector.item_selected.connect(func(index: int):
		_slot = index
		preview.text = _options.preview(index))
	var apply_title := "Apply kit"
	if not NetworkManager.is_host():
		apply_title = "Apply opening gun only   /   Host controls rules"
	elif GameConfig.private_yard:
		apply_title = "Apply kit   /   Leave Switchyard"
	elif not NetworkManager.rotation.itinerary.is_empty():
		apply_title = "Apply kit   /   Keep rotation arena"
	_button(apply_title, _apply)
	_button("Rename", _rename)
	if not GameConfig.is_signal_theft() and not GameConfig.is_switchyard():
		_button("Overwrite with current setup…", _confirm)
	_button("Back", _close)
	_focus(_rows[focus_row][0])


func _apply() -> void:
	if _menu._joining() or Deployment.visible:
		return
	_options.apply(_slot)
	_menu._load_selections_from_config()
	_menu._refresh_summary()
	_menu._refresh_lobby()
	_menu._save_profile_now()
	_close()


func _confirm() -> void:
	_return_row = 3
	_page("REPLACE SAVED KIT?")
	_label("Replace %s with your current setup?" % _options.kits[_slot].title)
	_label(_options.describe(_options.current_setup()))
	var cancel := _button("Cancel", _kits)
	_button("Overwrite", func():
		_options.overwrite(_slot)
		ProfileManager.save_profile()
		_kits())
	_focus(cancel)


func _rename() -> void:
	_return_row = 2
	_page("RENAME KIT")
	var edit := LineEdit.new()
	edit.max_length = _options.NAME_LIMIT
	edit.text = _options.kits[_slot].title
	_body.add_child(edit)
	_rows.append([edit])
	# On-screen keys let a controller finish the entire edit on desktop.
	for letters in ["ABCDEFGHI", "JKLMNOPQR", "STUVWXYZ-", "1234567890"]:
		var row := HBoxContainer.new()
		_body.add_child(row)
		for letter in letters:
			_button(letter, func(): edit.text = (edit.text + letter).left(edit.max_length), row)
		_rows.append(row.get_children())
	var tools := HBoxContainer.new()
	_body.add_child(tools)
	_button("Clear", edit.clear, tools)
	_button("Space", func(): edit.text = (edit.text + " ").left(edit.max_length), tools)
	_button("Delete", func(): edit.text = edit.text.left(-1), tools)
	_rows.append(tools.get_children())
	var save := func():
		var kit := _options.kits[_slot]
		kit.title = _options.clean_title(edit.text, kit.title)
		ProfileManager.save_profile()
		_kits()
	edit.text_submitted.connect(func(_text: String): save.call())
	_button("Save name", save)
	_button("Cancel", _kits)
	_focus(tools.get_child(0))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var pad_back: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed
	if event.is_action_pressed("ui_cancel") or pad_back:
		get_viewport().set_input_as_handled()
		if _return_row >= 0:
			_kits()
		else:
			_close()


func _close() -> void:
	hide()
	if _origin.is_visible_in_tree():
		_origin.grab_focus()
	queue_free()
