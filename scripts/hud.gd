extends CanvasLayer
## Tactical FPS HUD: dynamic 4-bar crosshair, polished hitmarker, live kill feed,
## HP & Vest Armor bars, ammo, kill counter, pickup toasts, flashbang whiteout,
## plus Milestone 4B match-loop UI (Match Bar, Tab Scoreboard, Respawn Banner,
## Esc Pause Menu, and End-of-Match Victory/Defeat summary screen).

signal resume_requested()

const WorldMarkerProjector := preload("res://scripts/world_marker_projector.gd")
const ProjectileSmoke := preload("res://scripts/projectile_smoke.gd")
const MapRegistryScript := preload("res://scripts/map_registry.gd")

const CROSSHAIR_HIP_GAP := preload("res://scripts/comfort_settings.gd").HIP_GAP
const CROSSHAIR_ADS_GAP: float = 3.0
const CROSSHAIR_MAX_BLOOM: float = 36.0
const KILL_FEED_MAX_ENTRIES: int = 4
const END_SCREEN_MAX_ROWS: int = 8
## Ammo readout colours (normal / Phase-40 heat warning / overheated).
const AMMO_COLOR: Color = Color(0.55, 0.85, 1.0)
const HEAT_HOT_COLOR: Color = Color(1.0, 0.62, 0.22)
const OVERHEAT_COLOR: Color = Color(1.0, 0.165, 0.12)
## BioMech War brand kit palette (#0A0F1A / #0D1424 / #8CB8FF / #FF2A1F / #8CD9FF).
const BRAND_VOID: Color = Color(0.039, 0.059, 0.102, 0.90)     # #0A0F1A
const BRAND_PANEL: Color = Color(0.051, 0.078, 0.141, 0.92)    # #0D1424
const BRAND_BLUE: Color = Color(0.549, 0.722, 1.0, 1.0)        # #8CB8FF
const BRAND_CRIMSON: Color = Color(1.0, 0.165, 0.122, 1.0)     # #FF2A1F
const BRAND_CYAN: Color = Color(0.549, 0.851, 1.0, 1.0)        # #8CD9FF
const BRAND_AMBER: Color = Color(1.0, 0.74, 0.28, 1.0)
## TDM Team Accent Colors (Resistance #47C2FF / Biomech #FF2A1F).
const TEAM_BLUE: Color = Color(0.278, 0.761, 1.0, 1.0)         # #47C2FF
const TEAM_RED: Color = BRAND_CRIMSON                          # #FF2A1F
## Player-relative friendliness colors (Design #5: allies are ALWAYS friendly blue/cyan,
## enemies are ALWAYS hostile red/orange regardless of cosmetic faction choice).
const ALLY_COLOR: Color = Color(0.278, 0.780, 1.0, 1.0)        # #47C7FF friendly cyan-blue
const ENEMY_COLOR: Color = Color(1.0, 0.275, 0.145, 1.0)       # #FF4625 high-contrast hostile red-orange
const MARKER_OUTLINE_COLOR: Color = Color(0.03, 0.05, 0.09, 0.92)
const WORLD_MARKER_ALLY_RANGE: float = 75.0
const WORLD_MARKER_ENEMY_LOS_RANGE: float = 48.0
## Bot AI Difficulty Pill Accent Colors (Recruit green / Veteran ice-blue / Terminator crimson).
const DIFF_RECRUIT_COLOR: Color = Color(0.28, 0.88, 0.56, 1.0)
const DIFF_VETERAN_COLOR: Color = BRAND_CYAN
const DIFF_TERMINATOR_COLOR: Color = BRAND_CRIMSON
## Directional damage indicator, tactical radar, and reload bar tuning.
const DAMAGE_INDICATOR_DURATION: float = 0.85
const DAMAGE_INDICATOR_RADIUS: float = 78.0
const DAMAGE_INDICATOR_HALF_ARC: float = 0.34
const RADAR_SIZE: float = 136.0
const RADAR_RANGE: float = 45.0
const RADAR_SCAN_HZ: float = 15.0
const RADAR_SCAN_INTERVAL: float = 1.0 / RADAR_SCAN_HZ  # ~0.067s (15 Hz bounded scan rate)
const RELOAD_BAR_WIDTH: float = 110.0
const RELOAD_BAR_HEIGHT: float = 5.0
## Sniper scope overlay styling.
const SCOPE_FRAME_COLOR: Color = Color(0.01, 0.015, 0.02, 0.97)
const SCOPE_RETICLE_COLOR: Color = Color(0.02, 0.03, 0.04, 0.95)
const SCOPE_ACCENT_COLOR: Color = Color(0.35, 0.9, 1.0, 0.85)
const WAVE_BANNER_DURATION: float = 3.2

var _font_display: Font = null
var _font_mono: Font = null

var hp_bar: ProgressBar
var armor_bar: ProgressBar
var _vitals_panel: PanelContainer
var _ammo_panel: PanelContainer
var _reserve_label: Label
var hp_label: Label
var armor_label: Label
var weapon_label: Label
var ammo_label: Label
var score_label: Label
var toast_label: Label
var _echo_caption: Label
var _echo_time := 0.0
var hitmarker_label: Label
var flash_overlay: ColorRect
var damage_overlay: ColorRect
var kill_feed_box: VBoxContainer

# v0.1.6 tactical HUD widgets
var _world_indicators_overlay: Control = null
var _damage_dir_overlay: Control = null
var _damage_indicators: Array[Dictionary] = []  # [{"pos": Vector3, "time": float}]
var _radar_control: Control = null
var _radar_scan_timer: float = 0.0
var _radar_pickup_blips: Array[Dictionary] = []
var _radar_combatant_blips: Array[Dictionary] = []
var _reload_bar_root: Control = null
var _reload_bar_fill: ColorRect = null
var _reload_elapsed: float = 0.0
var _reload_duration: float = 1.8
var _was_reloading: bool = false
var _spawn_shield_panel: PanelContainer = null
var _spawn_shield_label: Label = null
var _flashlight_badge: Label = null
var _controls_hint_label: Label = null
var _last_using_gamepad: bool = false
var _scoreboard_diff_pill: PanelContainer = null
var _scoreboard_diff_label: Label = null
var _career_recorded: bool = false

# v0.2.0 multiplayer NET status pill & mid-match disconnect banner
var _net_status_pill: PanelContainer = null
var _net_status_dot: Panel = null
var _net_status_label: Label = null
var _disconnect_banner: PanelContainer = null
var _disconnect_label: Label = null
var _host_disconnected: bool = false

# Match-loop UI nodes
var _ffa_match_bar: PanelContainer = null
var _match_timer_label: Label
var _match_kills_label: Label
# v0.1.7 TDM Score Banner nodes
var _tdm_match_bar: PanelContainer = null
var _tdm_res_score_label: Label = null
var _tdm_bio_score_label: Label = null
var _tdm_timer_label: Label = null
var _tdm_subtitle_label: Label = null
# v0.1.8 Co-op Wave Survival HUD nodes & state
var _coop_wave_bar: PanelContainer = null
var _coop_wave_label: Label = null
var _coop_hostiles_label: Label = null
var _coop_lives_label: Label = null
var _coop_hint_label: Label = null
var _coop_wave_hint_text: String = ""
var _wave_banner_panel: PanelContainer = null
var _wave_banner_title: Label = null
var _wave_banner_subtitle: Label = null
var _wave_banner_timer: float = 0.0
var _coop_wave_num: int = 1
var _coop_enemies_remaining: int = 0
var _coop_total_in_wave: int = 0
var _coop_intermission_left: float = 0.0
var _coop_squad_lives: int = 3
var _scoreboard_panel: PanelContainer
var _scoreboard_rows_box: VBoxContainer
var _respawn_panel: PanelContainer
var _respawn_label: Label
var _pause_backdrop: ColorRect
var _fps_label := Label.new()
var _pause_panel: PanelContainer
var _resume_btn: Button
var _end_backdrop: ColorRect
var _end_panel: PanelContainer
var _end_title_label: Label
var _end_winner_label: Label
var _end_scroll: ScrollContainer
var _ballot: VBoxContainer
var _end_rows_box: VBoxContainer
var _play_again_btn: Button
var _end_main_menu_btn: Button

var _crosshair_root: Control
var _ch_top: ColorRect
var _ch_bottom: ColorRect
var _ch_left: ColorRect
var _ch_right: ColorRect
var _crosshair_bloom: float = 0.0
var _crosshair_gap: float = CROSSHAIR_HIP_GAP
var _is_ads: bool = false

# Sniper scope overlay (M24) — drawn procedurally in _draw_sniper_scope()
var _scope_root: Control
var _scope_label: Label
var _sniper_scoped: bool = false
var _eye_relief := 0.0

var _toast_timer: float = 0.0
var _hitmarker_timer: float = 0.0
var _hitmarker_duration: float = 0.14
var _flash_alpha: float = 0.0
var _damage_alpha: float = 0.0
var _kill_limit: int = 25


var _filter: ColorRect
var _rec_clock: Label
var _last_second := -1


func _build_bodycam() -> void:
	# First child in the HUD layer samples only the 3D scene.
	_filter = ColorRect.new()
	_filter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var effect := ShaderMaterial.new()
	effect.shader = preload("res://shaders/bodycam_post.gdshader")
	_filter.material = effect
	_update_bodycam_strength()
	GameConfig.graphics.visuals_changed.connect(_update_bodycam_strength)
	add_child(_filter)

	_rec_clock = Label.new()
	_apply_mono_font(_rec_clock)
	_rec_clock.add_theme_font_size_override("font_size", 12)
	_rec_clock.add_theme_color_override("font_shadow_color", Color.BLACK)
	_rec_clock.position = Vector2(30, 184)
	_rec_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rec_clock)
	_set_bodycam(GameConfig.bodycam_filter)


func _update_bodycam_strength() -> void:
	GameConfig.graphics.apply_bodycam(_filter.material)


func _set_bodycam(enabled: bool) -> void:
	_filter.visible = enabled
	_rec_clock.visible = enabled
	GameConfig.bodycam_filter = enabled


func _ready() -> void:
	# Keep HUD responsive while the scene tree is paused (Pause Menu / End Screen)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_brand_fonts()
	_build_bodycam()
	_build_ui()
	_connect_match_manager()
	_connect_network_manager()


func _exit_tree() -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null:
		if mm.timer_updated.is_connected(update_match_timer):
			mm.timer_updated.disconnect(update_match_timer)
		if mm.scoreboard_updated.is_connected(_on_scoreboard_updated):
			mm.scoreboard_updated.disconnect(_on_scoreboard_updated)
		if mm.has_signal("kill_recorded") and mm.kill_recorded.is_connected(_on_kill_recorded):
			mm.kill_recorded.disconnect(_on_kill_recorded)
		if mm.has_signal("match_ended") and mm.match_ended.is_connected(_on_hud_match_ended):
			mm.match_ended.disconnect(_on_hud_match_ended)
		if mm.has_signal("wave_changed") and mm.is_connected("wave_changed", _on_wave_changed):
			mm.disconnect("wave_changed", _on_wave_changed)
		if mm.has_signal("wave_banner") and mm.is_connected("wave_banner", _on_wave_banner):
			mm.disconnect("wave_banner", _on_wave_banner)
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		if nm.has_signal("player_list_changed") and nm.is_connected("player_list_changed", _refresh_net_status_pill):
			nm.disconnect("player_list_changed", _refresh_net_status_pill)
		if nm.has_signal("server_disconnected") and nm.is_connected("server_disconnected", _on_network_server_disconnected):
			nm.disconnect("server_disconnected", _on_network_server_disconnected)
		if nm.has_signal("connection_failed") and nm.is_connected("connection_failed", _on_network_connection_failed):
			nm.disconnect("connection_failed", _on_network_connection_failed)


func _load_brand_fonts() -> void:
	var display_paths: Array[String] = [
		"res://assets/fonts/chakra-petch-latin-700-normal.woff2",
		"res://assets/fonts/chakra-petch-latin-600-normal.woff2",
		"res://assets/fonts/ChakraPetch-Bold.ttf",
		"res://assets/fonts/ChakraPetch-SemiBold.ttf",
	]
	for path: String in display_paths:
		if ResourceLoader.exists(path):
			var loaded: Resource = load(path)
			if loaded is Font:
				_font_display = loaded as Font
				break
	if _font_display == null:
		var sys_disp := SystemFont.new()
		sys_disp.font_names = PackedStringArray(["Chakra Petch", "Rajdhani", "DejaVu Sans", "sans-serif"])
		_font_display = sys_disp

	var mono_paths: Array[String] = [
		"res://assets/fonts/jetbrains-mono-latin-700-normal.woff2",
		"res://assets/fonts/jetbrains-mono-latin-500-normal.woff2",
		"res://assets/fonts/JetBrainsMono-Bold.ttf",
		"res://assets/fonts/JetBrainsMono-Regular.ttf",
	]
	for path: String in mono_paths:
		if ResourceLoader.exists(path):
			var loaded_mono: Resource = load(path)
			if loaded_mono is Font:
				_font_mono = loaded_mono as Font
				break
	if _font_mono == null:
		var sys_mono := SystemFont.new()
		sys_mono.font_names = PackedStringArray(["JetBrains Mono", "DejaVu Sans Mono", "Consolas", "Menlo", "monospace"])
		_font_mono = sys_mono


func _apply_display_font(ctrl: Control) -> void:
	if ctrl != null and _font_display != null:
		ctrl.add_theme_font_override("font", _font_display)


func _apply_mono_font(ctrl: Control) -> void:
	if ctrl != null and _font_mono != null:
		ctrl.add_theme_font_override("font", _font_mono)


func _get_local_player() -> Node3D:
	var parent_node: Node = get_parent()
	if parent_node != null and parent_node is Node3D:
		return parent_node as Node3D
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("player"):
		if node is Node3D:
			if node.has_method("is_local_authority") and not bool(node.call("is_local_authority")):
				continue
			return node as Node3D
	return null


func _get_player_camera(player: Node3D) -> Camera3D:
	if player == null:
		return null
	if "camera" in player:
		var raw_cam: Variant = player.get("camera")
		if raw_cam is Camera3D and is_instance_valid(raw_cam):
			return raw_cam as Camera3D
	return null


func _is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func _is_tdm() -> bool:
	return GameConfig.has_method("is_tdm") and bool(GameConfig.call("is_tdm"))


func _is_coop() -> bool:
	return GameConfig.has_method("is_coop") and bool(GameConfig.call("is_coop"))


func _get_difficulty_display_name() -> String:
	if GameConfig != null and GameConfig.has_method("get_difficulty_display_name"):
		var raw: Variant = GameConfig.call("get_difficulty_display_name")
		if raw is String and String(raw) != "":
			return String(raw).to_upper()
	return "VETERAN"


func _get_difficulty_color(diff_name: String) -> Color:
	match diff_name.to_upper():
		"RECRUIT":
			return DIFF_RECRUIT_COLOR
		"TERMINATOR":
			return DIFF_TERMINATOR_COLOR
		_:
			return DIFF_VETERAN_COLOR


func _apply_difficulty_pill_style(pill: PanelContainer, lbl: Label, prefix: String = "") -> void:
	if pill == null or lbl == null:
		return
	var diff_name: String = _get_difficulty_display_name()
	var accent: Color = _get_difficulty_color(diff_name)
	var bg: Color = Color(accent.r * 0.16, accent.g * 0.16, accent.b * 0.16, 0.88)
	var border: Color = Color(accent.r, accent.g, accent.b, 0.88)
	pill.add_theme_stylebox_override("panel", _make_panel_style(bg, border, 10, 10, 2))
	lbl.text = "%s%s" % [prefix, diff_name]
	lbl.add_theme_color_override("font_color", accent)


func _make_difficulty_pill(prefix: String = "", font_size: int = 11) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lbl := Label.new()
	lbl.name = "DifficultyLabel"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_mono_font(lbl)
	lbl.add_theme_font_size_override("font_size", font_size)
	pill.add_child(lbl)
	_apply_difficulty_pill_style(pill, lbl, prefix)
	return pill


func _get_local_player_team() -> String:
	var player: Node3D = _get_local_player()
	var p_team: String = _get_node_team(player)
	if p_team != "":
		return p_team
	var raw_team: Variant = GameConfig.get("player_team")
	if raw_team is String and String(raw_team) != "":
		return String(raw_team)
	return "resistance"


func _get_node_team(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node.has_method("get_team_id"):
		return String(node.call("get_team_id"))
	if "team_id" in node:
		return String(node.get("team_id"))
	return ""


## Player-relative friendliness check: true only in team modes (TDM / Co-op) when the
## target shares the local player's active team_id. Cosmetic skin/gender never affects this.
func _is_target_friendly(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if not (_is_tdm() or _is_coop()):
		return false
	var local_team: String = _get_local_player_team()
	if local_team == "":
		return false
	var target_team: String = _get_node_team(node)
	return target_team != "" and target_team == local_team


func _get_friendliness_color(is_friendly: bool) -> Color:
	return ALLY_COLOR if is_friendly else ENEMY_COLOR


func _get_combatant_display_name(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node.has_method("get_scoreboard_label"):
		var raw_lbl: Variant = node.call("get_scoreboard_label")
		if raw_lbl is String and String(raw_lbl) != "":
			return String(raw_lbl)
	if "display_name" in node:
		var raw_dn: Variant = node.get("display_name")
		if raw_dn is String and String(raw_dn) != "":
			return String(raw_dn)
	if "bot_name" in node:
		var raw_bn: Variant = node.get("bot_name")
		if raw_bn is String and String(raw_bn) != "":
			return String(raw_bn)
	return String(node.name)


func _is_boss_target(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if "bot_tier" in node:
		return String(node.get("bot_tier")).to_lower() == "juggernaut"
	return false


func _is_combatant_dead(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return true
	if node.has_method("is_dead") and bool(node.call("is_dead")):
		return true
	if "_dead" in node and bool(node.get("_dead")):
		return true
	return false


func _get_match_kill_limit(mm: Node) -> int:
	if mm != null and mm.has_method("get_kill_limit"):
		return 90 if GameConfig.is_signal_theft() else int(mm.call("get_kill_limit"))
	if _is_tdm():
		return 35
	if mm != null:
		return int(mm.KILL_LIMIT)
	return 25


func _get_team_score(team_id: String, rows_fallback: Array[Dictionary] = []) -> int:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("get_team_score"):
		return int(mm.call("get_team_score", team_id))
	var total: int = 0
	var rows: Array[Dictionary] = rows_fallback
	if rows.is_empty() and mm != null and mm.has_method("get_scoreboard_sorted"):
		rows = mm.get_scoreboard_sorted()
	for entry: Dictionary in rows:
		if _infer_row_team(entry) == team_id:
			total += int(entry.get("kills", 0))
	return total


func _infer_row_team(entry: Dictionary) -> String:
	var raw_team: Variant = entry.get("team_id", entry.get("team", ""))
	if raw_team is String and String(raw_team) != "":
		return String(raw_team)
	var cname: String = String(entry.get("name", ""))
	if entry.get("id", "") == MatchManager.get_local_entity_id():
		return _get_local_player_team()
	if cname.begins_with("RES-"):
		return "resistance"
	if cname.begins_with("T-800"):
		return "biomech"
	return "resistance"


func _unhandled_input(event: InputEvent) -> void:
	# v0.2.0: if the host disconnected mid-match, ESC / Start returns cleanly to Main Menu.
	if _host_disconnected:
		if (
			(event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE)
			or (InputMap.has_action("pause_menu") and event.is_action_pressed("pause_menu"))
			or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START)
		):
			get_viewport().set_input_as_handled()
			_on_main_menu_pressed()
			return
	# Allow pressing Esc or Gamepad Start to close the Pause Menu while the scene tree is paused
	if _pause_panel != null and _pause_panel.visible:
		if (
			(event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE)
			or (InputMap.has_action("pause_menu") and event.is_action_pressed("pause_menu"))
			or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START)
		):
			get_viewport().set_input_as_handled()
			resume_requested.emit()


func _process(delta: float) -> void:
	var second := int(Time.get_unix_time_from_system())
	if _fps_label.visible != GameConfig.graphics.show_fps:
		_fps_label.visible = GameConfig.graphics.show_fps
	if _fps_label.visible and (second != _last_second or _fps_label.text.is_empty()):
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if second != _last_second:
		_last_second = second
		_rec_clock.text = "REC  ●  %s" % Time.get_time_string_from_system()

	if _echo_time > 0.0:
		_echo_time -= delta
		_echo_caption.visible = _echo_time > 0.0
	if _toast_timer > 0.0 and toast_label.visible:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.text = ""

	if _wave_banner_timer > 0.0 and _wave_banner_panel != null:
		_wave_banner_timer = maxf(0.0, _wave_banner_timer - delta)
		if _wave_banner_timer <= 0.0:
			_wave_banner_panel.visible = false
			_wave_banner_panel.modulate.a = 1.0
		else:
			# Hold crisp for the first 2.2s, then fade smoothly over the final 1.0s.
			var fade_alpha: float = clampf(_wave_banner_timer / 1.0, 0.0, 1.0)
			_wave_banner_panel.modulate.a = fade_alpha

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
		flash_overlay.color = ProfileManager.comfort.flash_color(_flash_alpha)

	if _damage_alpha > 0.0:
		_damage_alpha = max(0.0, _damage_alpha - delta * 1.6)
		damage_overlay.color = Color(0.85, 0.08, 0.08, _damage_alpha)

	# Hold Tab to inspect live Scoreboard (disabled while paused or match ended)
	if _scoreboard_panel != null:
		var can_show_tab := not _pause_panel.visible and not _end_panel.visible
		var want_scoreboard := can_show_tab and Input.is_action_pressed("scoreboard")
		if _scoreboard_panel.visible != want_scoreboard:
			_scoreboard_panel.visible = want_scoreboard
			if want_scoreboard:
				_apply_difficulty_pill_style(_scoreboard_diff_pill, _scoreboard_diff_label, "AI: ")
				_refresh_scoreboard_rows(_scoreboard_rows_box)

	# Hide crosshair during modal overlays or respawn countdown
	var hud_combat_visible: bool = (
		not _pause_panel.visible
		and not _end_panel.visible
		and not _respawn_panel.visible
		and not _sniper_scoped
	)
	var show_readouts := not _pause_panel.visible and not _end_panel.visible
	_vitals_panel.visible = show_readouts
	_ammo_panel.visible = show_readouts
	score_label.visible = show_readouts
	_rec_clock.visible = show_readouts and _filter.visible
	if _crosshair_root != null:
		_crosshair_root.visible = hud_combat_visible

	# Update directional damage arcs
	_update_damage_indicators(delta)

	# Update world-space team callsign colors + colorblind-friendly overhead indicators
	var local_player: Node3D = _get_local_player()
	_sync_world_callsigns(local_player)
	if _world_indicators_overlay != null:
		_world_indicators_overlay.visible = hud_combat_visible and local_player != null
		if _world_indicators_overlay.visible:
			_world_indicators_overlay.queue_redraw()

	# Update tactical motion radar (bounded to RADAR_SCAN_HZ to avoid per-frame group scans),
	# reload bar, spawn shield pill, and flashlight tag.
	if _radar_control != null:
		var want_radar: bool = hud_combat_visible and local_player != null
		if want_radar and not _radar_control.visible:
			_radar_scan_timer = 0.0
		_radar_control.visible = want_radar
		if want_radar:
			_radar_scan_timer -= delta
			if _radar_scan_timer <= 0.0:
				_radar_scan_timer = RADAR_SCAN_INTERVAL
				_refresh_radar_scan(local_player)
				_radar_control.queue_redraw()
	_update_reload_bar(delta, local_player, hud_combat_visible)
	_update_status_badges(local_player, hud_combat_visible)


func _connect_match_manager() -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm == null:
		return
	_kill_limit = _get_match_kill_limit(mm)
	if _tdm_subtitle_label != null:
		_tdm_subtitle_label.text = "FIRST TO %d" % _kill_limit
	mm.timer_updated.connect(update_match_timer)
	mm.scoreboard_updated.connect(_on_scoreboard_updated)
	if mm.has_signal("kill_recorded"):
		mm.kill_recorded.connect(_on_kill_recorded)
	if mm.has_signal("match_ended") and not mm.match_ended.is_connected(_on_hud_match_ended):
		mm.match_ended.connect(_on_hud_match_ended)
	if mm.has_signal("wave_changed") and not mm.is_connected("wave_changed", _on_wave_changed):
		mm.connect("wave_changed", _on_wave_changed)
	if mm.has_signal("wave_banner") and not mm.is_connected("wave_banner", _on_wave_banner):
		mm.connect("wave_banner", _on_wave_banner)
	update_match_timer(mm.time_left)
	_on_scoreboard_updated()


func _on_hud_match_ended(_winner_name: String, player_won: bool) -> void:
	if _career_recorded or GameConfig.is_practice() or GameConfig.is_skirmish() or GameConfig.is_last_signal() or GameConfig.is_switchyard():
		return
	_career_recorded = true
	var profile_mgr: Node = get_node_or_null("/root/ProfileManager")
	if profile_mgr == null:
		return
	if _is_coop() and profile_mgr.has_method("record_coop_wave"):
		var wave_to_record: int = GameConfig.wave_limit() if player_won else maxi(1, _coop_wave_num)
		profile_mgr.call("record_coop_wave", wave_to_record)
	if not profile_mgr.has_method("record_match_result"):
		return
	var kills: int = int(GameConfig.kills)
	var deaths: int = int(GameConfig.deaths)
	var effective_won: bool = player_won
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("get_scoreboard_sorted"):
		var local_id: String = mm.get_local_entity_id()
		var rows: Array[Dictionary] = mm.get_scoreboard_sorted()
		for row in rows:
			if row.get("id", "") == local_id:
				kills = int(row["kills"])
				deaths = int(row["deaths"])
				break
		if not _is_coop() and not _is_tdm() and not _get_ffa_tie_leaders(rows).is_empty():
			effective_won = false
	var raw_map: Variant = GameConfig.get("selected_map")
	var map_id: String = String(raw_map) if raw_map != null and String(raw_map) != "" else String(GameConfig.selected_map_id)
	profile_mgr.call("record_match_result", kills, deaths, effective_won, map_id)


func _on_kill_recorded(
	killer_id: String,
	victim_id: String,
	weapon_name: String,
	is_headshot: bool
) -> void:
	var local_id: String = MatchManager.get_local_entity_id()
	var online := _is_multiplayer()
	# In solo, player.gd handles local events. Keep bot-vs-bot entries in the feed.
	if not online and (killer_id == local_id or victim_id == local_id):
		return
	var killer_name: String = MatchManager.get_entity_display_name(killer_id)
	var victim_name: String = MatchManager.get_entity_display_name(victim_id)
	var used_weapon: String = weapon_name if weapon_name != "" else "ELIMINATION"
	add_kill_feed_entry(killer_name, used_weapon, victim_name, is_headshot)
	if online and killer_id == local_id and killer_id != victim_id:
		update_score()
		show_toast("ELIMINATED %s" % victim_name, 2.0)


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

	# Player-relative world-projected team/hostile shape indicators (Design #5)
	_build_world_indicators_overlay()

	# M24 sniper scope overlay (hidden until set_sniper_scope(true))
	_build_sniper_scope()

	# Directional damage arc overlay centered around crosshair
	_build_damage_direction_overlay()

	# Dynamic 4-line tactical crosshair (ColorRect bars)
	_crosshair_root = Control.new()
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair_root)

	var ch_color: Color = ProfileManager.comfort.COLORS[ProfileManager.comfort.reticle]
	_ch_top = _make_crosshair_bar(ch_color)
	_ch_bottom = _make_crosshair_bar(ch_color)
	_ch_left = _make_crosshair_bar(ch_color)
	_ch_right = _make_crosshair_bar(ch_color)
	_crosshair_root.add_child(_ch_top)
	_crosshair_root.add_child(_ch_bottom)
	_crosshair_root.add_child(_ch_left)
	_crosshair_root.add_child(_ch_right)
	_update_crosshair_bars()

	# Thin horizontal reload progress bar below crosshair
	_build_reload_bar()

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
	score_label.position = Vector2(20, 14)
	_apply_mono_font(score_label)
	score_label.add_theme_font_size_override("font_size", 14)
	score_label.add_theme_color_override("font_color", Color("e4f3ff"))
	score_label.add_theme_color_override("font_outline_color", Color("081220ce"))
	score_label.add_theme_constant_override("outline_size", 4)
	add_child(score_label)
	update_score()

	# Top-left circular Tactical Motion Radar
	_build_motion_radar()

	# Top-center Match Bar (timer + kill limit progress)
	_build_match_bar()

	# Brief ice-blue Spawn Shield pill
	_build_spawn_shield_badge()

	# v0.2.0: Top-right compact multiplayer NET status pill (shown only in MP matches)
	_build_net_status_pill()

	# Below network status, above kill feed. This stays at native resolution.
	_fps_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps_label.offset_left = -160
	_fps_label.offset_right = -20
	_fps_label.offset_top = 42
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.add_theme_font_size_override("font_size", 15)
	_fps_label.add_theme_constant_override("outline_size", 4)
	_apply_mono_font(_fps_label)
	_fps_label.visible = GameConfig.graphics.show_fps
	add_child(_fps_label)

	# Top-right live Kill Feed (last 4 kills, fades out after 5s)
	kill_feed_box = VBoxContainer.new()
	kill_feed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	kill_feed_box.offset_left = -460
	kill_feed_box.offset_right = -20
	kill_feed_box.offset_top = 72
	kill_feed_box.offset_bottom = 232
	kill_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kill_feed_box.add_theme_constant_override("separation", 4)
	add_child(kill_feed_box)

	# Center-top toast notifications (pickups, kills) — positioned cleanly below Match Bar
	toast_label = Label.new()
	toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast_label.offset_top = 74 if (_is_tdm() or _is_coop()) else 62
	toast_label.offset_bottom = 108 if (_is_tdm() or _is_coop()) else 96
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_display_font(toast_label)
	toast_label.add_theme_font_size_override("font_size", ProfileManager.comfort.text_size(18))
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.38))
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_label)

	_build_readouts()

	# Milestone 4B overlays (ordered back-to-front)
	_build_respawn_banner()
	_build_disconnect_banner()
	_build_scoreboard_overlay()
	_build_pause_menu()
	_build_end_of_match_screen()


# Anchor the readouts to the full-resolution canvas, independent of 3D scale.
func _readout_panel(right: bool, width: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if right else Control.PRESET_BOTTOM_LEFT)
	if ProfileManager.comfort.large_text:
		width += 72
	panel.offset_left = -20 - width if right else 20
	panel.offset_right = -20 if right else 20 + width
	panel.offset_top = -112 if ProfileManager.comfort.large_text else -94
	panel.offset_bottom = -20
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var surface := _make_panel_style(Color("081322de"), BRAND_CYAN, 2, 14, 7)
	surface.set_border_width_all(0)
	if right:
		surface.border_width_right = 3
	else:
		surface.border_width_left = 3
	panel.add_theme_stylebox_override("panel", surface)
	add_child(panel)
	return panel


func _readout_label(parent: Control, pixels: int, color: Color, mono := false) -> Label:
	var label := Label.new()
	if mono:
		_apply_mono_font(label)
	else:
		_apply_display_font(label)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _build_readouts() -> void:
	_vitals_panel = _readout_panel(false, 272)
	var vitals := HBoxContainer.new()
	vitals.add_theme_constant_override("separation", 18)
	_vitals_panel.add_child(vitals)
	for health in [true, false]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", 2)
		vitals.add_child(column)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_child(row)
		var caption := _readout_label(row, ProfileManager.comfort.text_size(13), Color("c3d6e9"))
		caption.text = "HP" if health else "ARMOR"
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value := _readout_label(row, ProfileManager.comfort.text_size(26), Color.WHITE, true)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 6
		bar.add_theme_stylebox_override("background", _make_bar_style(Color("304158"), Color("304158")))
		bar.add_theme_stylebox_override("fill", _make_bar_style(BRAND_CYAN, BRAND_CYAN))
		column.add_child(bar)
		if health:
			hp_bar = bar
			hp_label = value
		else:
			armor_bar = bar
			armor_label = value
	update_vitals(100, 0)

	_ammo_panel = _readout_panel(true, 288)
	# Keep the right margin fixed when a long binding and weapon name share the header.
	_ammo_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var ammo := VBoxContainer.new()
	ammo.alignment = BoxContainer.ALIGNMENT_CENTER
	ammo.add_theme_constant_override("separation", 0)
	_ammo_panel.add_child(ammo)
	var header := HBoxContainer.new()
	ammo.add_child(header)
	_flashlight_badge = _readout_label(header, ProfileManager.comfort.text_size(12), BRAND_CYAN, true)
	_flashlight_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapon_label = _readout_label(header, ProfileManager.comfort.text_size(16), Color.WHITE)
	var counter := HBoxContainer.new()
	counter.alignment = BoxContainer.ALIGNMENT_END
	counter.add_theme_constant_override("separation", 10)
	ammo.add_child(counter)
	ammo_label = _readout_label(counter, ProfileManager.comfort.text_size(26), AMMO_COLOR, true)
	_reserve_label = _readout_label(counter, ProfileManager.comfort.text_size(18), Color("c3d6e9"), true)


## Full-screen M24 optic: dark outer frame around a clear circular lens, thin black duplex
## crosshairs with a cyan centre, mil-dot rangefinder ticks, and a small monospace readout.
## Everything is drawn in _draw_sniper_scope() so it stays crisp at any resolution.
func _build_sniper_scope() -> void:
	_scope_root = Control.new()
	_scope_root.name = "SniperScope"
	_scope_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_root.visible = false
	_scope_root.draw.connect(_draw_sniper_scope)
	_scope_root.resized.connect(_scope_root.queue_redraw)
	add_child(_scope_root)

	_scope_label = Label.new()
	_scope_label.text = "4.0x // M24 OPTIC"
	_scope_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_scope_label.offset_left = -260
	_scope_label.offset_right = -28
	_scope_label.offset_top = -168
	_scope_label.offset_bottom = -144
	_scope_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_mono_font(_scope_label)
	_scope_label.add_theme_font_size_override("font_size", 13)
	_scope_label.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0, 0.8))
	_scope_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_root.add_child(_scope_label)


# Preserve the original aperture and reticle from the first scoped tick.
# Ease the off-axis shadow away as the physical ocular reaches the eye.
func set_eye_relief(weight: float) -> void:
	if not is_equal_approx(weight, _eye_relief):
		_eye_relief = weight
		_scope_root.queue_redraw()


func _draw_sniper_scope() -> void:
	var view: Vector2 = _scope_root.size
	if view.x <= 0.0 or view.y <= 0.0:
		return
	var c: Vector2 = view * 0.5
	var r: float = minf(view.x, view.y) * 0.46  # lens radius

	# Dark frame: solid side/top/bottom bands outside the lens square...
	_scope_root.draw_rect(Rect2(0.0, 0.0, c.x - r, view.y), SCOPE_FRAME_COLOR)
	_scope_root.draw_rect(Rect2(c.x + r, 0.0, view.x - (c.x + r), view.y), SCOPE_FRAME_COLOR)
	_scope_root.draw_rect(Rect2(c.x - r, 0.0, r * 2.0, c.y - r), SCOPE_FRAME_COLOR)
	_scope_root.draw_rect(Rect2(c.x - r, c.y + r, r * 2.0, view.y - (c.y + r)), SCOPE_FRAME_COLOR)
	# ...plus a thick ring that fills the corners between the circle and that square.
	var ring_w: float = r * 0.5
	_scope_root.draw_arc(c, r + ring_w * 0.5 - 1.0, 0.0, TAU, 160, SCOPE_FRAME_COLOR, ring_w, true)
	# Lens edge: soft vignette band + thin cyan rim.
	_scope_root.draw_arc(c, r - 10.0, 0.0, TAU, 160, Color(0.0, 0.0, 0.0, 0.35), 20.0, true)
	_scope_root.draw_arc(c, r, 0.0, TAU, 160, Color(0.35, 0.9, 1.0, 0.35), 1.5, true)

	if _eye_relief > 0:
		for i in 8:
			var width := r * .023 * _eye_relief
			# Follow the incoming bell at lower right without moving the reticle.
			var center := c - Vector2(.06,.04) * r * _eye_relief
			_scope_root.draw_arc(center, r - width*(i+.5), 0, TAU, 128,
					Color(.01,.02,.035,(8-i)*.08*_eye_relief), maxf(1,width+1), true)

	# Duplex reticle: heavy outer posts, thin precision lines toward the centre.
	var inner: float = r * 0.42
	var post_w: float = 4.0
	_scope_root.draw_line(Vector2(c.x - r, c.y), Vector2(c.x - inner, c.y), SCOPE_RETICLE_COLOR, post_w)
	_scope_root.draw_line(Vector2(c.x + inner, c.y), Vector2(c.x + r, c.y), SCOPE_RETICLE_COLOR, post_w)
	_scope_root.draw_line(Vector2(c.x, c.y + inner), Vector2(c.x, c.y + r), SCOPE_RETICLE_COLOR, post_w)
	_scope_root.draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y - inner), SCOPE_RETICLE_COLOR, post_w)
	_scope_root.draw_line(Vector2(c.x - inner, c.y), Vector2(c.x + inner, c.y), SCOPE_RETICLE_COLOR, 1.0)
	_scope_root.draw_line(Vector2(c.x, c.y - inner), Vector2(c.x, c.y + inner), SCOPE_RETICLE_COLOR, 1.0)

	# Rangefinder (mil-dot) ticks along both thin lines; every 2nd tick is longer.
	var step: float = inner / 5.0
	for i in range(1, 5):
		var d: float = step * float(i)
		var tick: float = 7.0 if i % 2 == 0 else 4.0
		for sgn: float in [-1.0, 1.0]:
			_scope_root.draw_line(Vector2(c.x + d * sgn, c.y - tick), Vector2(c.x + d * sgn, c.y + tick), SCOPE_RETICLE_COLOR, 1.0)
			_scope_root.draw_line(Vector2(c.x - tick, c.y + d * sgn), Vector2(c.x + tick, c.y + d * sgn), SCOPE_RETICLE_COLOR, 1.0)

	# Bullet-drop holdover chevrons below centre (cyan accent).
	for j in range(1, 3):
		var y: float = c.y + step * (float(j) + 0.5)
		var half: float = 5.0 + 2.0 * float(j)
		_scope_root.draw_line(Vector2(c.x - half, y), Vector2(c.x + half, y), SCOPE_ACCENT_COLOR, 1.0)

	# Crisp cyan centre: tiny cross + dot.
	_scope_root.draw_line(Vector2(c.x - 6.0, c.y), Vector2(c.x + 6.0, c.y), SCOPE_ACCENT_COLOR, 1.0)
	_scope_root.draw_line(Vector2(c.x, c.y - 6.0), Vector2(c.x, c.y + 6.0), SCOPE_ACCENT_COLOR, 1.0)
	_scope_root.draw_circle(c, 1.5, SCOPE_ACCENT_COLOR)


## Called by player.gd when the M24 scope is raised / lowered.
func set_sniper_scope(is_scoped: bool) -> void:
	_sniper_scoped = is_scoped
	# The scope signal can arrive after the HUD process pass.
	if _crosshair_root != null and is_scoped:
		_crosshair_root.hide()
	if not is_scoped:
		_eye_relief = 0
	if _scope_root != null:
		_scope_root.visible = is_scoped
		if is_scoped:
			_scope_root.queue_redraw()


# =========================================================================
#  v0.1.6 TACTICAL OVERLAYS: Directional Damage, Motion Radar, Reload Bar,
#  Spawn Shield Pill & Flashlight Tag
# =========================================================================

func _build_damage_direction_overlay() -> void:
	_damage_dir_overlay = Control.new()
	_damage_dir_overlay.name = "DamageDirectionOverlay"
	_damage_dir_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_dir_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_dir_overlay.draw.connect(_draw_damage_indicators)
	_damage_dir_overlay.resized.connect(_damage_dir_overlay.queue_redraw)
	add_child(_damage_dir_overlay)


## Called by player.gd when hit by an attacker so a glowing crimson arc points
## toward the attacker's world position relative to the player camera.
func show_damage_direction(attacker_world_pos: Vector3) -> void:
	if _damage_indicators.size() >= 8:
		_damage_indicators.pop_front()
	_damage_indicators.append({
		"pos": attacker_world_pos,
		"time": DAMAGE_INDICATOR_DURATION,
	})
	if _damage_dir_overlay != null:
		_damage_dir_overlay.queue_redraw()


func _update_damage_indicators(delta: float) -> void:
	if _damage_indicators.is_empty():
		return
	var next_list: Array[Dictionary] = []
	for entry: Dictionary in _damage_indicators:
		var remaining: float = float(entry.get("time", 0.0)) - delta
		if remaining > 0.0:
			entry["time"] = remaining
			next_list.append(entry)
	_damage_indicators = next_list
	if _damage_dir_overlay != null:
		_damage_dir_overlay.queue_redraw()


func _draw_damage_indicators() -> void:
	if _damage_indicators.is_empty() or _damage_dir_overlay == null:
		return
	var player: Node3D = _get_local_player()
	var cam: Camera3D = _get_player_camera(player)
	if cam == null:
		return

	var view: Vector2 = _damage_dir_overlay.size
	if view.x <= 0.0 or view.y <= 0.0:
		return
	var center: Vector2 = view * 0.5

	var fwd: Vector3 = -cam.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		return
	fwd = fwd.normalized()

	var right: Vector3 = cam.global_transform.basis.x
	right.y = 0.0
	if right.length_squared() < 0.0001:
		return
	right = right.normalized()

	for entry: Dictionary in _damage_indicators:
		var raw_pos: Variant = entry.get("pos", Vector3.ZERO)
		if not (raw_pos is Vector3):
			continue
		var to_attacker: Vector3 = (raw_pos as Vector3) - cam.global_position
		to_attacker.y = 0.0
		if to_attacker.length_squared() < 0.001:
			continue
		to_attacker = to_attacker.normalized()

		var fwd_dot: float = fwd.dot(to_attacker)
		var right_dot: float = right.dot(to_attacker)
		var angle: float = atan2(-fwd_dot, right_dot)
		var alpha: float = clampf(float(entry.get("time", 0.0)) / DAMAGE_INDICATOR_DURATION, 0.0, 1.0)
		var a_start: float = angle - DAMAGE_INDICATOR_HALF_ARC
		var a_end: float = angle + DAMAGE_INDICATOR_HALF_ARC

		# Outer soft crimson glow + crisp core arc
		var glow_col: Color = Color(BRAND_CRIMSON.r, BRAND_CRIMSON.g, BRAND_CRIMSON.b, alpha * 0.35)
		var core_col: Color = Color(BRAND_CRIMSON.r, BRAND_CRIMSON.g, BRAND_CRIMSON.b, alpha * 0.95)
		_damage_dir_overlay.draw_arc(center, DAMAGE_INDICATOR_RADIUS, a_start, a_end, 24, glow_col, 11.0, true)
		_damage_dir_overlay.draw_arc(center, DAMAGE_INDICATOR_RADIUS, a_start, a_end, 24, core_col, 4.5, true)


func _build_motion_radar() -> void:
	_radar_control = Control.new()
	_radar_control.name = "MotionRadar"
	_radar_control.position = Vector2(20, 42)
	_radar_control.size = Vector2(RADAR_SIZE, RADAR_SIZE)
	_radar_control.custom_minimum_size = Vector2(RADAR_SIZE, RADAR_SIZE)
	_radar_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_control.draw.connect(_draw_radar)
	add_child(_radar_control)


## Scans nearby pickups and combatants at a bounded rate (RADAR_SCAN_HZ) and caches
## their world positions & marker metadata so _draw_radar() never calls get_nodes_in_group().
func _refresh_radar_scan(player: Node3D) -> void:
	_radar_pickup_blips.clear()
	_radar_combatant_blips.clear()
	if player == null or not is_instance_valid(player):
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var player_pos: Vector3 = player.global_position
	var cam := _get_player_camera(player)
	var range_sq: float = RADAR_RANGE * RADAR_RANGE

	# Nearby pickups (colorblind-distinct small square for ammo/RPG, plus-square for vest)
	for raw_pickup in tree.get_nodes_in_group("pickup"):
		if not (raw_pickup is Node3D) or not is_instance_valid(raw_pickup):
			continue
		if "_active" in raw_pickup and not bool(raw_pickup.get("_active")):
			continue
		var pickup_pos: Vector3 = (raw_pickup as Node3D).global_position
		var delta_p: Vector3 = pickup_pos - player_pos
		delta_p.y = 0.0
		if delta_p.length_squared() > range_sq:
			continue
		var p_type: int = int(raw_pickup.get("pickup_type")) if "pickup_type" in raw_pickup else 2
		var dot_col: Color = BRAND_CYAN if p_type == 1 else BRAND_AMBER
		_radar_pickup_blips.append({
			"pos": pickup_pos,
			"color": dot_col,
			"is_vest": p_type == 1,
		})

	# Combatants ("damageable" excluding local player):
	# Design #5: ALWAYS player-relative colors (allies = friendly blue/cyan,
	# enemies = hostile red/orange) + colorblind-friendly shapes (ally circle+ring
	# vs enemy diamond).
	for raw_target in tree.get_nodes_in_group("damageable"):
		if raw_target == player or not (raw_target is Node3D) or not is_instance_valid(raw_target):
			continue
		var target_node: Node = raw_target as Node
		if _is_combatant_dead(target_node):
			continue
		var target_pos: Vector3 = (raw_target as Node3D).global_position
		var delta_e: Vector3 = target_pos - player_pos
		delta_e.y = 0.0
		if delta_e.length_squared() > range_sq:
			continue
		var is_friendly: bool = _is_target_friendly(target_node)
		if not is_friendly and _smoke_hides_enemy(cam, raw_target):
			continue
		_radar_combatant_blips.append({
			"pos": target_pos,
			"color": _get_friendliness_color(is_friendly),
			"is_friendly": is_friendly,
			"is_boss": _is_boss_target(target_node),
		})


func _draw_radar() -> void:
	if _radar_control == null:
		return
	var player: Node3D = _get_local_player()
	if player == null:
		return

	var radius: float = RADAR_SIZE * 0.5 - 3.0
	var center: Vector2 = Vector2(RADAR_SIZE * 0.5, RADAR_SIZE * 0.5)

	# Semi-transparent dark void disc (#0A0F1A)
	_radar_control.draw_circle(center, radius, Color(0.039, 0.059, 0.102, 0.78))

	# Subtle player facing cone (pointing UP / 12 o'clock)
	var cone_half: float = deg_to_rad(36.0)
	var cone_pts: PackedVector2Array = PackedVector2Array([center])
	var cone_steps: int = 12
	for i: int in range(cone_steps + 1):
		var frac: float = float(i) / float(cone_steps)
		var ang: float = -PI * 0.5 - cone_half + frac * cone_half * 2.0
		cone_pts.append(center + Vector2(cos(ang), sin(ang)) * (radius - 2.0))
	_radar_control.draw_colored_polygon(cone_pts, Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.11))

	# Inner range ring and crosshairs
	var grid_col: Color = Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.24)
	_radar_control.draw_arc(center, radius * 0.5, 0.0, TAU, 48, grid_col, 1.0, true)
	_radar_control.draw_line(Vector2(center.x - radius, center.y), Vector2(center.x + radius, center.y), grid_col, 1.0)
	_radar_control.draw_line(Vector2(center.x, center.y - radius), Vector2(center.x, center.y + radius), grid_col, 1.0)

	# Compute player horizontal basis (prefer camera yaw if present, else player basis)
	var cam: Camera3D = _get_player_camera(player)
	var ref_basis: Basis = cam.global_transform.basis if cam != null else player.global_transform.basis
	var fwd: Vector3 = -ref_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3(0.0, 0.0, -1.0)
	else:
		fwd = fwd.normalized()
	var right: Vector3 = ref_basis.x
	right.y = 0.0
	if right.length_squared() < 0.0001:
		right = Vector3(1.0, 0.0, 0.0)
	else:
		right = right.normalized()

	var player_pos: Vector3 = player.global_position
	var range_sq: float = RADAR_RANGE * RADAR_RANGE
	var blip_scale: float = radius - 6.0

	# Render cached pickup blips (populated at RADAR_SCAN_HZ by _refresh_radar_scan)
	for entry: Dictionary in _radar_pickup_blips:
		var delta_p: Vector3 = (entry["pos"] as Vector3) - player_pos
		delta_p.y = 0.0
		if delta_p.length_squared() > range_sq:
			continue
		var px: float = right.dot(delta_p) / RADAR_RANGE
		var py: float = -fwd.dot(delta_p) / RADAR_RANGE
		var blip_pos: Vector2 = center + Vector2(px, py) * blip_scale
		_draw_radar_pickup_marker(blip_pos, entry["color"] as Color, bool(entry["is_vest"]))

	# Render cached combatant blips (populated at RADAR_SCAN_HZ by _refresh_radar_scan)
	for entry: Dictionary in _radar_combatant_blips:
		var delta_e: Vector3 = (entry["pos"] as Vector3) - player_pos
		delta_e.y = 0.0
		if delta_e.length_squared() > range_sq:
			continue
		var ex: float = right.dot(delta_e) / RADAR_RANGE
		var ey: float = -fwd.dot(delta_e) / RADAR_RANGE
		var blip_pos: Vector2 = center + Vector2(ex, ey) * blip_scale
		var blip_col: Color = entry["color"] as Color
		if bool(entry["is_friendly"]):
			_draw_radar_ally_marker(blip_pos, blip_col)
		else:
			_draw_radar_enemy_marker(blip_pos, blip_col, bool(entry["is_boss"]))

	# Perimeter steel-blue ring (#8CB8FF)
	_radar_control.draw_arc(center, radius, 0.0, TAU, 64, Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.85), 2.0, true)

	# Center player chevron pointing up
	var tri: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -5.5),
		center + Vector2(-4.0, 4.0),
		center + Vector2(4.0, 4.0),
	])
	_radar_control.draw_colored_polygon(tri, BRAND_CYAN)


## Colorblind-friendly radar marker for pickups: small hollow-outlined square (or plus for Vest).
func _draw_radar_pickup_marker(pos: Vector2, col: Color, is_vest: bool) -> void:
	if is_vest:
		_radar_control.draw_line(pos + Vector2(-3.0, 0.0), pos + Vector2(3.0, 0.0), col, 1.8)
		_radar_control.draw_line(pos + Vector2(0.0, -3.0), pos + Vector2(0.0, 3.0), col, 1.8)
	else:
		_radar_control.draw_rect(Rect2(pos - Vector2(2.4, 2.4), Vector2(4.8, 4.8)), MARKER_OUTLINE_COLOR)
		_radar_control.draw_rect(Rect2(pos - Vector2(1.7, 1.7), Vector2(3.4, 3.4)), col)


## Colorblind-friendly radar marker for allies: cyan-blue circle with crisp dark outline & bright core.
func _draw_radar_ally_marker(pos: Vector2, col: Color) -> void:
	_radar_control.draw_circle(pos, 6.2, Color(col.r, col.g, col.b, 0.25))
	_radar_control.draw_circle(pos, 4.1, MARKER_OUTLINE_COLOR)
	_radar_control.draw_circle(pos, 3.2, col)
	_radar_control.draw_circle(pos, 1.2, Color(0.92, 0.98, 1.0, 0.95))


## Colorblind-friendly radar marker for enemies: sharp 4-point diamond (double-diamond for bosses).
func _draw_radar_enemy_marker(pos: Vector2, col: Color, is_boss: bool) -> void:
	var r: float = 5.2 if is_boss else 4.1
	var halo_r: float = 8.0 if is_boss else 6.0
	_radar_control.draw_circle(pos, halo_r, Color(col.r, col.g, col.b, 0.28))
	var outer: PackedVector2Array = PackedVector2Array([
		pos + Vector2(0.0, -(r + 1.0)),
		pos + Vector2(r + 1.0, 0.0),
		pos + Vector2(0.0, r + 1.0),
		pos + Vector2(-(r + 1.0), 0.0),
	])
	var inner: PackedVector2Array = PackedVector2Array([
		pos + Vector2(0.0, -r),
		pos + Vector2(r, 0.0),
		pos + Vector2(0.0, r),
		pos + Vector2(-r, 0.0),
	])
	_radar_control.draw_colored_polygon(outer, MARKER_OUTLINE_COLOR)
	_radar_control.draw_colored_polygon(inner, col)
	if is_boss:
		var core: PackedVector2Array = PackedVector2Array([
			pos + Vector2(0.0, -2.0),
			pos + Vector2(2.0, 0.0),
			pos + Vector2(0.0, 2.0),
			pos + Vector2(-2.0, 0.0),
		])
		_radar_control.draw_colored_polygon(core, Color(1.0, 0.92, 0.72, 0.95))


# =========================================================================
#  DESIGN #5: WORLD-SPACE TEAM CALLSIGN SYNC & COLORBLIND SHAPE INDICATORS
# =========================================================================

func _build_world_indicators_overlay() -> void:
	_world_indicators_overlay = Control.new()
	_world_indicators_overlay.name = "WorldIndicatorsOverlay"
	_world_indicators_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_world_indicators_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_indicators_overlay.draw.connect(_draw_world_indicators)
	_world_indicators_overlay.resized.connect(_world_indicators_overlay.queue_redraw)
	add_child(_world_indicators_overlay)


## Keeps every 3D CallsignLabel on remote players/bots strictly synced to player-relative
## friendliness colors (allies = ALLY_COLOR, enemies = ENEMY_COLOR), fixing faction-color
## inversion when playing as Biomech in TDM.
func _sync_world_callsigns(local_player: Node3D) -> void:
	var cam := _get_player_camera(local_player)
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for raw_target in tree.get_nodes_in_group("damageable"):
		if raw_target == local_player or not (raw_target is Node3D) or not is_instance_valid(raw_target):
			continue
		var target_node: Node3D = raw_target as Node3D
		var callsign_lbl: Node = target_node.get_node_or_null("CallsignLabel")
		if callsign_lbl is Label3D:
			var is_friendly: bool = _is_target_friendly(target_node)
			var label := callsign_lbl as Label3D
			label.modulate = _get_friendliness_color(is_friendly)
			var hidden := not is_friendly and _smoke_hides_enemy(cam, target_node)
			label.visible = not hidden and not _is_combatant_dead(target_node)


func _smoke_hides_enemy(cam: Camera3D, target: Node3D) -> bool:
	if cam == null:
		return false
	var height := 1.65 if _is_boss_target(target) else 1.35
	return ProjectileSmoke.blocks_segment(get_tree(), cam.global_position, target.global_position + Vector3.UP * height)


## Raycasts from the player camera to an enemy's upper body so enemy shape markers
## are only shown when the target is actually visible (no wallhacks).
func _has_enemy_line_of_sight(cam: Camera3D, local_player: Node3D, target: Node3D) -> bool:
	if _smoke_hides_enemy(cam, target):
		return false
	var world: World3D = cam.get_world_3d()
	if world == null:
		return false
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	if space_state == null:
		return false
	var aim_height: float = 1.65 if _is_boss_target(target) else 1.35
	var to_pos: Vector3 = target.global_position + Vector3(0.0, aim_height, 0.0)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam.global_position, to_pos, 1)
	var exclude_rids: Array[RID] = []
	if local_player is CollisionObject3D:
		exclude_rids.append((local_player as CollisionObject3D).get_rid())
	if target is CollisionObject3D:
		exclude_rids.append((target as CollisionObject3D).get_rid())
	query.exclude = exclude_rids
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider: Object = hit.get("collider")
	return collider == target


static func _bodycam_marker_position(projected: Vector2, view: Vector2) -> Vector2:
	return WorldMarkerProjector.bodycam_marker_position(projected, view)


func _draw_world_indicators() -> void:
	if _world_indicators_overlay == null:
		return
	var local_player: Node3D = _get_local_player()
	var cam: Camera3D = _get_player_camera(local_player)
	if local_player == null or cam == null:
		return
	var view: Vector2 = _world_indicators_overlay.size
	if view.x <= 0.0 or view.y <= 0.0:
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var cam_pos: Vector3 = cam.global_position
	var screen_rect: Rect2 = Rect2(Vector2(-24.0, -24.0), view + Vector2(48.0, 48.0))

	for raw_target in tree.get_nodes_in_group("damageable"):
		if raw_target == local_player or not (raw_target is Node3D) or not is_instance_valid(raw_target):
			continue
		var target_node: Node3D = raw_target as Node3D
		if _is_combatant_dead(target_node):
			continue

		var is_friendly: bool = _is_target_friendly(target_node)
		var dist: float = cam_pos.distance_to(target_node.global_position)
		var max_dist: float = WORLD_MARKER_ALLY_RANGE if is_friendly else WORLD_MARKER_ENEMY_LOS_RANGE
		if dist > max_dist or dist < 1.2:
			continue

		var is_boss: bool = _is_boss_target(target_node)
		var head_offset_y: float = 2.85 if is_boss else 2.28
		var marker_world: Vector3 = target_node.global_position + Vector3(0.0, head_offset_y, 0.0)
		var screen_pos := WorldMarkerProjector.project(cam, marker_world, view, _filter.visible)
		if not screen_rect.has_point(screen_pos):
			continue

		if not is_friendly and not _has_enemy_line_of_sight(cam, local_player, target_node):
			continue

		var col: Color = _get_friendliness_color(is_friendly)
		var dist_alpha: float = clampf(1.0 - (dist / max_dist) * 0.45, 0.45, 0.96)
		var draw_col: Color = Color(col.r, col.g, col.b, dist_alpha)
		var outline_col: Color = Color(MARKER_OUTLINE_COLOR.r, MARKER_OUTLINE_COLOR.g, MARKER_OUTLINE_COLOR.b, dist_alpha)

		if is_friendly:
			# Ally world shape: downward chevron + small circle pip above head
			var chev_pts: PackedVector2Array = PackedVector2Array([
				screen_pos + Vector2(-7.0, -5.0),
				screen_pos + Vector2(0.0, 2.5),
				screen_pos + Vector2(7.0, -5.0),
			])
			_world_indicators_overlay.draw_polyline(chev_pts, outline_col, 4.2, true)
			_world_indicators_overlay.draw_polyline(chev_pts, draw_col, 2.2, true)
			_world_indicators_overlay.draw_circle(screen_pos + Vector2(0.0, -8.0), 3.2, outline_col)
			_world_indicators_overlay.draw_circle(screen_pos + Vector2(0.0, -8.0), 2.1, draw_col)

			# Draw callsign above allied bots (remote players already display synced CallsignLabel)
			if target_node.get_node_or_null("CallsignLabel") == null and _font_mono != null:
				var ally_name: String = _get_combatant_display_name(target_node)
				if ally_name != "":
					var font_sz: int = 11
					var text_pos: Vector2 = screen_pos + Vector2(-60.0, -15.0)
					_world_indicators_overlay.draw_string(
						_font_mono, text_pos + Vector2(1.0, 1.0), ally_name,
						HORIZONTAL_ALIGNMENT_CENTER, 120.0, font_sz, outline_col
					)
					_world_indicators_overlay.draw_string(
						_font_mono, text_pos, ally_name,
						HORIZONTAL_ALIGNMENT_CENTER, 120.0, font_sz, draw_col
					)
		else:
			# Enemy world shape: hostile diamond (larger double-diamond for Juggernaut boss)
			var r: float = 7.5 if is_boss else 5.2
			var outer_d: PackedVector2Array = PackedVector2Array([
				screen_pos + Vector2(0.0, -(r + 1.5)),
				screen_pos + Vector2(r + 1.5, 0.0),
				screen_pos + Vector2(0.0, r + 1.5),
				screen_pos + Vector2(-(r + 1.5), 0.0),
			])
			var inner_d: PackedVector2Array = PackedVector2Array([
				screen_pos + Vector2(0.0, -r),
				screen_pos + Vector2(r, 0.0),
				screen_pos + Vector2(0.0, r),
				screen_pos + Vector2(-r, 0.0),
			])
			_world_indicators_overlay.draw_colored_polygon(outer_d, outline_col)
			_world_indicators_overlay.draw_colored_polygon(inner_d, draw_col)
			if is_boss:
				var core_d: PackedVector2Array = PackedVector2Array([
					screen_pos + Vector2(0.0, -2.8),
					screen_pos + Vector2(2.8, 0.0),
					screen_pos + Vector2(0.0, 2.8),
					screen_pos + Vector2(-2.8, 0.0),
				])
				_world_indicators_overlay.draw_colored_polygon(core_d, Color(1.0, 0.92, 0.72, dist_alpha))


func _build_reload_bar() -> void:
	_reload_bar_root = Control.new()
	_reload_bar_root.name = "ReloadBar"
	_reload_bar_root.set_anchors_preset(Control.PRESET_CENTER)
	_reload_bar_root.offset_left = -RELOAD_BAR_WIDTH * 0.5
	_reload_bar_root.offset_right = RELOAD_BAR_WIDTH * 0.5
	_reload_bar_root.offset_top = 28.0
	_reload_bar_root.offset_bottom = 28.0 + RELOAD_BAR_HEIGHT
	_reload_bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_bar_root.visible = false
	add_child(_reload_bar_root)

	var track := ColorRect.new()
	track.set_anchors_preset(Control.PRESET_FULL_RECT)
	track.color = Color(0.039, 0.059, 0.102, 0.85)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_bar_root.add_child(track)

	_reload_bar_fill = ColorRect.new()
	_reload_bar_fill.position = Vector2.ZERO
	_reload_bar_fill.size = Vector2(0.0, RELOAD_BAR_HEIGHT)
	_reload_bar_fill.color = BRAND_CYAN
	_reload_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_bar_root.add_child(_reload_bar_fill)


func _update_reload_bar(delta: float, player: Node3D, hud_visible: bool) -> void:
	if _reload_bar_root == null or _reload_bar_fill == null:
		return
	var wm: Node = null
	if player != null and "weapon_manager" in player:
		var raw_wm: Variant = player.get("weapon_manager")
		if raw_wm is Node and is_instance_valid(raw_wm):
			wm = raw_wm as Node

	var is_reloading: bool = false
	if wm != null and "_reloading" in wm:
		is_reloading = bool(wm.get("_reloading"))

	if not is_reloading or not hud_visible:
		_reload_bar_root.visible = false
		_was_reloading = false
		_reload_elapsed = 0.0
		return

	if not _was_reloading:
		_was_reloading = true
		_reload_elapsed = 0.0
		_reload_duration = 1.8
		if "weapons" in wm and "current_slot" in wm:
			var raw_weapons: Variant = wm.get("weapons")
			var raw_slot: Variant = wm.get("current_slot")
			if raw_weapons is Dictionary:
				var w_dict: Dictionary = raw_weapons as Dictionary
				if w_dict.has(raw_slot) and w_dict[raw_slot] is Dictionary:
					var cur_w: Dictionary = w_dict[raw_slot] as Dictionary
					var rt: float = float(cur_w.get("reload_time", 1.8))
					if rt > 0.05:
						_reload_duration = rt

	_reload_elapsed += delta
	var progress: float = clampf(_reload_elapsed / maxf(_reload_duration, 0.05), 0.0, 1.0)

	# Prefer exact time_left from weapon_manager's active reload Timer child when present
	for child: Node in wm.get_children():
		if child is Timer:
			var t: Timer = child as Timer
			if not t.is_stopped() and t.wait_time > 0.05:
				progress = clampf(1.0 - (t.time_left / t.wait_time), 0.0, 1.0)
				break

	_reload_bar_root.visible = true
	_reload_bar_fill.size = Vector2(RELOAD_BAR_WIDTH * progress, RELOAD_BAR_HEIGHT)


func _build_spawn_shield_badge() -> void:
	_spawn_shield_panel = PanelContainer.new()
	_spawn_shield_panel.name = "SpawnShieldBadge"
	_spawn_shield_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_spawn_shield_panel.offset_left = -100
	_spawn_shield_panel.offset_right = 100
	_spawn_shield_panel.offset_top = 102
	_spawn_shield_panel.offset_bottom = 130
	_spawn_shield_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spawn_shield_panel.visible = false
	_spawn_shield_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(BRAND_PANEL, Color(BRAND_CYAN.r, BRAND_CYAN.g, BRAND_CYAN.b, 0.92), 12, 14, 4)
	)
	add_child(_spawn_shield_panel)

	_spawn_shield_label = Label.new()
	_spawn_shield_label.text = "SPAWN SHIELD"
	_spawn_shield_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spawn_shield_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_display_font(_spawn_shield_label)
	_spawn_shield_label.add_theme_font_size_override("font_size", ProfileManager.comfort.text_size(13))
	_spawn_shield_label.add_theme_color_override("font_color", BRAND_CYAN)
	_spawn_shield_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spawn_shield_panel.add_child(_spawn_shield_label)


func _update_status_badges(player: Node3D, hud_visible: bool) -> void:
	if _spawn_shield_panel != null and _spawn_shield_label != null:
		var protected: bool = (
			hud_visible
			and player != null
			and player.has_method("is_spawn_protected")
			and bool(player.call("is_spawn_protected"))
		)
		_spawn_shield_panel.visible = protected
		if protected and player.has_method("get_spawn_protect_remaining"):
			var rem: float = float(player.call("get_spawn_protect_remaining"))
			_spawn_shield_label.text = "SPAWN SHIELD  %.1fs" % maxf(0.0, rem)

	var gamepad_active: bool = false
	if player != null and "using_gamepad" in player:
		gamepad_active = bool(player.get("using_gamepad"))

	if _flashlight_badge != null and player != null and player.has_method("is_flashlight_on"):
		var light_on: bool = bool(player.call("is_flashlight_on"))
		var light_key := GameConfig.controls.label("toggle_flashlight", gamepad_active)
		_flashlight_badge.text = "[%s] LIGHT: %s" % [light_key, "ON" if light_on else "OFF"]
		_flashlight_badge.add_theme_color_override(
			"font_color",
			BRAND_CYAN if light_on else Color(0.45, 0.53, 0.64)
		)

	if _controls_hint_label != null and gamepad_active != _last_using_gamepad:
		_last_using_gamepad = gamepad_active
		_controls_hint_label.text = GameConfig.controls.legend(gamepad_active)


func _make_bar_style(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	return sb


func _match_style() -> StyleBoxFlat:
	var style := _make_panel_style(Color("081322de"), Color("799aba"), 2, 14, 6)
	style.set_border_width_all(0)
	style.border_width_bottom = 2
	return style


func _build_match_bar() -> void:
	var tdm_active: bool = _is_tdm()
	var coop_active: bool = _is_coop()

	# Classic FFA top-center Match Bar (timer + personal kill limit progress + solo AI pill)
	var show_solo_diff: bool = GameConfig.competitive_bot_count() > 0
	_ffa_match_bar = PanelContainer.new()
	_ffa_match_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	var half_width := 192 if show_solo_diff else 165
	if GameConfig.is_skirmish():
		half_width += 40  # Room for the mode name beside the difficulty.
	_ffa_match_bar.offset_left = -half_width
	_ffa_match_bar.offset_right = half_width
	_ffa_match_bar.offset_top = 10
	_ffa_match_bar.offset_bottom = 52
	_ffa_match_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ffa_match_bar.visible = not tdm_active and not coop_active and not GameConfig.is_practice()
	_ffa_match_bar.add_theme_stylebox_override("panel", _match_style())
	add_child(_ffa_match_bar)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ffa_match_bar.add_child(row)

	_match_timer_label = Label.new()
	_match_timer_label.text = "10:00"
	_apply_mono_font(_match_timer_label)
	_match_timer_label.add_theme_font_size_override("font_size", 20)
	_match_timer_label.add_theme_color_override("font_color", Color(0.88, 0.95, 1.0))
	_match_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_match_timer_label)

	var divider := Label.new()
	divider.text = "|"
	divider.add_theme_font_size_override("font_size", 18)
	divider.add_theme_color_override("font_color", Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.55))
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(divider)

	_match_kills_label = Label.new()
	_match_kills_label.text = "KILLS  0 / %d" % _kill_limit
	_apply_mono_font(_match_kills_label)
	_match_kills_label.add_theme_font_size_override("font_size", 17)
	_match_kills_label.add_theme_color_override("font_color", BRAND_CYAN)
	_match_kills_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_match_kills_label)

	if show_solo_diff:
		var diff_div := Label.new()
		diff_div.text = "|"
		diff_div.add_theme_font_size_override("font_size", 18)
		diff_div.add_theme_color_override("font_color", Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.55))
		diff_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(diff_div)
		var mode := "SKIRMISH · " if GameConfig.is_skirmish() else ""
		match GameConfig.field_trial():
			GameConfig.SoloSession.ECHO:
				mode = "ECHO · "
			GameConfig.SoloSession.R6:
				mode = "R-6 · "
		row.add_child(_make_difficulty_pill(mode, 11))

	# v0.1.7 TDM Score Banner: RESISTANCE <score> | <time> | <score> BIOMECH + FIRST TO 35
	_tdm_match_bar = PanelContainer.new()
	_tdm_match_bar.name = "TdmScoreBanner"
	_tdm_match_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tdm_match_bar.offset_left = -255
	_tdm_match_bar.offset_right = 255
	_tdm_match_bar.offset_top = 8
	_tdm_match_bar.offset_bottom = 66
	_tdm_match_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tdm_match_bar.visible = tdm_active and not coop_active
	_tdm_match_bar.add_theme_stylebox_override("panel", _match_style())
	add_child(_tdm_match_bar)

	var tdm_vbox := VBoxContainer.new()
	tdm_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tdm_vbox.add_theme_constant_override("separation", 1)
	tdm_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tdm_match_bar.add_child(tdm_vbox)

	var tdm_row := HBoxContainer.new()
	tdm_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tdm_row.add_theme_constant_override("separation", 14)
	tdm_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_vbox.add_child(tdm_row)

	var res_name_lbl := Label.new()
	res_name_lbl.text = "RESISTANCE"
	_apply_display_font(res_name_lbl)
	res_name_lbl.add_theme_font_size_override("font_size", 15)
	res_name_lbl.add_theme_color_override("font_color", TEAM_BLUE)
	res_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_row.add_child(res_name_lbl)

	_tdm_res_score_label = Label.new()
	_tdm_res_score_label.text = "0"
	_apply_mono_font(_tdm_res_score_label)
	_tdm_res_score_label.add_theme_font_size_override("font_size", 22)
	_tdm_res_score_label.add_theme_color_override("font_color", TEAM_BLUE)
	_tdm_res_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_row.add_child(_tdm_res_score_label)

	var sep_l := Label.new()
	sep_l.text = "|"
	sep_l.add_theme_font_size_override("font_size", 18)
	sep_l.add_theme_color_override("font_color", Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.45))
	sep_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_row.add_child(sep_l)

	_tdm_timer_label = Label.new()
	_tdm_timer_label.text = "10:00"
	_apply_mono_font(_tdm_timer_label)
	_tdm_timer_label.add_theme_font_size_override("font_size", 19)
	_tdm_timer_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	_tdm_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_row.add_child(_tdm_timer_label)

	var sep_r := Label.new()
	sep_r.text = "|"
	sep_r.add_theme_font_size_override("font_size", 18)
	sep_r.add_theme_color_override("font_color", Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.45))
	sep_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_row.add_child(sep_r)

	_tdm_bio_score_label = Label.new()
	_tdm_bio_score_label.text = "0"
	_apply_mono_font(_tdm_bio_score_label)
	_tdm_bio_score_label.add_theme_font_size_override("font_size", 22)
	_tdm_bio_score_label.add_theme_color_override("font_color", TEAM_RED)
	_tdm_bio_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_row.add_child(_tdm_bio_score_label)

	var bio_name_lbl := Label.new()
	bio_name_lbl.text = "BIOMECH"
	_apply_display_font(bio_name_lbl)
	bio_name_lbl.add_theme_font_size_override("font_size", 15)
	bio_name_lbl.add_theme_color_override("font_color", TEAM_RED)
	bio_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_row.add_child(bio_name_lbl)

	var tdm_sub_row := HBoxContainer.new()
	tdm_sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tdm_sub_row.add_theme_constant_override("separation", 10)
	tdm_sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_vbox.add_child(tdm_sub_row)

	_tdm_subtitle_label = Label.new()
	_tdm_subtitle_label.text = "FIRST TO %d" % (35 if tdm_active else _kill_limit)
	_tdm_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_mono_font(_tdm_subtitle_label)
	_tdm_subtitle_label.add_theme_font_size_override("font_size", 11)
	_tdm_subtitle_label.add_theme_color_override("font_color", Color(0.68, 0.78, 0.90))
	_tdm_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tdm_sub_row.add_child(_tdm_subtitle_label)

	if show_solo_diff:
		tdm_sub_row.add_child(_make_difficulty_pill("", 10))

	# v0.1.8 Co-op Wave Survival Bar & Center-Screen Wave Banner
	_build_coop_wave_hud(coop_active)


func _build_coop_wave_hud(coop_active: bool) -> void:
	_coop_wave_bar = PanelContainer.new()
	_coop_wave_bar.name = "CoopWaveBar"
	_coop_wave_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_coop_wave_bar.offset_left = -345
	_coop_wave_bar.offset_right = 345
	_coop_wave_bar.offset_top = 10
	_coop_wave_bar.offset_bottom = 58
	_coop_wave_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coop_wave_bar.visible = coop_active
	_coop_wave_bar.add_theme_stylebox_override("panel", _match_style())
	add_child(_coop_wave_bar)

	var coop_vbox := VBoxContainer.new()
	coop_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	coop_vbox.add_theme_constant_override("separation", 3)
	coop_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coop_wave_bar.add_child(coop_vbox)

	var coop_row := HBoxContainer.new()
	coop_row.alignment = BoxContainer.ALIGNMENT_CENTER
	coop_row.add_theme_constant_override("separation", 16)
	coop_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_vbox.add_child(coop_row)

	_coop_wave_label = Label.new()
	_coop_wave_label.text = "WAVE 1 / %d" % GameConfig.wave_limit()
	_apply_display_font(_coop_wave_label)
	_coop_wave_label.add_theme_font_size_override("font_size", 17)
	_coop_wave_label.add_theme_color_override("font_color", BRAND_BLUE)
	_coop_wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_row.add_child(_coop_wave_label)

	var sep_1 := Label.new()
	sep_1.text = "|"
	sep_1.add_theme_font_size_override("font_size", 16)
	sep_1.add_theme_color_override("font_color", Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.45))
	sep_1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_row.add_child(sep_1)

	_coop_hostiles_label = Label.new()
	_coop_hostiles_label.text = "HOSTILES: 0"
	_apply_mono_font(_coop_hostiles_label)
	_coop_hostiles_label.add_theme_font_size_override("font_size", 16)
	_coop_hostiles_label.add_theme_color_override("font_color", BRAND_CRIMSON)
	_coop_hostiles_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_row.add_child(_coop_hostiles_label)

	var sep_2 := Label.new()
	sep_2.text = "|"
	sep_2.add_theme_font_size_override("font_size", 16)
	sep_2.add_theme_color_override("font_color", Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.45))
	sep_2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_row.add_child(sep_2)

	_coop_lives_label = Label.new()
	_coop_lives_label.text = "SQUAD LIVES: 3"
	_apply_mono_font(_coop_lives_label)
	_coop_lives_label.add_theme_font_size_override("font_size", 16)
	_coop_lives_label.add_theme_color_override("font_color", BRAND_CYAN)
	_coop_lives_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_row.add_child(_coop_lives_label)

	var sep_3 := Label.new()
	sep_3.text = "|"
	sep_3.add_theme_font_size_override("font_size", 16)
	sep_3.add_theme_color_override("font_color", Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.45))
	sep_3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coop_row.add_child(sep_3)

	coop_row.add_child(_make_difficulty_pill("", 11))

	# Upcoming wave composition hint (shown during Co-op intermission when WaveDirector exposes it)
	_coop_hint_label = Label.new()
	_coop_hint_label.name = "CoopWaveHintLabel"
	_coop_hint_label.text = ""
	_coop_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_mono_font(_coop_hint_label)
	_coop_hint_label.add_theme_font_size_override("font_size", 11)
	_coop_hint_label.add_theme_color_override("font_color", BRAND_AMBER)
	_coop_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coop_hint_label.visible = false
	coop_vbox.add_child(_coop_hint_label)

	# Dramatic center-screen Wave Banner (Boss Waves in crimson, standard/cleared in ice-blue).
	_wave_banner_panel = PanelContainer.new()
	_wave_banner_panel.name = "WaveBannerPanel"
	_wave_banner_panel.set_anchors_preset(Control.PRESET_CENTER)
	_wave_banner_panel.offset_left = -330
	_wave_banner_panel.offset_right = 330
	_wave_banner_panel.offset_top = -175
	_wave_banner_panel.offset_bottom = -85
	_wave_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_banner_panel.visible = false
	_wave_banner_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(BRAND_VOID, Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.90), 8, 24, 12)
	)
	add_child(_wave_banner_panel)

	var banner_vbox := VBoxContainer.new()
	banner_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_vbox.add_theme_constant_override("separation", 4)
	banner_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_banner_panel.add_child(banner_vbox)

	_wave_banner_title = Label.new()
	_wave_banner_title.text = "WAVE 1 / %d" % GameConfig.wave_limit()
	_wave_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_display_font(_wave_banner_title)
	_wave_banner_title.add_theme_font_size_override("font_size", 28)
	_wave_banner_title.add_theme_color_override("font_color", BRAND_BLUE)
	_wave_banner_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_vbox.add_child(_wave_banner_title)

	_wave_banner_subtitle = Label.new()
	_wave_banner_subtitle.text = ""
	_wave_banner_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_mono_font(_wave_banner_subtitle)
	_wave_banner_subtitle.add_theme_font_size_override("font_size", ProfileManager.comfort.text_size(14))
	_wave_banner_subtitle.add_theme_color_override("font_color", Color(0.86, 0.92, 1.0))
	_wave_banner_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_vbox.add_child(_wave_banner_subtitle)


func _on_wave_changed(
	wave_num: int,
	enemies_remaining: int,
	total_in_wave: int,
	intermission_left: float,
	squad_lives: int
) -> void:
	_coop_wave_num = maxi(1, wave_num) if wave_num > 0 else _coop_wave_num
	_coop_enemies_remaining = maxi(0, enemies_remaining)
	_coop_total_in_wave = maxi(0, total_in_wave)
	_coop_intermission_left = maxf(0.0, intermission_left)
	_coop_squad_lives = maxi(0, squad_lives)

	if _coop_wave_bar == null:
		return
	_coop_wave_bar.visible = _is_coop()
	if _coop_wave_label != null:
		var shown_wave: int = maxi(1, wave_num)
		_coop_wave_label.text = "WAVE %d / %d" % [shown_wave, GameConfig.wave_limit()]
		var is_boss_wave: bool = shown_wave == 5 or shown_wave == MatchManager.COOP_MAX_WAVES
		_coop_wave_label.add_theme_color_override("font_color", BRAND_CRIMSON if is_boss_wave else BRAND_BLUE)
	if _coop_hostiles_label != null:
		if _coop_intermission_left > 0.05:
			var secs: int = maxi(1, int(ceil(_coop_intermission_left)))
			_coop_hostiles_label.text = "NEXT WAVE IN %ds" % secs
			_coop_hostiles_label.add_theme_color_override("font_color", BRAND_CYAN)
		else:
			_coop_hostiles_label.text = "HOSTILES: %d" % _coop_enemies_remaining
			_coop_hostiles_label.add_theme_color_override("font_color", BRAND_CRIMSON)
	if _coop_lives_label != null:
		_coop_lives_label.text = "SQUAD LIVES: %d" % _coop_squad_lives
		_coop_lives_label.add_theme_color_override(
			"font_color",
			BRAND_CRIMSON if _coop_squad_lives <= 1 else BRAND_CYAN
		)
	_update_coop_wave_hint()


## Queries WaveDirector safely via has_method() for an upcoming wave composition hint
## during Co-op intermissions (supporting string or dictionary hint methods).
func _update_coop_wave_hint() -> void:
	if _coop_hint_label == null or _coop_wave_bar == null:
		return
	if not _is_coop() or _coop_intermission_left <= 0.05:
		_coop_wave_hint_text = ""
		_coop_hint_label.visible = false
		_coop_wave_bar.offset_bottom = 58
		return
	var next_wave: int = mini(GameConfig.wave_limit(), _coop_wave_num + 1)
	var hint: String = _fetch_upcoming_wave_hint(next_wave)
	_coop_wave_hint_text = hint
	if hint != "":
		_coop_hint_label.text = "INCOMING WAVE %d: %s" % [next_wave, hint]
		_coop_hint_label.visible = true
		_coop_wave_bar.offset_bottom = 78
	else:
		_coop_hint_label.visible = false
		_coop_wave_bar.offset_bottom = 58


func _find_wave_director() -> Node:
	var tree: SceneTree = get_tree()
	if tree != null and tree.current_scene != null:
		var wd: Node = tree.current_scene.get_node_or_null("WaveDirector")
		if wd != null:
			return wd
	var local_player: Node3D = _get_local_player()
	if local_player != null and local_player.get_parent() != null:
		return local_player.get_parent().get_node_or_null("WaveDirector")
	return null


func _fetch_upcoming_wave_hint(next_wave: int) -> String:
	var wd: Node = _find_wave_director()
	if wd == null or not is_instance_valid(wd):
		return ""
	var raw_hint: Variant = null
	if wd.has_method("get_upcoming_wave_hint"):
		raw_hint = wd.call("get_upcoming_wave_hint")
	elif wd.has_method("get_next_wave_hint"):
		raw_hint = wd.call("get_next_wave_hint")
	elif wd.has_method("get_wave_composition_hint"):
		raw_hint = wd.call("get_wave_composition_hint", next_wave)
	elif wd.has_method("get_next_wave_composition"):
		raw_hint = wd.call("get_next_wave_composition")
	if raw_hint is String:
		return String(raw_hint).strip_edges().to_upper()
	if raw_hint is Dictionary:
		var comp: Dictionary = raw_hint as Dictionary
		var parts: Array[String] = []
		var std_n: int = int(comp.get("standard", 0))
		var enf_n: int = int(comp.get("enforcer", 0))
		var jug_n: int = int(comp.get("juggernaut", 0))
		if std_n > 0:
			parts.append("%d T-800" % std_n)
		if enf_n > 0:
			parts.append("%d ENFORCER" % enf_n)
		if jug_n > 0:
			parts.append("%d JUGGERNAUT BOSS" % jug_n)
		return " · ".join(parts)
	return ""


func _on_wave_banner(title: String, subtitle: String) -> void:
	if _wave_banner_panel == null or _wave_banner_title == null or _wave_banner_subtitle == null:
		return
	var upper_title: String = title.to_upper()
	var is_boss: bool = upper_title.contains("BOSS") or upper_title.contains("FINAL") or upper_title.contains("JUGGERNAUT")
	var accent: Color = BRAND_CRIMSON if is_boss else BRAND_BLUE
	var bg: Color = Color(0.12, 0.03, 0.04, 0.92) if is_boss else BRAND_VOID
	_wave_banner_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(bg, Color(accent.r, accent.g, accent.b, 0.92), 8, 24, 12)
	)
	_wave_banner_title.text = title
	_wave_banner_title.add_theme_color_override("font_color", accent)
	_wave_banner_subtitle.text = subtitle
	_wave_banner_subtitle.visible = not subtitle.is_empty()
	_wave_banner_panel.modulate.a = 1.0
	_wave_banner_panel.visible = true
	_wave_banner_timer = WAVE_BANNER_DURATION


func _build_respawn_banner() -> void:
	_respawn_panel = PanelContainer.new()
	_respawn_panel.set_anchors_preset(Control.PRESET_CENTER)
	_respawn_panel.offset_left = -310
	_respawn_panel.offset_right = 310
	_respawn_panel.offset_top = -42
	_respawn_panel.offset_bottom = 42
	_respawn_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_respawn_panel.visible = false
	_respawn_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.11, 0.03, 0.04, 0.92), Color(BRAND_CRIMSON.r, BRAND_CRIMSON.g, BRAND_CRIMSON.b, 0.95), 8, 22, 14)
	)
	add_child(_respawn_panel)

	_respawn_label = Label.new()
	_respawn_label.text = "ELIMINATED — RESPAWNING IN 3..."
	_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_display_font(_respawn_label)
	_respawn_label.add_theme_font_size_override("font_size", ProfileManager.comfort.text_size(22))
	_respawn_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.85))
	_respawn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_respawn_panel.add_child(_respawn_label)


func _build_net_status_pill() -> void:
	_net_status_pill = PanelContainer.new()
	_net_status_pill.name = "NetStatusPill"
	_net_status_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_net_status_pill.offset_left = -240
	_net_status_pill.offset_right = -20
	_net_status_pill.offset_top = 12
	_net_status_pill.offset_bottom = 38
	_net_status_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_net_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_net_status_pill.visible = false
	_net_status_pill.add_theme_stylebox_override(
		"panel",
		_make_panel_style(BRAND_VOID, Color(BRAND_BLUE.r, BRAND_BLUE.g, BRAND_BLUE.b, 0.72), 12, 10, 4)
	)
	add_child(_net_status_pill)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_net_status_pill.add_child(row)

	_net_status_dot = Panel.new()
	_net_status_dot.custom_minimum_size = Vector2(8, 8)
	_net_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_net_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_net_status_dot.add_theme_stylebox_override("panel", _make_net_dot_style(Color(0.28, 0.92, 0.56, 1.0)))
	row.add_child(_net_status_dot)

	_net_status_label = Label.new()
	_net_status_label.text = "CONNECTED · CLIENT"
	_net_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_mono_font(_net_status_label)
	_net_status_label.add_theme_font_size_override("font_size", 11)
	_net_status_label.add_theme_color_override("font_color", Color(0.88, 0.96, 1.0))
	_net_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_net_status_label)


func _make_net_dot_style(dot_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = dot_color
	sb.set_corner_radius_all(4)
	return sb


func _build_disconnect_banner() -> void:
	_disconnect_banner = PanelContainer.new()
	_disconnect_banner.name = "HostDisconnectBanner"
	_disconnect_banner.set_anchors_preset(Control.PRESET_CENTER)
	_disconnect_banner.offset_left = -360
	_disconnect_banner.offset_right = 360
	_disconnect_banner.offset_top = -120
	_disconnect_banner.offset_bottom = -44
	_disconnect_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disconnect_banner.visible = false
	_disconnect_banner.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.14, 0.03, 0.04, 0.95), Color(BRAND_CRIMSON.r, BRAND_CRIMSON.g, BRAND_CRIMSON.b, 0.95), 8, 22, 14)
	)
	add_child(_disconnect_banner)

	_disconnect_label = Label.new()
	_disconnect_label.text = "HOST DISCONNECTED — PRESS ESC TO RETURN TO MENU"
	_disconnect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_disconnect_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_display_font(_disconnect_label)
	_disconnect_label.add_theme_font_size_override("font_size", ProfileManager.comfort.text_size(20))
	_disconnect_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.88))
	_disconnect_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disconnect_banner.add_child(_disconnect_label)


func _connect_network_manager() -> void:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	if nm.has_signal("player_list_changed") and not nm.is_connected("player_list_changed", _refresh_net_status_pill):
		nm.connect("player_list_changed", _refresh_net_status_pill)
	if nm.has_signal("server_disconnected") and not nm.is_connected("server_disconnected", _on_network_server_disconnected):
		nm.connect("server_disconnected", _on_network_server_disconnected)
	if nm.has_signal("connection_failed") and not nm.is_connected("connection_failed", _on_network_connection_failed):
		nm.connect("connection_failed", _on_network_connection_failed)
	_refresh_net_status_pill()


func _refresh_net_status_pill() -> void:
	if _net_status_pill == null or _net_status_label == null:
		return
	if _host_disconnected:
		_net_status_pill.visible = true
		_net_status_label.text = "DISCONNECTED"
		if _net_status_dot != null:
			_net_status_dot.add_theme_stylebox_override("panel", _make_net_dot_style(BRAND_CRIMSON))
		return
	var mp_active: bool = _is_multiplayer()
	_net_status_pill.visible = mp_active
	if not mp_active:
		return
	var nm: Node = get_node_or_null("/root/NetworkManager")
	var is_host_peer: bool = nm != null and nm.has_method("is_host") and bool(nm.call("is_host"))
	if is_host_peer:
		var count: int = 1
		if nm != null and "players" in nm:
			var raw_players: Variant = nm.get("players")
			if raw_players is Dictionary:
				count = maxi(1, (raw_players as Dictionary).size())
		_net_status_label.text = "HOST · %d PLAYERS" % count
	else:
		_net_status_label.text = "CONNECTED · CLIENT"
	if _net_status_dot != null:
		_net_status_dot.add_theme_stylebox_override("panel", _make_net_dot_style(Color(0.28, 0.92, 0.56, 1.0)))


func _on_network_server_disconnected() -> void:
	_show_host_disconnected_banner()


func _on_network_connection_failed(_reason: String) -> void:
	_show_host_disconnected_banner()


func _show_host_disconnected_banner() -> void:
	_host_disconnected = true
	if _disconnect_banner != null:
		_disconnect_banner.visible = true
	_refresh_net_status_pill()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _build_scoreboard_overlay() -> void:
	var tdm_active: bool = _is_tdm()
	_scoreboard_panel = PanelContainer.new()
	_scoreboard_panel.set_anchors_preset(Control.PRESET_CENTER)
	_scoreboard_panel.offset_left = -330
	_scoreboard_panel.offset_right = 330
	_scoreboard_panel.offset_top = -255 if tdm_active else -200
	_scoreboard_panel.offset_bottom = 255 if tdm_active else 200
	_scoreboard_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard_panel.visible = false
	_scoreboard_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color("0c1727f7"), Color("546b83"), 6, 20, 16)
	)
	add_child(_scoreboard_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard_panel.add_child(outer)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 12)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(title_row)

	var title := Label.new()
	title.text = "%s — LIVE SCOREBOARD" % _arena_title()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_display_font(title)
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", BRAND_BLUE)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(title)

	_scoreboard_diff_pill = _make_difficulty_pill("AI: ", 11)
	_scoreboard_diff_label = _scoreboard_diff_pill.get_node("DifficultyLabel") as Label
	title_row.add_child(_scoreboard_diff_pill)

	outer.add_child(_make_scoreboard_header())

	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(sep)

	var scoreboard_scroll := ScrollContainer.new()
	scoreboard_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scoreboard_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scoreboard_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scoreboard_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scoreboard_scroll.custom_minimum_size = Vector2(0, 320 if tdm_active else 220)
	scoreboard_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(scoreboard_scroll)

	_scoreboard_rows_box = VBoxContainer.new()
	_scoreboard_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scoreboard_rows_box.add_theme_constant_override("separation", 4)
	_scoreboard_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scoreboard_scroll.add_child(_scoreboard_rows_box)


func _build_pause_menu() -> void:
	_pause_backdrop = ColorRect.new()
	_pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Keep the live scene unobscured for the graphics preview.
	_pause_backdrop.color = Color.TRANSPARENT
	_pause_backdrop.visible = false
	add_child(_pause_backdrop)

	# Keep the arena visible while tuning render scale. Give the full control
	# legend a quiet background away from the graphics controls.
	var reference := PanelContainer.new()
	reference.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	reference.grow_vertical = Control.GROW_DIRECTION_BEGIN
	reference.offset_left = 28
	reference.offset_top = -215
	reference.offset_right = 728
	reference.offset_bottom = -32
	reference.add_theme_stylebox_override("panel", _make_panel_style(BRAND_VOID, Color("445c73"), 5, 22, 12))
	_pause_backdrop.add_child(reference)
	var legend := VBoxContainer.new()
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("separation", 7)
	reference.add_child(legend)
	var heading := _readout_label(legend, 17, BRAND_CYAN)
	heading.text = "CONTROLS"
	_controls_hint_label = _readout_label(legend, 15, Color("deebfa"), true)
	_controls_hint_label.text = GameConfig.controls.legend(false)
	_controls_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls_hint_label.add_theme_constant_override("line_spacing", 3)

	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_pause_panel.offset_left = -468
	_pause_panel.offset_right = -20
	_pause_panel.offset_top = -298
	_pause_panel.offset_bottom = 298
	_pause_panel.visible = false
	_pause_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color("0c1727f7"), Color("546b83"), 6, 26, 22)
	)
	add_child(_pause_panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 9)
	_pause_panel.add_child(box)

	var title := Label.new()
	title.text = "MATCH MENU" if _is_multiplayer() else "MATCH PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_display_font(title)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = _arena_title()
	if GameConfig.is_short_round():
		subtitle.text += "  /  SHORT"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_mono_font(subtitle)
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", BRAND_BLUE)
	box.add_child(subtitle)

	box.add_child(HSeparator.new())
	var graphics_title := _readout_label(box, 16, BRAND_CYAN)
	graphics_title.text = "GRAPHICS"
	var graphics := preload("res://scripts/graphics_panel.gd").new()
	graphics.name = "GraphicsPanel"
	box.add_child(graphics)
	var filter_toggle := CheckButton.new()
	filter_toggle.text = "Bodycam Filter"
	filter_toggle.button_pressed = GameConfig.bodycam_filter
	filter_toggle.toggled.connect(func(enabled: bool):
		_set_bodycam(enabled)
		ProfileManager.save_profile()
	)
	box.add_child(filter_toggle)

	_resume_btn = _make_tactical_button("RESUME", Color(0.14, 0.32, 0.48))
	_resume_btn.pressed.connect(func(): resume_requested.emit())
	box.add_child(_resume_btn)

	var menu_btn := _make_tactical_button("MAIN MENU", Color(0.28, 0.14, 0.16))
	menu_btn.pressed.connect(_on_main_menu_pressed)
	box.add_child(menu_btn)

	var controls: Array[Control] = [graphics.preset, graphics.scale_slider, graphics.samples,
			graphics.shake, graphics.fps, graphics.more, filter_toggle, _resume_btn, menu_btn]
	for i in range(controls.size()):
		var control := controls[i]
		control.focus_mode = Control.FOCUS_ALL
		control.focus_neighbor_top = control.get_path_to(controls[i - 1])
		control.focus_neighbor_bottom = control.get_path_to(controls[(i + 1) % controls.size()])


func _build_end_of_match_screen() -> void:
	_end_backdrop = ColorRect.new()
	_end_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_backdrop.color = Color(0.02, 0.03, 0.07, 0.78)
	_end_backdrop.visible = false
	add_child(_end_backdrop)

	_end_panel = PanelContainer.new()
	_end_panel.set_anchors_preset(Control.PRESET_CENTER)
	var end_tdm: bool = _is_tdm()
	_end_panel.offset_left = -345
	_end_panel.offset_right = 345
	_end_panel.offset_top = -290
	_end_panel.offset_bottom = 290
	_end_panel.visible = false
	_end_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color("0c1727f7"), Color("546b83"), 6, 26, 20)
	)
	add_child(_end_panel)

	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	_end_panel.add_child(box)

	_end_title_label = Label.new()
	_end_title_label.text = "VICTORY"
	_end_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_display_font(_end_title_label)
	_end_title_label.add_theme_font_size_override("font_size", 36)
	box.add_child(_end_title_label)

	_end_winner_label = Label.new()
	_end_winner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_winner_label.text = "WINNER: YOU"
	_end_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_mono_font(_end_winner_label)
	_end_winner_label.add_theme_font_size_override("font_size", 15)
	_end_winner_label.add_theme_color_override("font_color", BRAND_BLUE)
	box.add_child(_end_winner_label)

	box.add_child(_make_scoreboard_header())

	var sep := HSeparator.new()
	box.add_child(sep)

	# Bounded ScrollContainer so even a full 8-player TDM roster never pushes the footer
	# buttons below the bottom edge of a 1280x720 viewport.
	_end_scroll = ScrollContainer.new()
	_end_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_end_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_end_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_end_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_scroll.custom_minimum_size = Vector2(0, 260 if end_tdm else 220)
	box.add_child(_end_scroll)

	_end_rows_box = VBoxContainer.new()
	_end_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_rows_box.add_theme_constant_override("separation", 4)
	_end_scroll.add_child(_end_rows_box)

	var footer_sep := HSeparator.new()
	box.add_child(footer_sep)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	box.add_child(btn_row)

	_play_again_btn = _make_tactical_button("PLAY AGAIN", Color(0.12, 0.36, 0.44))
	_play_again_btn.custom_minimum_size = Vector2(200, 44)
	_play_again_btn.focus_mode = Control.FOCUS_ALL
	_play_again_btn.pressed.connect(_on_play_again_pressed)
	btn_row.add_child(_play_again_btn)

	_end_main_menu_btn = _make_tactical_button("MAIN MENU", Color(0.28, 0.14, 0.16))
	_end_main_menu_btn.custom_minimum_size = Vector2(200, 44)
	_end_main_menu_btn.focus_mode = Control.FOCUS_ALL
	_end_main_menu_btn.pressed.connect(_on_main_menu_pressed)
	btn_row.add_child(_end_main_menu_btn)


func _make_scoreboard_header() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	var header_color := Color(0.58, 0.72, 0.86)
	header.add_child(_make_col_label("RANK", 64, HORIZONTAL_ALIGNMENT_CENTER, header_color, 13))
	var name_lbl := _make_col_label("HOLD / CONTEST (s)   NAME" if GameConfig.is_signal_theft() else "COMBATANT", 220, HORIZONTAL_ALIGNMENT_LEFT, header_color, 13)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_lbl)
	header.add_child(_make_col_label("KILLS", 80, HORIZONTAL_ALIGNMENT_RIGHT, header_color, 13))
	header.add_child(_make_col_label("DEATHS", 80, HORIZONTAL_ALIGNMENT_RIGHT, header_color, 13))
	return header


func _refresh_scoreboard_rows(target_box: VBoxContainer, rows_override: Array[Dictionary] = []) -> void:
	if target_box == null:
		return
	for child in target_box.get_children():
		target_box.remove_child(child)
		child.queue_free()

	var rows: Array[Dictionary] = rows_override
	if rows.is_empty():
		var mm := get_node_or_null("/root/MatchManager")
		if mm != null:
			rows = mm.get_scoreboard_sorted()

	var local_id: String = MatchManager.get_local_entity_id()
	if _is_tdm():
		var res_rows: Array[Dictionary] = []
		var bio_rows: Array[Dictionary] = []
		for entry: Dictionary in rows:
			if _infer_row_team(entry) == "biomech":
				bio_rows.append(entry)
			else:
				res_rows.append(entry)
		var res_total: int = _get_team_score("resistance", rows)
		var bio_total: int = _get_team_score("biomech", rows)

		target_box.add_child(_make_tdm_team_section_header("RESISTANCE", res_total, TEAM_BLUE))
		var res_limit: int = mini(res_rows.size(), END_SCREEN_MAX_ROWS)
		for i: int in range(res_limit):
			target_box.add_child(_make_scoreboard_row_panel(i + 1, res_rows[i], local_id, TEAM_BLUE))

		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(0, 6)
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		target_box.add_child(spacer)

		target_box.add_child(_make_tdm_team_section_header("BIOMECH", bio_total, TEAM_RED))
		var bio_limit: int = mini(bio_rows.size(), END_SCREEN_MAX_ROWS)
		for i: int in range(bio_limit):
			target_box.add_child(_make_scoreboard_row_panel(i + 1, bio_rows[i], local_id, TEAM_RED))
		return

	var limit: int = mini(rows.size(), END_SCREEN_MAX_ROWS)
	for i in range(limit):
		var entry: Dictionary = rows[i]
		target_box.add_child(_make_scoreboard_row_panel(i + 1, entry, local_id, Color(0.0, 0.0, 0.0, 0.0)))


func _make_tdm_team_section_header(team_title: String, team_score: int, accent: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: Color = Color(accent.r * 0.20, accent.g * 0.20, accent.b * 0.20, 0.85)
	var border: Color = Color(accent.r, accent.g, accent.b, 0.85)
	panel.add_theme_stylebox_override("panel", _make_panel_style(bg, border, 4, 10, 4))

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hbox)

	var left_lbl := Label.new()
	left_lbl.text = team_title
	left_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_display_font(left_lbl)
	left_lbl.add_theme_font_size_override("font_size", 14)
	left_lbl.add_theme_color_override("font_color", accent)
	hbox.add_child(left_lbl)

	var right_lbl := Label.new()
	right_lbl.text = "TEAM SCORE: %d" % team_score
	right_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_mono_font(right_lbl)
	right_lbl.add_theme_font_size_override("font_size", 13)
	right_lbl.add_theme_color_override("font_color", accent)
	hbox.add_child(right_lbl)
	return panel


func _make_scoreboard_row_panel(rank: int, entry: Dictionary, local_id: String, team_accent: Color) -> PanelContainer:
	var combatant_name: String = String(entry.get("name", "UNKNOWN"))
	var kills: int = int(entry.get("kills", 0))
	var deaths: int = int(entry.get("deaths", 0))
	var is_player: bool = entry.get("id", "") == local_id

	var row_panel := PanelContainer.new()
	row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg: Color
	var border: Color
	if is_player:
		bg = Color(0.10, 0.26, 0.40, 0.85)
		border = Color(0.35, 0.82, 1.0, 0.85)
	elif team_accent.a > 0.0:
		bg = Color(team_accent.r * 0.08 + 0.05, team_accent.g * 0.08 + 0.06, team_accent.b * 0.08 + 0.09, 0.60)
		border = Color(team_accent.r, team_accent.g, team_accent.b, 0.28)
	else:
		bg = Color(0.08, 0.12, 0.18, 0.55)
		border = Color(0.18, 0.26, 0.36, 0.35)
	var stripe := _make_panel_style(bg, border, 1, 8, 5)
	stripe.set_border_width_all(0)
	stripe.border_width_left = 3
	row_panel.add_theme_stylebox_override("panel", stripe)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row_panel.add_child(row)

	var text_color: Color = Color(0.55, 0.96, 1.0) if is_player else Color(0.88, 0.92, 0.98)
	row.add_child(_make_col_label("#%d" % rank, 64, HORIZONTAL_ALIGNMENT_CENTER, text_color, 16))
	if GameConfig.is_signal_theft():
		combatant_name = "%3d / %3d  %s" % [entry.get("hold", 0), entry.get("contest", 0), combatant_name]
	var name_lbl := _make_col_label(combatant_name, 220, HORIZONTAL_ALIGNMENT_LEFT, text_color, 16)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_lbl)
	row.add_child(_make_col_label(str(kills), 80, HORIZONTAL_ALIGNMENT_RIGHT, text_color, 16))
	row.add_child(_make_col_label(str(deaths), 80, HORIZONTAL_ALIGNMENT_RIGHT, text_color, 16))
	return row_panel


func _make_col_label(
	text: String,
	min_w: float,
	align: HorizontalAlignment,
	color: Color,
	font_size: int
) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.custom_minimum_size = Vector2(min_w, 0)
	lbl.horizontal_alignment = align
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_mono_font(lbl)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_panel_style(
	bg_color: Color,
	border_color: Color,
	corner_radius: int,
	pad_h: int,
	pad_v: int
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(corner_radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _make_tactical_button(label_text: String, base_color: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 44)
	_apply_display_font(btn)
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0))
	btn.add_theme_stylebox_override(
		"normal",
		_make_panel_style(base_color, base_color.lightened(0.35), 6, 16, 10)
	)
	btn.add_theme_stylebox_override(
		"hover",
		_make_panel_style(base_color.lightened(0.15), base_color.lightened(0.55), 6, 16, 10)
	)
	btn.add_theme_stylebox_override(
		"pressed",
		_make_panel_style(base_color.darkened(0.15), base_color.lightened(0.45), 6, 16, 10)
	)
	var focus_sb := _make_panel_style(base_color.lightened(0.12), BRAND_BLUE, 6, 16, 10)
	focus_sb.set_border_width_all(2)
	btn.add_theme_stylebox_override("focus", focus_sb)
	return btn


func _on_scoreboard_updated() -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null:
		var limit: int = _get_match_kill_limit(mm)
		update_match_progress(mm.get_player_kills(), limit)
		if _is_tdm():
			var res_score: int = _get_team_score("resistance")
			var bio_score: int = _get_team_score("biomech")
			if _tdm_res_score_label != null:
				_tdm_res_score_label.text = str(res_score)
			if _tdm_bio_score_label != null:
				_tdm_bio_score_label.text = str(bio_score)
			if _tdm_subtitle_label != null:
				_tdm_subtitle_label.text = "FIRST TO %d" % limit
	if _scoreboard_panel != null and _scoreboard_panel.visible:
		_refresh_scoreboard_rows(_scoreboard_rows_box)


func _arena_title() -> String:
	if GameConfig.is_switchyard():
		return "SWITCHYARD 12"
	return MapRegistryScript.get_display_name(GameConfig.selected_map_id).to_upper()


func _on_play_again_pressed() -> void:
	if _is_multiplayer():
		NetworkManager.return_to_lobby()
		return
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("stop_match"):
		mm.stop_match()
	get_tree().paused = false
	if GameConfig.is_switchyard():
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file(MapRegistryScript.get_scene_path(GameConfig.selected_map_id))


func _on_main_menu_pressed() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("stop_match"):
		mm.stop_match()
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active():
		if nm.has_method("disconnect_game"):
			nm.disconnect_game()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameConfig.clear_solo_session()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func update_match_timer(time_left: float) -> void:
	var clamped: int = int(ceil(maxf(0.0, time_left)))
	var mins: int = clamped / 60
	var secs: int = clamped % 60
	var formatted: String = "%02d:%02d" % [mins, secs]
	var urgent: bool = time_left <= 60.0
	var timer_col: Color = Color(1.0, 0.42, 0.32) if urgent else Color(0.88, 0.95, 1.0)
	if _match_timer_label != null:
		_match_timer_label.text = formatted
		_match_timer_label.add_theme_color_override("font_color", timer_col)
	if _tdm_timer_label != null:
		_tdm_timer_label.text = formatted
		_tdm_timer_label.add_theme_color_override("font_color", timer_col)


func update_match_progress(kills: int, kill_limit: int) -> void:
	_kill_limit = kill_limit
	if _match_kills_label != null:
		_match_kills_label.text = "KILLS  %d / %d" % [kills, kill_limit]


func show_respawn_banner(killer_name: String, seconds_left: float) -> void:
	if _respawn_panel == null or _respawn_label == null:
		return
	var countdown: int = maxi(1, int(ceil(seconds_left)))
	_respawn_label.text = "ELIMINATED BY %s — RESPAWNING IN %d..." % [killer_name, countdown]
	_respawn_panel.visible = true


func show_eliminated_no_lives(killer_name: String) -> void:
	if _respawn_panel == null or _respawn_label == null:
		return
	_respawn_label.text = "ELIMINATED BY %s — NO SQUAD LIVES REMAINING" % killer_name
	_respawn_panel.visible = true


func hide_respawn_banner() -> void:
	if _respawn_panel != null:
		_respawn_panel.visible = false


func show_pause_menu(visible_flag: bool) -> void:
	if _pause_panel == null or _pause_backdrop == null:
		return
	_pause_backdrop.visible = visible_flag
	_pause_panel.visible = visible_flag
	# Preserve the remaining reading time for cache alerts, including live network play.
	if GameConfig.is_switchyard() and GameConfig.split_power:
		toast_label.visible = not visible_flag
	if visible_flag:
		_resume_btn.grab_focus()
	if visible_flag and _scoreboard_panel != null:
		_scoreboard_panel.visible = false


func _get_ffa_tie_leaders(rows: Array[Dictionary]) -> Array[String]:
	var leaders: Array[String] = []
	if rows.size() < 2:
		return leaders
	var max_kills: int = -1
	for entry: Dictionary in rows:
		var k: int = int(entry.get("kills", 0))
		if k > max_kills:
			max_kills = k
	for entry: Dictionary in rows:
		if int(entry.get("kills", 0)) == max_kills:
			leaders.append(String(entry.get("name", "UNKNOWN")))
	if leaders.size() < 2:
		leaders.clear()
	return leaders


func _configure_end_screen_focus() -> void:
	var has_rematch: bool = _play_again_btn != null and not _play_again_btn.disabled
	if _play_again_btn != null:
		_play_again_btn.focus_mode = Control.FOCUS_ALL
	if _end_main_menu_btn != null:
		_end_main_menu_btn.focus_mode = Control.FOCUS_ALL

	if has_rematch and _end_main_menu_btn != null:
		var to_menu: NodePath = _play_again_btn.get_path_to(_end_main_menu_btn)
		var to_rematch: NodePath = _end_main_menu_btn.get_path_to(_play_again_btn)
		_play_again_btn.focus_neighbor_right = to_menu
		_play_again_btn.focus_neighbor_left = to_menu
		_play_again_btn.focus_neighbor_top = NodePath(".")
		_play_again_btn.focus_neighbor_bottom = NodePath(".")
		_play_again_btn.focus_next = to_menu
		_play_again_btn.focus_previous = to_menu

		_end_main_menu_btn.focus_neighbor_left = to_rematch
		_end_main_menu_btn.focus_neighbor_right = to_rematch
		_end_main_menu_btn.focus_neighbor_top = NodePath(".")
		_end_main_menu_btn.focus_neighbor_bottom = NodePath(".")
		_end_main_menu_btn.focus_next = to_rematch
		_end_main_menu_btn.focus_previous = to_rematch

		_play_again_btn.grab_focus()
		_play_again_btn.call_deferred("grab_focus")
	elif _end_main_menu_btn != null:
		_end_main_menu_btn.focus_neighbor_left = NodePath(".")
		_end_main_menu_btn.focus_neighbor_right = NodePath(".")
		_end_main_menu_btn.focus_neighbor_top = NodePath(".")
		_end_main_menu_btn.focus_neighbor_bottom = NodePath(".")
		_end_main_menu_btn.focus_next = NodePath(".")
		_end_main_menu_btn.focus_previous = NodePath(".")

		_end_main_menu_btn.grab_focus()
		_end_main_menu_btn.call_deferred("grab_focus")


func show_end_of_match(winner_name: String, player_won: bool, scoreboard: Array[Dictionary]) -> void:
	if _end_panel == null or _end_backdrop == null:
		return
	show_pause_menu(false)
	hide_respawn_banner()
	if _scoreboard_panel != null:
		_scoreboard_panel.visible = false

	if _is_coop():
		var reached_wave: int = GameConfig.wave_limit() if player_won else maxi(1, _coop_wave_num)
		var pm: Node = get_node_or_null("/root/ProfileManager")
		if pm != null and pm.has_method("record_coop_wave"):
			pm.call("record_coop_wave", reached_wave)
		if player_won:
			_end_title_label.text = "RESISTANCE SURVIVED (WAVE %d)" % reached_wave
			_end_title_label.add_theme_color_override("font_color", TEAM_BLUE)
			_end_winner_label.text = "ALL %d BIOMECH WAVES REPELLED" % reached_wave
		else:
			_end_title_label.text = "OVERRUN ON WAVE %d" % reached_wave
			_end_title_label.add_theme_color_override("font_color", BRAND_CRIMSON)
			_end_winner_label.text = "SQUAD ELIMINATED — WAVE %d / %d" % [reached_wave, GameConfig.wave_limit()]
	elif _is_tdm():
		var res_score: int = _get_team_score("resistance", scoreboard)
		var bio_score: int = _get_team_score("biomech", scoreboard)
		var win_key: String = winner_name.strip_edges().to_lower()
		var headline: String
		var headline_color: Color
		if win_key.contains("draw") or (win_key == "" and res_score == bio_score):
			headline = "MATCH DRAW"
			headline_color = BRAND_AMBER
		elif win_key.contains("resistance") or (not win_key.contains("biomech") and res_score > bio_score):
			headline = "RESISTANCE VICTORY"
			headline_color = TEAM_BLUE
		elif win_key.contains("biomech") or bio_score > res_score:
			headline = "BIOMECH VICTORY"
			headline_color = TEAM_RED
		else:
			headline = "MATCH DRAW"
			headline_color = BRAND_AMBER

		_end_title_label.text = headline
		_end_title_label.add_theme_color_override("font_color", headline_color)
		var outcome_tag: String = "DRAW" if headline == "MATCH DRAW" else ("VICTORY" if player_won else "DEFEAT")
		_end_winner_label.text = "RESISTANCE %d  —  %d BIOMECH  |  %s" % [res_score, bio_score, outcome_tag]
	else:
		var ffa_rows: Array[Dictionary] = scoreboard
		if ffa_rows.is_empty():
			var mm := get_node_or_null("/root/MatchManager")
			if mm != null and mm.has_method("get_scoreboard_sorted"):
				ffa_rows = mm.get_scoreboard_sorted()
		var tie_leaders: Array[String] = _get_ffa_tie_leaders(ffa_rows)
		# Callsigns (even "DRAW") are display text. Only equal top scores mean a tie.
		if not tie_leaders.is_empty():
			_end_title_label.text = "MATCH TIED — DRAW"
			_end_title_label.add_theme_color_override("font_color", BRAND_AMBER)
			var top_kills: int = 0
			for entry: Dictionary in ffa_rows:
				top_kills = maxi(top_kills, int(entry.get("kills", 0)))
			_end_winner_label.text = "TIED AT %d KILLS: %s" % [top_kills, ", ".join(tie_leaders)]
		else:
			_end_title_label.text = "VICTORY" if player_won else "DEFEAT"
			_end_title_label.add_theme_color_override(
				"font_color",
				Color(0.25, 0.95, 0.78) if player_won else Color(1.0, 0.24, 0.28)
			)
			_end_winner_label.text = "MATCH WINNER: %s" % winner_name
	_refresh_scoreboard_rows(_end_rows_box, scoreboard)
	if _end_scroll != null:
		_end_scroll.scroll_vertical = 0
	if _play_again_btn != null:
		var online := _is_multiplayer()
		var waiting := online and not multiplayer.is_server()
		_play_again_btn.disabled = waiting
		_play_again_btn.text = "WAITING FOR HOST" if waiting else ("RETURN TO LOBBY" if online else "PLAY AGAIN")
		_end_main_menu_btn.text = "LEAVE MATCH" if online else "MAIN MENU"

	_end_backdrop.visible = true
	_end_panel.visible = true
	_configure_end_screen_focus()
	if _ballot == null and _is_multiplayer() and not NetworkManager.rotation.choices.is_empty():
		_end_scroll.custom_minimum_size.y = 148
		_ballot = preload("res://scripts/rotation_ballot.gd").new()
		var box := _end_scroll.get_parent()
		box.add_child(_ballot)
		box.move_child(_ballot, _end_scroll.get_index() + 1)
		_ballot.open(_play_again_btn, _end_main_menu_btn)


func update_vitals(hp: float, armor: float) -> void:
	hp_bar.value = hp
	armor_bar.value = armor
	hp_label.text = str(ceili(hp))
	armor_label.text = str(ceili(armor))
	var tint := Color("ff6e60") if hp <= 25 else Color("49e4ad")
	var fill := hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	fill.bg_color = tint
	fill.border_color = tint
	hp_label.add_theme_color_override("font_color", tint)


func update_weapon(weapon_name: String, mag: int, reserve: int, is_reloading: bool) -> void:
	weapon_label.text = weapon_name
	_reserve_label.visible = not is_reloading and weapon_name != "PHASE-40 PLASMA"
	if weapon_name == "PHASE-40 PLASMA":
		# Plasma contract (weapon_manager.gd): mag = heat %, is_reloading = overheated.
		if is_reloading:
			ammo_label.text = "OVERHEATED"
			ammo_label.add_theme_color_override("font_color", OVERHEAT_COLOR)
		else:
			ammo_label.text = "HEAT: %d%%" % mag
			var heat_t: float = clampf((float(mag) - 50.0) / 50.0, 0.0, 1.0)
			ammo_label.add_theme_color_override("font_color", AMMO_COLOR.lerp(HEAT_HOT_COLOR, heat_t))
		return
	ammo_label.add_theme_color_override("font_color", AMMO_COLOR)
	if is_reloading:
		ammo_label.text = "RELOADING..."
	else:
		ammo_label.text = str(mag)
		_reserve_label.text = "/ %d" % reserve


func update_score() -> void:
	var map_title: String = _arena_title()
	score_label.text = map_title


func show_echo_caption(caption: String) -> void:
	if _echo_caption == null:
		_echo_caption = Label.new()
		add_child(_echo_caption)
		_echo_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_echo_caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_echo_caption.position.y = 104
		_echo_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_echo_caption.add_theme_font_size_override("font_size", 18)
		_echo_caption.add_theme_constant_override("outline_size", 6)
	_echo_caption.text = caption
	_echo_caption.show()
	_echo_time = 0.75


func show_toast(msg: String, duration: float = 2.5) -> void:
	toast_label.text = msg
	_toast_timer = duration


func _make_crosshair_bar(bar_color: Color) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = bar_color
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


## Only the four bars yield to the physical reflex lens. Hit cues stay live.
func set_reflex_aim(active: bool) -> void:
	for bar in [_ch_top, _ch_bottom, _ch_left, _ch_right]:
		bar.visible = not active


func _update_crosshair_bars() -> void:
	if _ch_top == null:
		return
	var bar := ProfileManager.comfort.bar_size()
	var half_t := bar.x * 0.5
	var g := _crosshair_gap
	_ch_top.position = Vector2(-half_t, -(g + bar.y))
	_ch_bottom.position = Vector2(-half_t, g)
	_ch_top.size = bar
	_ch_bottom.size = bar
	_ch_left.position = Vector2(-(g + bar.y), -half_t)
	_ch_right.position = Vector2(g, -half_t)
	_ch_left.size = Vector2(bar.y, bar.x)
	_ch_right.size = _ch_left.size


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
	entry.add_theme_font_size_override("font_size", ProfileManager.comfort.text_size(14))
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


## Non-confirming feedback: the shot connected but the target rejected the damage
## (spawn shield, friendly-fire immunity). A small, dim grey marker that never reads as a hit.
func show_blocked_hitmarker() -> void:
	hitmarker_label.visible = true
	hitmarker_label.modulate.a = 1.0
	hitmarker_label.add_theme_font_size_override("font_size", 18)
	# Alpha lives in the colour because _process() drives modulate.a for the fade-out.
	hitmarker_label.add_theme_color_override("font_color", Color(0.55, 0.6, 0.66, 0.55))
	_hitmarker_duration = 0.1
	_hitmarker_timer = _hitmarker_duration


func trigger_flashbang(intensity: float) -> void:
	_flash_alpha = clamp(max(_flash_alpha, intensity), 0.0, 1.0)


func trigger_damage_flash() -> void:
	_damage_alpha = 0.45
