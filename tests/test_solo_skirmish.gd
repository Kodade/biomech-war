extends SceneTree
## Run with the isolated home from tests/run_all.sh. Exercises real profile saves.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS  " if ok else "FAIL  ", label)
	if not ok:
		failures += 1


func _check_save(config: Node, profile: Node, original: Dictionary, career: Dictionary) -> void:
	config.bodycam_filter = not config.bodycam_filter
	profile.record_match_result(10, 2, true, config.selected_map_id)
	profile.save_profile()
	var saved := ConfigFile.new()
	_check(saved.load(profile.PROFILE_PATH) == OK, "Profile saved")
	for key in original:
		_check(saved.get_value("operator", key) == original[key], "Preserved " + key)
	_check(saved.get_value("settings", "bodycam_filter") == config.bodycam_filter, "Settings saved")
	_check(profile.get_career_stats() == career, "Career unchanged")
	_check(saved.get_value("career", "last_map_id") == career.last_map_id, "Continue map preserved")


func _run() -> void:
	var config := root.get_node("GameConfig")
	var mm := root.get_node("MatchManager")
	var profile := root.get_node("ProfileManager")
	# Restore the previous file even when this test runs after another suite.
	var path: String = profile.PROFILE_PATH
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	config.selected_map_id = "foundry_09"
	config.game_mode = "tdm"
	config.player_team = "biomech"
	config.bot_difficulty = "terminator"
	config.starting_primary = "M24"
	profile.last_map_id = "bio_vault"
	var original: Dictionary = config.operator_for_profile()
	var career: Dictionary = profile.get_career_stats()

	config.begin_practice()
	config.clear_solo_session()
	_check(not config.is_practice() and config.operator_for_profile() == original, "Exit Practice")
	config.begin_practice()
	config.starting_primary = "MP5"
	config.begin_practice()
	_check(config.is_practice() and config.bot_difficulty == "recruit", "Practice retry uses Recruit")
	_check(config.game_mode == "ffa" and config.selected_map_id == "sector7_ruins", "Sector 7 FFA")
	mm.start_match()
	var hud: CanvasLayer = load("res://scripts/hud.gd").new()
	root.add_child(hud)
	_check(not hud._ffa_match_bar.visible, "Practice hides match bar")
	for i in 26:
		mm.record_kill("YOU", "Target")
	mm._process(601.0)
	_check(mm.is_match_active() and mm.time_left == 0.0, "Practice ignores kills and clock")
	config.starting_primary = "MP5"
	_check_save(config, profile, original, career)
	hud.free()
	mm.stop_match()

	config.begin_skirmish()
	_check(config.is_skirmish() and not config.is_practice(), "Skirmish replaces Practice")
	_check(config.bot_difficulty == "terminator" and config.starting_primary == "M24", "Chosen loadout and AI")
	mm.start_match()
	hud = load("res://scripts/hud.gd").new()
	root.add_child(hud)
	_check(hud._ffa_match_bar.visible and hud._match_timer_label.text == "04:00", "Skirmish clock")
	var pill: Label = hud._ffa_match_bar.find_child("DifficultyLabel", true, false)
	_check(pill.text == "SKIRMISH · TERMINATOR", "Skirmish status")
	for i in 9:
		mm.record_kill("YOU", "Target")
	_check(mm.is_match_active() and hud._match_kills_label.text.contains("9 / 10"), "Nine of ten")
	mm.record_kill("YOU", "Target")
	_check(not mm.is_match_active() and mm._player_won, "Tenth kill wins")
	_check_save(config, profile, original, career)

	hud._on_play_again_pressed()
	hud.free()
	await scene_changed
	_check(config.is_skirmish() and mm.time_left == 240.0 and mm.get_player_kills() == 0, "Replay resets round")
	_check(get_nodes_in_group("biomech_bot").size() == 5, "Five Sector 7 bots")
	hud = get_first_node_in_group("player").hud
	mm._process(239.0)
	_check(mm.is_match_active() and hud._match_timer_label.text == "00:01", "Last second")
	mm._process(1.0)
	_check(not mm.is_match_active() and profile.get_career_stats() == career, "Timeout without career credit")
	# Let deferred player setup and end-screen focus finish before changing scenes.
	await process_frame
	await process_frame
	hud._on_main_menu_pressed()
	await scene_changed
	_check(not config.is_skirmish() and config.selected_map_id == "foundry_09", "Exit Skirmish")
	config.clear_solo_session()
	_check(not config.is_skirmish() and config.operator_for_profile() == original, "Menu restores operator")
	mm.start_match()
	_check(mm.time_left == 600.0 and mm.get_kill_limit() == 35, "Classic TDM")
	config.game_mode = "ffa"
	mm.start_match()
	_check(mm.time_left == 600.0 and mm.get_kill_limit() == 25, "Classic FFA")
	config.game_mode = "coop"
	mm.start_match()
	mm._process(601.0)
	_check(mm.is_match_active() and mm.time_left == 601.0 and mm.squad_lives == 5, "Co-op counts up")
	mm.stop_match()
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)
