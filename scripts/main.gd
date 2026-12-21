extends Control
## BioMech War — Start Menu & Loadout Screen.
## The operator preview, arena gallery and navigation stay visible.
## Mission setup and multiplayer share the right panel. Settings and
## server browsing are modal so focus stays with the active controls.

const Gallery := preload("res://scripts/ui/arena_gallery.gd")
var _gallery := Gallery.new()
var _loadout: PanelContainer
var _online: PanelContainer

const CharacterRigScript := preload("res://scripts/character_rig.gd")
const RoomCodeClientScript := preload("res://scripts/room_code_client.gd")
const MapRegistryScript := preload("res://scripts/map_registry.gd")
const UpdateCheckerScript := preload("res://scripts/update_checker.gd")

## BioMech War Brand Kit palette.
const COLOR_NIGHT := Color("#0A0F1A")    # page background
const COLOR_STEEL := Color("#0D1424")    # panels / cards
const COLOR_ICE := Color("#8CB8FF")      # accents, focus rings, headers
const COLOR_CRIMSON := Color("#FF2A1F")  # calls-to-action + alerts
const COLOR_TEXT := Color("#E6EDF7")     # crisp body text
const COLOR_MUTED := Color("#a1b1c6")    # secondary text (derived from Text on Steel)

## Self-hosted Brand Kit fonts (SIL OFL, see assets/fonts/OFL-*.txt). Each one falls back
## to Godot's built-in font if the file is missing or can't be loaded.
const FONT_HEADING_PATH: String = "res://assets/fonts/chakra-petch-latin-700-normal.woff2"
const FONT_BODY_PATH: String = "res://assets/fonts/inter-latin-400-normal.woff2"
const FONT_MONO_PATH: String = "res://assets/fonts/jetbrains-mono-latin-500-normal.woff2"

## Display-only kit stats for the summary panel (gameplay values live in weapon_manager.gd).
const KIT_INFO := {
	"AR-15": "AR-15 Assault Rifle\n28 dmg  |  650 RPM  |  30 rnd",
	"MP5": "MP5 SMG\n20 dmg  |  850 RPM  |  30 rnd",
	"M870": "M870 Shotgun\n8 x 14 dmg  |  0.85s pump  |  6 shells",
	"M24": "M24 Sniper\n85 dmg (170 head)  |  4x scope  |  5 rnd",
}
## _primary_btn item index -> GameConfig.starting_primary ID (order must match add_item calls).
const PRIMARY_IDS: Array[String] = ["AR-15", "MP5", "M870", "M24"]
const SKIN_INFO := {
	"Human Resistance": "Matte tactical jacket, olive Kevlar vest plates, warm amber visor.",
	"Biomech Infiltrator": "Chrome/titanium endoskeleton, battle-damaged synthetic plating, crimson optics + power core.",
}
## v0.1.7: _mode_btn item index -> GameConfig mode ID; _team_btn item index -> team ID.
const MODE_IDS: Array[String] = ["ffa", "tdm", "coop", GameConfig.MODE_SIGNAL]  # v0.1.8: + Co-op Wave Survival
const COOP_MODE_HINT: String = "All operators defend together vs. 10 escalating Biomech waves"
const TEAM_IDS: Array[String] = ["resistance", "biomech"]
## v0.1.9: _difficulty_btn item index -> GameConfig.DIFF_* ID (order must match add_item calls).
const DIFFICULTY_IDS: Array[String] = ["recruit", "veteran", "terminator"]
## Lobby status-line colours.
const STATUS_INFO := Color(0.6, 0.68, 0.76)
const STATUS_OK := Color(0.45, 0.95, 0.6)
const STATUS_AMBER := Color(1.0, 0.74, 0.28)
const STATUS_ERROR := Color(1.0, 0.4, 0.35)

var _subtitle_label: Label
var _quick_play_btn: Button
var _quick_mp_btn: Button
var _quick_customize_btn: Button
var _gender_btn: OptionButton
var _skin_btn: OptionButton
var _primary_btn: OptionButton
var _arena_label := Label.new()
var _bots_label := Label.new()
var _map_btn: OptionButton
var _map_summary_label: Label
var _deploy_btn: Button
var _settings_btn: Button
var _selectors: VBoxContainer
var _menu_scroll: ScrollContainer
var _mp_scroll: ScrollContainer
# v0.1.7 game mode / team widgets
var _mode_btn: OptionButton
var _preset_btn: OptionButton
var _count_btn: OptionButton
var _rules_label: Label
var _team_label: Label
var _team_btn: OptionButton
var _mode_hint_label: Label  # v0.1.8: Co-op explanation under the Game Mode dropdown
var _ff_check: CheckBox
# v0.1.9 bot difficulty widget (host-controlled in a lobby)
var _difficulty_btn: OptionButton

# Operator Profile panel widgets
var _preview_camera: Camera3D
var _preview_rig: CharacterRigScript
var _profile_title: Label
var _kit_label: Label

# Multiplayer lobby widgets
var _callsign_edit: LineEdit
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _bots_check: CheckBox
var _host_btn: Button
var _join_btn: Button
var _setup_box: VBoxContainer   # callsign / IP / port / host+join (shown when offline)
var _lobby_actions: HBoxContainer
var _lobby_box: VBoxContainer   # roster + start / leave (shown when hosting or connected)
var _lobby_header: Label
var _edit_lobby_btn: Button
var _rotation_editor := preload("res://scripts/rotation_editor.gd").new()
var _back_to_lobby_btn: Button
var _start_warning: Label
var _join_target: Control
var _roster_list: VBoxContainer
var _start_btn: Button
var _waiting_label: Label
var _leave_btn: Button
var _status_label: Label
var _solo_notice: Label
# Milestone 6B room-code widgets
var _room_code_edit: LineEdit       # joiner types S7-XXXX (or just XXXX)
var _join_code_btn: Button
var _matchmaker_edit: LineEdit      # bound to GameConfig.room_server_url
var _room_banner: PanelContainer    # lobby: "ROOM CODE: S7-XXXX" + COPY CODE
var _room_code_label: Label
var _copy_code_btn: Button
# v0.2.0 Public Server Browser + UPnP widgets
var _public_room_check: CheckBox
var _public_servers_btn: Button
var _upnp_status_label: Label
var _browser_overlay: Control
var _browser_status_label: Label
var _browser_refresh_btn: Button
var _browser_close_btn: Button
var _browser_list: VBoxContainer
var _browser_loading: bool = false
var _browser_timeout_timer: Timer
# v0.3.1: tracks active room-code lookup so late replies are ignored after cancel or solo deploy.
# v0.3.2 (Finding #9): _room_lookup_gen is the NetworkManager lookup id of OUR latest
# request; replies for any older, overlapping lookup are ignored.
var _room_lookup_gen: int = 0
var _room_lookup_active: bool = false
# v0.3.2 (Finding #12): a solo action pressed while in a multiplayer lobby must be pressed
# a second time (within SOLO_LEAVE_CONFIRM_MSEC) before we drop the lobby and its peers.
const SOLO_LEAVE_CONFIRM_MSEC: int = 5000
var _solo_leave_armed_action: String = ""
var _solo_leave_armed_until_msec: int = 0

# v0.1.6 Brand Kit fonts (null = use Godot's default font)
var _heading_font: Font
var _mono_font: Font

# v0.1.6 profile / update / settings widgets
var _trials_btn: Button
var _practice_btn: Button
var _practice_options_btn: Button
var _kits_btn: Button
var _continue_btn: Button
var _career_label: Label
var _update_banner: Button
var _update_url: String = ""
var _update_checker: UpdateCheckerScript
var _settings_overlay: Control
var _sens_slider: HSlider
var _sens_value: Label
var _volume_slider: HSlider
var _volume_value: Label
var _fov_slider: HSlider
var _fov_value: Label
var _bodycam_check: CheckBox
var _fullscreen_check: CheckBox
# v0.1.9 gamepad settings widgets
var _pad_sens_slider: HSlider
var _pad_sens_value: Label
var _deadzone_slider: HSlider
var _deadzone_value: Label
var _invert_y_check: CheckBox
var _controller_status_label: Label
## Debounces profile saves while a slider is dragged or a text field is typed in.
var _save_timer: Timer


func _ready() -> void:
	Deployment.hide()
	GameConfig.support_trial = GameConfig.SupportTrial.CLASSIC
	GameConfig.clear_solo_session()
	if not NetworkManager.is_multiplayer_active():
		_restore_standard_rules()
	ProfileManager.deployment_options.unguided = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.timeout.connect(_save_profile_now)
	add_child(_save_timer)

	# Safety net for Public Server Browser refreshes so the UI never stays stuck loading.
	_browser_timeout_timer = Timer.new()
	_browser_timeout_timer.one_shot = true
	_browser_timeout_timer.wait_time = RoomCodeClientScript.REQUEST_TIMEOUT + 2.0
	_browser_timeout_timer.timeout.connect(_on_browser_timeout)
	add_child(_browser_timeout_timer)

	_build_menu()
	# Recreating the menu between rounds must preserve the live lobby, including
	# changes made since launch. Map and bot inclusion already live in GameConfig.
	if NetworkManager.is_multiplayer_active() and not _joining():
		var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if NetworkManager.is_host() and peer != null:
			_port_edit.text = str(peer.host.get_local_port())
		GameConfig.game_mode = NetworkManager.game_mode
		GameConfig.friendly_fire = NetworkManager.friendly_fire
		GameConfig.bot_difficulty = NetworkManager.bot_difficulty
		var me: Dictionary = NetworkManager.players.get(multiplayer.get_unique_id(), {})
		GameConfig.player_team = me.get("team", GameConfig.player_team)
		GameConfig.player_name = me.get("name", GameConfig.player_name)
		GameConfig.character_gender = me.get("gender", GameConfig.character_gender)
		GameConfig.character_skin = me.get("skin", GameConfig.character_skin)
		GameConfig.starting_primary = me.get("primary", GameConfig.starting_primary)
	else:
		_apply_cli_flags()
	_load_selections_from_config()
	_refresh_summary()
	_refresh_career()

	# Ask GitHub (in the background) whether a newer release exists.
	_update_checker = UpdateCheckerScript.new()
	add_child(_update_checker)
	_update_checker.update_available.connect(_on_update_available)
	_update_checker.check_now()

	# Live lobby updates from the NetworkManager autoload. These connections are removed
	# automatically when this menu is freed (e.g. when the match scene loads).
	NetworkManager.player_list_changed.connect(_refresh_lobby)
	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	NetworkManager.room_code_ready.connect(_on_room_code_ready)
	NetworkManager.room_code_failed.connect(_on_room_code_failed)
	if NetworkManager.has_signal("room_code_expired"):
		NetworkManager.connect("room_code_expired", _on_room_code_expired)
	NetworkManager.upnp_status_changed.connect(_on_upnp_status_changed)
	NetworkManager.public_servers_updated.connect(_on_public_servers_updated)
	if NetworkManager.has_signal("public_servers_failed"):
		NetworkManager.connect("public_servers_failed", _on_public_servers_failed)
	if NetworkManager.room_client != null and NetworkManager.room_client.has_signal("request_failed"):
		NetworkManager.room_client.connect("request_failed", _on_room_client_request_failed)
	if NetworkManager.room_client != null and NetworkManager.room_client.has_signal("room_resolved"):
		NetworkManager.room_client.connect("room_resolved", _on_room_client_room_resolved)
	# v0.1.9: keep the Settings controller status line current as pads plug in / out.
	Input.joy_connection_changed.connect(_on_joy_connection_changed)

	# Explain why we landed back here if the host dropped us mid-match.
	var disconnected := NetworkManager.last_disconnect_reason != ""
	if disconnected:
		_set_status(NetworkManager.last_disconnect_reason, STATUS_ERROR)
		NetworkManager.last_disconnect_reason = ""
	_refresh_lobby()
	_show_online(NetworkManager.is_multiplayer_active() or disconnected)
	if NetworkManager.is_multiplayer_active():
		if NetworkManager.lobby_notice != "":
			_set_status(NetworkManager.lobby_notice, STATUS_AMBER)
			NetworkManager.lobby_notice = ""
		elif _joining():
			_set_status("Waiting for the host to confirm.", STATUS_INFO)
		else:
			_set_status("Back in the lobby." if NetworkManager.is_host() else "Connected to the lobby.", STATUS_OK)
		_focus_multiplayer()
		return
	# A deferred grab could steal focus from Settings opened in the same frame.
	if _quick_play_btn != null:
		_quick_play_btn.grab_focus()
	elif _deploy_btn != null:
		_deploy_btn.grab_focus()

	# Report the live presentation gate only after normal menu initialization.
	if OS.get_cmdline_user_args().has("--desktop-smoke"):
		const Gate := preload("res://scripts/realism/vault_light.gd")
		print("DESKTOP_SMOKE menu_ready mode=", Gate.Mode.find_key(Gate.mode()))


func _exit_tree() -> void:
	_cancel_pending_room_lookup()


func _process(delta: float) -> void:
	if (
		_solo_notice.visible
		and (Time.get_ticks_msec() > _solo_leave_armed_until_msec or not NetworkManager.is_multiplayer_active())
	):
		_solo_notice.hide()
	# Slow turntable spin + idle breathing for the character preview.
	if _preview_rig != null:
		_preview_rig.rotation.y += delta * 0.36
		_preview_rig.update_locomotion(delta, 0.0, false)


func _build_menu() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = _build_brand_theme()
	add_child(_gallery)
	# Keep fixed coordinates in the project's 1280 x 720 design space.
	# Canvas stretch scales them independently of the 3D render settings.
	var mark := TextureRect.new()
	mark.texture = preload("res://assets/brand/desktop/icon-linux-512.png")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.position = Vector2(42, 17)
	mark.size = Vector2(54, 54)
	add_child(mark)
	_label_at("BIOMECH", Vector2(105, 21), 34, COLOR_TEXT)
	_label_at("WAR", Vector2(267, 21), 34, Color("ff483b"))
	var rule := HSeparator.new()
	rule.position = Vector2(48, 83)
	rule.size.x = 1184
	add_child(rule)
	_career_label = _label_at("", Vector2(400, 35), 13, Color("c4d2e2"), true)
	_career_label.size.x = 827
	_career_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_career_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_quick_play_btn = _nav_button("QUICK PLAY     /     SECTOR 7", 108, _on_quick_play_pressed)
	_quick_play_btn.tooltip_text = "Play Sector 7 Ruins with your saved loadout"
	_quick_customize_btn = _nav_button("CUSTOMIZE", 155, _on_quick_customize_pressed)
	_quick_mp_btn = _nav_button("MULTIPLAYER", 202, _on_quick_multiplayer_pressed)
	_settings_btn = _nav_button("SETTINGS", 249, _open_settings)
	_practice_btn = _nav_button("PRACTICE  /  SECTOR 7", 296, _on_practice_pressed)
	_apply_heading_font(_practice_btn, 17)
	_practice_btn.size.x = 230
	_practice_options_btn = _nav_button("OPTIONS", 296, _open_deployment_panel.bind(true))
	_apply_heading_font(_practice_options_btn, 17)
	_practice_options_btn.position.x = 284
	_practice_options_btn.size.x = 110
	_practice_btn.tooltip_text = "Learn the power crate route, then try a four-minute solo Skirmish"
	_continue_btn = _nav_button("CONTINUE LAST DEPLOY", 343, _on_continue_pressed)
	_trials_btn = _nav_button("FIELD TRIALS", 390, open_field_trials)
	_subtitle_label = _label_at("", Vector2(46, 462), 39, COLOR_TEXT)
	_map_summary_label = _label_at("", Vector2(48, 517), 15, Color("bdcddd"))
	_map_summary_label.size.x = 378
	_map_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_summary_label.add_theme_font_override("font", theme.default_font)

	_build_preview()
	_loadout = _build_loadout()
	_online = _build_multiplayer_panel()
	for panel in [_loadout, _online]:
		panel.position = Vector2(834, 108)
		panel.size = Vector2(398, 552)
		add_child(panel)
	_online.visible = false
	_gallery.build(_map_btn, _mono_font)
	_update_banner = Button.new()
	_update_banner.visible = false
	_update_banner.custom_minimum_size = Vector2(0, 40)
	_update_banner.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_update_banner.add_theme_stylebox_override("normal", _make_box(COLOR_CRIMSON.darkened(0.35), COLOR_CRIMSON, 0, 0, 2))
	_update_banner.add_theme_stylebox_override(
		"hover", _make_box(COLOR_CRIMSON.darkened(0.15), COLOR_CRIMSON.lightened(0.3), 0, 0, 2)
	)
	_update_banner.add_theme_stylebox_override("pressed", _make_box(COLOR_CRIMSON.darkened(0.5), COLOR_CRIMSON, 0, 0, 2))
	_update_banner.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_update_banner.add_theme_color_override(state, COLOR_TEXT)
	_apply_heading_font(_update_banner, 18)
	_update_banner.pressed.connect(_on_update_banner_pressed)
	_update_banner.position = Vector2(408, 23)
	_update_banner.size = Vector2(795, 42)
	add_child(_update_banner)
	# Version badge, bottom-right corner (above the menu, below the Settings / Browser modals).
	var badge := Label.new()
	badge.name = "VersionBadge"
	badge.text = "v" + GameConfig.APP_VERSION
	badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", COLOR_ICE)
	if _mono_font != null:
		badge.add_theme_font_override("font", _mono_font)
	add_child(badge)

	# This warning must stay visible in either view without moving the button
	# the player needs to press a second time.
	_solo_notice = _label_at("", Vector2(36, 663), 14, STATUS_AMBER)
	_solo_notice.size = Vector2(1120, 54)
	_solo_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_solo_notice.add_theme_stylebox_override("normal", _make_box(COLOR_NIGHT, STATUS_AMBER, 1, 4))
	_solo_notice.hide()
	_settings_overlay = _build_settings_overlay()
	add_child(_settings_overlay)

	_browser_overlay = _build_server_browser_overlay()
	add_child(_browser_overlay)


func _label_at(text: String, at: Vector2, pixels: int, color: Color, mono := false) -> Label:
	var label := Label.new()
	label.position = at
	label.text = text
	label.add_theme_color_override("font_color", color)
	_apply_heading_font(label, pixels)
	if mono and _mono_font:
		label.add_theme_font_override("font", _mono_font)
	add_child(label)
	return label


func _nav_button(title: String, y: float, action: Callable) -> Button:
	var button := Button.new()
	button.text = "    " + title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.position = Vector2(48, y)
	button.size = Vector2(346, 43)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_heading_font(button, 20)
	for state in ["normal", "hover", "focus", "pressed"]:
		var active: bool = state != "normal"
		var box := _make_box(Color("244567e8") if active else Color("101e3077"), COLOR_ICE, 0, 0)
		box.border_width_left = 4 if active else 1
		box.border_color = Color("8cd9ff") if active else Color("516880")
		button.add_theme_stylebox_override(state, box)
	button.pressed.connect(action)
	add_child(button)
	return button


func _build_loadout() -> PanelContainer:
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	margin.add_child(vbox)
	var heading := Label.new()
	heading.text = "MISSION SETUP"
	heading.add_theme_color_override("font_color", COLOR_ICE)
	_apply_heading_font(heading, 22)
	var header := HBoxContainer.new()
	vbox.add_child(header)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	_kits_btn = Button.new()
	_kits_btn.text = "SAVED KITS"
	_kits_btn.pressed.connect(_open_deployment_panel.bind(false))
	header.add_child(_kits_btn)
	vbox.add_child(HSeparator.new())
	# Deploy stays visible even if the selector list grows.
	_menu_scroll = ScrollContainer.new()
	_menu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_scroll.follow_focus = true
	vbox.add_child(_menu_scroll)

	_selectors = VBoxContainer.new()
	_selectors.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_scroll.add_child(_selectors)

	# Man / Woman cosmetic selector
	var g_label := Label.new()
	g_label.text = "OPERATOR"
	_selectors.add_child(g_label)

	_gender_btn = OptionButton.new()
	_gender_btn.add_item("Man")
	_gender_btn.add_item("Woman")
	_selectors.add_child(_gender_btn)

	# Faction / Skin selector
	var s_label := Label.new()
	s_label.text = "FACTION SKIN"
	_selectors.add_child(s_label)

	_skin_btn = OptionButton.new()
	_skin_btn.add_item("Human Resistance")
	_skin_btn.add_item("Biomech Infiltrator")
	_selectors.add_child(_skin_btn)

	# Starting Primary selector
	var p_label := Label.new()
	p_label.text = "STARTING PRIMARY"
	_selectors.add_child(p_label)

	_primary_btn = OptionButton.new()
	_primary_btn.add_item("AR-15 (Assault Rifle)")
	_primary_btn.add_item("MP5 (SMG)")
	_primary_btn.add_item("M870 (Shotgun)")
	_primary_btn.add_item("M24 (Sniper Rifle)")
	_selectors.add_child(_primary_btn)

	# Arena Map selector (synced live from Host to Clients in Multiplayer)
	_arena_label.text = "ARENA"
	_selectors.add_child(_arena_label)

	_map_btn = OptionButton.new()
	for map_entry: Dictionary in MapRegistryScript.MAPS:
		_map_btn.add_item(str(map_entry.get("name", "Sector 7 Ruins")))
	_selectors.add_child(_map_btn)

	# v0.1.7: Game Mode (host-controlled in a lobby) + Team / Friendly Fire (TDM only).
	_rules_label = Label.new()
	_selectors.add_child(_rules_label)
	var rules := HBoxContainer.new()
	_selectors.add_child(rules)
	_mode_btn = OptionButton.new()
	_mode_btn.add_item("Free-For-All")
	_mode_btn.add_item("Team Deathmatch")
	_mode_btn.add_item("Co-op Survival")
	_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules.add_child(_mode_btn)
	_preset_btn = OptionButton.new()
	_preset_btn.add_item("Classic")
	_preset_btn.add_item("Short")
	_preset_btn.item_selected.connect(_on_round_selected)
	rules.add_child(_preset_btn)

	_mode_hint_label = Label.new()
	_mode_hint_label.text = COOP_MODE_HINT
	_mode_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_hint_label.add_theme_font_size_override("font_size", 13)
	_mode_hint_label.add_theme_color_override("font_color", COLOR_MUTED)
	_mode_hint_label.visible = false
	_selectors.add_child(_mode_hint_label)

	_team_label = Label.new()
	_team_label.text = "TEAM"
	_selectors.add_child(_team_label)

	_team_btn = OptionButton.new()
	_team_btn.add_item("Resistance (Blue)")
	_team_btn.add_item("Biomech (Crimson)")
	_selectors.add_child(_team_btn)

	_ff_check = CheckBox.new()
	_ff_check.text = "Friendly Fire"
	_selectors.add_child(_ff_check)

	# v0.1.9: Biomech bot difficulty (host-controlled in a lobby). Bots only — humans are
	# always identical, so this never touches the Fair PvP invariant.
	_bots_label.text = "BOT DIFFICULTY"
	_selectors.add_child(_bots_label)

	var bots := HBoxContainer.new()
	_selectors.add_child(bots)
	_difficulty_btn = OptionButton.new()
	_difficulty_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_difficulty_btn.add_item("Recruit (Easy)")
	_difficulty_btn.add_item("Veteran (Standard)")
	_difficulty_btn.add_item("Terminator (Brutal)")
	bots.add_child(_difficulty_btn)
	_count_btn = OptionButton.new()
	for count in range(GameConfig.MAX_BOTS + 1):
		_count_btn.add_item("1 bot" if count == 1 else "%d bots" % count)
	_count_btn.item_selected.connect(_on_round_selected.bind(true))
	bots.add_child(_count_btn)

	# Persistent sticky footer: always visible regardless of mode or scroll position.
	var footer_vbox := VBoxContainer.new()
	footer_vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(footer_vbox)

	footer_vbox.add_child(HSeparator.new())

	_deploy_btn = Button.new()
	_deploy_btn.text = "DEPLOY: SECTOR 7 RUINS (SOLO)"
	_deploy_btn.custom_minimum_size = Vector2(0, 44)
	_style_cta_button(_deploy_btn)
	_deploy_btn.pressed.connect(_on_deploy_pressed)
	footer_vbox.add_child(_deploy_btn)

	# Live summary refresh whenever any selector changes (also re-sends our lobby profile).
	_gender_btn.item_selected.connect(func(_i: int): _on_loadout_changed())
	_skin_btn.item_selected.connect(func(_i: int): _on_loadout_changed())
	_primary_btn.item_selected.connect(func(_i: int): _on_loadout_changed())
	_map_btn.item_selected.connect(_on_map_selected)
	_mode_btn.item_selected.connect(_on_mode_selected)
	_team_btn.item_selected.connect(_on_team_selected)
	_ff_check.toggled.connect(_on_friendly_fire_toggled)
	_difficulty_btn.item_selected.connect(_on_difficulty_selected)

	for item in _selectors.get_children():
		if item is Label and item != _mode_hint_label:
			item.add_theme_color_override("font_color", Color("abc2d8"))
			_apply_heading_font(item, 13)
	return panel


func _build_preview() -> void:
	# The operator is a real rotating rig with its own lighting. Keep the
	# background as a single still, so the menu never needs to run the arena.
	var view_box := SubViewportContainer.new()
	view_box.position = Vector2(416, 86)
	view_box.size = Vector2(412, 490)
	view_box.stretch = true
	view_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view_box)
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
	key_light.light_energy = 2.4
	viewport.add_child(key_light)

	var rim_light := OmniLight3D.new()
	rim_light.position = Vector3(-1.2, 1.8, 1.0)
	rim_light.light_color = Color(0.5, 0.7, 1.0)
	rim_light.light_energy = 3.2
	rim_light.omni_range = 5.0
	viewport.add_child(rim_light)

	var cam := Camera3D.new()
	var cam_pos := Vector3(0.0, 1.15, 2.7)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0.0, 0.95, 0.0) - cam_pos, Vector3.UP), cam_pos)
	cam.fov = 40.2
	viewport.add_child(cam)
	_preview_camera = cam

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, -135, 0)
	fill.light_color = Color("ffb875")
	fill.light_energy = 2.6
	viewport.add_child(fill)
	_preview_rig = CharacterRigScript.new()
	viewport.add_child(_preview_rig)

	_preview_rig.rotation.y = PI - 0.55
	_profile_title = _label_at("", Vector2(438, 579), 20, COLOR_TEXT)
	_kit_label = _label_at("", Vector2(438, 610), 12, COLOR_TEXT, true)
	for label in [_profile_title, _kit_label]:
		label.size.x = 368
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_PASS
	_label_at("Cosmetic only  /  Same speed, health and hitboxes", Vector2(48, 676), 12, COLOR_MUTED, true)


## Re-reads the three selectors and updates the preview rig + summary text.
func _refresh_summary() -> void:
	if _preview_rig == null:
		return
	var gender := _gender_btn.get_item_text(_gender_btn.selected)
	var skin := _skin_btn.get_item_text(_skin_btn.selected)
	var primary: String = _get_selected_primary()

	var spin := _preview_rig.rotation.y
	_preview_rig.setup(gender, skin)
	const Weapons := preload("res://scripts/weapon_manager.gd")
	_preview_rig.preview_weapon(Weapons.SLOT_MODELS[Weapons.STARTING_PRIMARY_SLOTS[primary]])
	_preview_rig.rotation.y = spin  # keep the turntable angle across rebuilds
	var accent: Color = _preview_rig.accent_color

	_profile_title.text = "%s  //  %s" % [gender.to_upper(), skin.to_upper()]
	_profile_title.add_theme_color_override("font_color", accent.lightened(0.2))
	_profile_title.tooltip_text = SKIN_INFO.get(skin, "")
	_kit_label.text = "%s\n1911 .45   /   Frag   /   Flash   /   Smoke" % KIT_INFO[primary]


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
	if not is_client_in_lobby and NetworkManager.rotation.itinerary.is_empty() and _map_btn != null and _map_btn.selected >= 0 and _map_btn.selected < MapRegistryScript.MAPS.size():
		var map_entry: Dictionary = MapRegistryScript.MAPS[_map_btn.selected]
		GameConfig.selected_map_id = str(map_entry.get("id", MapRegistryScript.DEFAULT_MAP_ID))
	var callsign: String = _callsign_edit.text.strip_edges()
	GameConfig.player_name = callsign if callsign != "" else "OPERATOR"
	_apply_matchmaker_url()
	# v0.1.6: every selection change / deploy / host / join persists the profile.
	_save_profile_now()


## Restores the selectors from GameConfig so returning to the menu keeps your choices.
func _load_selections_from_config() -> void:
	_gender_btn.select(1 if GameConfig.character_gender == "Woman" else 0)
	_skin_btn.select(1 if GameConfig.character_skin == "Biomech Infiltrator" else 0)
	_primary_btn.select(maxi(0, PRIMARY_IDS.find(GameConfig.starting_primary)))
	_select_map_dropdown_by_id(GameConfig.selected_map_id)
	_refresh_map_info()
	_refresh_mode_widgets()
	# Values below were restored from user://profile.cfg by ProfileManager at startup.
	_callsign_edit.text = GameConfig.player_name
	_matchmaker_edit.text = GameConfig.room_server_url
	_bots_check.set_pressed_no_signal(GameConfig.include_bots_in_mp)
	if _public_room_check != null:
		_public_room_check.set_pressed_no_signal(NetworkManager.is_public_room)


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
	_gallery.visible = not GameConfig.private_yard
	_gallery.refresh(_map_btn)
	var map_summary: String = str(map_info.get("summary", ""))
	if GameConfig.private_yard:
		map_name = "Switchyard 12"
		map_summary = "Choose a standard mode to leave the trial."
	if _subtitle_label != null:
		_subtitle_label.text = map_name.to_upper()
		_subtitle_label.add_theme_font_size_override("font_size", 33 if map_name.length() > 16 else 39)
	if _map_summary_label != null:
		_map_summary_label.text = map_summary
	if _deploy_btn != null:
		var deploy_tag: String = "SOLO"
		if GameConfig.is_tdm():
			deploy_tag = "SIGNAL THEFT" if GameConfig.is_signal_theft() else "SOLO TDM"
		elif GameConfig.is_coop():
			deploy_tag = "SOLO CO-OP"
		_deploy_btn.text = "DEPLOY   /   " + deploy_tag


func _on_map_selected(index: int) -> void:
	if _map_btn.disabled or not NetworkManager.is_host() or index < 0 or index >= MapRegistryScript.MAPS.size():
		return
	AudioManager.play_menu_cue()
	var entry: Dictionary = MapRegistryScript.MAPS[index]
	var map_id: String = str(entry.get("id", MapRegistryScript.DEFAULT_MAP_ID))
	NetworkManager.set_selected_map(map_id)
	_refresh_map_info()
	_refresh_lobby()
	_save_profile_now()


func _on_round_selected(_index: int, changing_count := false) -> void:
	AudioManager.play_menu_cue()
	var preset := GameConfig.ROUND_SHORT if _preset_btn.selected == 1 else GameConfig.ROUND_CLASSIC
	NetworkManager.set_round_settings(preset, _index if changing_count else GameConfig.bot_count)
	_refresh_lobby()


## Field Trials entry. Use the normal Deploy or lobby Start after choosing sides.
func select_signal_theft() -> void:
	if _joining() or not NetworkManager.is_host() or Deployment.visible:
		return
	NetworkManager.set_game_mode(GameConfig.MODE_SIGNAL)
	_refresh_lobby()
	if NetworkManager.is_multiplayer_active():
		_edit_lobby()
	else:
		_show_online(false)
	_team_btn.grab_focus()


func _on_mode_selected(index: int) -> void:
	if index < 0 or index >= MODE_IDS.size():
		return
	AudioManager.play_menu_cue()
	if index == 3 and GameConfig.private_yard:
		return
	if MODE_IDS[index] == GameConfig.MODE_SIGNAL:
		select_signal_theft()
		return
	NetworkManager.set_game_mode(MODE_IDS[index])
	_refresh_map_info()
	_refresh_lobby()
	_save_profile_now()


## v0.1.7: our Team Deathmatch side. In a lobby the host updates our roster tag for everyone.
func _on_team_selected(index: int) -> void:
	if index < 0 or index >= TEAM_IDS.size():
		return
	AudioManager.play_menu_cue()
	NetworkManager.set_local_team(TEAM_IDS[index])
	_refresh_lobby()
	_save_profile_now()


## v0.1.7: friendly fire (optional in solo TDM, host-only in a multiplayer lobby).
func _on_friendly_fire_toggled(pressed: bool) -> void:
	NetworkManager.set_friendly_fire(pressed)
	_refresh_lobby()


## v0.1.9: Recruit / Veteran / Terminator. NetworkManager ignores this on lobby clients and
## syncs it live to everyone when we host. Saved to the profile right away.
func _on_difficulty_selected(index: int) -> void:
	if index < 0 or index >= DIFFICULTY_IDS.size():
		return
	AudioManager.play_menu_cue()
	NetworkManager.set_bot_difficulty(DIFFICULTY_IDS[index])
	_refresh_lobby()
	_save_profile_now()


## v0.1.9 / v0.2.0: apply launch flags (`--difficulty`, `--public`, `--server-name`)
## without overwriting saved profile defaults.
func _apply_cli_flags() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = 0
	while i < args.size():
		var arg: String = args[i]
		var value: String = args[i + 1] if i + 1 < args.size() else ""
		if arg == "--difficulty" and value != "":
			var diff_arg: String = value.to_lower()
			if GameConfig.is_valid_difficulty(diff_arg):
				NetworkManager.set_bot_difficulty(diff_arg)
			i += 1
		elif arg == "--public":
			NetworkManager.is_public_room = true
		elif arg == "--server-name" and value != "":
			NetworkManager.server_display_name = value.strip_edges().left(32)
			i += 1
		i += 1


## v0.1.7: sync the mode / team / friendly-fire widgets with GameConfig (which a lobby host
## may have just changed) and lock what this player is not allowed to edit.
func _refresh_mode_widgets() -> void:
	if _mode_btn == null:
		return
	var in_lobby: bool = NetworkManager.is_multiplayer_active()
	var is_client: bool = in_lobby and not NetworkManager.is_host()
	var tdm: bool = GameConfig.is_tdm()
	var coop: bool = GameConfig.is_coop()

	# Trial modes are entered through Field Trials. Keep the regular modes available to exit.
	var theft := GameConfig.is_signal_theft()
	if theft or GameConfig.private_yard:
		if _mode_btn.item_count == 3:
			_mode_btn.add_item("")
		_mode_btn.set_item_text(3, "Switchyard 12" if GameConfig.private_yard else "Signal Theft")
	elif _mode_btn.item_count > 3:
		_mode_btn.remove_item(3)
	_preset_btn.visible = not theft
	var mode_index: int = maxi(0, MODE_IDS.find(GameConfig.game_mode))
	if GameConfig.private_yard:
		mode_index = 3
	if _mode_btn.selected != mode_index:
		_mode_btn.select(mode_index)
	_mode_btn.disabled = is_client
	_preset_btn.disabled = is_client
	_preset_btn.select(int(GameConfig.round_preset == GameConfig.ROUND_SHORT))
	_bots_label.visible = not GameConfig.private_yard
	_difficulty_btn.get_parent().visible = not GameConfig.private_yard
	_count_btn.visible = not coop
	_count_btn.disabled = is_client
	_count_btn.set_item_disabled(0, tdm and not in_lobby)
	_count_btn.select(GameConfig.competitive_bot_count())
	if theft:
		_rules_label.text = "SIGNAL THEFT   /   5 MIN   /   90 POINTS"
	elif coop:
		_rules_label.text = "MODE   /   %d WAVES" % GameConfig.wave_limit()
		_mode_hint_label.text = "Survive through the first Enforcer. Separate short stats." if GameConfig.is_short_round() else COOP_MODE_HINT
	else:
		var minutes := int(MatchManager.get_round_duration() / 60)
		_rules_label.text = "MODE   /   %d MIN   /   %d KILLS" % [minutes, MatchManager.get_kill_limit()]

	var team_index: int = maxi(0, TEAM_IDS.find(GameConfig.player_team))
	if _team_btn.selected != team_index:
		_team_btn.select(team_index)
	# Team picker only matters in TDM. In Co-op (v0.1.8) everyone is Resistance, so hide it.
	_team_label.visible = tdm
	_selectors.add_theme_constant_override("separation", 2 if tdm else 5)
	_team_btn.visible = tdm
	_team_btn.disabled = not tdm
	if _mode_hint_label != null:
		_mode_hint_label.visible = coop or GameConfig.is_solo_warmup()
		if GameConfig.is_solo_warmup():
			_mode_hint_label.text = "Solo warm-up · No opponents or career credit"
	_team_btn.add_theme_color_override("font_color", GameConfig.get_team_color(GameConfig.player_team))

	_ff_check.visible = tdm
	_ff_check.disabled = is_client or not tdm
	_ff_check.set_pressed_no_signal(GameConfig.friendly_fire)

	# v0.1.9: bot difficulty follows the host in a lobby; clients see it but can't change it.
	if _difficulty_btn != null:
		var diff_index: int = maxi(0, DIFFICULTY_IDS.find(GameConfig.bot_difficulty))
		if _difficulty_btn.selected != diff_index:
			_difficulty_btn.select(diff_index)
		_difficulty_btn.disabled = is_client

	_wire_menu_focus_neighbors()


func _on_loadout_changed() -> void:
	AudioManager.play_menu_cue()
	_refresh_summary()
	_apply_selections_to_config()
	# In a lobby, everyone's roster should show our new Man/Woman / Skin / Primary.
	NetworkManager.update_local_profile()


## A shared launcher can supply a callback to reopen its own menu on Back.
func open_local_challenge(on_back := Callable()) -> void:
	if Deployment.visible or _joining() or NetworkManager.is_multiplayer_active():
		return
	var previous := get_viewport().gui_get_focus_owner() if not on_back.is_valid() else null
	var panel := preload("res://scripts/route_panel.gd").new()
	add_child(panel)
	panel.setup(_launch_route, func():
		panel.queue_free()
		if on_back.is_valid():
			on_back.call()
		elif is_instance_valid(previous) and previous.is_visible_in_tree():
			previous.grab_focus()
		else:
			_quick_play_btn.grab_focus()
	)


func _launch_route(code: String) -> void:
	if Deployment.visible or _joining() or NetworkManager.is_multiplayer_active():
		return
	_apply_selections_to_config()
	if GameConfig.begin_local_challenge(code):
		_load_solo_arena(GameConfig.selected_map_id)


func launch_field_trial(session: GameConfig.SoloSession) -> void:
	if Deployment.visible or _joining() or NetworkManager.is_multiplayer_active():
		return
	_apply_selections_to_config()
	if GameConfig.begin_field_trial(session):
		_load_solo_arena(GameConfig.selected_map_id)


func launch_last_signal() -> void:
	if Deployment.visible or _joining() or NetworkManager.is_multiplayer_active():
		return
	get_tree().change_scene_to_file("res://scenes/last_signal.tscn")


func open_field_trials() -> void:
	if Deployment.visible or _joining() or not NetworkManager.is_host() or has_node("FieldTrials"):
		return
	_trials_btn.grab_focus()
	var trials := preload("res://scripts/ui/field_trials.gd").new()
	trials.name = "FieldTrials"
	trials.kit_selected.connect(launch_field_trial)
	trials.pilot_selected.connect(launch_last_signal)
	trials.weekly_selected.connect(func(): open_local_challenge(_return_to_weekly))
	trials.switchyard.connect(open_switchyard)
	trials.support.connect(_start_support_trial)
	trials.signal_theft.connect(select_signal_theft)
	add_child(trials)


func _return_to_weekly() -> void:
	open_field_trials()
	if has_node("FieldTrials"):
		$FieldTrials.find_child("Weekly", true, false).grab_focus()


func _start_support_trial(map_id: String, choice: int) -> void:
	if Deployment.visible or _joining() or NetworkManager.is_multiplayer_active():
		return
	if not MapRegistryScript.is_valid_map(map_id) or choice < GameConfig.SupportTrial.SPLICER or choice > GameConfig.SupportTrial.BOTH:
		return
	_apply_selections_to_config()
	GameConfig.begin_support_setup(map_id)
	_select_map_dropdown_by_id(map_id)
	launch_support_trial(choice)


func open_switchyard() -> void:
	if Deployment.visible or _joining() or (NetworkManager.is_multiplayer_active() and not NetworkManager.can_select_yard()):
		return
	var dialog := preload("res://scripts/ui/switchyard_dialog.gd").new()
	dialog.launch.connect(_configure_yard if NetworkManager.is_multiplayer_active() else _launch_switchyard)
	add_child(dialog)


func _configure_yard(teams: bool, split: bool, reverse: bool) -> void:
	NetworkManager.select_yard(teams, split, reverse)
	_refresh_lobby()
	_show_online(true)


func _launch_switchyard(teams: bool, split: bool, reverse: bool) -> void:
	if Deployment.visible or _joining() or NetworkManager.is_multiplayer_active():
		return
	_apply_selections_to_config()
	if not GameConfig.begin_switchyard(teams, split, reverse):
		return
	GameConfig.kills = 0
	GameConfig.deaths = 0
	AudioManager.play_menu_cue(true)
	await Deployment.begin("Switchyard 12")
	get_tree().change_scene_to_file(GameConfig.SWITCHYARD_PATH)


## Practice is offline only. Recheck on activation in case a join just started.
func _open_deployment_panel(practice: bool) -> void:
	if Deployment.visible or _joining() or (practice and NetworkManager.is_multiplayer_active()):
		return
	var panel := preload("res://scripts/deployment_panel.gd").new()
	panel.open(self, _practice_options_btn if practice else _kits_btn, practice)


func _on_practice_pressed(unguided := false) -> void:
	if Deployment.visible or _joining() or NetworkManager.is_multiplayer_active():
		return
	_apply_selections_to_config()
	ProfileManager.deployment_options.unguided = unguided
	GameConfig.begin_practice()
	# Skip the normal deployment save so Continue keeps its previous arena.
	_load_solo_arena(GameConfig.selected_map_id)


## Quick Play and Continue keep the last standard mode across a trial.
func _restore_standard_rules() -> void:
	if not GameConfig.is_signal_theft():
		return
	var saved := ConfigFile.new()
	saved.load(ProfileManager.PROFILE_PATH)
	GameConfig.selected_map_id = saved.get_value("operator", "selected_map", MapRegistryScript.DEFAULT_MAP_ID)
	var mode: String = saved.get_value("operator", "game_mode", GameConfig.MODE_FFA)
	NetworkManager.set_game_mode(mode if mode in ProfileManager.VALID_MODES else GameConfig.MODE_FFA)
	NetworkManager.set_local_team(saved.get_value("operator", "player_team", GameConfig.TEAM_RESISTANCE))


## v0.2.3: 1-click Quick Play — deploys immediately into Sector 7 Ruins solo
## with the player's saved/default loadout.
func _on_quick_play_pressed() -> void:
	if not _confirm_leave_lobby_for_solo("quick_play", "QUICK PLAY"):
		return
	NetworkManager.disconnect_game()
	_apply_selections_to_config()
	var default_map: String = MapRegistryScript.DEFAULT_MAP_ID
	_restore_standard_rules()
	GameConfig.selected_map_id = default_map
	_deploy_solo(default_map)


## Only the active page participates in keyboard and controller navigation.
func _show_online(active: bool) -> void:
	_back_to_lobby_btn.hide()
	_deploy_btn.show()
	_online.visible = active
	_loadout.visible = not active
	_wire_menu_focus_neighbors()


func _on_quick_multiplayer_pressed() -> void:
	AudioManager.play_menu_cue()
	_show_online(true)
	_focus_multiplayer()


func _focus_multiplayer() -> void:
	_mp_scroll.scroll_vertical = 0
	for control in [_start_btn, _edit_lobby_btn, _leave_btn, _room_code_edit]:
		if _is_control_navigable(control):
			control.grab_focus()
			return


## Reuse the mission selectors so map shortcuts and team changes stay in sync.
func _edit_lobby() -> void:
	_show_online(false)
	_deploy_btn.hide()
	_back_to_lobby_btn.show()
	_wire_menu_focus_neighbors()
	var target := _team_btn
	if NetworkManager.is_host():
		target = _mode_btn if _map_btn.disabled else _map_btn
	target.grab_focus()


## v0.2.3: Scrolls to and focuses the loadout / mode / map customization selectors.
func _on_quick_customize_pressed() -> void:
	AudioManager.play_menu_cue()
	_show_online(false)
	if _menu_scroll != null:
		_menu_scroll.scroll_vertical = 0
	for ctrl in [_gender_btn, _skin_btn, _primary_btn, _map_btn, _mode_btn, _difficulty_btn]:
		if _is_control_navigable(ctrl):
			ctrl.grab_focus()
			return


## Field Trials entry. The caller selects the co-op mode and arena first.
func launch_support_trial(choice: int) -> void:
	if Deployment.visible or _joining() or NetworkManager.is_multiplayer_active() or not GameConfig.is_coop():
		return
	if choice < GameConfig.SupportTrial.SPLICER or choice > GameConfig.SupportTrial.BOTH:
		return
	_apply_selections_to_config()
	GameConfig.support_trial = choice as GameConfig.SupportTrial
	_load_solo_arena(GameConfig.selected_map_id)


func _on_deploy_pressed() -> void:
	# Solo always runs offline: drop any lobby we were sitting in first (after confirming).
	if not _confirm_leave_lobby_for_solo("deploy", "DEPLOY"):
		return
	NetworkManager.disconnect_game()
	_apply_selections_to_config()
	_deploy_solo(GameConfig.selected_map_id)


## v0.1.6: jump straight back into the last map played, solo vs bots, with the current loadout.
func _on_continue_pressed() -> void:
	var map_id: String = ProfileManager.last_map_id
	if not MapRegistryScript.is_valid_map(map_id):
		return
	if not _confirm_leave_lobby_for_solo("continue", "CONTINUE"):
		return
	NetworkManager.disconnect_game()
	_apply_selections_to_config()
	_restore_standard_rules()
	GameConfig.selected_map_id = map_id
	_deploy_solo(map_id)


## v0.3.2 (Finding #12): solo actions used to silently disconnect an active multiplayer
## lobby (dropping every connected friend when hosting). Now the first press only explains
## what will happen; pressing the same action again within a few seconds confirms it.
## Returns true when it is OK to go offline and deploy solo.
func _confirm_leave_lobby_for_solo(action_key: String, action_label: String) -> bool:
	if not NetworkManager.is_multiplayer_active():
		_solo_leave_armed_action = ""
		return true
	var now: int = Time.get_ticks_msec()
	if _solo_leave_armed_action == action_key and now <= _solo_leave_armed_until_msec:
		_solo_leave_armed_action = ""
		var was_host: bool = NetworkManager.is_host()
		print("[BioMech War] Leaving multiplayer lobby (%s) for a solo deploy." % ("host" if was_host else "client"))
		return true
	_solo_leave_armed_action = action_key
	_solo_leave_armed_until_msec = now + SOLO_LEAVE_CONFIRM_MSEC
	var others: int = maxi(0, NetworkManager.players.size() - 1)
	var message: String
	if NetworkManager.is_host():
		message = "You are HOSTING a multiplayer lobby"
		if others > 0:
			message += " with %d other player%s" % [others, "" if others == 1 else "s"]
		message += ". Press %s again within %d s to close the lobby and deploy solo, or press START MATCH to play together." % [
			action_label, SOLO_LEAVE_CONFIRM_MSEC / 1000]
	else:
		message = "You are in a multiplayer lobby. Press %s again within %d s to leave it and deploy solo." % [
			action_label, SOLO_LEAVE_CONFIRM_MSEC / 1000]
	_solo_notice.text = message
	_solo_notice.show()
	return false


## Shared solo launch: remember the map for CONTINUE LAST DEPLOY, save, load the arena.
func _deploy_solo(map_id: String) -> void:
	if Deployment.visible:
		return
	_cancel_pending_room_lookup()
	if not GameConfig.is_signal_theft() and not GameConfig.is_short_round() and not GameConfig.is_solo_warmup():
		ProfileManager.last_map_id = map_id
	_save_profile_now()
	_load_solo_arena(map_id)


func _load_solo_arena(map_id: String) -> void:
	AudioManager.play_menu_cue(true)
	GameConfig.kills = 0
	GameConfig.deaths = 0
	await Deployment.begin(MapRegistryScript.get_display_name(map_id))
	get_tree().change_scene_to_file(MapRegistryScript.get_scene_path(map_id))


# ===========================================================================
# MULTIPLAYER (LAN / LOCALHOST) panel  —  Milestone 5A
# ===========================================================================

## Right-most column: Host / Join setup, then the live Lobby Roster once connected.
func _build_multiplayer_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(398, 552)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "MULTIPLAYER"
	_apply_heading_font(header, 22)
	header.add_theme_color_override("font_color", COLOR_ICE)
	vbox.add_child(header)

	# Keep multiplayer controls inside a ScrollContainer so tall lobby/setup views never
	# push the status line below the viewport.
	_mp_scroll = ScrollContainer.new()
	_mp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mp_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mp_scroll.follow_focus = true
	vbox.add_child(_mp_scroll)

	var mp_body := VBoxContainer.new()
	mp_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp_body.add_theme_constant_override("separation", 4)
	_mp_scroll.add_child(mp_body)

	# --- Setup view (offline): callsign, address, Host / Join ---
	_setup_box = VBoxContainer.new()
	_setup_box.add_theme_constant_override("separation", 3)
	mp_body.add_child(_setup_box)

	var name_label := Label.new()
	name_label.text = "Player Callsign:"
	_setup_box.add_child(name_label)

	_callsign_edit = LineEdit.new()
	_callsign_edit.text = "OPERATOR"
	_callsign_edit.placeholder_text = "OPERATOR"
	_callsign_edit.max_length = NetworkManager.MAX_NAME_LENGTH
	_callsign_edit.text_changed.connect(_on_callsign_changed)
	_setup_box.add_child(_callsign_edit)

	# --- Milestone 6B: join by room code ---
	var code_label := Label.new()
	code_label.text = "Room Code (from the host):"
	_setup_box.add_child(code_label)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 6)
	_setup_box.add_child(code_row)

	_room_code_edit = LineEdit.new()
	_room_code_edit.placeholder_text = "S7-XXXX"
	_room_code_edit.max_length = 32
	_room_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_code_edit.text_submitted.connect(func(_t: String): _on_join_code_pressed())
	code_row.add_child(_room_code_edit)

	_join_code_btn = Button.new()
	_join_code_btn.text = "JOIN BY CODE"
	_style_cta_button(_join_code_btn)
	_join_code_btn.custom_minimum_size.y = 40
	_join_code_btn.pressed.connect(_on_join_code_pressed)
	code_row.add_child(_join_code_btn)

	# v0.2.0: 1-click Public Server Browser button.
	_public_servers_btn = Button.new()
	_public_servers_btn.text = "PUBLIC SERVERS"
	_public_servers_btn.custom_minimum_size = Vector2(0, 40)
	_public_servers_btn.add_theme_stylebox_override("normal", _make_box(COLOR_ICE.darkened(0.72), COLOR_ICE, 1, 4))
	_public_servers_btn.add_theme_stylebox_override("hover", _make_box(COLOR_ICE.darkened(0.55), COLOR_ICE.lightened(0.2), 1, 4))
	_public_servers_btn.add_theme_stylebox_override("pressed", _make_box(COLOR_ICE.darkened(0.8), COLOR_ICE, 1, 4))
	_apply_heading_font(_public_servers_btn, 16)
	_public_servers_btn.pressed.connect(_open_server_browser)
	_setup_box.add_child(_public_servers_btn)

	var addr_label := Label.new()
	addr_label.text = "Direct IP  /  Host or join port"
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
	_join_btn.text = "JOIN BY IP"
	_join_btn.custom_minimum_size = Vector2(0, 40)
	_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_btn.pressed.connect(_on_join_pressed)
	btn_row.add_child(_join_btn)

	var mm_label := Label.new()
	mm_label.text = "Matchmaker URL (room-code server):"
	_setup_box.add_child(mm_label)

	_matchmaker_edit = LineEdit.new()
	_matchmaker_edit.text = GameConfig.room_server_url
	_matchmaker_edit.placeholder_text = "https://biomechwar.kodade.com"
	_matchmaker_edit.text_changed.connect(_on_matchmaker_changed)
	_setup_box.add_child(_matchmaker_edit)

	var hint := Label.new()
	hint.text = "Even unlisted hosts share their IP with the directory and anyone with the code. UPnP tries to open the UDP port on your router."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", COLOR_MUTED)
	_setup_box.add_child(hint)

	# Bots + Public Server Browser toggles live outside both views: editable offline and by the host in the lobby.
	_bots_check = CheckBox.new()
	_bots_check.text = "Include Biomech AI Bots"
	_bots_check.button_pressed = GameConfig.include_bots_in_mp
	_bots_check.toggled.connect(_on_bots_toggled)
	mp_body.add_child(_bots_check)

	_public_room_check = CheckBox.new()
	_public_room_check.text = "List in Public Server Browser"
	_public_room_check.button_pressed = NetworkManager.is_public_room
	_public_room_check.toggled.connect(_on_public_room_toggled)
	mp_body.add_child(_public_room_check)

	# --- Lobby view (hosting or connected) ---
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override("separation", 8)
	mp_body.add_child(_lobby_box)

	_lobby_header = Label.new()
	_lobby_header.add_theme_font_size_override("font_size", 15)
	_lobby_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_header.add_theme_color_override("font_color", COLOR_TEXT)
	_lobby_box.add_child(_lobby_header)
	_edit_lobby_btn = Button.new()
	_edit_lobby_btn.pressed.connect(_edit_lobby)
	_lobby_box.add_child(_edit_lobby_btn)
	_lobby_box.add_child(_rotation_editor)
	_rotation_editor.edited.connect(_refresh_lobby)

	_back_to_lobby_btn = Button.new()
	_back_to_lobby_btn.text = "BACK TO LOBBY"
	_back_to_lobby_btn.custom_minimum_size.y = 44
	_style_cta_button(_back_to_lobby_btn)
	_back_to_lobby_btn.pressed.connect(_on_quick_multiplayer_pressed)
	_back_to_lobby_btn.hide()
	_deploy_btn.get_parent().add_child(_back_to_lobby_btn)

	# Milestone 6B: bold, copyable room-code banner (only while a code is active).
	_room_banner = PanelContainer.new()
	_lobby_box.add_child(_room_banner)
	var banner_row := HBoxContainer.new()
	banner_row.add_theme_constant_override("separation", 8)
	_room_banner.add_child(banner_row)
	_room_code_label = Label.new()
	_room_code_label.add_theme_font_size_override("font_size", 17)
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

	# v0.2.0: live NAT / UPnP status line shown to the host in the lobby.
	_upnp_status_label = Label.new()
	_upnp_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upnp_status_label.text = "NAT: CHECKING NAT (UPnP)..."
	_upnp_status_label.add_theme_font_size_override("font_size", 13)
	_upnp_status_label.add_theme_color_override("font_color", COLOR_ICE)
	if _mono_font != null:
		_upnp_status_label.add_theme_font_override("font", _mono_font)
	_upnp_status_label.visible = false
	_lobby_box.add_child(_upnp_status_label)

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
	_style_cta_button(_start_btn)
	_start_btn.pressed.connect(_on_start_pressed)
	_start_warning = Label.new()
	_start_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_start_warning.add_theme_color_override("font_color", STATUS_AMBER)
	vbox.add_child(_start_warning)
	# Lobby actions stay in reach while the roster scrolls.
	_lobby_actions = HBoxContainer.new()
	_lobby_actions.hide()
	_lobby_actions.add_theme_constant_override("separation", 8)
	vbox.add_child(_lobby_actions)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_actions.add_child(_start_btn)

	_waiting_label = Label.new()
	_waiting_label.text = "Waiting for host"
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.add_theme_color_override("font_color", Color(0.85, 0.75, 0.4))
	_waiting_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_actions.add_child(_waiting_label)

	_leave_btn = Button.new()
	_leave_btn.text = "LEAVE LOBBY"
	_leave_btn.pressed.connect(_on_leave_pressed)
	_lobby_actions.add_child(_leave_btn)

	# --- Status / error line (always visible) ---
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 15)
	vbox.add_child(_status_label)
	_set_status("Enter a room code or just its last four characters.", STATUS_INFO)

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
	_cancel_pending_room_lookup()
	_join_target = null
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


func _begin_room_lookup(code: String) -> void:
	_join_target = _room_code_edit
	_set_status("Looking up room %s…" % code, STATUS_INFO)
	_room_lookup_active = true
	if _join_code_btn != null:
		_join_code_btn.disabled = true  # re-enabled when the lookup / connection resolves
	# v0.3.2 (Finding #9): NetworkManager hands out a monotonically increasing lookup id;
	# only the reply for this (latest) id may call join_game().
	_room_lookup_gen = NetworkManager.join_by_room_code(code)
	_refresh_lobby()


func _cancel_pending_room_lookup() -> void:
	_room_lookup_active = false
	if _join_code_btn != null:
		_join_code_btn.disabled = false
	# Invalidate NetworkManager's pending lookup (bumps its lookup id) so a late
	# room_resolved reply cannot call join_game() after the player cancelled or
	# deployed into a solo match.
	NetworkManager.cancel_room_lookup()
	_room_lookup_gen = 0


func _on_room_client_room_resolved(code: String, _address: String, _port: int, _host_name: String) -> void:
	if not _room_lookup_active:
		return
	# v0.3.2 (Finding #9): NetworkManager handles room_resolved first (it connected earlier).
	# If our lookup is superseded, or still pending because this reply belonged to an
	# older overlapping lookup, keep waiting for the right answer.
	if _room_lookup_gen != NetworkManager.get_room_lookup_id():
		return
	if NetworkManager.is_room_lookup_pending(_room_lookup_gen):
		return
	_room_lookup_active = false
	_set_status("Joining room %s… Waiting for the host to confirm." % code, STATUS_INFO)
	_refresh_lobby()


func _on_join_code_pressed() -> void:
	var code: String = RoomCodeClientScript.normalize_code(_room_code_edit.text)
	if not RoomCodeClientScript.is_valid_code(code):
		_set_status("Enter a room code like S7-4829 (or just 4829).", STATUS_ERROR)
		return
	_room_code_edit.text = code
	_apply_selections_to_config()
	_begin_room_lookup(code)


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


## v0.3.2 (Finding #5): the room server forgot our code (heartbeat 404). NetworkManager
## already cleared it, so hide the banner and say what happened; a fresh code (if any)
## arrives through _on_room_code_ready / _on_room_code_failed.
func _on_room_code_expired(old_code: String, reregistering: bool) -> void:
	if reregistering:
		_set_status("Room code %s expired on the room server. Requesting a fresh code — do not share the old one." % old_code, STATUS_AMBER)
	else:
		_set_status("Room code %s expired on the room server. Friends can still join by IP." % old_code, STATUS_AMBER)
	_refresh_lobby()


func _on_room_code_failed(reason: String) -> void:
	if NetworkManager.is_multiplayer_active() and NetworkManager.is_host():
		_join_code_btn.disabled = false
		# Hosting itself succeeded — only the code is missing. Never treat this as fatal.
		var port: int = _read_port()
		_set_status("Hosting on port %d. No room code. Friends can still join by IP.\n%s" % [
			port if port > 0 else NetworkManager.DEFAULT_PORT, reason], STATUS_INFO)
		_refresh_lobby()
		return
	if not _room_lookup_active:
		return
	_room_lookup_active = false
	_join_code_btn.disabled = false
	_set_status("Room lookup failed: %s Check the code and retry." % reason, STATUS_ERROR)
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
	_cancel_pending_room_lookup()
	_apply_selections_to_config()
	_join_target = _ip_edit
	var err: Error = NetworkManager.join_game(address, port)
	if err != OK:
		_set_status("Could not start connection to %s:%d: %s" % [address, port, error_string(err)], STATUS_ERROR)
	else:
		_set_status("Joining %s:%d… Waiting for the host to confirm." % [address, port], STATUS_INFO)
	_refresh_lobby()


func _joining() -> bool:
	return _room_lookup_active or NetworkManager.is_join_pending()


func _on_start_pressed() -> void:
	if not NetworkManager.is_multiplayer_active() or not NetworkManager.is_host():
		return
	if not NetworkManager.start_block_reason().is_empty():
		_refresh_lobby()
		return
	_apply_selections_to_config()
	AudioManager.play_menu_cue(true)
	NetworkManager.start_multiplayer_match()


func _on_leave_pressed() -> void:
	var cancelled := _joining()
	_cancel_pending_room_lookup()
	NetworkManager.disconnect_game()
	_restore_standard_rules()
	_set_status("Join cancelled. Try again when ready." if cancelled else "Left the lobby. You are offline.", STATUS_INFO)
	_refresh_lobby()


func _on_bots_toggled(pressed: bool) -> void:
	# Host in a lobby broadcasts the change; offline it just stores the preference.
	if NetworkManager.is_host():
		NetworkManager.set_include_bots(pressed)
	_refresh_lobby()


func _on_public_room_toggled(pressed: bool) -> void:
	if not NetworkManager.is_host() or GameConfig.private_yard:
		return
	NetworkManager.is_public_room = pressed
	if GameConfig.is_signal_theft():
		_refresh_lobby()
	NetworkManager.refresh_room_listing()


func _on_upnp_status_changed(status_text: String, internet_ready: bool) -> void:
	_refresh_upnp_status_label(status_text, internet_ready)


func _refresh_upnp_status_label(status_text: String, internet_ready: bool) -> void:
	if _upnp_status_label == null:
		return
	var in_lobby: bool = NetworkManager.is_multiplayer_active()
	var is_host: bool = in_lobby and NetworkManager.is_host()
	_upnp_status_label.visible = is_host
	if not is_host:
		return
	_upnp_status_label.text = "NAT: %s" % status_text
	if internet_ready:
		_upnp_status_label.add_theme_color_override("font_color", STATUS_OK)
	elif status_text.begins_with("CHECKING"):
		_upnp_status_label.add_theme_color_override("font_color", COLOR_ICE)
	else:
		_upnp_status_label.add_theme_color_override("font_color", STATUS_AMBER)


func _on_connection_succeeded() -> void:
	_room_lookup_active = false
	_join_code_btn.disabled = false
	_show_online(true)
	_join_target = null
	_refresh_lobby()
	if not _joining():
		_focus_multiplayer()
		_set_status("Connected to the lobby.", STATUS_OK)


func _on_connection_failed(reason: String) -> void:
	_room_lookup_active = false
	_join_code_btn.disabled = false
	_set_status("Join failed: %s Try again when ready." % reason, STATUS_ERROR)
	_refresh_lobby()


func _on_server_disconnected() -> void:
	_restore_standard_rules()
	_set_status(NetworkManager.last_disconnect_reason, STATUS_ERROR)
	NetworkManager.last_disconnect_reason = ""
	_refresh_lobby()


func _set_status(message: String, color: Color) -> void:
	if _online != null and not _online.visible and color in [STATUS_ERROR, STATUS_AMBER]:
		_show_online(true)
		_quick_mp_btn.grab_focus()
	_status_label.text = message
	_status_label.add_theme_color_override("font_color", color)


## Rebuilds the multiplayer panel from NetworkManager state: setup vs lobby view,
## the roster rows, and which buttons the local player may use.
func _refresh_lobby() -> void:
	if _lobby_box == null:
		return
	var joining := _joining()
	var in_lobby := NetworkManager.is_multiplayer_active() and not joining
	var is_host := in_lobby and NetworkManager.is_host()
	var setup := not in_lobby and not joining
	_practice_btn.visible = setup
	_trials_btn.visible = setup or is_host
	_practice_options_btn.visible = setup
	var changed_view := _lobby_box.visible != in_lobby or _setup_box.visible != setup
	_setup_box.visible = setup
	_lobby_box.visible = in_lobby
	_lobby_actions.visible = in_lobby or joining
	_leave_btn.text = "CANCEL JOIN" if joining else "LEAVE LOBBY"
	_waiting_label.visible = joining or (in_lobby and not is_host)
	_waiting_label.text = "Joining…" if joining else "Waiting for host"
	_rotation_editor.refresh(is_host and not GameConfig.private_yard)
	_edit_lobby_btn.visible = in_lobby and (is_host or GameConfig.is_tdm())
	_edit_lobby_btn.text = "MAP & MATCH SETTINGS" if is_host else "CHOOSE TEAM"
	_start_btn.visible = is_host
	_start_warning.text = NetworkManager.start_block_reason() if is_host else ""
	_start_warning.visible = not _start_warning.text.is_empty()
	_start_btn.disabled = _start_warning.visible
	if _online.visible and (changed_view or (_start_btn.disabled and _start_btn.has_focus())):
		if setup:
			var target := _join_target if _join_target != null else _host_btn
			target.grab_focus()
			_join_target = null
		else:
			_focus_multiplayer()
	_bots_check.visible = not GameConfig.private_yard and not joining and not GameConfig.is_coop()
	_public_room_check.visible = not joining and (not in_lobby or is_host)
	_bots_check.disabled = in_lobby and not is_host
	_bots_check.set_pressed_no_signal(GameConfig.include_bots_in_mp)
	_public_room_check.disabled = GameConfig.private_yard or (in_lobby and not is_host)
	_public_room_check.set_pressed_no_signal(NetworkManager.is_public_room)
	if _map_btn != null:
		_arena_label.visible = not GameConfig.private_yard
		_map_btn.visible = not GameConfig.private_yard
		_map_btn.disabled = GameConfig.private_yard or GameConfig.is_signal_theft() or joining or (in_lobby and not is_host) or not NetworkManager.rotation.itinerary.is_empty()
		_select_map_dropdown_by_id(GameConfig.selected_map_id)
	_refresh_map_info()
	_refresh_mode_widgets()

	var room_code: String = GameConfig.active_room_code
	_room_banner.visible = in_lobby and is_host and room_code != ""
	_room_code_label.text = "ROOM CODE: %s" % room_code
	_refresh_upnp_status_label(NetworkManager.upnp_status_text, NetworkManager.upnp_internet_ready)

	if not in_lobby:
		_wire_menu_focus_neighbors()
		return

	var count: int = NetworkManager.players.size()
	var map_name: String = MapRegistryScript.get_display_name(GameConfig.selected_map_id).to_upper()
	var mode_name := "TDM" if GameConfig.is_tdm() else "FFA"
	var length := "%d MIN" % (MatchManager.get_round_duration() / 60)
	var limits := "%s / %d KILLS" % [length, MatchManager.get_kill_limit()]
	if GameConfig.is_coop():
		mode_name = "CO-OP"
		limits = "%d WAVES" % GameConfig.wave_limit()
	mode_name += " / %s / %s" % [GameConfig.round_preset.to_upper(), limits]
	if GameConfig.is_signal_theft():
		mode_name = "SIGNAL THEFT / 5 MIN / 90 POINTS"
	if GameConfig.private_yard:
		map_name = "SWITCHYARD 12 / " + ("SPLIT POWER" if GameConfig.split_power else "CLASSIC")
		mode_name = ("2v2" if GameConfig.is_tdm() else "DUEL") + " / " + limits
	if GameConfig.is_tdm() and GameConfig.friendly_fire:
		mode_name += " / FF ON"
	var diff_name := GameConfig.get_difficulty_display_name()
	if not GameConfig.is_coop():
		diff_name = "%d / %s" % [GameConfig.bot_count, diff_name] if GameConfig.include_bots_in_mp else "OFF"
	if GameConfig.private_yard:
		diff_name = "OFF / %s END %s" % ["RESISTANCE" if GameConfig.is_tdm() else "HOST", "B" if GameConfig.reverse_yard else "A"]
	_lobby_header.text = "LOBBY ROSTER  (%d / %d)%s\nMAP: %s\nMODE: %s\nBOTS: %s" % [
		count, NetworkManager.get_max_players(), "  -  YOU ARE HOST" if is_host else "", map_name, mode_name, diff_name]

	for child in _roster_list.get_children():
		child.queue_free()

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
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_roster_list.add_child(row)

		# v0.1.7: coloured [RES] / [BIO] team tag in Team Deathmatch (v0.1.8: [RES] in Co-op).
		if GameConfig.is_tdm() or GameConfig.is_coop():
			var team_id: String = NetworkManager.get_player_team(peer_id)
			var team_tag := Label.new()
			team_tag.text = "[BIO]" if team_id == GameConfig.TEAM_BIOMECH else "[RES]"
			team_tag.add_theme_font_size_override("font_size", 15)
			team_tag.add_theme_color_override("font_color", GameConfig.get_team_color(team_id))
			if _mono_font != null:
				team_tag.add_theme_font_override("font", _mono_font)
			row.add_child(team_tag)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.text = "%s%s\n    %s  |  %s  |  %s" % [
			NetworkManager.get_player_display_name(peer_id), tag,
			str(entry.get("gender", "Man")), str(entry.get("skin", "Human Resistance")),
			str(entry.get("primary", "AR-15"))]
		info.add_theme_font_size_override("font_size", 15)
		# Fit four two-line loadouts at 720p without shrinking text or the warning area.
		if GameConfig.private_yard and GameConfig.is_tdm():
			info.add_theme_constant_override("line_spacing", 0)
		var is_biomech: bool = str(entry.get("skin", "")) == "Biomech Infiltrator"
		info.add_theme_color_override("font_color",
			Color(1.0, 0.55, 0.5) if is_biomech else Color(0.95, 0.85, 0.6))
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(info)

	_wire_menu_focus_neighbors()


## Wires explicit keyboard / controller focus neighbors across all currently visible
## interactive controls in navigation and the current setup panel.
func _wire_menu_focus_neighbors() -> void:
	if _deploy_btn == null or _settings_btn == null:
		return

	var left_rows: Array = []
	for button in [_quick_play_btn, _quick_customize_btn, _quick_mp_btn, _settings_btn, _practice_btn, _continue_btn, _trials_btn]:
		if _is_control_navigable(button):
			left_rows.append([button, _practice_options_btn] if button == _practice_btn else [button])
	var right_rows: Array = []
	for field in [_kits_btn, _gender_btn, _skin_btn, _primary_btn, _map_btn, _mode_btn, _team_btn, _ff_check, _difficulty_btn, _deploy_btn, _back_to_lobby_btn]:
		if _is_control_navigable(field):
			var row := [field]
			if field == _mode_btn and _is_control_navigable(_preset_btn):
				row.append(_preset_btn)
			if field == _difficulty_btn and _is_control_navigable(_count_btn):
				row.append(_count_btn)
			right_rows.append(row)
	if _setup_box != null and _setup_box.visible:
		if _is_control_navigable(_callsign_edit):
			right_rows.append([_callsign_edit])
		var code_ctrls: Array = []
		if _is_control_navigable(_room_code_edit):
			code_ctrls.append(_room_code_edit)
		if _is_control_navigable(_join_code_btn):
			code_ctrls.append(_join_code_btn)
		if not code_ctrls.is_empty():
			right_rows.append(code_ctrls)
		if _is_control_navigable(_public_servers_btn):
			right_rows.append([_public_servers_btn])
		var addr_ctrls: Array = []
		if _is_control_navigable(_ip_edit):
			addr_ctrls.append(_ip_edit)
		if _is_control_navigable(_port_edit):
			addr_ctrls.append(_port_edit)
		if not addr_ctrls.is_empty():
			right_rows.append(addr_ctrls)
		var host_ctrls: Array = []
		if _is_control_navigable(_host_btn):
			host_ctrls.append(_host_btn)
		if _is_control_navigable(_join_btn):
			host_ctrls.append(_join_btn)
		if not host_ctrls.is_empty():
			right_rows.append(host_ctrls)
		for ctrl in [_matchmaker_edit, _bots_check, _public_room_check]:
			if _is_control_navigable(ctrl):
				right_rows.append([ctrl])
	else:
		for ctrl in [_bots_check, _public_room_check, _edit_lobby_btn] + _rotation_editor.get_children() + [_copy_code_btn]:
			if _is_control_navigable(ctrl):
				right_rows.append([ctrl])

		if _is_control_navigable(_leave_btn):
			right_rows.append([_start_btn, _leave_btn] if _is_control_navigable(_start_btn) else [_leave_btn])

	var right_entry: Control = right_rows[0][0] if not right_rows.is_empty() else null
	var left_entry: Control = _quick_play_btn if _is_control_navigable(_quick_play_btn) else (
		_deploy_btn if _is_control_navigable(_deploy_btn) else (left_rows[0][0] if not left_rows.is_empty() else null))

	_wire_column_rows(left_rows, null, right_entry)
	_wire_column_rows(right_rows, left_entry, null)

	# Flat tab order across left column then right column.
	var flat: Array[Control] = []
	for r: Array in left_rows:
		for c: Control in r:
			flat.append(c)
	for r: Array in right_rows:
		for c: Control in r:
			flat.append(c)
	for i in range(flat.size()):
		var cur: Control = flat[i]
		var prev_c: Control = flat[(i - 1 + flat.size()) % flat.size()]
		var next_c: Control = flat[(i + 1) % flat.size()]
		cur.focus_previous = cur.get_path_to(prev_c)
		cur.focus_next = cur.get_path_to(next_c)


func _is_control_navigable(ctrl: Control) -> bool:
	if ctrl == null or not ctrl.is_inside_tree() or not ctrl.is_visible_in_tree():
		return false
	if ctrl is BaseButton and (ctrl as BaseButton).disabled:
		return false
	return ctrl.focus_mode != Control.FOCUS_NONE


func _wire_column_rows(rows: Array, left_column_target: Control, right_column_target: Control) -> void:
	for row_idx in range(rows.size()):
		var cur_row: Array = rows[row_idx]
		var above_row: Array = rows[row_idx - 1] if row_idx > 0 else rows[rows.size() - 1]
		var below_row: Array = rows[row_idx + 1] if row_idx + 1 < rows.size() else rows[0]
		for col_idx in range(cur_row.size()):
			var ctrl: Control = cur_row[col_idx]
			var up_target: Control = above_row[mini(col_idx, above_row.size() - 1)]
			var down_target: Control = below_row[mini(col_idx, below_row.size() - 1)]
			ctrl.focus_neighbor_top = ctrl.get_path_to(up_target)
			ctrl.focus_neighbor_bottom = ctrl.get_path_to(down_target)
			if col_idx > 0:
				ctrl.focus_neighbor_left = ctrl.get_path_to(cur_row[col_idx - 1])
			elif left_column_target != null:
				ctrl.focus_neighbor_left = ctrl.get_path_to(left_column_target)
			else:
				ctrl.focus_neighbor_left = NodePath("")
			if col_idx + 1 < cur_row.size():
				ctrl.focus_neighbor_right = ctrl.get_path_to(cur_row[col_idx + 1])
			elif right_column_target != null:
				ctrl.focus_neighbor_right = ctrl.get_path_to(right_column_target)
			else:
				ctrl.focus_neighbor_right = NodePath("")


# ===========================================================================
# v0.1.6  —  Brand Kit theme, Update banner, Career stats, Settings modal
# ===========================================================================

## Loads a font file safely. Imported resources are preferred; a raw .woff2 that has
## not been imported yet is loaded directly; anything else returns null (= default font).
func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Font:
			return res as Font
	if FileAccess.file_exists(path):
		var font_file := FontFile.new()
		if font_file.load_dynamic_font(path) == OK:
			return font_file
	return null


## Builds a flat panel/button style. `bottom_width` >= 0 overrides only the bottom border.
func _make_box(bg_color: Color, border_color: Color, border_width: int, radius: int, bottom_width: int = -1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_color = border_color
	box.set_border_width_all(border_width)
	if bottom_width >= 0:
		box.border_width_bottom = bottom_width
	box.set_corner_radius_all(radius)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	return box


## The Start Menu theme: Inter body text at 18px, Steel panels, Ice-blue focus/hover.
func _build_brand_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	var body_font: Font = _load_font(FONT_BODY_PATH)
	if body_font != null:
		t.default_font = body_font
	_heading_font = _load_font(FONT_HEADING_PATH)
	_mono_font = _load_font(FONT_MONO_PATH)

	var ice_dim: Color = COLOR_ICE.darkened(0.6)
	var field_bg := Color("17263a")

	# Panels / cards
	var panel_box: StyleBoxFlat = _make_box(Color("0b1424ed"), Color("486581"), 1, 6)
	panel_box.content_margin_left = 0.0
	panel_box.content_margin_right = 0.0
	panel_box.content_margin_top = 0.0
	panel_box.content_margin_bottom = 0.0
	t.set_stylebox("panel", "PanelContainer", panel_box)

	# Text
	t.set_color("font_color", "Label", COLOR_TEXT)

	# Buttons (OptionButton inherits these through the Button type)
	t.set_stylebox("normal", "Button", _make_box(field_bg, ice_dim, 1, 4))
	t.set_stylebox("hover", "Button", _make_box(COLOR_STEEL.lightened(0.06), COLOR_ICE, 1, 4))
	t.set_stylebox("pressed", "Button", _make_box(COLOR_ICE.darkened(0.7), COLOR_ICE, 1, 4))
	t.set_stylebox("disabled", "Button", _make_box(COLOR_NIGHT, COLOR_STEEL.lightened(0.08), 1, 4))
	var focus_box: StyleBoxFlat = _make_box(Color(0, 0, 0, 0), COLOR_ICE, 2, 4)
	focus_box.draw_center = false
	t.set_stylebox("focus", "Button", focus_box)
	t.set_color("font_color", "Button", COLOR_TEXT)
	t.set_color("font_hover_color", "Button", COLOR_ICE)
	t.set_color("font_pressed_color", "Button", COLOR_TEXT)
	t.set_color("font_focus_color", "Button", COLOR_TEXT)
	t.set_color("font_disabled_color", "Button", COLOR_MUTED.darkened(0.3))

	# Check boxes stay frameless (just the tick + label)
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		t.set_stylebox(state, "CheckBox", StyleBoxEmpty.new())
	t.set_icon("unchecked", "CheckBox", _checkbox_icon(false))
	t.set_icon("checked", "CheckBox", _checkbox_icon(true))
	t.set_constant("h_separation", "CheckBox", 8)
	t.set_color("font_color", "CheckBox", COLOR_TEXT)
	t.set_color("font_hover_color", "CheckBox", COLOR_ICE)
	t.set_color("font_pressed_color", "CheckBox", COLOR_TEXT)

	# Text fields
	t.set_stylebox("normal", "LineEdit", _make_box(field_bg, ice_dim, 1, 4))
	t.set_stylebox("focus", "LineEdit", focus_box)
	t.set_color("font_color", "LineEdit", COLOR_TEXT)
	t.set_color("font_placeholder_color", "LineEdit", COLOR_MUTED.darkened(0.25))
	t.set_color("caret_color", "LineEdit", COLOR_ICE)
	t.set_color("selection_color", "LineEdit", COLOR_ICE.darkened(0.55))

	# Dropdown popups
	t.set_stylebox("panel", "PopupMenu", _make_box(COLOR_STEEL, COLOR_ICE.darkened(0.4), 1, 4))
	t.set_stylebox("hover", "PopupMenu", _make_box(COLOR_ICE.darkened(0.65), COLOR_ICE.darkened(0.65), 0, 2))
	t.set_color("font_color", "PopupMenu", COLOR_TEXT)
	t.set_color("font_hover_color", "PopupMenu", COLOR_ICE)

	# Sliders (Settings modal)
	var track: StyleBoxFlat = _make_box(field_bg, ice_dim, 1, 3)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	t.set_stylebox("slider", "HSlider", track)
	var filled: StyleBoxFlat = _make_box(COLOR_ICE.darkened(0.25), COLOR_ICE.darkened(0.25), 0, 3)
	filled.content_margin_top = 3.0
	filled.content_margin_bottom = 3.0
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)

	# Separators: a thin Ice-blue rule
	var rule := StyleBoxLine.new()
	rule.color = ice_dim
	rule.thickness = 1
	t.set_stylebox("separator", "HSeparator", rule)
	return t


## Chakra Petch heading font at `size` (keeps the default font if it failed to load).
func _apply_heading_font(control: Control, size: int) -> void:
	if _heading_font != null:
		control.add_theme_font_override("font", _heading_font)
	control.add_theme_font_size_override("font_size", size)


## Signal-crimson call-to-action style (DEPLOY / START MATCH).
func _style_cta_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(COLOR_CRIMSON.darkened(0.25), COLOR_CRIMSON, 1, 4))
	btn.add_theme_stylebox_override("hover", _make_box(COLOR_CRIMSON, COLOR_CRIMSON.lightened(0.35), 1, 4))
	btn.add_theme_stylebox_override("pressed", _make_box(COLOR_CRIMSON.darkened(0.45), COLOR_CRIMSON, 1, 4))
	btn.add_theme_stylebox_override("disabled", _make_box(COLOR_CRIMSON.darkened(0.7), COLOR_CRIMSON.darkened(0.55), 1, 4))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, COLOR_TEXT)
	_apply_heading_font(btn, 19)


# --- Update banner ---------------------------------------------------------

func _on_update_available(latest_tag: String, release_url: String) -> void:
	_update_url = release_url
	_update_banner.text = "UPDATE AVAILABLE (%s) — CLICK TO DOWNLOAD" % latest_tag
	_update_banner.tooltip_text = release_url
	_career_label.hide()
	_update_banner.visible = true


func _on_update_banner_pressed() -> void:
	if _update_url != "":
		OS.shell_open(_update_url)


# --- Profile persistence + career ------------------------------------------

## Saves user://profile.cfg right away (also the debounce Timer's timeout target).
func _save_profile_now() -> void:
	if _save_timer != null:
		_save_timer.stop()
	ProfileManager.save_profile()


## Restarts the debounce Timer so rapid edits (typing, dragging) cause one save.
func _queue_profile_save() -> void:
	if _save_timer != null:
		_save_timer.start()


func _on_callsign_changed(new_text: String) -> void:
	var callsign: String = new_text.strip_edges()
	GameConfig.player_name = callsign if callsign != "" else "OPERATOR"
	_queue_profile_save()


func _on_matchmaker_changed(_new_text: String) -> void:
	_apply_matchmaker_url()
	_queue_profile_save()


## Updates the CAREER STATS line and the CONTINUE LAST DEPLOY button.
func _refresh_career() -> void:
	var stats: Dictionary = ProfileManager.get_career_stats()
	var kills: int = int(stats.get("total_kills", 0))
	var deaths: int = int(stats.get("total_deaths", 0))
	var kd: float = float(stats.get("kd", 0.0))
	var wins: int = int(stats.get("matches_won", 0))
	var matches: int = int(stats.get("matches_played", 0))
	var best_wave: int = int(stats.get("highest_wave", 0))
	if _career_label != null:
		var career_text: String = "KILLS  %d     DEATHS  %d     K/D  %.2f     WINS  %d     MATCHES  %d" % [kills, deaths, kd, wins, matches]
		# v0.1.8: best Co-op Wave Survival wave, once one has been reached.
		if best_wave > 0:
			career_text += "  BEST WAVE: %d" % best_wave
		var short := ProfileManager.short_results
		if short.played > 0 or short.best_wave > 0:
			career_text += "\nSHORT   KILLS %d   DEATHS %d   WINS %d   MATCHES %d   BEST WAVE %d" % [
				short.kills, short.deaths, short.wins, short.played, short.best_wave]
			_career_label.position.y = 23
		_career_label.text = career_text
		_career_label.tooltip_text = career_text

	if _continue_btn != null:
		var last_map: String = str(stats.get("last_map_id", ""))
		var has_last: bool = last_map != "" and MapRegistryScript.is_valid_map(last_map)
		_continue_btn.visible = has_last
		_trials_btn.position.y = 390 if has_last else 343
		if has_last:
			_continue_btn.tooltip_text = "Solo vs bots on %s" % MapRegistryScript.get_display_name(last_map)
		_wire_menu_focus_neighbors()


# --- Settings modal --------------------------------------------------------

## Full-screen dimmed overlay holding the SETTINGS card. Hidden until SETTINGS is pressed.
func _build_settings_overlay() -> Control:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP  # block clicks to the menu behind
	overlay.visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(COLOR_NIGHT, 0.82)
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	panel.add_theme_stylebox_override("panel", _make_box(COLOR_STEEL, COLOR_ICE.darkened(0.3), 1, 6))
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 22)
	panel.add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	margin.add_child(columns)
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size.x = 410
	vbox.add_theme_constant_override("separation", 6)
	columns.add_child(vbox)
	columns.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 430
	right.add_theme_constant_override("separation", 9)
	columns.add_child(right)
	var heading := Label.new()
	heading.text = "GRAPHICS"
	_apply_heading_font(heading, 26)
	heading.add_theme_color_override("font_color", COLOR_ICE)
	var tabs := HBoxContainer.new()
	right.add_child(tabs)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(heading)
	var switch_page := Button.new()
	switch_page.name = "ComfortSwitch"
	switch_page.text = "AUDIO & COMFORT"
	switch_page.toggle_mode = true
	tabs.add_child(switch_page)
	right.add_child(HSeparator.new())
	var graphics := preload("res://scripts/graphics_panel.gd").new()
	graphics.name = "GraphicsPanel"
	graphics.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(graphics)
	graphics.add_preview(_preview_camera)
	var comfort := preload("res://scripts/ui/comfort_panel.gd").new()
	comfort.name = "ComfortPanel"
	comfort.hide()
	right.add_child(comfort)
	switch_page.toggled.connect(func(active: bool):
		graphics.visible = not active
		comfort.visible = active
		heading.text = "AUDIO & COMFORT" if active else "GRAPHICS"
		switch_page.text = "BACK TO GRAPHICS" if active else "AUDIO & COMFORT"
		switch_page.focus_neighbor_bottom = switch_page.get_path_to(comfort.samples.Ambience if active else graphics.preset)
		if active:
			comfort.refresh()
	)

	var title := Label.new()
	title.text = "SETTINGS"
	_apply_heading_font(title, 26)
	title.add_theme_color_override("font_color", COLOR_ICE)
	vbox.add_child(title)
	vbox.add_child(HSeparator.new())

	_sens_value = Label.new()
	_sens_slider = _add_setting_slider(vbox, "Mouse Sensitivity", _sens_value,
		ProfileManager.SENSITIVITY_MIN, ProfileManager.SENSITIVITY_MAX, 0.0001)
	_sens_slider.value_changed.connect(_on_sensitivity_changed)

	_volume_value = Label.new()
	_volume_slider = _add_setting_slider(vbox, "Master Volume", _volume_value, 0.0, 100.0, 1.0)
	_volume_slider.value_changed.connect(_on_volume_changed)

	_fov_value = Label.new()
	_fov_slider = _add_setting_slider(vbox, "Field of View", _fov_value,
		ProfileManager.FOV_MIN, ProfileManager.FOV_MAX, 1.0)
	_fov_slider.value_changed.connect(_on_fov_changed)

	_fullscreen_check = CheckBox.new()
	_fullscreen_check.text = "Fullscreen"
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	var display_options := HBoxContainer.new()
	display_options.add_theme_constant_override("separation", 24)
	vbox.add_child(display_options)
	display_options.add_child(_fullscreen_check)
	_bodycam_check = CheckBox.new()
	_bodycam_check.text = "Bodycam Filter"
	_bodycam_check.toggled.connect(func(enabled: bool):
		GameConfig.bodycam_filter = enabled
		_save_profile_now()
	)
	display_options.add_child(_bodycam_check)
	_bodycam_check.focus_neighbor_right = _bodycam_check.get_path_to(switch_page)
	switch_page.focus_neighbor_left = switch_page.get_path_to(_bodycam_check)

	# v0.1.9: gamepad / controller settings.
	vbox.add_child(HSeparator.new())

	var pad_head := HBoxContainer.new()
	vbox.add_child(pad_head)
	var pad_title := Label.new()
	pad_title.text = "CONTROLLER"
	pad_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad_title.add_theme_color_override("font_color", COLOR_ICE)
	pad_head.add_child(pad_title)
	_controller_status_label = Label.new()
	_controller_status_label.add_theme_font_size_override("font_size", 12)
	if _mono_font != null:
		_controller_status_label.add_theme_font_override("font", _mono_font)
	pad_head.add_child(_controller_status_label)

	_pad_sens_value = Label.new()
	_pad_sens_slider = _add_setting_slider(vbox, "Gamepad Sensitivity", _pad_sens_value,
		ProfileManager.GAMEPAD_SENS_MIN, ProfileManager.GAMEPAD_SENS_MAX, 0.1)
	_pad_sens_slider.value_changed.connect(_on_pad_sensitivity_changed)

	_deadzone_value = Label.new()
	_deadzone_slider = _add_setting_slider(vbox, "Stick Deadzone", _deadzone_value,
		ProfileManager.DEADZONE_MIN, ProfileManager.DEADZONE_MAX, 0.01)
	_deadzone_slider.value_changed.connect(_on_deadzone_changed)

	_invert_y_check = CheckBox.new()
	_invert_y_check.text = "Invert Look Y"
	_invert_y_check.toggled.connect(_on_invert_y_toggled)
	vbox.add_child(_invert_y_check)

	vbox.add_child(HSeparator.new())

	var close_btn := Button.new()
	close_btn.text = "DONE"
	close_btn.custom_minimum_size = Vector2(0, 42)
	close_btn.pressed.connect(_close_settings)
	# Secondary settings pages share the same frame and return to their entry.
	var entries := HBoxContainer.new()
	vbox.add_child(entries)
	var controls_btn := Button.new()
	controls_btn.name = "ControlsEntry"
	controls_btn.text = "CONTROLS"
	controls_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entries.add_child(controls_btn)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entries.add_child(close_btn)
	# Up/down visits both columns even when a slider consumes horizontal input.
	overlay.ready.connect(func():
		var path: Array[Control] = [_sens_slider, _volume_slider, _fov_slider, _fullscreen_check,
			_bodycam_check, _pad_sens_slider, _deadzone_slider, _invert_y_check, controls_btn,
			close_btn, switch_page, graphics.preset, graphics.scale_slider, graphics.samples,
			graphics.shake, graphics.fps]
		for i in range(1, path.size()):
			path[i - 1].focus_neighbor_bottom = path[i - 1].get_path_to(path[i])
			path[i].focus_neighbor_top = path[i].get_path_to(path[i - 1])
		comfort.samples.Ambience.focus_neighbor_top = comfort.samples.Ambience.get_path_to(switch_page)
		for last in [graphics.more, comfort._dark]:
			last.focus_neighbor_bottom = last.get_path_to(_sens_slider)
		_sens_slider.focus_neighbor_top = _sens_slider.get_path_to(switch_page)
		controls_btn.focus_neighbor_right = controls_btn.get_path_to(close_btn)
		close_btn.focus_neighbor_left = close_btn.get_path_to(controls_btn)
	)
	var controls := preload("res://scripts/ui/controls_panel.gd").new()
	controls.name = "ControlsPanel"
	controls.hide()
	margin.add_child(controls)
	controls_btn.pressed.connect(func():
		columns.hide()
		controls.open()
	)
	controls.closed.connect(func():
		_save_profile_now()
		controls.hide()
		columns.show()
		controls_btn.grab_focus()
	)

	return overlay


## One labelled slider row: "Name ........ value" above the slider itself.
func _add_setting_slider(parent: VBoxContainer, label_text: String, value_label: Label,
		min_value: float, max_value: float, step: float) -> HSlider:
	var head := HBoxContainer.new()
	parent.add_child(head)

	var name_label := Label.new()
	name_label.text = label_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)

	value_label.add_theme_color_override("font_color", COLOR_ICE)
	if _mono_font != null:
		value_label.add_theme_font_override("font", _mono_font)
	head.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.custom_minimum_size = Vector2(0, 26)
	slider.drag_ended.connect(func(_changed: bool): _save_profile_now())
	parent.add_child(slider)
	return slider


func _open_settings() -> void:
	AudioManager.play_menu_cue()
	# Sync widgets from GameConfig without firing their change handlers.
	_sens_slider.set_value_no_signal(GameConfig.mouse_sensitivity)
	_volume_slider.set_value_no_signal(roundf(GameConfig.master_volume * 100.0))
	_fov_slider.set_value_no_signal(GameConfig.base_fov)
	_fullscreen_check.set_pressed_no_signal(GameConfig.fullscreen)
	_bodycam_check.set_pressed_no_signal(GameConfig.bodycam_filter)
	_pad_sens_slider.set_value_no_signal(GameConfig.gamepad_sensitivity)
	_deadzone_slider.set_value_no_signal(GameConfig.gamepad_deadzone)
	_invert_y_check.set_pressed_no_signal(GameConfig.invert_y)
	_refresh_setting_labels()
	_refresh_controller_status()
	# Keep directional focus and Tab inside the modal, including subpages.
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_settings_overlay.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED
	_settings_overlay.visible = true
	_sens_slider.grab_focus()


func _close_settings() -> void:
	AudioManager.play_menu_cue()
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_settings_overlay.visible = false
	_save_profile_now()
	if _settings_btn != null and _settings_btn.is_visible_in_tree():
		_settings_btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	# Esc closes the Public Server Browser or Settings modal.
	if _browser_overlay != null and _browser_overlay.visible and event.is_action_pressed("ui_cancel"):
		_close_server_browser()
		get_viewport().set_input_as_handled()
		return
	# The desktop ui_cancel default only maps Escape. Keep B local to Settings.
	var pad_back: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
	if _settings_overlay != null and _settings_overlay.visible and (event.is_action_pressed("ui_cancel") or pad_back):
		_close_settings()
		get_viewport().set_input_as_handled()
		return
	if _back_to_lobby_btn.is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		_on_quick_multiplayer_pressed()
		get_viewport().set_input_as_handled()
		return
	if _online.visible and _joining() and event.is_action_pressed("ui_cancel"):
		_on_leave_pressed()
		get_viewport().set_input_as_handled()
		return
	if _online.visible and event.is_action_pressed("ui_cancel"):
		_show_online(false)
		_quick_mp_btn.grab_focus()
		get_viewport().set_input_as_handled()


# ===========================================================================
# v0.2.0  —  Public Server Browser modal
# ===========================================================================

func _build_server_browser_overlay() -> Control:
	var overlay := Control.new()
	overlay.name = "ServerBrowserOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(COLOR_NIGHT, 0.84)
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(860, 520)
	panel.add_theme_stylebox_override("panel", _make_box(COLOR_STEEL, COLOR_ICE.darkened(0.25), 1, 6))
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 22)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	vbox.add_child(header_row)

	var title := Label.new()
	title.text = "PUBLIC SERVER BROWSER"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_heading_font(title, 26)
	title.add_theme_color_override("font_color", COLOR_ICE)
	header_row.add_child(title)

	_browser_refresh_btn = Button.new()
	_browser_refresh_btn.text = "REFRESH"
	_browser_refresh_btn.custom_minimum_size = Vector2(120, 38)
	_browser_refresh_btn.pressed.connect(_refresh_public_servers)
	header_row.add_child(_browser_refresh_btn)

	_browser_close_btn = Button.new()
	_browser_close_btn.text = "CLOSE"
	_browser_close_btn.custom_minimum_size = Vector2(100, 38)
	_browser_close_btn.pressed.connect(_close_server_browser)
	header_row.add_child(_browser_close_btn)

	_browser_status_label = Label.new()
	_browser_status_label.text = "Loading public servers..."
	_browser_status_label.add_theme_font_size_override("font_size", 14)
	_browser_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	if _mono_font != null:
		_browser_status_label.add_theme_font_override("font", _mono_font)
	vbox.add_child(_browser_status_label)

	vbox.add_child(HSeparator.new())

	# Column headers
	var col_header := HBoxContainer.new()
	col_header.add_theme_constant_override("separation", 10)
	vbox.add_child(col_header)
	col_header.add_child(_make_browser_header_label("SERVER / HOST", 250, true))
	col_header.add_child(_make_browser_header_label("MAP", 145, false))
	col_header.add_child(_make_browser_header_label("MODE", 65, false))
	col_header.add_child(_make_browser_header_label("DIFFICULTY", 95, false))
	col_header.add_child(_make_browser_header_label("PLAYERS", 75, false))
	col_header.add_child(_make_browser_header_label("CODE", 85, false))
	col_header.add_child(_make_browser_header_label("", 96, false))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_browser_list = VBoxContainer.new()
	_browser_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browser_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_browser_list)

	return overlay


func _make_browser_header_label(text: String, min_w: float, expand: bool) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.custom_minimum_size = Vector2(min_w, 0)
	if expand:
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", COLOR_ICE)
	if _mono_font != null:
		lbl.add_theme_font_override("font", _mono_font)
	return lbl


func _open_server_browser() -> void:
	if _browser_overlay == null:
		return
	_apply_matchmaker_url()
	_browser_overlay.visible = true
	if _browser_close_btn != null:
		_browser_close_btn.grab_focus()
	_refresh_public_servers()


func _close_server_browser() -> void:
	NetworkManager.room_client.cancel_public_list()
	_browser_loading = false
	if _browser_timeout_timer != null:
		_browser_timeout_timer.stop()
	if _browser_refresh_btn != null:
		_browser_refresh_btn.disabled = false
	if _browser_overlay != null:
		_browser_overlay.visible = false
	if _public_servers_btn != null and _public_servers_btn.is_visible_in_tree():
		_public_servers_btn.grab_focus()
	elif _deploy_btn != null and _deploy_btn.is_visible_in_tree():
		_deploy_btn.grab_focus()


func _refresh_public_servers() -> void:
	_browser_loading = true
	if _browser_timeout_timer != null:
		_browser_timeout_timer.start()
	if _browser_status_label != null:
		_browser_status_label.text = "Loading public servers..."
		_browser_status_label.add_theme_color_override("font_color", COLOR_ICE)
	if _browser_refresh_btn != null:
		_browser_refresh_btn.disabled = true
	if _browser_list != null:
		for child in _browser_list.get_children():
			child.queue_free()
	NetworkManager.fetch_public_servers()


func _on_room_client_request_failed(reason: String) -> void:
	# RoomCodeClient shares request_failed between background heartbeats and directory
	# refreshes. Only update the server browser if a directory fetch is actively in flight.
	if not _browser_loading:
		return
	_on_public_servers_failed(reason)


func _on_browser_timeout() -> void:
	if not _browser_loading:
		return
	_on_public_servers_failed("Timed out waiting for the server directory.")


func _on_public_servers_failed(reason: String) -> void:
	_browser_loading = false
	if _browser_timeout_timer != null:
		_browser_timeout_timer.stop()
	if _browser_refresh_btn != null:
		_browser_refresh_btn.disabled = false

	var clean_reason: String = reason.strip_edges()
	if clean_reason.is_empty():
		clean_reason = "Could not reach the server directory."
	if _browser_status_label != null:
		_browser_status_label.text = "Error: %s — Press REFRESH to retry." % clean_reason
		_browser_status_label.add_theme_color_override("font_color", STATUS_ERROR)

	if _browser_list != null:
		for child in _browser_list.get_children():
			child.queue_free()
		var err_lbl := Label.new()
		err_lbl.text = "Could not load public servers from %s.\n%s\n\nCheck your Matchmaker URL or network connection, then press REFRESH to try again." % [
			GameConfig.room_server_url, clean_reason]
		err_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		err_lbl.add_theme_font_size_override("font_size", 15)
		err_lbl.add_theme_color_override("font_color", STATUS_ERROR)
		_browser_list.add_child(err_lbl)

	if _browser_overlay != null and _browser_overlay.visible and _browser_refresh_btn != null:
		_browser_refresh_btn.grab_focus()


func _on_public_servers_updated(servers: Array) -> void:
	_browser_loading = false
	if _browser_timeout_timer != null:
		_browser_timeout_timer.stop()
	if _browser_refresh_btn != null:
		_browser_refresh_btn.disabled = false
	if _browser_list == null:
		return
	for child in _browser_list.get_children():
		child.queue_free()

	if servers.is_empty():
		if _browser_status_label != null:
			_browser_status_label.text = "No public servers online — host one!"
			_browser_status_label.add_theme_color_override("font_color", COLOR_MUTED)
		var empty_lbl := Label.new()
		empty_lbl.text = "No active public servers found on %s.\nCheck 'List in Public Server Browser' and click HOST MATCH to start one!" % GameConfig.room_server_url
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 15)
		empty_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_browser_list.add_child(empty_lbl)
		return

	var count: int = servers.size()
	if _browser_status_label != null:
		_browser_status_label.text = "%d active public server%s" % [count, "" if count == 1 else "s"]
		_browser_status_label.add_theme_color_override("font_color", STATUS_OK)

	for raw_srv in servers:
		if raw_srv is Dictionary:
			var srv: Dictionary = raw_srv as Dictionary
			_browser_list.add_child(_make_server_browser_row(srv))


func _make_server_browser_row(srv: Dictionary) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.add_theme_stylebox_override("panel", _make_box(COLOR_NIGHT.lightened(0.05), COLOR_ICE.darkened(0.55), 1, 4))

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	row_panel.add_child(hbox)

	var host_name: String = str(srv.get("host_name", "UNKNOWN HOST"))
	var is_dedicated: bool = bool(srv.get("is_dedicated", false))
	var internet_ready: bool = bool(srv.get("internet_ready", false))
	var map_id: String = str(srv.get("map_id", MapRegistryScript.DEFAULT_MAP_ID))
	var mode_id: String = str(srv.get("game_mode", "ffa")).to_lower()
	var diff_id: String = str(srv.get("bot_difficulty", "veteran")).to_lower()
	var cur_players: int = int(srv.get("players", 1))
	var max_players: int = int(srv.get("max_players", NetworkManager.MAX_PLAYERS))
	var code: String = str(srv.get("code", ""))
	var state: String = str(srv.get("state", "lobby")).strip_edges().to_lower()
	var server_joinable: bool = bool(srv.get("joinable", true))
	var is_full: bool = max_players > 0 and cur_players >= max_players
	var is_in_match: bool = state != "" and state != "lobby"
	var can_join: bool = (not code.is_empty()) and server_joinable and (not is_full) and (not is_in_match)

	# Server/Host name + badges
	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.custom_minimum_size = Vector2(250, 0)
	name_box.add_theme_constant_override("separation", 2)
	hbox.add_child(name_box)

	var name_lbl := Label.new()
	name_lbl.text = host_name
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	name_box.add_child(name_lbl)

	if is_dedicated or internet_ready:
		var badge_row := HBoxContainer.new()
		badge_row.add_theme_constant_override("separation", 6)
		name_box.add_child(badge_row)
		if is_dedicated:
			var ded_lbl := Label.new()
			ded_lbl.text = "[DEDICATED]"
			ded_lbl.add_theme_font_size_override("font_size", 11)
			ded_lbl.add_theme_color_override("font_color", COLOR_ICE)
			if _mono_font != null:
				ded_lbl.add_theme_font_override("font", _mono_font)
			badge_row.add_child(ded_lbl)
		if internet_ready:
			var net_lbl := Label.new()
			net_lbl.text = "[INTERNET]"
			net_lbl.add_theme_font_size_override("font_size", 11)
			net_lbl.add_theme_color_override("font_color", STATUS_OK)
			if _mono_font != null:
				net_lbl.add_theme_font_override("font", _mono_font)
			badge_row.add_child(net_lbl)

	# Map
	var map_lbl := Label.new()
	map_lbl.text = MapRegistryScript.get_display_name(map_id)
	map_lbl.custom_minimum_size = Vector2(145, 0)
	map_lbl.add_theme_font_size_override("font_size", 14)
	map_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	hbox.add_child(map_lbl)

	# Mode
	var mode_text: String = "FFA"
	if mode_id == "tdm":
		mode_text = "TDM"
	elif mode_id == "coop":
		mode_text = "CO-OP"
	var mode_lbl := Label.new()
	mode_lbl.text = mode_text
	mode_lbl.custom_minimum_size = Vector2(65, 0)
	mode_lbl.add_theme_font_size_override("font_size", 13)
	mode_lbl.add_theme_color_override("font_color", COLOR_ICE)
	if _mono_font != null:
		mode_lbl.add_theme_font_override("font", _mono_font)
	hbox.add_child(mode_lbl)

	# Difficulty
	var diff_lbl := Label.new()
	diff_lbl.text = GameConfig.get_difficulty_display_name(diff_id)
	diff_lbl.custom_minimum_size = Vector2(95, 0)
	diff_lbl.add_theme_font_size_override("font_size", 12)
	var diff_col: Color = COLOR_ICE
	if diff_id == "recruit":
		diff_col = STATUS_OK
	elif diff_id == "terminator":
		diff_col = COLOR_CRIMSON
	diff_lbl.add_theme_color_override("font_color", diff_col)
	if _mono_font != null:
		diff_lbl.add_theme_font_override("font", _mono_font)
	hbox.add_child(diff_lbl)

	# Players
	var players_lbl := Label.new()
	players_lbl.text = "%d/%d" % [cur_players, max_players]
	players_lbl.custom_minimum_size = Vector2(75, 0)
	players_lbl.add_theme_font_size_override("font_size", 14)
	players_lbl.add_theme_color_override("font_color", STATUS_AMBER if cur_players >= max_players else COLOR_TEXT)
	if _mono_font != null:
		players_lbl.add_theme_font_override("font", _mono_font)
	hbox.add_child(players_lbl)

	# Code
	var code_lbl := Label.new()
	code_lbl.text = code
	code_lbl.custom_minimum_size = Vector2(85, 0)
	code_lbl.add_theme_font_size_override("font_size", 14)
	code_lbl.add_theme_color_override("font_color", STATUS_OK)
	if _mono_font != null:
		code_lbl.add_theme_font_override("font", _mono_font)
	hbox.add_child(code_lbl)

	# 1-click JOIN button (disabled with clear status label for in-match, full, or locked rooms)
	var join_btn := Button.new()
	if is_in_match:
		join_btn.text = "IN MATCH"
		join_btn.tooltip_text = "Match is already in progress"
	elif is_full:
		join_btn.text = "FULL"
		join_btn.tooltip_text = "Server is full"
	elif not server_joinable:
		join_btn.text = "LOCKED"
		join_btn.tooltip_text = "Server is not accepting new players"
	else:
		join_btn.text = "JOIN"
		join_btn.tooltip_text = "Join room %s" % code
	join_btn.custom_minimum_size = Vector2(96, 34)
	join_btn.disabled = not can_join
	_style_cta_button(join_btn)
	join_btn.add_theme_font_size_override("font_size", 14)
	if can_join:
		join_btn.pressed.connect(_on_browser_join_pressed.bind(code))
	hbox.add_child(join_btn)

	return row_panel


func _on_browser_join_pressed(code: String) -> void:
	if code.is_empty():
		return
	_close_server_browser()
	_room_code_edit.text = code
	_apply_selections_to_config()
	_begin_room_lookup(code)


func _refresh_setting_labels() -> void:
	_sens_value.text = "%.4f" % GameConfig.mouse_sensitivity
	_volume_value.text = "%d%%" % int(roundf(GameConfig.master_volume * 100.0))
	_fov_value.text = "%d°" % int(roundf(GameConfig.base_fov))
	_pad_sens_value.text = "%.1fx" % GameConfig.gamepad_sensitivity
	_deadzone_value.text = "%.2f" % GameConfig.gamepad_deadzone


func _on_sensitivity_changed(value: float) -> void:
	GameConfig.mouse_sensitivity = clampf(value, ProfileManager.SENSITIVITY_MIN, ProfileManager.SENSITIVITY_MAX)
	_refresh_setting_labels()
	_queue_profile_save()


func _on_volume_changed(value: float) -> void:
	GameConfig.master_volume = clampf(value / 100.0, 0.0, 1.0)
	ProfileManager.apply_settings()  # live: hear the new volume immediately
	_refresh_setting_labels()
	_queue_profile_save()


func _on_fov_changed(value: float) -> void:
	GameConfig.base_fov = clampf(value, ProfileManager.FOV_MIN, ProfileManager.FOV_MAX)
	_refresh_setting_labels()
	_queue_profile_save()


func _on_fullscreen_toggled(pressed: bool) -> void:
	GameConfig.fullscreen = pressed
	ProfileManager.apply_settings()
	_save_profile_now()


## v0.1.9 gamepad settings ------------------------------------------------------

func _on_pad_sensitivity_changed(value: float) -> void:
	GameConfig.gamepad_sensitivity = clampf(value, ProfileManager.GAMEPAD_SENS_MIN, ProfileManager.GAMEPAD_SENS_MAX)
	_refresh_setting_labels()
	_queue_profile_save()


func _on_deadzone_changed(value: float) -> void:
	GameConfig.gamepad_deadzone = clampf(value, ProfileManager.DEADZONE_MIN, ProfileManager.DEADZONE_MAX)
	_refresh_setting_labels()
	_queue_profile_save()


func _on_invert_y_toggled(pressed: bool) -> void:
	GameConfig.invert_y = pressed
	_save_profile_now()


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_controller_status()


## Subtle status line in the Settings modal: is any gamepad plugged in right now?
func _refresh_controller_status() -> void:
	if _controller_status_label == null:
		return
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.size() > 0:
		_controller_status_label.text = "CONTROLLER DETECTED"
		_controller_status_label.add_theme_color_override("font_color", STATUS_OK)
	else:
		_controller_status_label.text = "KEYBOARD + MOUSE"
		_controller_status_label.add_theme_color_override("font_color", COLOR_MUTED)


func _checkbox_icon(checked: bool) -> Texture2D:
	var icon := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	icon.fill(COLOR_ICE if checked else Color("91b9d4"))
	if checked:
		for x in range(3, 15):
			icon.fill_rect(Rect2i(x, 11 - absi(x - 7), 2, 3), COLOR_NIGHT)
	else:
		icon.fill_rect(Rect2i(2, 2, 14, 14), COLOR_NIGHT)
	return ImageTexture.create_from_image(icon)
