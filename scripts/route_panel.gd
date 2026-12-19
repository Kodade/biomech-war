extends ColorRect
## Used both over deployment and inside the paused finish screen.
const Rules := preload("res://scripts/route_rules.gd")
const AMBER := Color("ffc759")
const ICE := Color("8cd9ff")
var column := VBoxContainer.new()
var field: LineEdit
var status: Label
var controls: Array[Control] = []
var _back: Callable


func _ready() -> void:
	color = Color("05080de8")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("0d1424")
	style.border_color = Color("547499")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	panel.add_child(column)
	column.custom_minimum_size.x = 520
	column.add_theme_constant_override("separation", 10)


func caption(title: String, pixels := 17, tint := Color("e6f2ff")) -> Label:
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", tint)
	column.add_child(label)
	return label


func plate() -> void:
	if not Rules.earned():
		caption("Finish a route to earn the Night Runner plate", 16, ICE)
		return
	var badge := caption("///   NIGHT RUNNER    •    " + GameConfig.player_name, 18, AMBER)
	var stripe := StyleBoxFlat.new()
	stripe.bg_color = Color("24385f")
	stripe.border_color = AMBER
	stripe.border_width_left = 4
	stripe.set_content_margin_all(6)
	badge.add_theme_stylebox_override("normal", stripe)


func button(title: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = title
	btn.custom_minimum_size.y = 42
	btn.pressed.connect(action)
	column.add_child(btn)
	controls.append(btn)
	return btn


func wire(back: Callable) -> void:
	_back = back
	for i in controls.size():
		var item := controls[i]
		item.focus_neighbor_top = item.get_path_to(controls[i - 1])
		item.focus_neighbor_bottom = item.get_path_to(controls[(i + 1) % controls.size()])
		item.focus_next = item.focus_neighbor_bottom
		item.focus_previous = item.focus_neighbor_top
		item.focus_neighbor_left = NodePath(".")
		item.focus_neighbor_right = NodePath(".")
		var outline := StyleBoxFlat.new()
		outline.draw_center = false
		outline.set_border_width_all(3)
		outline.border_color = AMBER
		item.add_theme_stylebox_override("focus", outline)
	controls[0].grab_focus()


func setup(launch: Callable, back: Callable) -> void:
	caption("SECTOR 7    /    WEEKLY ROUTE", 27, ICE)
	caption("Cross each beacon in order. Fastest time wins.\nSolo • Weapons offline • New code Mondays UTC")
	plate()
	button("Run this code", func():
		if Rules.valid(field.text):
			launch.call(field.text)
		else:
			_preview(field.text)
	)
	field = LineEdit.new()
	field.placeholder_text = "Enter a route code"
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.select_all_on_focus = true
	field.text_changed.connect(_preview)
	field.text_submitted.connect(func(_text): controls[0].grab_focus())
	column.add_child(field)
	controls.append(field)
	status = caption("", 17, AMBER)
	button("This week   /   Standard   •   5 gates", _weekly.bind(false))
	button("This week   /   Expert   •   6 precision gates", _weekly.bind(true))
	button("Copy route code", _copy)
	button("Back", back)
	_weekly(false)
	wire(back)


func _weekly(expert: bool) -> void:
	field.text = Rules.weekly(int(Time.get_unix_time_from_system()), expert)
	_preview(field.text)
	controls[0].grab_focus()


func _preview(code: String) -> void:
	if not Rules.valid(code):
		status.text = "Invalid code • Use S7-V1-S-000123 or choose a weekly route"
		return
	var best := Rules.best(code)
	status.text = "%s   /   %s" % ["Expert" if code.contains("-X-") else "Standard",
		"Best  " + Rules.clock(best) if best else "No local time yet"]


func _copy() -> void:
	_preview(field.text)
	if Rules.valid(field.text) and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(field.text)
		status.text += "   •   Copied"


func _input(event: InputEvent) -> void:
	var pad_back: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if event.is_action_pressed("ui_cancel") or pad_back:
		get_viewport().set_input_as_handled()
		_back.call()
	elif event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
