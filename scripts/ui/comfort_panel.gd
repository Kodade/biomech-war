extends VBoxContainer
## Drop into a settings column. Changes are live for the mixer and preview.
## HUDs pick up the saved presentation when a match starts.
var sliders := {}
var samples := {}
var _values := {}
var _color := Button.new()
var _bold := CheckBox.new()
var _large := CheckBox.new()
var _dark := CheckBox.new()
var _preview := ColorRect.new()
var _prompt := Label.new()


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var order: Array[Control] = []
	for bus in ProfileManager.comfort.levels:
		_add_level(bus)
		order.append(samples[bus])
		order.append(sliders[bus])
	add_child(HSeparator.new())
	var row := HBoxContainer.new()
	add_child(row)
	var title := Label.new()
	title.text = "Reticle"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(title)
	_color.custom_minimum_size.x = 100
	_color.tooltip_text = "Cycle reticle color"
	row.add_child(_color)
	_color.pressed.connect(func():
		var prefs := ProfileManager.comfort
		prefs.reticle = (prefs.reticle + 1) % prefs.COLORS.size()
		_commit()
	)
	_toggle(row, _bold, "Bold", "bold")
	_preview.color = Color("#091221")
	_preview.custom_minimum_size.y = 96
	_preview.draw.connect(_draw_preview)
	add_child(_preview)
	_prompt.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.text = "Ammo collected"
	_preview.add_child(_prompt)
	_toggle(self, _large, "Larger HUD & prompts", "large_text")
	_toggle(self, _dark, "Dark flashbang", "dark_flash")
	var hint := Label.new()
	hint.text = "Same duration and obscuration."
	hint.add_theme_color_override("font_color", Color("#b5cde1"))
	add_child(hint)
	# Sliders consume horizontal actions, so every control has a vertical route.
	order.append_array([_color, _bold, _large, _dark])
	for i in range(1, order.size()):
		order[i - 1].focus_neighbor_bottom = order[i - 1].get_path_to(order[i])
		order[i].focus_neighbor_top = order[i].get_path_to(order[i - 1])
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			AudioManager.stop_sample()
	)
	refresh()


func _add_level(bus: String) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = bus
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	var value := Label.new()
	value.custom_minimum_size.x = 62
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.add_theme_color_override("font_color", Color("#8cd9ff"))
	_values[bus] = value
	row.add_child(value)
	var sample := Button.new()
	sample.text = "Sample"
	sample.tooltip_text = "Play %s sample" % bus
	sample.pressed.connect(AudioManager.play_sample.bind(bus))
	row.add_child(sample)
	samples[bus] = sample
	var slider := HSlider.new()
	slider.custom_minimum_size.y = 24
	slider.step = 5
	slider.value_changed.connect(func(level: float):
		ProfileManager.comfort.levels[bus] = int(level)
		ProfileManager.comfort.apply_audio()
		value.text = "%d%%" % level
		ProfileManager.save_profile()
	)
	add_child(slider)
	sliders[bus] = slider


func _toggle(parent: Control, button: CheckBox, title: String, key: String) -> void:
	button.text = title
	parent.add_child(button)
	button.toggled.connect(func(enabled: bool):
		ProfileManager.comfort.set(key, enabled)
		_commit()
	)


func _commit() -> void:
	refresh()
	ProfileManager.save_profile()


func refresh() -> void:
	var settings := ProfileManager.comfort
	for bus in sliders:
		sliders[bus].set_value_no_signal(settings.levels[bus])
		_values[bus].text = "%d%%" % settings.levels[bus]
	_color.text = settings.COLOR_NAMES[settings.reticle] + "  ›"
	_bold.set_pressed_no_signal(settings.bold)
	_large.set_pressed_no_signal(settings.large_text)
	_dark.set_pressed_no_signal(settings.dark_flash)
	_prompt.add_theme_font_size_override("font_size", settings.text_size(18))
	_prompt.offset_top = -36
	_preview.queue_redraw()


func _draw_preview() -> void:
	var settings := ProfileManager.comfort
	var center := Vector2(roundf(_preview.size.x / 2), 31)
	var bar := settings.bar_size()
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var extent := bar if direction.x == 0 else Vector2(bar.y, bar.x)
		var point: Vector2 = center + direction * (settings.HIP_GAP + bar.y / 2)
		_preview.draw_rect(Rect2(point - extent / 2, extent), settings.COLORS[settings.reticle])
