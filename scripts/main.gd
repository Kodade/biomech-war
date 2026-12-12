extends Control
## BioMech War — Start Menu & Loadout Screen.
## Lets the player choose Man/Woman (cosmetic), Skin (Human Resistance / Biomech Infiltrator),
## and starting primary weapon (AR-15 / MP5 / M870 / M24) before deploying into Sector 7 Ruins.
##
## Milestone 3B: a live "Operator Profile" panel beside the menu shows a rotating 3D
## CharacterRig preview plus a summary (skin accent colour, starting kit, and a
## reminder that hitbox / speed / HP are identical) that updates on every toggle.
##
## Milestone 5A: a third "MULTIPLAYER (LAN / LOCALHOST)" column lets players HOST or JOIN
## a match over ENet (see scripts/network_manager.gd). Once in a lobby it shows a live
## roster, a host-only START MATCH button, and LEAVE LOBBY.
##
## Milestone 6B: the same column adds Internet Room Codes. HOST MATCH also asks the room
## server (Matchmaker URL) for a code like S7-4829, shown in the lobby with a COPY CODE
## button; friends type it into Room Code and press JOIN BY CODE. If the room server is
## offline, hosting still works on LAN / direct IP — only the code is missing.

const CharacterRigScript := preload("res://scripts/character_rig.gd")
const PlayerScript := preload("res://scripts/player.gd")  # read speed constants for the summary
const RoomCodeClientScript := preload("res://scripts/room_code_client.gd")
const MapRegistryScript := preload("res://scripts/map_registry.gd")

## Display-only kit stats for the summary panel (gameplay values live in weapon_manager.gd).
const KIT_INFO := {
	"AR-15": "AR-15 Assault Rifle  -  28 dmg  |  650 RPM  |  30 rnd",
	"MP5": "MP5 SMG  -  20 dmg  |  850 RPM  |  30 rnd",
	"M870": "M870 Shotgun  -  8 x 14 dmg  |  0.85s pump  |  6 shells",
	"M24": "M24 Sniper  -  85 dmg (170 head)  |  4x scope  |  5 rnd",
}
## _primary_btn item index -> GameConfig.starting_primary ID (order must match add_item calls).
const PRIMARY_IDS: Array[String] = ["AR-15", "MP5", "M870", "M24"]
const SKIN_INFO := {
	"Human Resistance": "Matte tactical jacket, olive Kevlar vest plates, warm amber visor.",
	"Biomech Infiltrator": "Chrome/titanium endoskeleton, battle-damaged synthetic plating, crimson optics + power core.",
}
## Lobby status-line colours.
const STATUS_INFO := Color(0.6, 0.68, 0.76)
const STATUS_OK := Color(0.45, 0.95, 0.6)
const STATUS_ERROR := Color(1.0, 0.4, 0.35)

var _subtitle_label: Label
var _gender_btn: OptionButton
var _skin_btn: OptionButton
var _primary_btn: OptionButton
var _map_btn: OptionButton
var _map_summary_label: Label
var _deploy_btn: Button

# Operator Profile panel widgets
var _preview_rig: CharacterRigScript
var _profile_title: Label
var _accent_swatch: ColorRect
var _accent_label: Label
var _skin_desc: Label
var _kit_label: Label

# Multiplayer lobby widgets
var _callsign_edit: LineEdit
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _bots_check: CheckBox
var _host_btn: Button
var _join_btn: Button
var _setup_box: VBoxContainer   # callsign / IP / port / host+join (shown when offline)
var _lobby_box: VBoxContainer   # roster + start / leave (shown when hosting or connected)
var _lobby_header: Label
var _roster_list: VBoxContainer
var _start_btn: Button
var _waiting_label: Label
var _leave_btn: Button
var _status_label: Label
# Milestone 6B room-code widgets
var _room_code_edit: LineEdit       # joiner types S7-XXXX (or just XXXX)
var _join_code_btn: Button
var _matchmaker_edit: LineEdit      # bound to GameConfig.room_server_url
var _room_banner: PanelContainer    # lobby: "ROOM CODE: S7-XXXX" + COPY CODE
var _room_code_label: Label
var _copy_code_btn: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_menu()
	_load_selections_from_config()
	_refresh_summary()

	# Live lobby updates from the NetworkManager autoload. These connections are removed
	# automatically when this menu is freed (e.g. when the match scene loads).
	NetworkManager.player_list_changed.connect(_refresh_lobby)
	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	NetworkManager.room_code_ready.connect(_on_room_code_ready)
	NetworkManager.room_code_failed.connect(_on_room_code_failed)

	# Explain why we landed back here if the host dropped us mid-match.
	if NetworkManager.last_disconnect_reason != "":
		_set_status(NetworkManager.last_disconnect_reason, STATUS_ERROR)
		NetworkManager.last_disconnect_reason = ""
	_refresh_lobby()


func _process(delta: float) -> void:
	# Slow turntable spin + idle breathing for the character preview.
	if _preview_rig != null:
		_preview_rig.rotation.y += delta * 0.6
		_preview_rig.update_locomotion(delta, 0.0, false)


func _build_menu() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# Comfortable base font size across all Start Menu controls (labels, buttons, inputs, dropdowns).
	var menu_theme := Theme.new()
	menu_theme.default_font_size = 18
	theme = menu_theme

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.1)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	# Menu (left) + live Operator Profile (center) + Multiplayer (right), side by side.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	center.add_child(row)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(410, 540)
	row.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "BIOMECH WAR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.85, 0.93, 1.0))
	vbox.add_child(title)

	_subtitle_label = Label.new()
	_subtitle_label.text = "SECTOR 7 RUINS  //  2029 FUTURE WAR"
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.add_theme_font_size_override("font_size", 16)
	_subtitle_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.25))
	vbox.add_child(_subtitle_label)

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
	_primary_btn.add_item("M870 (Shotgun)")
	_primary_btn.add_item("M24 (Sniper Rifle)")
	vbox.add_child(_primary_btn)

	# Arena Map selector (synced live from Host to Clients in Multiplayer)
	var m_label := Label.new()
	m_label.text = "Arena Map:"
	vbox.add_child(m_label)

	_map_btn = OptionButton.new()
	for map_entry: Dictionary in MapRegistryScript.MAPS:
		_map_btn.add_item(str(map_entry.get("name", "Sector 7 Ruins")))
	vbox.add_child(_map_btn)

	_map_summary_label = Label.new()
	_map_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_summary_label.add_theme_font_size_override("font_size", 13)
	_map_summary_label.add_theme_color_override("font_color", Color(0.65, 0.74, 0.84))
	vbox.add_child(_map_summary_label)

	vbox.add_child(HSeparator.new())

	_deploy_btn = Button.new()
	_deploy_btn.text = "DEPLOY: SECTOR 7 RUINS (SOLO)"
	_deploy_btn.custom_minimum_size = Vector2(0, 48)
	_deploy_btn.pressed.connect(_on_deploy_pressed)
	vbox.add_child(_deploy_btn)

	# Live summary refresh whenever any selector changes (also re-sends our lobby profile).
	_gender_btn.item_selected.connect(func(_i: int): _on_loadout_changed())
	_skin_btn.item_selected.connect(func(_i: int): _on_loadout_changed())
	_primary_btn.item_selected.connect(func(_i: int): _on_loadout_changed())
	_map_btn.item_selected.connect(_on_map_selected)

	row.add_child(_build_profile_panel())
	row.add_child(_build_multiplayer_panel())


## Right-hand "Operator Profile" card: 3D rig preview + live loadout summary.
func _build_profile_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(370, 540)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "OPERATOR PROFILE"
	header.add_theme_font_size_override("font_size", 17)
	header.add_theme_color_override("font_color", Color(0.6, 0.68, 0.76))
	vbox.add_child(header)

	# --- 3D turntable preview in its own isolated world ---
	var view_box := SubViewportContainer.new()
	view_box.stretch = true
	view_box.custom_minimum_size = Vector2(300, 200)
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
	_profile_title.add_theme_font_size_override("font_size", 21)
	vbox.add_child(_profile_title)

	var accent_row := HBoxContainer.new()
	accent_row.add_theme_constant_override("separation", 8)
	_accent_swatch = ColorRect.new()
	_accent_swatch.custom_minimum_size = Vector2(20, 20)
	accent_row.add_child(_accent_swatch)
	_accent_label = Label.new()
	_accent_label.add_theme_font_size_override("font_size", 15)
	accent_row.add_child(_accent_label)
	vbox.add_child(accent_row)

	_skin_desc = Label.new()
	_skin_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skin_desc.add_theme_font_size_override("font_size", 15)
	_skin_desc.add_theme_color_override("font_color", Color(0.75, 0.8, 0.86))
	vbox.add_child(_skin_desc)

	var fair := Label.new()
	fair.text = "FAIR PvP: Hitbox capsule r0.40 x h1.80  |  100 HP\nWalk %.1f / Sprint %.1f m/s  -  IDENTICAL for every choice" % [
		PlayerScript.WALK_SPEED, PlayerScript.SPRINT_SPEED]
	fair.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fair.add_theme_font_size_override("font_size", 14)
	fair.add_theme_color_override("font_color", Color(0.45, 0.95, 0.6))
	vbox.add_child(fair)

	_kit_label = Label.new()
	_kit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kit_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_kit_label)

	return panel


## Re-reads the three selectors and updates the preview rig + summary text.
func _refresh_summary() -> void:
	if _preview_rig == null:
		return
	var gender := _gender_btn.get_item_text(_gender_btn.selected)
	var skin := _skin_btn.get_item_text(_skin_btn.selected)
	var primary: String = _get_selected_primary()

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


## Maps the Starting Primary dropdown to its weapon ID ("AR-15", "MP5", "M870", "M24").
func _get_selected_primary() -> String:
	var idx: int = _primary_btn.selected
	if idx < 0 or idx >= PRIMARY_IDS.size():
		return "AR-15"
	return PRIMARY_IDS[idx]


## Copies the menu selections into GameConfig (read by player.gd and NetworkManager).
func _apply_selections_to_config() -> void:
	GameConfig.character_gender = _gender_btn.get_item_text(_gender_btn.selected)
	GameConfig.character_skin = _skin_btn.get_item_text(_skin_btn.selected)
	GameConfig.starting_primary = _get_selected_primary()
	var is_client_in_lobby: bool = NetworkManager.is_multiplayer_active() and not NetworkManager.is_host()
	if not is_client_in_lobby and _map_btn != null and _map_btn.selected >= 0 and _map_btn.selected < MapRegistryScript.MAPS.size():
		var map_entry: Dictionary = MapRegistryScript.MAPS[_map_btn.selected]
		GameConfig.selected_map_id = str(map_entry.get("id", MapRegistryScript.DEFAULT_MAP_ID))
	var callsign: String = _callsign_edit.text.strip_edges()
	GameConfig.player_name = callsign if callsign != "" else "OPERATOR"
	_apply_matchmaker_url()


## Restores the selectors from GameConfig so returning to the menu keeps your choices.
func _load_selections_from_config() -> void:
	_gender_btn.select(1 if GameConfig.character_gender == "Woman" else 0)
	_skin_btn.select(1 if GameConfig.character_skin == "Biomech Infiltrator" else 0)
	_primary_btn.select(maxi(0, PRIMARY_IDS.find(GameConfig.starting_primary)))
	_select_map_dropdown_by_id(GameConfig.selected_map_id)
	_refresh_map_info()
	_callsign_edit.text = GameConfig.player_name
	_matchmaker_edit.text = GameConfig.room_server_url
	_bots_check.set_pressed_no_signal(GameConfig.include_bots_in_mp)


func _select_map_dropdown_by_id(map_id: String) -> void:
	if _map_btn == null:
		return
	var target_index: int = 0
	for i: int in range(MapRegistryScript.MAPS.size()):
		var entry: Dictionary = MapRegistryScript.MAPS[i]
		if str(entry.get("id", "")) == map_id:
			target_index = i
			break
	if _map_btn.selected != target_index:
		_map_btn.select(target_index)


func _refresh_map_info() -> void:
	var map_info: Dictionary = MapRegistryScript.get_map(GameConfig.selected_map_id)
	var map_name: String = str(map_info.get("name", "Sector 7 Ruins"))
	var map_subtitle: String = str(map_info.get("subtitle", "2029 Future-War Night"))
	var map_summary: String = str(map_info.get("summary", ""))
	if _subtitle_label != null:
		_subtitle_label.text = "%s  //  %s" % [map_name.to_upper(), map_subtitle.to_upper()]
	if _map_summary_label != null:
		_map_summary_label.text = "%s — %s" % [map_subtitle, map_summary]
	if _deploy_btn != null:
		_deploy_btn.text = "DEPLOY: %s (SOLO)" % map_name.to_upper()


func _on_map_selected(index: int) -> void:
	if index < 0 or index >= MapRegistryScript.MAPS.size():
		return
	var entry: Dictionary = MapRegistryScript.MAPS[index]
	var map_id: String = str(entry.get("id", MapRegistryScript.DEFAULT_MAP_ID))
	NetworkManager.set_selected_map(map_id)
	_refresh_map_info()
	_refresh_lobby()


func _on_loadout_changed() -> void:
	_refresh_summary()
	_apply_selections_to_config()
	# In a lobby, everyone's roster should show our new Man/Woman / Skin / Primary.
	NetworkManager.update_local_profile()


func _on_deploy_pressed() -> void:
	# Solo always runs offline: drop any lobby we were sitting in first.
	NetworkManager.disconnect_game()
	_apply_selections_to_config()
	GameConfig.kills = 0
	GameConfig.deaths = 0
	get_tree().change_scene_to_file(MapRegistryScript.get_scene_path(GameConfig.selected_map_id))


# ===========================================================================
# MULTIPLAYER (LAN / LOCALHOST) panel  —  Milestone 5A
# ===========================================================================

## Right-most column: Host / Join setup, then the live Lobby Roster once connected.
func _build_multiplayer_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 540)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "MULTIPLAYER (LAN / ROOM CODE)"
	header.add_theme_font_size_override("font_size", 17)
	header.add_theme_color_override("font_color", Color(0.6, 0.68, 0.76))
	vbox.add_child(header)

	# --- Setup view (offline): callsign, address, Host / Join ---
	_setup_box = VBoxContainer.new()
	_setup_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_setup_box)

	var name_label := Label.new()
	name_label.text = "Player Callsign:"
	_setup_box.add_child(name_label)

	_callsign_edit = LineEdit.new()
	_callsign_edit.text = "OPERATOR"
	_callsign_edit.placeholder_text = "OPERATOR"
	_callsign_edit.max_length = NetworkManager.MAX_NAME_LENGTH
	_setup_box.add_child(_callsign_edit)

	var addr_label := Label.new()
	addr_label.text = "Join Address (IP : Port):"
	_setup_box.add_child(addr_label)

	var addr_row := HBoxContainer.new()
	addr_row.add_theme_constant_override("separation", 6)
	_setup_box.add_child(addr_row)

	_ip_edit = LineEdit.new()
	_ip_edit.text = "127.0.0.1"
	_ip_edit.placeholder_text = "127.0.0.1"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr_row.add_child(_ip_edit)

	_port_edit = LineEdit.new()
	_port_edit.text = str(NetworkManager.DEFAULT_PORT)
	_port_edit.placeholder_text = str(NetworkManager.DEFAULT_PORT)
	_port_edit.custom_minimum_size = Vector2(80, 0)
	addr_row.add_child(_port_edit)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	_setup_box.add_child(btn_row)

	_host_btn = Button.new()
	_host_btn.text = "HOST MATCH"
	_host_btn.custom_minimum_size = Vector2(0, 40)
	_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_btn.pressed.connect(_on_host_pressed)
	btn_row.add_child(_host_btn)

	_join_btn = Button.new()
	_join_btn.text = "JOIN MATCH"
	_join_btn.custom_minimum_size = Vector2(0, 40)
	_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_btn.pressed.connect(_on_join_pressed)
	btn_row.add_child(_join_btn)

	# --- Milestone 6B: join by room code ---
	var code_label := Label.new()
	code_label.text = "Room Code (from the host):"
	_setup_box.add_child(code_label)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 6)
	_setup_box.add_child(code_row)

	_room_code_edit = LineEdit.new()
	_room_code_edit.placeholder_text = "S7-XXXX"
	_room_code_edit.max_length = 7
	_room_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_code_edit.text_submitted.connect(func(_t: String): _on_join_code_pressed())
	code_row.add_child(_room_code_edit)

	_join_code_btn = Button.new()
	_join_code_btn.text = "JOIN BY CODE"
	_join_code_btn.pressed.connect(_on_join_code_pressed)
	code_row.add_child(_join_code_btn)

	var mm_label := Label.new()
	mm_label.text = "Matchmaker URL (room-code server):"
	_setup_box.add_child(mm_label)

	_matchmaker_edit = LineEdit.new()
	_matchmaker_edit.text = GameConfig.room_server_url
	_matchmaker_edit.placeholder_text = "https://biomechwar.kodade.com"
	_matchmaker_edit.text_changed.connect(func(_t: String): _apply_matchmaker_url())
	_setup_box.add_child(_matchmaker_edit)

	var hint := Label.new()
	hint.text = "Host uses the Port field and gets a room code if the matchmaker is online.\nSame PC: join 127.0.0.1. LAN: join the host's local IP (e.g. 192.168.x.x)."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.5, 0.56, 0.64))
	_setup_box.add_child(hint)

	# Bots toggle lives outside both views: editable offline and by the host in the lobby.
	_bots_check = CheckBox.new()
	_bots_check.text = "Include Biomech AI Bots"
	_bots_check.button_pressed = GameConfig.include_bots_in_mp
	_bots_check.toggled.connect(_on_bots_toggled)
	vbox.add_child(_bots_check)

	# --- Lobby view (hosting or connected) ---
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_lobby_box)

	_lobby_header = Label.new()
	_lobby_header.add_theme_font_size_override("font_size", 18)
	_lobby_header.add_theme_color_override("font_color", Color(0.85, 0.93, 1.0))
	_lobby_box.add_child(_lobby_header)

	# Milestone 6B: bold, copyable room-code banner (only while a code is active).
	_room_banner = PanelContainer.new()
	_lobby_box.add_child(_room_banner)
	var banner_row := HBoxContainer.new()
	banner_row.add_theme_constant_override("separation", 8)
	_room_banner.add_child(banner_row)
	_room_code_label = Label.new()
	_room_code_label.add_theme_font_size_override("font_size", 22)
	_room_code_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.6))
	_room_code_label.add_theme_color_override("font_outline_color", Color(0.05, 0.2, 0.1))
	_room_code_label.add_theme_constant_override("outline_size", 4)  # faux-bold
	_room_code_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_room_code_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_code_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_row.add_child(_room_code_label)
	_copy_code_btn = Button.new()
	_copy_code_btn.text = "COPY CODE"
	_copy_code_btn.pressed.connect(_on_copy_code_pressed)
	banner_row.add_child(_copy_code_btn)

	var roster_panel := PanelContainer.new()
	roster_panel.custom_minimum_size = Vector2(0, 170)
	_lobby_box.add_child(roster_panel)

	var roster_scroll := ScrollContainer.new()
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_panel.add_child(roster_scroll)

	_roster_list = VBoxContainer.new()
	_roster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_list.add_theme_constant_override("separation", 4)
	roster_scroll.add_child(_roster_list)

	_start_btn = Button.new()
	_start_btn.text = "START MATCH"
	_start_btn.custom_minimum_size = Vector2(0, 44)
	_start_btn.pressed.connect(_on_start_pressed)
	_lobby_box.add_child(_start_btn)

	_waiting_label = Label.new()
	_waiting_label.text = "Waiting for Host to start..."
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.add_theme_color_override("font_color", Color(0.85, 0.75, 0.4))
	_lobby_box.add_child(_waiting_label)

	_leave_btn = Button.new()
	_leave_btn.text = "LEAVE LOBBY"
	_leave_btn.pressed.connect(_on_leave_pressed)
	_lobby_box.add_child(_leave_btn)

	# --- Status / error line (always visible) ---
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_status_label)
	_set_status("Offline. Host a match, or join by room code or IP.", STATUS_INFO)

	return panel


## Returns the port typed in the Port field, or -1 if it isn't a valid 1-65535 number.
func _read_port() -> int:
	var text: String = _port_edit.text.strip_edges()
	if not text.is_valid_int():
		return -1
	var port: int = text.to_int()
	if port < 1 or port > 65535:
		return -1
	return port


func _on_host_pressed() -> void:
	var port: int = _read_port()
	if port < 0:
		_set_status("Invalid port. Enter a number from 1 to 65535 (default 7777).", STATUS_ERROR)
		return
	_apply_selections_to_config()
	# Hosts the ENet match right away, then asks the matchmaker for a room code in the
	# background. If the matchmaker is offline we just stay a normal LAN host.
	var err: Error = NetworkManager.host_with_room_code(port)
	if err == ERR_CANT_CREATE or err == ERR_ALREADY_IN_USE:
		_set_status("Could not host: port %d is already in use (is another window already hosting?)." % port, STATUS_ERROR)
	elif err != OK:
		_set_status("Could not host on port %d: %s" % [port, error_string(err)], STATUS_ERROR)
	else:
		_set_status("Hosting on port %d. Requesting room code..." % port, STATUS_OK)
	_refresh_lobby()


func _on_join_code_pressed() -> void:
	var code: String = RoomCodeClientScript.normalize_code(_room_code_edit.text)
	if not RoomCodeClientScript.is_valid_code(code):
		_set_status("Enter a room code like S7-4829 (or just 4829).", STATUS_ERROR)
		return
	_room_code_edit.text = code
	_apply_selections_to_config()
	_join_code_btn.disabled = true  # re-enabled when the lookup / connection resolves
	NetworkManager.join_by_room_code(code)
	_set_status("Looking up room %s ..." % code, STATUS_INFO)


## Copies the Matchmaker URL field into GameConfig (blank = default local server).
func _apply_matchmaker_url() -> void:
	if _matchmaker_edit == null:
		return
	var url: String = _matchmaker_edit.text.strip_edges()
	GameConfig.room_server_url = url if url != "" else "https://biomechwar.kodade.com"


func _on_copy_code_pressed() -> void:
	if GameConfig.active_room_code == "":
		return
	DisplayServer.clipboard_set(GameConfig.active_room_code)
	_set_status("Copied %s to clipboard. Send it to your friends!" % GameConfig.active_room_code, STATUS_OK)


func _on_room_code_ready(code: String) -> void:
	_set_status("Room code %s is live. Friends press JOIN BY CODE (port %d must be reachable)." % [
		code, _read_port()], STATUS_OK)
	_refresh_lobby()


func _on_room_code_failed(reason: String) -> void:
	_join_code_btn.disabled = false
	if NetworkManager.is_multiplayer_active() and NetworkManager.is_host():
		# Hosting itself succeeded — only the code is missing. Never treat this as fatal.
		var port: int = _read_port()
		_set_status("Hosting LAN on port %d (Room server offline — friends can still join by IP).\n%s" % [
			port if port > 0 else NetworkManager.DEFAULT_PORT, reason], STATUS_INFO)
	else:
		_set_status("Join by code failed: %s" % reason, STATUS_ERROR)
	_refresh_lobby()


func _on_join_pressed() -> void:
	var port: int = _read_port()
	if port < 0:
		_set_status("Invalid port. Enter a number from 1 to 65535 (default 7777).", STATUS_ERROR)
		return
	var address: String = _ip_edit.text.strip_edges()
	if address.is_empty():
		_set_status("Enter the host's IP address (127.0.0.1 for the same PC).", STATUS_ERROR)
		return
	_apply_selections_to_config()
	var err: Error = NetworkManager.join_game(address, port)
	if err != OK:
		_set_status("Could not start connection to %s:%d: %s" % [address, port, error_string(err)], STATUS_ERROR)
	else:
		_set_status("Connecting to %s:%d ..." % [address, port], STATUS_INFO)
	_refresh_lobby()


func _on_start_pressed() -> void:
	if not NetworkManager.is_host():
		return
	_apply_selections_to_config()
	NetworkManager.start_multiplayer_match()


func _on_leave_pressed() -> void:
	NetworkManager.disconnect_game()
	_set_status("Left the lobby. You are offline.", STATUS_INFO)
	_refresh_lobby()


func _on_bots_toggled(pressed: bool) -> void:
	# Host in a lobby broadcasts the change; offline it just stores the preference.
	NetworkManager.set_include_bots(pressed)


func _on_connection_succeeded() -> void:
	_join_code_btn.disabled = false
	_set_status("Connected! Waiting in lobby.", STATUS_OK)
	_refresh_lobby()


func _on_connection_failed(reason: String) -> void:
	_join_code_btn.disabled = false
	_set_status("Connection failed: %s" % reason, STATUS_ERROR)
	_refresh_lobby()


func _on_server_disconnected() -> void:
	_set_status(NetworkManager.last_disconnect_reason, STATUS_ERROR)
	NetworkManager.last_disconnect_reason = ""
	_refresh_lobby()


func _set_status(message: String, color: Color) -> void:
	_status_label.text = message
	_status_label.add_theme_color_override("font_color", color)


## Rebuilds the multiplayer panel from NetworkManager state: setup vs lobby view,
## the roster rows, and which buttons the local player may use.
func _refresh_lobby() -> void:
	if _lobby_box == null:
		return
	var in_lobby: bool = NetworkManager.is_multiplayer_active()
	var is_host: bool = in_lobby and NetworkManager.is_host()

	_setup_box.visible = not in_lobby
	_lobby_box.visible = in_lobby
	_start_btn.visible = is_host
	_waiting_label.visible = in_lobby and not is_host
	_bots_check.disabled = in_lobby and not is_host
	_bots_check.set_pressed_no_signal(GameConfig.include_bots_in_mp)
	if _map_btn != null:
		_map_btn.disabled = in_lobby and not is_host
		_select_map_dropdown_by_id(GameConfig.selected_map_id)
	_refresh_map_info()

	var room_code: String = GameConfig.active_room_code
	_room_banner.visible = in_lobby and is_host and room_code != ""
	_room_code_label.text = "ROOM CODE: %s" % room_code

	if not in_lobby:
		return

	var count: int = NetworkManager.players.size()
	var map_name: String = MapRegistryScript.get_display_name(GameConfig.selected_map_id).to_upper()
	_lobby_header.text = "LOBBY ROSTER  (%d / %d)%s\nMAP: %s" % [
		count, NetworkManager.MAX_PLAYERS, "  -  YOU ARE HOST" if is_host else "", map_name]
	_start_btn.disabled = count < 1

	for child in _roster_list.get_children():
		child.queue_free()

	if count == 0:
		var pending := Label.new()
		pending.text = "Connecting to host..."
		pending.add_theme_color_override("font_color", STATUS_INFO)
		_roster_list.add_child(pending)
		return

	var my_id: int = multiplayer.get_unique_id()
	var ids: Array = NetworkManager.players.keys()
	ids.sort()  # host (id 1) first, then clients in join order-ish
	for raw_id in ids:
		var peer_id: int = int(raw_id)
		var entry: Dictionary = NetworkManager.players[peer_id]
		var tag: String = ""
		if peer_id == 1:
			tag += "  [HOST]"
		if peer_id == my_id:
			tag += "  (YOU)"
		var row := Label.new()
		row.text = "%s%s\n    %s  |  %s  |  %s" % [
			NetworkManager.get_player_display_name(peer_id), tag,
			str(entry.get("gender", "Man")), str(entry.get("skin", "Human Resistance")),
			str(entry.get("primary", "AR-15"))]
		row.add_theme_font_size_override("font_size", 15)
		var is_biomech: bool = str(entry.get("skin", "")) == "Biomech Infiltrator"
		row.add_theme_color_override("font_color",
			Color(1.0, 0.55, 0.5) if is_biomech else Color(0.95, 0.85, 0.6))
		_roster_list.add_child(row)
