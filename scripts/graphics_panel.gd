extends VBoxContainer
## Shared by Settings and the pause menu. The latter leaves the actual game
## camera visible so players can judge distant edges and lighting in place.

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
	add_theme_constant_override("separation", 10)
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
	add_child(scale_slider)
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
	add_child(_resolution)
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
	add_child(fps)
	fps.toggled.connect(func(enabled: bool):
		graphics.show_fps = enabled
		_commit()
	)
	get_window().size_changed.connect(_resize)
	visibility_changed.connect(_on_visibility_changed)
	refresh()


func _row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	add_child(row)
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
	elif not _settle.is_stopped():
		_commit()


func refresh() -> void:
	var graphics := GameConfig.graphics
	shake.set_value_no_signal(GameConfig.get_camera_shake_scale() * 100.0)
	_update_shake_label()
	scale_slider.set_value_no_signal(graphics.scale_percent)
	samples.select(graphics.msaa)
	fps.set_pressed_no_signal(graphics.show_fps)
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
