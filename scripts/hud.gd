extends CanvasLayer
## Tactical FPS HUD: dynamic 4-bar crosshair, polished hitmarker, live kill feed,
## HP & Vest Armor bars, ammo, kill counter, pickup toasts, flashbang whiteout,
## plus Milestone 4B match-loop UI (Match Bar, Tab Scoreboard, Respawn Banner,
## Esc Pause Menu, and End-of-Match Victory/Defeat summary screen).

signal resume_requested()

const MapRegistryScript := preload("res://scripts/map_registry.gd")

const CROSSHAIR_THICKNESS: float = 2.0
const CROSSHAIR_LENGTH: float = 10.0
const CROSSHAIR_HIP_GAP: float = 8.0
const CROSSHAIR_ADS_GAP: float = 3.0
const CROSSHAIR_MAX_BLOOM: float = 36.0
const KILL_FEED_MAX_ENTRIES: int = 4
const END_SCREEN_MAX_ROWS: int = 8
## Ammo readout colours (normal / Phase-40 heat warning / overheated).
const AMMO_COLOR: Color = Color(0.55, 0.85, 1.0)
const HEAT_HOT_COLOR: Color = Color(1.0, 0.62, 0.22)
const OVERHEAT_COLOR: Color = Color(0.92, 0.12, 0.16)
## Sniper scope overlay styling.
const SCOPE_FRAME_COLOR: Color = Color(0.01, 0.015, 0.02, 0.97)
const SCOPE_RETICLE_COLOR: Color = Color(0.02, 0.03, 0.04, 0.95)
const SCOPE_ACCENT_COLOR: Color = Color(0.35, 0.9, 1.0, 0.85)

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

# Match-loop UI nodes
var _match_timer_label: Label
var _match_kills_label: Label
var _scoreboard_panel: PanelContainer
var _scoreboard_rows_box: VBoxContainer
var _respawn_panel: PanelContainer
var _respawn_label: Label
var _pause_backdrop: ColorRect
var _pause_panel: PanelContainer
var _end_backdrop: ColorRect
var _end_panel: PanelContainer
var _end_title_label: Label
var _end_winner_label: Label
var _end_rows_box: VBoxContainer
var _play_again_btn: Button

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

var _toast_timer: float = 0.0
var _hitmarker_timer: float = 0.0
var _hitmarker_duration: float = 0.14
var _flash_alpha: float = 0.0
var _damage_alpha: float = 0.0
var _kill_limit: int = 25


func _ready() -> void:
	# Keep HUD responsive while the scene tree is paused (Pause Menu / End Screen)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_connect_match_manager()


func _exit_tree() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null:
		if mm.timer_updated.is_connected(update_match_timer):
			mm.timer_updated.disconnect(update_match_timer)
		if mm.scoreboard_updated.is_connected(_on_scoreboard_updated):
			mm.scoreboard_updated.disconnect(_on_scoreboard_updated)
		if mm.has_signal("kill_recorded") and mm.kill_recorded.is_connected(_on_kill_recorded):
			mm.kill_recorded.disconnect(_on_kill_recorded)


func _is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func _get_local_player_name() -> String:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("get_local_player_name"):
		return String(mm.get_local_player_name())
	return "YOU"


func _unhandled_input(event: InputEvent) -> void:
	# Allow pressing Esc to close the Pause Menu while the scene tree is paused
	if _pause_panel != null and _pause_panel.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			resume_requested.emit()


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

	# Hold Tab to inspect live Scoreboard (disabled while paused or match ended)
	if _scoreboard_panel != null:
		var can_show_tab := not _pause_panel.visible and not _end_panel.visible
		var want_scoreboard := can_show_tab and Input.is_action_pressed("scoreboard")
		if _scoreboard_panel.visible != want_scoreboard:
			_scoreboard_panel.visible = want_scoreboard
			if want_scoreboard:
				_refresh_scoreboard_rows(_scoreboard_rows_box)

	# Hide crosshair during modal overlays or respawn countdown
	if _crosshair_root != null:
		_crosshair_root.visible = (
			not _pause_panel.visible
			and not _end_panel.visible
			and not _respawn_panel.visible
			and not _sniper_scoped
		)


func _connect_match_manager() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm == null:
		return
	_kill_limit = mm.KILL_LIMIT
	mm.timer_updated.connect(update_match_timer)
	mm.scoreboard_updated.connect(_on_scoreboard_updated)
	if mm.has_signal("kill_recorded"):
		mm.kill_recorded.connect(_on_kill_recorded)
	update_match_timer(mm.time_left)
	_on_scoreboard_updated()


func _on_kill_recorded(
	killer_name: String,
	victim_name: String,
	weapon_name: String,
	is_headshot: bool
) -> void:
	# In solo mode, player.gd already updates the kill feed directly.
	# In multiplayer, MatchManager broadcasts kills to every peer so everyone sees the live feed.
	if not _is_multiplayer():
		return
	var used_weapon: String = weapon_name if weapon_name != "" else "ELIMINATION"
	add_kill_feed_entry(killer_name, used_weapon, victim_name, is_headshot)
	if killer_name == _get_local_player_name() and killer_name != victim_name:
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

	# M24 sniper scope overlay (hidden until set_sniper_scope(true))
	_build_sniper_scope()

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

	# Top-center Match Bar (timer + kill limit progress)
	_build_match_bar()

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

	# Center-top toast notifications (pickups, kills) — positioned cleanly below Match Bar
	toast_label = Label.new()
	toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast_label.offset_top = 66
	toast_label.offset_bottom = 102
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 18)
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	ammo_box.offset_top = -128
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
	ammo_label.add_theme_color_override("font_color", AMMO_COLOR)
	ammo_box.add_child(ammo_label)

	var hint := Label.new()
	hint.text = "[1]AR15 [2]MP5 [3]1911 [4]RPG [7]M870 [8]M24 [9]PLASMA\n[G]Frag [Q]Flash [F]Smoke [R]Reload [Tab]Scores"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.65, 0.72, 0.8))
	ammo_box.add_child(hint)

	# Milestone 4B overlays (ordered back-to-front)
	_build_respawn_banner()
	_build_scoreboard_overlay()
	_build_pause_menu()
	_build_end_of_match_screen()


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

	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Menlo", "monospace"])

	_scope_label = Label.new()
	_scope_label.text = "4.0x // M24 OPTIC"
	_scope_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_scope_label.offset_left = -260
	_scope_label.offset_right = -28
	_scope_label.offset_top = -168
	_scope_label.offset_bottom = -144
	_scope_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scope_label.add_theme_font_override("font", mono)
	_scope_label.add_theme_font_size_override("font_size", 13)
	_scope_label.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0, 0.8))
	_scope_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_root.add_child(_scope_label)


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
	if _scope_root != null:
		_scope_root.visible = is_scoped
		if is_scoped:
			_scope_root.queue_redraw()


func _build_match_bar() -> void:
	var bar_panel := PanelContainer.new()
	bar_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bar_panel.offset_left = -165
	bar_panel.offset_right = 165
	bar_panel.offset_top = 10
	bar_panel.offset_bottom = 52
	bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.05, 0.08, 0.14, 0.84), Color(0.28, 0.48, 0.72, 0.85), 6, 12, 6)
	)
	add_child(bar_panel)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_panel.add_child(row)

	_match_timer_label = Label.new()
	_match_timer_label.text = "10:00"
	_match_timer_label.add_theme_font_size_override("font_size", 20)
	_match_timer_label.add_theme_color_override("font_color", Color(0.88, 0.95, 1.0))
	_match_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_match_timer_label)

	var divider := Label.new()
	divider.text = "|"
	divider.add_theme_font_size_override("font_size", 18)
	divider.add_theme_color_override("font_color", Color(0.35, 0.52, 0.72))
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(divider)

	_match_kills_label = Label.new()
	_match_kills_label.text = "KILLS: 0 / %d" % _kill_limit
	_match_kills_label.add_theme_font_size_override("font_size", 17)
	_match_kills_label.add_theme_color_override("font_color", Color(0.48, 0.86, 1.0))
	_match_kills_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_match_kills_label)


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
		_make_panel_style(Color(0.14, 0.04, 0.05, 0.90), Color(0.92, 0.22, 0.24, 0.95), 8, 22, 14)
	)
	add_child(_respawn_panel)

	_respawn_label = Label.new()
	_respawn_label.text = "ELIMINATED — RESPAWNING IN 3..."
	_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_respawn_label.add_theme_font_size_override("font_size", 22)
	_respawn_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.85))
	_respawn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_respawn_panel.add_child(_respawn_label)


func _build_scoreboard_overlay() -> void:
	_scoreboard_panel = PanelContainer.new()
	_scoreboard_panel.set_anchors_preset(Control.PRESET_CENTER)
	_scoreboard_panel.offset_left = -280
	_scoreboard_panel.offset_right = 280
	_scoreboard_panel.offset_top = -180
	_scoreboard_panel.offset_bottom = 180
	_scoreboard_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard_panel.visible = false
	_scoreboard_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.05, 0.08, 0.14, 0.90), Color(0.30, 0.52, 0.78, 0.90), 8, 20, 16)
	)
	add_child(_scoreboard_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard_panel.add_child(outer)

	var title := Label.new()
	title.text = "%s — LIVE SCOREBOARD" % MapRegistryScript.get_display_name(GameConfig.selected_map_id).to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.55, 0.86, 1.0))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(title)

	outer.add_child(_make_scoreboard_header())

	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(sep)

	_scoreboard_rows_box = VBoxContainer.new()
	_scoreboard_rows_box.add_theme_constant_override("separation", 4)
	_scoreboard_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_scoreboard_rows_box)


func _build_pause_menu() -> void:
	_pause_backdrop = ColorRect.new()
	_pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.color = Color(0.02, 0.04, 0.08, 0.65)
	_pause_backdrop.visible = false
	add_child(_pause_backdrop)

	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -190
	_pause_panel.offset_right = 190
	_pause_panel.offset_top = -125
	_pause_panel.offset_bottom = 125
	_pause_panel.visible = false
	_pause_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.05, 0.08, 0.14, 0.95), Color(0.32, 0.56, 0.82, 0.92), 10, 26, 22)
	)
	add_child(_pause_panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	_pause_panel.add_child(box)

	var title := Label.new()
	title.text = "MATCH PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.88, 0.95, 1.0))
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "%s  |  PRESS ESC TO RESUME" % MapRegistryScript.get_display_name(GameConfig.selected_map_id).to_upper()
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", Color(0.55, 0.70, 0.85))
	box.add_child(subtitle)

	var resume_btn := _make_tactical_button("RESUME", Color(0.14, 0.32, 0.48))
	resume_btn.pressed.connect(func(): resume_requested.emit())
	box.add_child(resume_btn)

	var menu_btn := _make_tactical_button("MAIN MENU", Color(0.28, 0.14, 0.16))
	menu_btn.pressed.connect(_on_main_menu_pressed)
	box.add_child(menu_btn)


func _build_end_of_match_screen() -> void:
	_end_backdrop = ColorRect.new()
	_end_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_backdrop.color = Color(0.02, 0.03, 0.07, 0.78)
	_end_backdrop.visible = false
	add_child(_end_backdrop)

	_end_panel = PanelContainer.new()
	_end_panel.set_anchors_preset(Control.PRESET_CENTER)
	_end_panel.offset_left = -300
	_end_panel.offset_right = 300
	_end_panel.offset_top = -230
	_end_panel.offset_bottom = 230
	_end_panel.visible = false
	_end_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.05, 0.08, 0.14, 0.96), Color(0.32, 0.56, 0.82, 0.95), 10, 26, 22)
	)
	add_child(_end_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_end_panel.add_child(box)

	_end_title_label = Label.new()
	_end_title_label.text = "VICTORY"
	_end_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title_label.add_theme_font_size_override("font_size", 38)
	box.add_child(_end_title_label)

	_end_winner_label = Label.new()
	_end_winner_label.text = "WINNER: YOU"
	_end_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_winner_label.add_theme_font_size_override("font_size", 16)
	_end_winner_label.add_theme_color_override("font_color", Color(0.78, 0.88, 0.98))
	box.add_child(_end_winner_label)

	box.add_child(_make_scoreboard_header())

	var sep := HSeparator.new()
	box.add_child(sep)

	_end_rows_box = VBoxContainer.new()
	_end_rows_box.add_theme_constant_override("separation", 4)
	_end_rows_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_end_rows_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	box.add_child(btn_row)

	_play_again_btn = _make_tactical_button("PLAY AGAIN", Color(0.12, 0.36, 0.44))
	_play_again_btn.custom_minimum_size = Vector2(200, 44)
	_play_again_btn.pressed.connect(_on_play_again_pressed)
	btn_row.add_child(_play_again_btn)

	var main_menu_btn := _make_tactical_button("MAIN MENU", Color(0.28, 0.14, 0.16))
	main_menu_btn.custom_minimum_size = Vector2(200, 44)
	main_menu_btn.pressed.connect(_on_main_menu_pressed)
	btn_row.add_child(main_menu_btn)


func _make_scoreboard_header() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	var header_color := Color(0.58, 0.72, 0.86)
	header.add_child(_make_col_label("RANK", 64, HORIZONTAL_ALIGNMENT_CENTER, header_color, 13))
	var name_lbl := _make_col_label("COMBATANT", 220, HORIZONTAL_ALIGNMENT_LEFT, header_color, 13)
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

	var local_name: String = _get_local_player_name()
	var limit: int = mini(rows.size(), END_SCREEN_MAX_ROWS)
	for i in range(limit):
		var entry: Dictionary = rows[i]
		var combatant_name := String(entry.get("name", "UNKNOWN"))
		var kills := int(entry.get("kills", 0))
		var deaths := int(entry.get("deaths", 0))
		var is_player: bool = combatant_name == local_name

		var row_panel := PanelContainer.new()
		row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := Color(0.10, 0.26, 0.40, 0.85) if is_player else Color(0.08, 0.12, 0.18, 0.55)
		var border := Color(0.35, 0.82, 1.0, 0.85) if is_player else Color(0.18, 0.26, 0.36, 0.35)
		row_panel.add_theme_stylebox_override("panel", _make_panel_style(bg, border, 4, 8, 5))

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		row_panel.add_child(row)

		var text_color := Color(0.55, 0.96, 1.0) if is_player else Color(0.88, 0.92, 0.98)
		row.add_child(_make_col_label("#%d" % (i + 1), 64, HORIZONTAL_ALIGNMENT_CENTER, text_color, 15))
		var name_lbl := _make_col_label(combatant_name, 220, HORIZONTAL_ALIGNMENT_LEFT, text_color, 15)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		row.add_child(_make_col_label(str(kills), 80, HORIZONTAL_ALIGNMENT_RIGHT, text_color, 15))
		row.add_child(_make_col_label(str(deaths), 80, HORIZONTAL_ALIGNMENT_RIGHT, text_color, 15))

		target_box.add_child(row_panel)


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
	btn.add_theme_font_size_override("font_size", 16)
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
	return btn


func _on_scoreboard_updated() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null:
		update_match_progress(mm.get_player_kills(), mm.KILL_LIMIT)
	if _scoreboard_panel != null and _scoreboard_panel.visible:
		_refresh_scoreboard_rows(_scoreboard_rows_box)


func _on_play_again_pressed() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("stop_match"):
		mm.stop_match()
	get_tree().paused = false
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
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func update_match_timer(time_left: float) -> void:
	if _match_timer_label == null:
		return
	var clamped: int = int(ceil(maxf(0.0, time_left)))
	var mins: int = clamped / 60
	var secs: int = clamped % 60
	_match_timer_label.text = "%02d:%02d" % [mins, secs]
	var urgent := time_left <= 60.0
	_match_timer_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.42, 0.32) if urgent else Color(0.88, 0.95, 1.0)
	)


func update_match_progress(kills: int, kill_limit: int) -> void:
	_kill_limit = kill_limit
	if _match_kills_label != null:
		_match_kills_label.text = "KILLS: %d / %d" % [kills, kill_limit]


func show_respawn_banner(killer_name: String, seconds_left: float) -> void:
	if _respawn_panel == null or _respawn_label == null:
		return
	var countdown: int = maxi(1, int(ceil(seconds_left)))
	_respawn_label.text = "ELIMINATED BY %s — RESPAWNING IN %d..." % [killer_name, countdown]
	_respawn_panel.visible = true


func hide_respawn_banner() -> void:
	if _respawn_panel != null:
		_respawn_panel.visible = false


func show_pause_menu(visible_flag: bool) -> void:
	if _pause_panel == null or _pause_backdrop == null:
		return
	_pause_backdrop.visible = visible_flag
	_pause_panel.visible = visible_flag
	if visible_flag and _scoreboard_panel != null:
		_scoreboard_panel.visible = false


func show_end_of_match(winner_name: String, player_won: bool, scoreboard: Array[Dictionary]) -> void:
	if _end_panel == null or _end_backdrop == null:
		return
	show_pause_menu(false)
	hide_respawn_banner()
	if _scoreboard_panel != null:
		_scoreboard_panel.visible = false

	_end_title_label.text = "VICTORY" if player_won else "DEFEAT"
	_end_title_label.add_theme_color_override(
		"font_color",
		Color(0.25, 0.95, 0.78) if player_won else Color(1.0, 0.24, 0.28)
	)
	_end_winner_label.text = "MATCH WINNER: %s" % winner_name
	_refresh_scoreboard_rows(_end_rows_box, scoreboard)
	if _play_again_btn != null:
		_play_again_btn.visible = not _is_multiplayer()

	_end_backdrop.visible = true
	_end_panel.visible = true


func update_vitals(hp: float, armor: float) -> void:
	hp_bar.value = hp
	armor_bar.value = armor
	hp_label.text = "HP: %d" % int(ceil(hp))
	armor_label.text = "VEST ARMOR: %d" % int(ceil(armor))


func update_weapon(weapon_name: String, mag: int, reserve: int, is_reloading: bool) -> void:
	weapon_label.text = weapon_name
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
		ammo_label.text = "%d / %d" % [mag, reserve]


func update_score() -> void:
	var map_title: String = MapRegistryScript.get_display_name(GameConfig.selected_map_id).to_upper()
	score_label.text = "%s  |  %s (%s)  |  KILLS: %d" % [
		map_title,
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
