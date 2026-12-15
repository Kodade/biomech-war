extends SceneTree
## Headless regression test for the Start Menu layout and the 4 arena maps (v0.2.3 Wave 3C).
##
## Run from the project root:
##   godot --headless --path . -s res://tests/test_menu_and_arenas.gd
##
## Proves that:
##   - at the 1280x720 design resolution the Start Menu's DEPLOY and SETTINGS buttons sit
##     fully inside the viewport in Free-For-All, Team Deathmatch AND Co-op (TDM adds the
##     team + friendly-fire rows, Co-op adds a hint line — neither may push the footer off
##     screen);
##   - the menu opens with keyboard/controller focus already on Quick Play or Deploy;
##   - every arena in the map catalog (Sector 7 Ruins, Bio-Vault, Deadlock Bridge,
##     Foundry 09) loads, enters the tree, and reports >= 8 distinct player spawn points
##     with no duplicates (two operators must never spawn inside each other).
##
## The menu auto-saves user://profile.cfg, so this test backs the file up first and puts
## it back afterwards — running it never changes your saved operator profile.
## Exits with code 0 on success, 1 on any failure.

const MapRegistryScript := preload("res://scripts/map_registry.gd")

const VIEW_SIZE := Vector2i(1280, 720)
const MODE_IDS: Array[String] = ["ffa", "tdm", "coop"]
## Every arena the brief names, by its catalog id. Checked against MapRegistry so a new map
## (or a renamed one) is noticed here.
const EXPECTED_MAP_IDS: Array[String] = ["sector7_ruins", "bio_vault", "deadlock_bridge", "foundry_09"]
const MIN_SPAWNS: int = 8
## Two spawn points closer than this (metres, horizontal) count as overlapping: a player
## capsule is 0.8 m wide, so anything under ~1 m would put two operators inside each other.
const MIN_SPAWN_SEPARATION: float = 1.0
const PROFILE_PATH: String = "user://profile.cfg"

var _failures: int = 0
var _checks: int = 0
var _profile_backup: PackedByteArray = PackedByteArray()
var _profile_existed: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  PASS  ", label)
	else:
		_failures += 1
		print("  FAIL  ", label)


func _wait_frames(frames: int) -> void:
	for i in range(frames):
		await process_frame


func _backup_profile() -> void:
	_profile_existed = FileAccess.file_exists(PROFILE_PATH)
	if _profile_existed:
		_profile_backup = FileAccess.get_file_as_bytes(PROFILE_PATH)


func _restore_profile() -> void:
	if _profile_existed:
		var f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_buffer(_profile_backup)
			f.close()
	elif FileAccess.file_exists(PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE_PATH))


## True when `ctrl` is drawn on screen and its whole rectangle fits inside `bounds`.
func _fits(ctrl: Control, bounds: Rect2) -> bool:
	if ctrl == null or not ctrl.is_visible_in_tree():
		return false
	var r: Rect2 = ctrl.get_global_rect()
	return r.size.x > 0.0 and r.size.y > 0.0 and bounds.encloses(r)


func _run() -> void:
	_backup_profile()
	root.size = VIEW_SIZE
	var gc: Node = root.get_node("GameConfig")
	var original_mode: String = str(gc.get("game_mode"))

	_test_graphics_defaults()
	await _test_menu(gc)
	await _test_bodycam_hud(gc)
	gc.set("game_mode", original_mode)
	await _test_arenas()

	_restore_profile()
	print("\n%d checks, %d failures" % [_checks, _failures])
	print("RESULT: ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


# ---------------------------------------------------------------------------
# Start Menu
# ---------------------------------------------------------------------------

func _test_graphics_defaults() -> void:
	var graphics := preload("res://scripts/graphics_settings.gd").new()
	graphics.set_new_profile_defaults(false, 2.0)
	_check(graphics.scale_percent == 100 and graphics.msaa == Viewport.MSAA_4X,
			"high-density non-Mac desktops retain Quality")
	graphics.set_new_profile_defaults(true, 1.0)
	_check(graphics.scale_percent == 100 and graphics.msaa == Viewport.MSAA_4X,
			"standard-density Macs retain Quality")
	graphics.set_new_profile_defaults(true, 2.0)
	_check(graphics.scale_percent == 40 and graphics.msaa == Viewport.MSAA_2X
			and graphics.preset_index() == -1, "new Retina profiles use 40% and 2x MSAA")

	var cfg := ConfigFile.new()
	graphics.read_config(cfg)
	_check(graphics.scale_percent == 100 and graphics.msaa == Viewport.MSAA_4X
			and not graphics.show_fps, "legacy profile keeps the native graphics defaults")
	cfg.set_value("graphics", "scale_percent", -3)
	cfg.set_value("graphics", "msaa", 213)
	cfg.set_value("graphics", "show_fps", "invalid")
	graphics.read_config(cfg)
	_check(graphics.scale_percent == graphics.MIN_SCALE and graphics.msaa == Viewport.MSAA_4X
			and not graphics.show_fps, "corrupt graphics settings fall back safely")
	cfg.set_value("graphics", "scale_percent", 200)
	graphics.read_config(cfg)
	_check(graphics.scale_percent == 100, "render scale cannot exceed native")


func _test_menu(gc: Node) -> void:
	print("\n[Menu] Start Menu at %dx%d" % [VIEW_SIZE.x, VIEW_SIZE.y])
	var menu: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _wait_frames(4)

	var bounds: Rect2 = menu.get_viewport().get_visible_rect()
	print("        viewport visible rect = %s" % bounds)
	_check(bounds.size.is_equal_approx(Vector2(VIEW_SIZE)), "viewport is %dx%d" % [VIEW_SIZE.x, VIEW_SIZE.y])

	var badge := menu.find_child("VersionBadge", true, false) as Label
	_check(_fits(badge, bounds) and badge.text == "v" + gc.APP_VERSION, "visible badge matches release version")
	var deploy: Button = menu.get("_deploy_btn")
	var settings: Button = menu.get("_settings_btn")
	_check(deploy != null and settings != null, "menu built DEPLOY and SETTINGS buttons")
	if deploy == null or settings == null:
		menu.queue_free()
		return

	var quick_play: Button = menu.get("_quick_play_btn")
	var focus_owner: Control = menu.get_viewport().gui_get_focus_owner()
	_check(focus_owner == deploy or (quick_play != null and focus_owner == quick_play),
			"initial keyboard/controller focus is on QUICK PLAY or DEPLOY (got %s)" %
			(focus_owner.name if focus_owner != null else "nothing"))
	_check(deploy.focus_mode == Control.FOCUS_ALL and settings.focus_mode == Control.FOCUS_ALL,
			"DEPLOY and SETTINGS accept keyboard/controller focus")

	var gallery = menu.get("_gallery")
	var selector: OptionButton = menu.get("_map_btn")
	var original_arena := selector.selected
	for i in MapRegistryScript.MAPS.size():
		var entry: Dictionary = MapRegistryScript.MAPS[i]
		var card: Button = gallery.get_node(entry.id)
		card.pressed.emit()
		await _wait_frames(2)
		_check(_fits(card, bounds) and selector.selected == i and gc.selected_map_id == entry.id
				and gallery._arena.texture == gallery.BACKDROPS[entry.id]
				and menu.get("_subtitle_label").text == entry.name.to_upper(), "gallery selects %s" % entry.id)
		_check(not card.get_global_rect().intersects(menu.get("_kit_label").get_global_rect()),
				"thumbnail clears operator summary")
	selector.disabled = true
	gallery.refresh(selector)
	var first: Button = gallery.get_node(MapRegistryScript.MAPS[0].id)
	first.pressed.emit()
	_check(first.disabled and selector.selected == MapRegistryScript.MAPS.size() - 1,
			"host-controlled arena also locks thumbnail shortcuts")
	selector.disabled = false
	selector.select(original_arena)
	selector.item_selected.emit(original_arena)

	menu.call("_on_quick_multiplayer_pressed")
	await _wait_frames(3)
	var online: Control = menu.get("_online")
	var code: LineEdit = menu.get("_room_code_edit")
	_check(_fits(online, bounds) and code.has_focus() and not deploy.is_visible_in_tree(),
			"Multiplayer focuses room code entry and hides solo deployment")
	_check(_fits(menu.get("_public_room_check"), menu.get("_mp_scroll").get_global_rect()),
			"online setup fits through the public listing option")
	code.text = "no"
	menu.call("_on_join_code_pressed")
	_check(menu.get("_status_label").text.contains("S7-") and menu.get("_setup_box").visible,
			"invalid code gives a local correction")
	# Cancel before the first network tick. No directory or router is involved.
	menu.get("_ip_edit").text = "127.0.0.1"
	menu.call("_on_join_pressed")
	var leave: Button = menu.get("_leave_btn")
	_check(leave.has_focus() and leave.text == "CANCEL JOIN" and not menu.get("_lobby_box").visible,
			"pending join offers cancellation without showing a confirmed roster")
	leave.pressed.emit()
	_check(menu.get("_ip_edit").has_focus() and menu.get("_status_label").text.contains("cancelled"),
			"cancellation restores direct IP retry focus")
	# A local peer exercises real lobby state without advertising a room.
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	var err := peer.create_server(0)
	_check(err == OK, "loopback lobby")
	if err == OK:
		var network := root.get_node("NetworkManager")
		root.multiplayer.multiplayer_peer = peer
		network.players = {1: {"name": "OPERATOR", "team": "resistance"}}
		gc.active_room_code = "S7-0000"
		menu.call("_refresh_lobby")
		await _wait_frames(4)
		_check(_fits(menu.get("_start_btn"), online.get_global_rect())
				and _fits(menu.get("_leave_btn"), online.get_global_rect())
				and menu.get("_start_btn").has_focus(), "lobby keeps both actions visible with focus on Start")
		gc.active_room_code = ""  # Map changes should never send a heartbeat.
		menu.get("_edit_lobby_btn").pressed.emit()
		_check(selector.has_focus() and not deploy.visible, "host edits the map without a solo deploy action")
		selector.select(1)
		selector.item_selected.emit(1)
		menu.get("_back_to_lobby_btn").pressed.emit()
		_check(online.visible and gc.selected_map_id == MapRegistryScript.MAPS[1].id,
				"returning from map settings keeps the new arena")
		# Simulate a second menu after results, with stale local profile values.
		network.game_mode = "tdm"
		network.players[1].team = "biomech"
		network.players[22] = {"name": "ALLY", "team": "resistance"}
		gc.game_mode = "ffa"
		gc.player_team = "resistance"
		var restored: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		root.add_child(restored)
		await _wait_frames(3)
		_check(restored.get("_online").visible and restored.get("_roster_list").get_child_count() == 2
				and restored.get("_team_btn").selected == 1 and restored.get("_mode_btn").selected == 1
				and restored.get("_map_btn").selected == 1 and restored.get("_start_btn").has_focus(),
				"recreated menu restores lobby roster, team, mode, map and Start focus")
		restored.free()
		menu.call("_on_quick_customize_pressed")
		menu.call("_on_deploy_pressed")
		await _wait_frames(2)
		_check(network.is_multiplayer_active() and _fits(menu.get("_solo_notice"), bounds)
				and deploy.is_visible_in_tree(), "first solo press warns without leaving or hiding Deploy")
		menu.call("_on_quick_multiplayer_pressed")
		menu.call("_on_leave_pressed")
		await _wait_frames(2)
		_check(not network.is_multiplayer_active() and menu.get("_host_btn").has_focus()
				and not menu.get("_solo_notice").visible, "leave returns focus to Host and clears confirmation")
	menu.call("_on_quick_customize_pressed")
	await _wait_frames(3)
	_check(menu.get("_gender_btn").has_focus() and not online.visible, "Customize restores setup focus")

	for i in range(MODE_IDS.size()):
		var mode: String = MODE_IDS[i]
		menu.call("_on_mode_selected", i)
		await _wait_frames(4)
		_check(str(gc.get("game_mode")) == mode, "[%s] mode selected" % mode)
		print("        [%s] deploy=%s settings=%s" % [mode, deploy.get_global_rect(), settings.get_global_rect()])
		_check(_fits(deploy, bounds), "[%s] DEPLOY fits inside the viewport" % mode)
		_check(_fits(menu.get("_difficulty_btn"), menu.get("_menu_scroll").get_global_rect()),
				"[%s] last selector visible without scrolling" % mode)
		_check(_fits(settings, bounds), "[%s] SETTINGS fits inside the viewport" % mode)
		# Changing mode must not steal focus from (or strand focus outside) the menu.
		var owner_now: Control = menu.get_viewport().gui_get_focus_owner()
		_check(owner_now != null and menu.is_ancestor_of(owner_now), "[%s] focus still inside the menu" % mode)

	menu.call("_open_settings")
	await _wait_frames(2)
	var toggle: CheckBox = menu.get("_bodycam_check")
	_check(_fits(toggle, bounds), "Bodycam Filter fits inside Settings")
	_check(toggle.get_theme_icon("checked") != toggle.get_theme_icon("unchecked"), "distinct checkbox states")
	var previous: bool = gc.get("bodycam_filter")
	toggle.button_pressed = not previous
	_check(gc.get("bodycam_filter") != previous, "Settings updates the filter preference")
	toggle.button_pressed = previous

	var graphics = gc.get("graphics")
	var panel = menu.find_child("GraphicsPanel", true, false)
	_check(_fits(panel, bounds), "graphics controls and preview fit in Settings")
	panel.shake.value = 35
	_check(_fits(panel.shake, bounds) and is_equal_approx(gc.camera_shake_scale, 0.35),
			"camera shake changes immediately in Settings")
	for i in 3:
		panel.preset.item_selected.emit(i)
		_check(graphics.preset_index() == i and graphics.scale_percent == [50, 67, 100][i]
				and graphics.msaa == [1, 1, 2][i], "preset %d sets scale and MSAA" % i)
	root.size = Vector2i(1920, 1200)
	await _wait_frames(2)
	_check(panel._resolution.text.contains("HUD  1920 × 1080"), "resize counts backing pixels once and excludes bars")
	root.size = VIEW_SIZE
	await _wait_frames(2)
	panel.samples.item_selected.emit(0)
	panel.fps.button_pressed = true
	panel.scale_slider.value = 58
	_check(graphics.preset_index() == -1 and panel.preset.text == "Custom", "manual settings show Custom")
	# Close immediately, before the scale debounce timer can run.
	menu.call("_close_settings")
	graphics.select_preset(2)
	graphics.show_fps = false
	gc.camera_shake_scale = 1.0
	root.get_node("ProfileManager").call("load_profile")
	_check(is_equal_approx(gc.camera_shake_scale, 0.35), "camera shake survives profile reload")
	_check(graphics.scale_percent == 58 and graphics.msaa == 0 and graphics.show_fps,
			"custom scale, MSAA and FPS survive a profile reload")
	menu.queue_free()
	current_scene = null
	await _wait_frames(2)


func _test_bodycam_hud(gc: Node) -> void:
	var previous: bool = gc.get("bodycam_filter")
	var old_map: String = gc.get("selected_map_id")
	var old_gender: String = gc.get("character_gender")
	var old_skin: String = gc.get("character_skin")
	# Longest map and operator names stress the space beside the centered bars.
	gc.set("selected_map_id", "bio_vault")
	gc.set("character_gender", "Woman")
	gc.set("character_skin", "Biomech Infiltrator")
	for mode in MODE_IDS:
		gc.set("game_mode", mode)
		var hud: CanvasLayer = load("res://scripts/hud.gd").new()
		root.add_child(hud)
		await _wait_frames(2)
		var badge: Label = hud.get("score_label")
		var bar: Control = hud.get({"ffa": "_ffa_match_bar", "tdm": "_tdm_match_bar", "coop": "_coop_wave_bar"}[mode])
		_check(bar.visible and badge.get_global_rect().end.x < bar.get_global_rect().position.x,
				"[%s] map badge clears the match bar" % mode)
		var effect: ColorRect = hud.get("_filter")
		var clock: Label = hud.get("_rec_clock")
		_check(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "filter ignores pointer input")
		for enabled in [false, true]:
			hud.call("_set_bodycam", enabled)
			_check(effect.visible == enabled and clock.visible == enabled, "filter and OSD toggle together")
		hud.call("update_vitals", 24.2, 72.5)
		var hp: Label = hud.get("hp_label")
		var low := hp.get_theme_color("font_color")
		_check(hp.text == "25" and hud.get("armor_label").text == "73", "rounded vitals")
		hud.call("update_vitals", 100, 0)
		_check(low != hp.get_theme_color("font_color"), "critical HP tint clears on recovery")
		hud.call("update_weapon", "TEST", 10, 40, false)
		var reserve: Label = hud.get("_reserve_label")
		_check(reserve.is_visible_in_tree() and reserve.text == "/ 40", "separate reserve count")
		hud.call("update_weapon", "TEST", 10, 40, true)
		_check(not reserve.visible, "reload hides stale reserve count")
		hud.call("update_weapon", "PHASE-40 PLASMA", 70, 0, false)
		_check(not reserve.visible and hud.get("ammo_label").text == "HEAT: 70%", "heat readout")
		var legend: Label = hud.get("_controls_hint_label")
		_check(not legend.is_visible_in_tree(), "controls stay off the playfield")
		hud.call("show_pause_menu", true)
		await _wait_frames(2)
		var panel = hud.find_child("GraphicsPanel", true, false)
		_check(_fits(hud.get("_pause_panel"), root.get_visible_rect()), "pause controls fit in %s" % mode)
		_check(_fits(legend, root.get_visible_rect()) and not hud.get("_ammo_panel").visible
				and not legend.get_global_rect().intersects(hud.get("_pause_panel").get_global_rect()),
				"control legend clears pause settings and readouts are hidden")
		_check(panel.scale_slider.value == 58 and panel.fps.button_pressed, "pause reflects settings from menu")
		paused = true
		_check(panel.shake.value == 35 and _fits(panel.shake, root.get_visible_rect())
				and panel.samples.get_node(panel.samples.focus_neighbor_bottom) == panel.shake,
				"pause shows saved shake in the controller focus path")
		panel.shake.value = 0
		_check(gc.get_camera_shake_scale() == 0 and panel._shake_value.text == "Off",
				"camera shake can be disabled while paused")
		panel.shake.value = 35
		panel.scale_slider.value = 62
		panel.fps.button_pressed = false
		await _wait_frames(2)
		_check(gc.get("graphics").scale_percent == 62 and not hud.get("_fps_label").visible,
				"graphics update during solo pause")
		panel.fps.button_pressed = true
		panel.scale_slider.value = 58
		hud.call("show_pause_menu", false)
		paused = false
		await _wait_frames(2)
		_check(_fits(hud.get("_ammo_panel"), root.get_visible_rect())
				and _fits(hud.get("_vitals_panel"), root.get_visible_rect()), "readouts return on resume")
		_check(_fits(hud.get("_fps_label"), root.get_visible_rect()), "FPS visible in match")
		hud.queue_free()
		await _wait_frames(2)
	gc.set("bodycam_filter", previous)
	gc.set("selected_map_id", old_map)
	gc.set("character_gender", old_gender)
	gc.set("character_skin", old_skin)


# ---------------------------------------------------------------------------
# Arenas
# ---------------------------------------------------------------------------

func _test_arenas() -> void:
	print("\n[Arenas] Every catalog arena loads with >= %d distinct spawns" % MIN_SPAWNS)
	var ids: Array[String] = MapRegistryScript.get_all_ids()
	for want in EXPECTED_MAP_IDS:
		_check(ids.has(want), "map catalog lists %s" % want)

	for map_id in EXPECTED_MAP_IDS:
		var path: String = MapRegistryScript.get_scene_path(map_id)
		var packed: PackedScene = load(path) as PackedScene
		_check(packed != null, "%s: scene %s loads" % [map_id, path])
		if packed == null:
			continue
		var arena: Node = packed.instantiate()
		_check(arena != null and arena.has_method("get_player_spawn_points"),
				"%s: instantiates and exposes get_player_spawn_points()" % map_id)
		if arena == null:
			continue
		root.add_child(arena)
		current_scene = arena
		await _wait_frames(3)
		_check(arena.is_inside_tree(), "%s: enters the scene tree" % map_id)

		var points: Array = arena.call("get_player_spawn_points") if arena.has_method("get_player_spawn_points") else []
		_check(points.size() >= MIN_SPAWNS, "%s: %d spawn points (>= %d)" % [map_id, points.size(), MIN_SPAWNS])

		var overlaps: Array[String] = []
		for a in range(points.size()):
			for b in range(a + 1, points.size()):
				var pa: Vector3 = points[a]
				var pb: Vector3 = points[b]
				if Vector2(pa.x - pb.x, pa.z - pb.z).length() < MIN_SPAWN_SEPARATION:
					overlaps.append("%s~%s" % [pa, pb])
		_check(overlaps.is_empty(), "%s: no duplicate/overlapping spawns %s" % [map_id, "" if overlaps.is_empty() else str(overlaps)])

		if map_id == "bio_vault":
			_check_server_lab(arena)
			_check_vault_rooms(arena)
		if map_id == "deadlock_bridge":
			_check_bridge(arena)
		if map_id == "sector7_ruins":
			_check_ruins(arena)
		if map_id == "foundry_09":
			_check_foundry(arena)
		arena.queue_free()
		current_scene = null
		await _wait_frames(3)


func _check_bridge(arena: Node) -> void:
	var trucks := [Vector3(-3.5, 0.75, 0), Vector3(3.5, 0.75, 0)]
	var cars := [Vector3(-2.5, 0.55, 13), Vector3(2.5, 0.55, -13),
		Vector3(0, 0.55, 31.5), Vector3(0, 0.55, -31.5)]
	var ramps := [Vector3(-12.5, 0, 30), Vector3(-12.5, 0, -30),
		Vector3(12.5, 0, 30), Vector3(12.5, 0, -30)]
	var count := 0
	for body in arena.find_children("*", "StaticBody3D", true, false):
		for col in body.get_children():
			if not col is CollisionShape3D or col.disabled or not col.shape is BoxShape3D:
				continue
			count += 1
			var size: Vector3 = col.shape.size
			if size == Vector3(2.6, 1.5, 7):
				trucks.erase(col.global_position)
			elif size == Vector3(2, 0.9, 4.4):
				cars.erase(col.global_position)
			elif size.x == 5 and size.y == 0.5:
				var top: Vector3 = col.global_transform * Vector3(0, size.y / 2, -size.z / 2)
				for target: Vector3 in ramps.duplicate():
					if top.distance_to(target) < 0.001:
						ramps.erase(target)
	_check(count == 69 and trucks.is_empty() and cars.is_empty() and ramps.is_empty(),
		"Deadlock retains 69 solids, both trucks, four cars and four ramp landings")
	_check(arena.call("get_player_spawn_points").size() == 10 and arena.call("_get_bot_spawns").size() == 5
		and arena.call("_get_pickup_defs").size() == 6, "Deadlock retains spawns, patrols and pickups")

	# The server omits every cosmetic section. Instantiate them separately so
	# CI still catches broken constructors, empty batches and extra collision.
	var headless := DisplayServer.get_name() == "headless"
	for key in ["Harbor", "Span", "Catwalks", "Convoy"]:
		var section := arena.get_node_or_null(key)
		if headless:
			_check(section == null, "Headless Deadlock skips %s" % key)
			section = load("res://scripts/bridge/%s.gd" % key.to_lower()).new()
			root.add_child(section)
			if key == "Convoy":
				section.call("truck", Transform3D.IDENTITY, null)
				section.call("car", Transform3D.IDENTITY)
			else:
				section.call("build")
			if key == "Catwalks":
				section.call("ramp", Transform3D.IDENTITY, 12.0)
		_check(section != null and not section.find_children("*", "MultiMeshInstance3D", true, false).is_empty()
			and section.find_children("*", "CollisionObject3D", true, false).is_empty(),
			"Deadlock %s adds batched visuals without collision" % key)
		if headless:
			section.free()


func _check_ruins(arena: Node) -> void:
	var ramps := [Vector3(-21.5, 2, 0), Vector3(21.5, 2, 0)]
	var deck := false
	var count := 0
	for body in arena.find_children("*", "StaticBody3D", true, false):
		for col in body.get_children():
			if not col is CollisionShape3D or col.disabled:
				continue
			count += 1
			if not col.shape is BoxShape3D:
				continue
			if col.shape.size == Vector3(9, 0.6, 5.5):
				ramps.erase(col.global_position)
			if col.shape.size == Vector3(36, 0.8, 7.5) and col.global_position == Vector3(0, 4, 0):
				deck = true
	_check(count == 54 and deck and ramps.is_empty(), "Sector 7 retains both ramps, deck and 54 solids")
	_check(arena.call("get_player_spawn_points").size() == 10 and arena.call("_get_bot_spawns").size() == 5
		and arena.call("_get_pickup_defs").size() == 6, "Sector 7 retains spawns, patrols and pickups")

	# Servers skip scenery. Exercise each builder separately in CI as well.
	for key in ["Skyline", "Depot", "Yard", "Overpass", "Salvage"]:
		var section := arena.get_node_or_null(key)
		if DisplayServer.get_name() == "headless":
			_check(section == null, "Headless Sector 7 skips %s" % key)
			section = load("res://scripts/ruins/%s.gd" % key.to_lower()).new()
			root.add_child(section)
			if key == "Salvage":
				section.call("wreck", Transform3D.IDENTITY, null, 0)
				section.call("horizon", null)
			else:
				section.call("build")
		_check(section != null and not section.find_children("*", "MultiMeshInstance3D", true, false).is_empty()
			and section.find_children("*", "CollisionObject3D", true, false).is_empty(),
			"Sector 7 %s adds batched visuals without collision" % key)
		if DisplayServer.get_name() == "headless":
			section.free()


# Independent coordinates catch accidental movement of an existing cover volume.
func _check_server_lab(arena: Node) -> void:
	var expected := [
		Vector3(-12, 1.2, 13.5), Vector3(12, 1.2, 13.5),
		Vector3(-12, 1.2, 18.5), Vector3(12, 1.2, 18.5),
		Vector3(-4.5, 1.2, 16), Vector3(4.5, 1.2, 16),
	]
	var count := 0
	for body in arena.get_children():
		if not body is StaticBody3D or body.position.z < 9.3:
			continue
		for child in body.get_children():
			if child is CollisionShape3D and child.shape is BoxShape3D:
				if child.shape.size == Vector3(4, 2.4, 1):
					count += 1
					if not child.disabled and child.global_basis.is_equal_approx(Basis.IDENTITY):
						expected.erase(child.global_position)
	_check(count == 6 and expected.is_empty(), "Bio-Vault retains all six solid server banks")
	if DisplayServer.get_name() == "headless":
		_check(not arena.has_node("NorthServerLab"), "headless arena skips room rendering")
	var atlas := load("res://assets/textures/server_lab_bounce.png") as Texture2D
	_check(atlas != null and atlas.get_size() == Vector2(72, 120), "four 72 x 30 bounce slices load")


func _check_vault_rooms(arena: Node) -> void:
	var tubes := [Vector3(-12, 1.85, -13), Vector3(-12, 1.85, -19),
		Vector3(12, 1.85, -13), Vector3(12, 1.85, -19),
		Vector3(-5, 1.85, -16), Vector3(5, 1.85, -16)]
	var crates := [Vector3(-14, 0.6, 5), Vector3(14, 0.6, -5),
		Vector3(-14, 0.6, -5), Vector3(14, 0.6, 5)]
	var count := 0
	for body in arena.get_children():
		if not body is StaticBody3D:
			continue
		for col in body.get_children():
			if not col is CollisionShape3D or col.disabled:
				continue
			count += 1
			if body.get_meta("audio_surface", "") != "metal":
				continue
			if col.shape is CylinderShape3D and is_equal_approx(col.shape.radius, 0.85) and is_equal_approx(col.shape.height, 3.7):
				tubes.erase(col.global_position)
			if col.shape is BoxShape3D and col.shape.size == Vector3(1.2, 1.2, 1.2):
				crates.erase(col.global_position)
	_check(count == 64 and tubes.is_empty() and crates.is_empty(), "Bio-Vault keeps all tubes and supply crates")
	_check(arena.has_method("_physics_process"), "Bio-Vault still checks for fallen players")
	var atlas := load("res://assets/textures/vault_bounce.png") as Texture2D
	_check(atlas != null and atlas.get_size() == Vector2(96, 384), "four 96 x 96 vault bounce slices load")
	if DisplayServer.get_name() != "headless":
		return
	for key in ["Containment", "CryoLab", "TransferHall", "WestRun", "EastRun"]:
		_check(not arena.has_node(key), "%s skips headless rendering" % key)
	# CI otherwise never runs the procedural visual builders. Build isolated rooms
	# and check they don't introduce any extra collision volumes on a client.
	for key in ["containment", "cryo", "hall", "service", "service_west"]:
		var source: String = "service" if key == "service_west" else key
		var room: Node3D = load("res://scripts/vault/%s.gd" % source).new()
		if key == "service_west":
			room.set("side", -1)
		root.add_child(room)
		room.call("build")
		_check(room.find_children("*", "CollisionObject3D", true, false).is_empty(), "%s is visual only" % key)
		_check(not room.find_children("*", "MultiMeshInstance3D", true, false).is_empty(), "%s batches load" % key)
		room.free()


func _check_foundry(arena: Node) -> void:
	var vats := [Vector3(-21, 0.8, 0), Vector3(21, 0.8, 0)]
	var ramps := 0
	var count := 0
	for body in arena.get_children():
		if not body is StaticBody3D:
			continue
		for col in body.get_children():
			if not col is CollisionShape3D or col.disabled:
				continue
			count += 1
			if col.shape is CylinderShape3D and is_equal_approx(col.shape.radius, 2.4) and is_equal_approx(col.shape.height, 1.6):
				vats.erase(col.global_position)
			if col.shape is BoxShape3D and col.shape.size.x == 3.5 and col.shape.size.y == 0.5:
				if is_equal_approx(col.global_basis.y.y, cos(deg_to_rad(24.0))):
					ramps += 1
	_check(count == 64 and vats.is_empty() and ramps == 4, "Foundry keeps both vats and all four ramps")

	# Exercise the decorative builders even on the headless CI renderer.
	for key in ["Mill", "Galleries", "Machinery", "Casting"]:
		var section: Node3D = arena.get_node_or_null(key)
		var headless := DisplayServer.get_name() == "headless"
		if headless:
			_check(section == null, "Foundry skips %s on a server" % key)
			section = load("res://scripts/foundry/%s.gd" % key.to_lower()).new()
			root.add_child(section)
			section.call("build")
		_check(section != null, "Foundry builds %s" % key)
		if section == null:
			continue
		_check(section.find_children("*", "CollisionObject3D", true, false).is_empty(), "%s adds no collision" % key)
		if key == "Casting":
			_check(section.has_node("StreamWest") and not section.has_node("StreamEast"), "Only the west ladle pours")
			for bath in ["BathWest", "BathEast"]:
				var pool := section.get_node_or_null(bath) as MeshInstance3D
				_check(pool != null and pool.position.y > 1.6, "%s clears the solid vat" % bath)
		if key == "Machinery":
			var carriers: Array = section.get("_carriers")
			_check(carriers.size() == 8, "Both conveyors have four carriers")
			if carriers.size() == 8:
				var z_west: float = carriers[1].position.z
				var z_east: float = carriers[5].position.z
				section.call("_process", 0.5)
				_check(is_equal_approx(carriers[1].position.z, z_west + 0.6), "West conveyor runs north")
				_check(is_equal_approx(carriers[5].position.z, z_east - 0.6), "East conveyor runs south")
		if headless:
			section.free()
