extends VBoxContainer
## Shared by Settings and the pause menu. The latter leaves the actual game
## camera visible so players can judge distant edges and lighting in place.

const Calibration := preload("res://scripts/foundry_calibration.gd")
var more := Button.new()
var _basic := VBoxContainer.new()
var _advanced := VBoxContainer.new()
var _effects: Array[HSlider] = []
var _values: Array[Label] = []
var _shadows := CheckBox.new()
var _test := Button.new()
var _result := Label.new()
var _apply := Button.new()
var _picture := TextureRect.new()
var _run: Calibration
var _proposal := {}

const ICE := Color("#8cd9ff")
var preset := OptionButton.new()
var scale_slider := HSlider.new()
var samples := OptionButton.new()
var fps := CheckBox.new()
var shake := HSlider.new()
var _shake_value := Label.new()
var _resolution := Label.new()
var _percentage := Label.new()
var _frame: TextureRect
var _preview: SubViewport
var _settle := Timer.new()


func _ready() -> void:
	add_theme_constant_override("separation", 5)
	add_child(_basic)
	_basic.add_theme_constant_override("separation", 5)
	var graphics := GameConfig.graphics
	var row := _row("Preset")
	for title in graphics.PRESETS:
		preset.add_item(title)
	preset.add_item("Custom")
	preset.set_item_disabled(graphics.PRESETS.size(), true)
	row.add_child(preset)
	preset.item_selected.connect(func(index: int):
		graphics.select_preset(index)
		_commit()
	)

	_row("3D Render Scale").add_child(_percentage)
	_percentage.add_theme_color_override("font_color", ICE)
	scale_slider.min_value = graphics.MIN_SCALE
	scale_slider.max_value = 100
	scale_slider.step = 1
	scale_slider.custom_minimum_size.y = 24
	_basic.add_child(scale_slider)
	scale_slider.value_changed.connect(func(value: float):
		graphics.scale_percent = int(value)
		_update_labels()
		_settle.start()
	)
	scale_slider.drag_ended.connect(func(changed: bool):
		if changed and not _settle.is_stopped():
			_commit()
	)
	# Reallocating a full set of render targets on every pointer event stutters.
	_settle.one_shot = true
	_settle.wait_time = 0.15
	_settle.timeout.connect(_commit)
	add_child(_settle)

	_resolution.add_theme_font_size_override("font_size", 14)
	_resolution.add_theme_color_override("font_color", ICE)
	_basic.add_child(_resolution)
	_row("Anti-aliasing").add_child(samples)
	for title in ["Off", "2× MSAA", "4× MSAA"]:
		samples.add_item(title)
	samples.item_selected.connect(func(index: int):
		graphics.msaa = index
		_commit()
	)
	var motion := _row("Camera Shake")
	shake.custom_minimum_size = Vector2(150, 24)
	shake.max_value = 100
	shake.step = 1
	shake.tooltip_text = "Adjust sprint, landing and impact motion. Set to zero for a steady camera."
	motion.add_child(shake)
	_shake_value.custom_minimum_size.x = 54
	_shake_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_shake_value.add_theme_color_override("font_color", ICE)
	motion.add_child(_shake_value)
	shake.value_changed.connect(func(value: float):
		GameConfig.camera_shake_scale = value / 100.0
		_update_shake_label()
		_settle.start()
	)
	fps.text = "Show FPS in match"
	_basic.add_child(fps)
	fps.toggled.connect(func(enabled: bool):
		graphics.show_fps = enabled
		_commit()
	)
	_build_advanced()
	get_window().size_changed.connect(_window_resized)
	visibility_changed.connect(_on_visibility_changed)
	refresh()


func _row(title: String, parent: VBoxContainer = _basic) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(label)
	return row


## Reuse the operator's world and animation without building another rig.
func add_preview(source: Camera3D) -> void:
	_frame = TextureRect.new()
	_frame.custom_minimum_size.y = 160
	_frame.size_flags_vertical = SIZE_EXPAND_FILL
	_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_frame)
	_preview = SubViewport.new()
	_preview.world_3d = source.get_world_3d()
	_frame.add_child(_preview)
	_frame.texture = _preview.get_texture()
	_frame.resized.connect(_resize)
	var camera := Camera3D.new()
	camera.transform = source.transform
	camera.fov = source.fov
	# The settings camera gets its own backdrop. Leave the menu rig unchanged.
	camera.environment = source.get_world_3d().environment.duplicate()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("#172b40")
	_preview.add_child(camera)


func _window_resized() -> void:
	if _run != null or not _proposal.is_empty():
		_cancel_test()
	_resize()


func _resize() -> void:
	if not is_visible_in_tree():
		return
	if _preview != null:
		# Size the preview in backing pixels before applying the chosen 3D scale.
		_preview.size = Vector2i((_frame.size * get_window().get_final_transform().get_scale()).round())
	_update_labels()


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		refresh()
	else:
		_show_advanced(false)
		if not _settle.is_stopped():
			_commit()


func refresh() -> void:
	# Calibration replaces the 3D view. A network match keeps running in its menu.
	_test.disabled = NetworkManager.is_multiplayer_active() or NetworkManager.is_join_pending()
	_test.text = "Performance test • offline only" if _test.disabled else "Run Foundry performance test"
	var graphics := GameConfig.graphics
	shake.set_value_no_signal(GameConfig.get_camera_shake_scale() * 100.0)
	_update_shake_label()
	scale_slider.set_value_no_signal(graphics.scale_percent)
	samples.select(graphics.msaa)
	fps.set_pressed_no_signal(graphics.show_fps)
	for i in _effects.size():
		_effects[i].set_value_no_signal(graphics.get(graphics.EFFECTS[i]))
		_values[i].text = "%d%%" % _effects[i].value
	_shadows.set_pressed_no_signal(graphics.bath_shadows)
	_resize()
	if _preview != null:
		graphics.apply(_preview)


func _update_shake_label() -> void:
	_shake_value.text = "Off" if shake.value == 0 else "%d%%" % int(shake.value)


func _update_labels() -> void:
	var graphics := GameConfig.graphics
	var index := graphics.preset_index()
	preset.select(index if index >= 0 else graphics.PRESETS.size())
	_percentage.text = "%d%%" % graphics.scale_percent
	# Convert the logical canvas to pixels once, excluding the letterbox bars.
	var window := get_window()
	var size := (window.get_visible_rect().size * window.get_final_transform().get_scale()).round()
	var scaled := Vector2i(size * (graphics.scale_percent / 100.0))
	_resolution.text = "3D  %d × %d     HUD  %d × %d" % [scaled.x, scaled.y, size.x, size.y]


func _commit() -> void:
	_settle.stop()
	GameConfig.graphics.apply(get_window())
	refresh()
	ProfileManager.save_profile()


func _build_advanced() -> void:
	add_child(_advanced)
	_advanced.hide()
	var graphics := GameConfig.graphics
	for title in ["Bodycam grain", "Color fringing", "Vignette"]:
		var row := _row(title, _advanced)
		var slider := HSlider.new()
		slider.custom_minimum_size = Vector2(140, 24)
		var key: String = graphics.EFFECTS[_effects.size()]
		_effects.append(slider)
		row.add_child(slider)
		var value := Label.new()
		value.custom_minimum_size.x = 54
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_color_override("font_color", ICE)
		row.add_child(value)
		_values.append(value)
		slider.value_changed.connect(func(percent: float):
			graphics.set(key, int(percent))
			value.text = "%d%%" % percent
			graphics.visuals_changed.emit()
			_settle.start()
		)
	_shadows.text = "Foundry bath shadows"
	_advanced.add_child(_shadows)
	_shadows.toggled.connect(func(enabled: bool):
		graphics.bath_shadows = enabled
		graphics.visuals_changed.emit()
		_commit()
	)
	_test.text = "Run Foundry performance test"
	_test.pressed.connect(_start_test)
	_advanced.add_child(_test)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.custom_minimum_size.y = 134
	_picture.hide()
	add_child(_picture)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.add_theme_font_size_override("font_size", 15)
	_result.hide()
	add_child(_result)
	_apply.text = "Apply recommendation"
	_apply.hide()
	_apply.pressed.connect(_apply_proposal)
	add_child(_apply)
	add_child(more)
	more.text = "Bodycam, shadows & performance"
	more.pressed.connect(func():
		if _result.visible:
			_cancel_test()
		else:
			_show_advanced(not _advanced.visible)
	)
	fps.focus_neighbor_bottom = fps.get_path_to(more)
	var controls: Array[Control] = [_effects[0], _effects[1], _effects[2], _shadows, _test, more]
	for i in range(controls.size() - 1):
		controls[i].focus_neighbor_bottom = controls[i].get_path_to(controls[i + 1])
		controls[i + 1].focus_neighbor_top = controls[i + 1].get_path_to(controls[i])
	more.focus_neighbor_top = more.get_path_to(fps)


func _show_advanced(enabled: bool) -> void:
	_clear_test()
	_basic.visible = not enabled
	_advanced.visible = enabled
	more.text = "Back to graphics" if enabled else "Bodycam, shadows & performance"
	more.focus_neighbor_top = more.get_path_to(_test if enabled else fps)
	if is_visible_in_tree():
		var last := _shadows if _test.disabled else _test
		_shadows.focus_neighbor_bottom = _shadows.get_path_to(more if _test.disabled else _test)
		if enabled:
			more.focus_neighbor_top = more.get_path_to(last)
		(_effects[0] if enabled else more).grab_focus()


# Back unwinds one layer before closing Settings or resuming a paused match.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (_advanced.visible or _result.visible):
		return
	var pad_back: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if pad_back or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _result.visible:
			_cancel_test()
		else:
			_show_advanced(false)


func _start_test() -> void:
	if NetworkManager.is_multiplayer_active() or NetworkManager.is_join_pending():
		return
	if not _settle.is_stopped():
		_commit()
	_advanced.hide()
	more.text = "Cancel"
	more.focus_neighbor_top = more.get_path_to(more)
	more.grab_focus()
	_result.show()
	if DisplayServer.get_name() == "headless":
		_result.text = "A rendering display is required."
		return
	if _frame != null:
		_frame.hide()
	_run = Calibration.new()
	_run.stage_changed.connect(func(description: String): _result.text = description)
	_run.finished.connect(_report)
	add_child(_run)
	_picture.texture = _run.get_texture()
	_picture.show()


func _report(times: Array) -> void:
	_advanced.hide()
	_result.show()
	_stop_rendering()
	var g := GameConfig.graphics
	_proposal = Calibration.recommend(times, g.scale_percent, g.msaa, g.bath_shadows)
	_result.text = "95th percentile · shadows on / off\nFloor %.1f / %.1f ms\nBridge %.1f / %.1f ms" % times
	_result.text += "\nSuggested: %d%% · %s · shadows %s" % [
		_proposal.scale, ["AA off", "2× MSAA", "4× MSAA"][_proposal.msaa],
		"on" if _proposal.shadows else "off"]
	if _proposal.scale == g.scale_percent and _proposal.msaa == g.msaa and _proposal.shadows == g.bath_shadows:
		_result.text += "\nKeep current settings"
		more.text = "Done"
	else:
		_apply.show()
		more.focus_neighbor_top = more.get_path_to(_apply)
		_apply.focus_neighbor_bottom = _apply.get_path_to(more)


func _apply_proposal() -> void:
	if _proposal.is_empty():
		return
	var g := GameConfig.graphics
	g.scale_percent = _proposal.scale
	g.msaa = _proposal.msaa
	g.bath_shadows = _proposal.shadows
	g.visuals_changed.emit()
	_cancel_test()
	_commit()


func _stop_rendering() -> void:
	if _frame != null:
		_frame.show()
	_picture.hide()
	_picture.texture = null
	if _run != null:
		_run.finished.disconnect(_report)
		_run.queue_free()
		_run = null


func _clear_test() -> void:
	_stop_rendering()
	_proposal = {}
	_apply.hide()
	_result.hide()


func _cancel_test() -> void:
	_show_advanced(true)
	_test.grab_focus()
