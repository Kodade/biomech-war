extends Control
## BioMech War — Start Menu & Loadout Screen.
## Lets the player choose Man/Woman (cosmetic), Skin (Human Resistance / Biomech Infiltrator),
## and starting primary weapon (AR-15 / MP5) before deploying into Sector 7 Ruins.

var _gender_btn: OptionButton
var _skin_btn: OptionButton
var _primary_btn: OptionButton


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_menu()


func _build_menu() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.1)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 420)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "BIOMECH WAR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(0.85, 0.93, 1.0))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "SECTOR 7 RUINS  //  2029 FUTURE WAR"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(1.0, 0.3, 0.25))
	vbox.add_child(subtitle)

	vbox.add_child(HSeparator.new())

	# Man / Woman cosmetic selector
	var g_label := Label.new()
	g_label.text = "Character (Equal Hitbox & Speed):"
	vbox.add_child(g_label)

	_gender_btn = OptionButton.new()
	_gender_btn.add_item("Man")
	_gender_btn.add_item("Woman")
	vbox.add_child(_gender_btn)

	# Faction / Skin selector
	var s_label := Label.new()
	s_label.text = "Appearance Skin:"
	vbox.add_child(s_label)

	_skin_btn = OptionButton.new()
	_skin_btn.add_item("Human Resistance")
	_skin_btn.add_item("Biomech Infiltrator")
	vbox.add_child(_skin_btn)

	# Starting Primary selector
	var p_label := Label.new()
	p_label.text = "Starting Primary (+ 1911 .45, Frag, Flashbang):"
	vbox.add_child(p_label)

	_primary_btn = OptionButton.new()
	_primary_btn.add_item("AR-15 (Assault Rifle)")
	_primary_btn.add_item("MP5 (SMG)")
	vbox.add_child(_primary_btn)

	vbox.add_child(HSeparator.new())

	var deploy_btn := Button.new()
	deploy_btn.text = "DEPLOY TO SECTOR 7 (SOLO VS BOTS)"
	deploy_btn.custom_minimum_size = Vector2(0, 48)
	deploy_btn.pressed.connect(_on_deploy_pressed)
	vbox.add_child(deploy_btn)

	var mp_note := Label.new()
	mp_note.text = "Multiplayer Host/Join unlocks in Milestone 5 (see docs/ROADMAP.md)"
	mp_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mp_note.add_theme_font_size_override("font_size", 11)
	mp_note.add_theme_color_override("font_color", Color(0.6, 0.68, 0.76))
	vbox.add_child(mp_note)


func _on_deploy_pressed() -> void:
	GameConfig.character_gender = _gender_btn.get_item_text(_gender_btn.selected)
	GameConfig.character_skin = _skin_btn.get_item_text(_skin_btn.selected)
	GameConfig.starting_primary = "MP5" if _primary_btn.selected == 1 else "AR-15"
	GameConfig.kills = 0
	GameConfig.deaths = 0
	get_tree().change_scene_to_file("res://scenes/sector7_ruins.tscn")
