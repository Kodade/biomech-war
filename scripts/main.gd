extends Control
## BioMech War — Start Menu & Loadout Screen.
## Lets the player choose Man/Woman (cosmetic), Skin (Human Resistance / Biomech Infiltrator),
## and starting primary weapon (AR-15 / MP5) before deploying into Sector 7 Ruins.
##
## Milestone 3B: a live "Operator Profile" panel beside the menu shows a rotating 3D
## CharacterRig preview plus a summary (skin accent colour, starting kit, and a
## reminder that hitbox / speed / HP are identical) that updates on every toggle.

const CharacterRigScript := preload("res://scripts/character_rig.gd")
const PlayerScript := preload("res://scripts/player.gd")  # read speed constants for the summary

## Display-only kit stats for the summary panel (gameplay values live in weapon_manager.gd).
const KIT_INFO := {
	"AR-15": "AR-15 Assault Rifle  -  28 dmg  |  650 RPM  |  30 rnd",
	"MP5": "MP5 SMG  -  20 dmg  |  850 RPM  |  30 rnd",
}
const SKIN_INFO := {
	"Human Resistance": "Matte tactical jacket, olive Kevlar vest plates, warm amber visor.",
	"Biomech Infiltrator": "Chrome/titanium endoskeleton, battle-damaged synthetic plating, crimson optics + power core.",
}

var _gender_btn: OptionButton
var _skin_btn: OptionButton
var _primary_btn: OptionButton

# Operator Profile panel widgets
var _preview_rig: CharacterRigScript
var _profile_title: Label
var _accent_swatch: ColorRect
var _accent_label: Label
var _skin_desc: Label
var _kit_label: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_menu()
	_refresh_summary()


func _process(delta: float) -> void:
	# Slow turntable spin + idle breathing for the character preview.
	if _preview_rig != null:
		_preview_rig.rotation.y += delta * 0.6
		_preview_rig.update_locomotion(delta, 0.0, false)


func _build_menu() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.1)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	# Menu (left) + live Operator Profile (right), side by side.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	center.add_child(row)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 420)
	row.add_child(panel)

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

	# Live summary refresh whenever any selector changes.
	_gender_btn.item_selected.connect(func(_i: int): _refresh_summary())
	_skin_btn.item_selected.connect(func(_i: int): _refresh_summary())
	_primary_btn.item_selected.connect(func(_i: int): _refresh_summary())

	row.add_child(_build_profile_panel())


## Right-hand "Operator Profile" card: 3D rig preview + live loadout summary.
func _build_profile_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 420)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "OPERATOR PROFILE"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(0.6, 0.68, 0.76))
	vbox.add_child(header)

	# --- 3D turntable preview in its own isolated world ---
	var view_box := SubViewportContainer.new()
	view_box.stretch = true
	view_box.custom_minimum_size = Vector2(320, 200)
	vbox.add_child(view_box)

	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	view_box.add_child(viewport)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.35, 0.4, 0.5)
	env.environment.ambient_light_energy = 0.8
	env.environment.glow_enabled = true
	viewport.add_child(env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation = Vector3(deg_to_rad(-35.0), deg_to_rad(30.0), 0.0)
	key_light.light_energy = 1.4
	viewport.add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(-1.2, 1.8, 1.0)
	rim_light.light_color = Color(0.5, 0.7, 1.0)
	rim_light.light_energy = 1.2
	rim_light.omni_range = 5.0
	viewport.add_child(rim_light)

	var cam := Camera3D.new()
	var cam_pos := Vector3(0.0, 1.15, 2.7)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0.0, 0.95, 0.0) - cam_pos, Vector3.UP), cam_pos)
	cam.fov = 45.0
	viewport.add_child(cam)

	_preview_rig = CharacterRigScript.new()
	viewport.add_child(_preview_rig)

	# --- Text summary ---
	_profile_title = Label.new()
	_profile_title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_profile_title)

	var accent_row := HBoxContainer.new()
	accent_row.add_theme_constant_override("separation", 8)
	_accent_swatch = ColorRect.new()
	_accent_swatch.custom_minimum_size = Vector2(18, 18)
	accent_row.add_child(_accent_swatch)
	_accent_label = Label.new()
	_accent_label.add_theme_font_size_override("font_size", 12)
	accent_row.add_child(_accent_label)
	vbox.add_child(accent_row)

	_skin_desc = Label.new()
	_skin_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skin_desc.add_theme_font_size_override("font_size", 12)
	_skin_desc.add_theme_color_override("font_color", Color(0.75, 0.8, 0.86))
	vbox.add_child(_skin_desc)

	var fair := Label.new()
	fair.text = "FAIR PvP: Hitbox capsule r0.40 x h1.80  |  100 HP\nWalk %.1f / Sprint %.1f m/s  -  IDENTICAL for every choice" % [
		PlayerScript.WALK_SPEED, PlayerScript.SPRINT_SPEED]
	fair.add_theme_font_size_override("font_size", 11)
	fair.add_theme_color_override("font_color", Color(0.45, 0.95, 0.6))
	vbox.add_child(fair)

	_kit_label = Label.new()
	_kit_label.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_kit_label)

	return panel


## Re-reads the three selectors and updates the preview rig + summary text.
func _refresh_summary() -> void:
	if _preview_rig == null:
		return
	var gender := _gender_btn.get_item_text(_gender_btn.selected)
	var skin := _skin_btn.get_item_text(_skin_btn.selected)
	var primary := "MP5" if _primary_btn.selected == 1 else "AR-15"

	var spin := _preview_rig.rotation.y
	_preview_rig.setup(gender, skin)
	_preview_rig.rotation.y = spin  # keep the turntable angle across rebuilds
	var accent: Color = _preview_rig.accent_color

	_profile_title.text = "%s  //  %s" % [gender.to_upper(), skin.to_upper()]
	_profile_title.add_theme_color_override("font_color", accent.lightened(0.2))
	_accent_swatch.color = accent
	_accent_label.text = "Accent: %s  #%s" % [
		"Crimson optics" if skin == "Biomech Infiltrator" else "Amber visor", accent.to_html(false).to_upper()]
	_skin_desc.text = SKIN_INFO.get(skin, "")
	_kit_label.text = "STARTING KIT\n  %s\n  1911 .45 Pistol  -  38 dmg  |  8 rnd\n  Frag Grenade  +  Flashbang" % KIT_INFO[primary]


func _on_deploy_pressed() -> void:
	GameConfig.character_gender = _gender_btn.get_item_text(_gender_btn.selected)
	GameConfig.character_skin = _skin_btn.get_item_text(_skin_btn.selected)
	GameConfig.starting_primary = "MP5" if _primary_btn.selected == 1 else "AR-15"
	GameConfig.kills = 0
	GameConfig.deaths = 0
	get_tree().change_scene_to_file("res://scenes/sector7_ruins.tscn")
