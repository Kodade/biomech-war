extends CanvasLayer
## Tactical FPS HUD: crosshair, hitmarker, HP & Vest Armor bars, ammo,
## kill counter, pickup toasts, and flashbang whiteout overlay.

var hp_bar: ProgressBar
var armor_bar: ProgressBar
var hp_label: Label
var armor_label: Label
var weapon_label: Label
var ammo_label: Label
var score_label: Label
var toast_label: Label
var hitmarker_label: Label
var flash_overlay: ColorRect
var damage_overlay: ColorRect

var _toast_timer: float = 0.0
var _hitmarker_timer: float = 0.0
var _flash_alpha: float = 0.0
var _damage_alpha: float = 0.0


func _ready() -> void:
	_build_ui()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.text = ""

	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0:
			hitmarker_label.visible = false

	if _flash_alpha > 0.0:
		_flash_alpha = max(0.0, _flash_alpha - delta * 0.45)
		flash_overlay.color = Color(0.95, 0.98, 1.0, _flash_alpha)

	if _damage_alpha > 0.0:
		_damage_alpha = max(0.0, _damage_alpha - delta * 1.6)
		damage_overlay.color = Color(0.85, 0.08, 0.08, _damage_alpha)


func _build_ui() -> void:
	# Flashbang full-screen whiteout
	flash_overlay = ColorRect.new()
	flash_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_overlay.color = Color(1, 1, 1, 0)
	add_child(flash_overlay)

	# Damage red flash
	damage_overlay = ColorRect.new()
	damage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_overlay.color = Color(0.85, 0.08, 0.08, 0)
	add_child(damage_overlay)

	# Center crosshair
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -16
	crosshair.offset_right = 16
	crosshair.offset_top = -16
	crosshair.offset_bottom = 16
	crosshair.add_theme_font_size_override("font_size", 24)
	crosshair.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0, 0.85))
	add_child(crosshair)

	# Hitmarker
	hitmarker_label = Label.new()
	hitmarker_label.text = "✕"
	hitmarker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hitmarker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hitmarker_label.set_anchors_preset(Control.PRESET_CENTER)
	hitmarker_label.offset_left = -20
	hitmarker_label.offset_right = 20
	hitmarker_label.offset_top = -20
	hitmarker_label.offset_bottom = 20
	hitmarker_label.add_theme_font_size_override("font_size", 28)
	hitmarker_label.visible = false
	add_child(hitmarker_label)

	# Top-left identity & score
	score_label = Label.new()
	score_label.position = Vector2(20, 16)
	score_label.add_theme_font_size_override("font_size", 16)
	score_label.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
	add_child(score_label)
	update_score()

	# Center-top toast notifications (pickups, kills)
	toast_label = Label.new()
	toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast_label.offset_top = 48
	toast_label.offset_bottom = 84
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 18)
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	add_child(toast_label)

	# Bottom-left HP & Vest Armor panel
	var vitals_box := VBoxContainer.new()
	vitals_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vitals_box.offset_left = 24
	vitals_box.offset_top = -108
	vitals_box.offset_right = 280
	vitals_box.offset_bottom = -20
	add_child(vitals_box)

	hp_label = Label.new()
	hp_label.text = "HP: 100"
	vitals_box.add_child(hp_label)

	hp_bar = ProgressBar.new()
	hp_bar.max_value = 100
	hp_bar.value = 100
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(240, 16)
	vitals_box.add_child(hp_bar)

	armor_label = Label.new()
	armor_label.text = "VEST ARMOR: 0"
	vitals_box.add_child(armor_label)

	armor_bar = ProgressBar.new()
	armor_bar.max_value = 100
	armor_bar.value = 0
	armor_bar.show_percentage = false
	armor_bar.custom_minimum_size = Vector2(240, 14)
	vitals_box.add_child(armor_bar)

	# Bottom-right Weapon & Ammo panel
	var ammo_box := VBoxContainer.new()
	ammo_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_box.offset_left = -310
	ammo_box.offset_top = -110
	ammo_box.offset_right = -24
	ammo_box.offset_bottom = -20
	add_child(ammo_box)

	weapon_label = Label.new()
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.add_theme_font_size_override("font_size", 20)
	weapon_label.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	ammo_box.add_child(weapon_label)

	ammo_label = Label.new()
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_size_override("font_size", 28)
	ammo_label.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	ammo_box.add_child(ammo_label)

	var hint := Label.new()
	hint.text = "[1]AR15 [2]MP5 [3]1911 [4]RPG [G]Frag [Q]Flash [R]Reload"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.65, 0.72, 0.8))
	ammo_box.add_child(hint)


func update_vitals(hp: float, armor: float) -> void:
	hp_bar.value = hp
	armor_bar.value = armor
	hp_label.text = "HP: %d" % int(ceil(hp))
	armor_label.text = "VEST ARMOR: %d" % int(ceil(armor))


func update_weapon(weapon_name: String, mag: int, reserve: int, is_reloading: bool) -> void:
	weapon_label.text = weapon_name
	if is_reloading:
		ammo_label.text = "RELOADING..."
	else:
		ammo_label.text = "%d / %d" % [mag, reserve]


func update_score() -> void:
	score_label.text = "SECTOR 7 RUINS  |  %s (%s)  |  KILLS: %d" % [
		GameConfig.character_gender,
		GameConfig.character_skin,
		GameConfig.kills,
	]


func show_toast(msg: String, duration: float = 2.5) -> void:
	toast_label.text = msg
	_toast_timer = duration


func show_hitmarker(is_headshot: bool) -> void:
	hitmarker_label.visible = true
	hitmarker_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.18, 0.18) if is_headshot else Color(1.0, 1.0, 1.0)
	)
	_hitmarker_timer = 0.14


func trigger_flashbang(intensity: float) -> void:
	_flash_alpha = clamp(max(_flash_alpha, intensity), 0.0, 1.0)


func trigger_damage_flash() -> void:
	_damage_alpha = 0.45
