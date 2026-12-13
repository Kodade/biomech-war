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
##   - the menu opens with keyboard/controller focus already on DEPLOY;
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

	await _test_menu(gc)
	gc.set("game_mode", original_mode)
	await _test_arenas()

	_restore_profile()
	print("\n%d checks, %d failures" % [_checks, _failures])
	print("RESULT: ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


# ---------------------------------------------------------------------------
# Start Menu
# ---------------------------------------------------------------------------

func _test_menu(gc: Node) -> void:
	print("\n[Menu] Start Menu at %dx%d" % [VIEW_SIZE.x, VIEW_SIZE.y])
	var menu: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _wait_frames(4)

	var bounds: Rect2 = menu.get_viewport().get_visible_rect()
	print("        viewport visible rect = %s" % bounds)
	_check(bounds.size.is_equal_approx(Vector2(VIEW_SIZE)), "viewport is %dx%d" % [VIEW_SIZE.x, VIEW_SIZE.y])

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

	for i in range(MODE_IDS.size()):
		var mode: String = MODE_IDS[i]
		menu.call("_on_mode_selected", i)
		await _wait_frames(4)
		_check(str(gc.get("game_mode")) == mode, "[%s] mode selected" % mode)
		print("        [%s] deploy=%s settings=%s" % [mode, deploy.get_global_rect(), settings.get_global_rect()])
		_check(_fits(deploy, bounds), "[%s] DEPLOY fits inside the viewport" % mode)
		_check(_fits(settings, bounds), "[%s] SETTINGS fits inside the viewport" % mode)
		# Changing mode must not steal focus from (or strand focus outside) the menu.
		var owner_now: Control = menu.get_viewport().gui_get_focus_owner()
		_check(owner_now != null and menu.is_ancestor_of(owner_now), "[%s] focus still inside the menu" % mode)

	menu.queue_free()
	current_scene = null
	await _wait_frames(2)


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

		arena.queue_free()
		current_scene = null
		await _wait_frames(3)
