extends CanvasLayer
## Tactical FPS HUD: dynamic 4-bar crosshair, polished hitmarker, live kill feed,
## HP & Vest Armor bars, ammo, kill counter, pickup toasts, and flashbang whiteout.

const CROSSHAIR_THICKNESS: float = 2.0
const CROSSHAIR_LENGTH: float = 10.0
const CROSSHAIR_HIP_GAP: float = 8.0
const CROSSHAIR_ADS_GAP: float = 3.0
const CROSSHAIR_MAX_BLOOM: float = 36.0
const KILL_FEED_MAX_ENTRIES: int = 4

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
var kill_feed_box: VBoxContainer

var _crosshair_root: Control
var _ch_top: ColorRect
var _ch_bottom: ColorRect
var _ch_left: ColorRect
var _ch_right: ColorRect
var _crosshair_bloom: float = 0.0
var _crosshair_gap: float = CROSSHAIR_HIP_GAP
var _is_ads: bool = false

var _toast_timer: float = 0.0
var _hitmarker_timer: float = 0.0
var _hitmarker_duration: float = 0.14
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
			hitmarker_label.modulate.a = 1.0
		else:
			# Smooth fade-out during the second half of the hitmarker flash
			hitmarker_label.modulate.a = clamp(_hitmarker_timer / max(_hitmarker_duration * 0.65, 0.01), 0.0, 1.0)

	# Smoothly decay crosshair firing bloom and interpolate ADS tightening
	_crosshair_bloom = lerp(_crosshair_bloom, 0.0, delta * 12.0)
	var target_gap := (CROSSHAIR_ADS_GAP if _is_ads else CROSSHAIR_HIP_GAP) + _crosshair_bloom
	_crosshair_gap = lerp(_crosshair_gap, target_gap, delta * 18.0)
	_update_crosshair_bars()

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

	# Dynamic 4-line tactical crosshair (ColorRect bars)
	_crosshair_root = Control.new()
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair_root)

	var ch_color := Color(0.85, 0.95, 1.0, 0.88)
	_ch_top = _make_crosshair_bar(ch_color)
	_ch_bottom = _make_crosshair_bar(ch_color)
	_ch_left = _make_crosshair_bar(ch_color)
	_ch_right = _make_crosshair_bar(ch_color)
	_crosshair_root.add_child(_ch_top)
	_crosshair_root.add_child(_ch_bottom)
	_crosshair_root.add_child(_ch_left)
	_crosshair_root.add_child(_ch_right)
	_update_crosshair_bars()

	# Hitmarker
	hitmarker_label = Label.new()
	hitmarker_label.text = "✕"
	hitmarker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hitmarker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hitmarker_label.set_anchors_preset(Control.PRESET_CENTER)
	hitmarker_label.offset_left = -22
	hitmarker_label.offset_right = 22
	hitmarker_label.offset_top = -22
	hitmarker_label.offset_bottom = 22
	hitmarker_label.add_theme_font_size_override("font_size", 28)
	hitmarker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitmarker_label.visible = false
	add_child(hitmarker_label)

	# Top-left identity & score
	score_label = Label.new()
	score_label.position = Vector2(20, 16)
	score_label.add_theme_font_size_override("font_size", 16)
	score_label.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
	add_child(score_label)
	update_score()

	# Top-right live Kill Feed (last 4 kills, fades out after 5s)
	kill_feed_box = VBoxContainer.new()
	kill_feed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	kill_feed_box.offset_left = -460
	kill_feed_box.offset_right = -20
	kill_feed_box.offset_top = 16
	kill_feed_box.offset_bottom = 176
	kill_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kill_feed_box.add_theme_constant_override("separation", 4)
	add_child(kill_feed_box)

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


func _make_crosshair_bar(bar_color: Color) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = bar_color
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


func _update_crosshair_bars() -> void:
	if _ch_top == null:
		return
	var half_t := CROSSHAIR_THICKNESS * 0.5
	var g := _crosshair_gap

	# Top bar
	_ch_top.position = Vector2(-half_t, -(g + CROSSHAIR_LENGTH))
	_ch_top.size = Vector2(CROSSHAIR_THICKNESS, CROSSHAIR_LENGTH)
	# Bottom bar
	_ch_bottom.position = Vector2(-half_t, g)
	_ch_bottom.size = Vector2(CROSSHAIR_THICKNESS, CROSSHAIR_LENGTH)
	# Left bar
	_ch_left.position = Vector2(-(g + CROSSHAIR_LENGTH), -half_t)
	_ch_left.size = Vector2(CROSSHAIR_LENGTH, CROSSHAIR_THICKNESS)
	# Right bar
	_ch_right.position = Vector2(g, -half_t)
	_ch_right.size = Vector2(CROSSHAIR_LENGTH, CROSSHAIR_THICKNESS)


## Expands the dynamic crosshair outward when firing.
func bloom_crosshair(amount: float) -> void:
	_crosshair_bloom = min(CROSSHAIR_MAX_BLOOM, _crosshair_bloom + amount * 480.0)


## Tightens the crosshair gap while aiming down sights (ADS).
func set_ads(is_ads: bool) -> void:
	_is_ads = is_ads


## Appends a kill entry to the top-right Kill Feed (max 4 entries, fades after 5s).
func add_kill_feed_entry(killer: String, weapon: String, victim: String, is_headshot: bool = false) -> void:
	if kill_feed_box == null:
		return

	# Keep at most 4 live entries
	while kill_feed_box.get_child_count() >= KILL_FEED_MAX_ENTRIES:
		var oldest := kill_feed_box.get_child(0)
		kill_feed_box.remove_child(oldest)
		oldest.queue_free()

	var entry := Label.new()
	var hs_tag := " [HEADSHOT]" if is_headshot else ""
	entry.text = "%s [%s] %s%s" % [killer, weapon, victim, hs_tag]
	entry.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.add_theme_font_size_override("font_size", 14)
	entry.add_theme_color_override(
		"font_color",
		Color(1.0, 0.45, 0.35) if is_headshot else Color(0.88, 0.94, 1.0)
	)
	entry.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	entry.add_theme_constant_override("shadow_offset_x", 1)
	entry.add_theme_constant_override("shadow_offset_y", 1)
	kill_feed_box.add_child(entry)

	# Hold for 5 seconds, then smoothly fade out and free
	var tween := entry.create_tween()
	tween.tween_interval(5.0)
	tween.tween_property(entry, "modulate:a", 0.0, 0.6)
	tween.tween_callback(entry.queue_free)


func show_hitmarker(is_headshot: bool) -> void:
	hitmarker_label.visible = true
	hitmarker_label.modulate.a = 1.0
	hitmarker_label.add_theme_font_size_override("font_size", 34 if is_headshot else 26)
	hitmarker_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.16, 0.16) if is_headshot else Color(1.0, 1.0, 1.0)
	)
	_hitmarker_duration = 0.18 if is_headshot else 0.13
	_hitmarker_timer = _hitmarker_duration


func trigger_flashbang(intensity: float) -> void:
	_flash_alpha = clamp(max(_flash_alpha, intensity), 0.0, 1.0)


func trigger_damage_flash() -> void:
	_damage_alpha = 0.45
