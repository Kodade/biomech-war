extends SceneTree
## Exercise real scene transitions, including an early exit through the player's HUD.
## Run with the isolated profile provided by tests/run_all.sh.

const MENU := "res://scenes/main.tscn"
const ARENA := "res://scenes/sector7_ruins.tscn"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _arrived(path: String) -> bool:
	for frame in range(120):
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
	_check(false, "Expected scene " + path)
	return false


func _run() -> void:
	# Direct runs outside the suite must also leave the player's profile intact.
	var path := "user://profile.cfg"
	var existed := FileAccess.file_exists(path)
	var original := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	await _exercise_menu()
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(original)
		file.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)


func _exercise_menu() -> void:
	root.size = Vector2i(1280, 720)
	var config := root.get_node("GameConfig")
	var network := root.get_node("NetworkManager")
	var profile := root.get_node("ProfileManager")
	config.selected_map_id = "foundry_09"
	config.game_mode = "tdm"
	config.bot_difficulty = "terminator"
	profile.last_map_id = "bio_vault"
	var career: Dictionary = profile.get_career_stats()
	change_scene_to_file(MENU)
	if not await _arrived(MENU):
		return

	var practice: Button = current_scene._practice_btn
	var resume: Button = current_scene._continue_btn
	var settings: Button = current_scene._settings_btn
	var bounds := Rect2(0, 0, 1280, 720)
	_check(current_scene._quick_play_btn.has_focus(), "Quick Play keeps initial focus")
	_check(practice.is_visible_in_tree() and bounds.encloses(practice.get_global_rect()), "Practice fits at 720p")
	_check(resume.visible and practice.get_global_rect().end.y <= resume.position.y
			and resume.get_global_rect().end.y + 12 <= current_scene._gallery._index.position.y, "Continue clears Practice and map title")
	_check(settings.get_node(settings.focus_neighbor_bottom) == practice
			and practice.get_node(practice.focus_neighbor_bottom) == resume, "Directional focus reaches both actions")

	# Simulate a stale activation even after the lobby has hidden the button.
	_check(network.host_game(0) == OK, "Host on an ephemeral port")
	current_scene._refresh_lobby()
	practice.pressed.emit()
	_check(not practice.visible and network.is_host() and not config.is_practice(), "Practice cannot close a lobby")
	current_scene._on_leave_pressed()
	_check(practice.visible, "Leaving restores Practice")
	practice.pressed.emit()
	if not await _arrived(ARENA):
		return
	_check(config.is_practice() and config.game_mode == "ffa" and config.bot_difficulty == "recruit", "Practice uses Recruit FFA")
	_check(profile.last_map_id == "bio_vault", "Practice preserves Continue")
	get_first_node_in_group("player").hud._on_main_menu_pressed()
	if not await _arrived(MENU):
		return
	_check(not config.is_practice() and not config.is_skirmish(), "Exit clears temporary rules")
	_check(config.selected_map_id == "foundry_09" and config.game_mode == "tdm"
			and config.bot_difficulty == "terminator", "Exit restores previous setup")
	_check(profile.get_career_stats() == career, "Practice leaves career unchanged")

	current_scene._quick_play_btn.pressed.emit()
	if not await _arrived(ARENA):
		return
	_check(not config.is_practice() and not config.is_skirmish()
			and profile.last_map_id == "sector7_ruins", "Quick Play still records a normal deployment")
	get_first_node_in_group("player").hud._on_main_menu_pressed()
	await _arrived(MENU)
