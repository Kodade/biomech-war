extends SceneTree
## Run with an isolated profile. Real Sector 7 actors are moved above the map
## so random spawns, cover and crossfire cannot change the measurements.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _tap(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _run() -> void:
	var config := root.get_node("GameConfig")
	var network := root.get_node("NetworkManager")
	var profile := root.get_node("ProfileManager")
	var audio := root.get_node("AudioManager")
	var trials: Dictionary = config.SoloSession
	var path: String = profile.PROFILE_PATH
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	config.starting_primary = "MP5"
	profile.last_map_id = "bio_vault"
	var career: Dictionary = profile.get_career_stats()
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	await process_frame
	var menu := current_scene
	menu._trials_btn.pressed.emit()
	await process_frame
	var echo: Button = menu.get_node("FieldTrials").find_child("Echo", true, false)
	var rifle: Button = echo.get_node(echo.focus_neighbor_bottom)
	check(echo.text.contains("ECHO") and rifle.text.contains("R-6"), "Keyboard and pad choices")
	check(Rect2(0, 0, 1280, 720).encloses(echo.get_parent().get_global_rect()), "Chooser fits 720p")
	var weekly: Button = rifle.get_node(rifle.focus_neighbor_bottom)
	weekly.pressed.emit()
	await process_frame
	check(root.gui_get_focus_owner().text.contains("Run this code"), "Weekly code entry from Field Trials")
	_tap(JOY_BUTTON_B)
	await process_frame
	check(root.gui_get_focus_owner().name == "Weekly", "Back restores Weekly in Field Trials")
	_tap(JOY_BUTTON_B)
	await process_frame
	check(menu._trials_btn.has_focus() and not config.is_skirmish(), "Back cancels")
	check(network.host_game(0) == OK, "Local lobby")
	menu._refresh_lobby()
	menu.launch_field_trial(trials.R6)
	check(not config.is_skirmish() and not config.begin_field_trial(trials.ECHO), "Lobby blocks both launches")
	menu._on_leave_pressed()
	menu._room_lookup_active = true
	menu.launch_field_trial(trials.ECHO)
	check(config.field_trial() == trials.NONE, "Pending room lookup blocks stale activation")
	menu._room_lookup_active = false
	menu._trials_btn.pressed.emit()
	await process_frame
	for i in 3:
		_tap(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	check(root.gui_get_focus_owner().text.contains("R-6"), "D-pad reaches carbine")
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	var player := get_first_node_in_group("player")
	var gun: Node = player.weapon_manager
	var bot := get_first_node_in_group("biomech_bot")
	for actor in get_nodes_in_group("biomech_bot") + [player]:
		actor.set_physics_process(false)
	gun.set_process(false)
	player.global_position = Vector3(0, 30, 0)
	player._spawn_protect_timer = 0.0
	bot.global_position = Vector3(0, 30, -6)
	bot.hp = 100.0
	bot.armor = 0.0
	await physics_frame
	await physics_frame
	check(gun.current_slot == 1 and gun.weapons[1].mag == 12 and gun.weapons[6].name == "FLASHBANG", "R-6 only")
	check(config.controls.legend(false).contains("R-6"), "R-6 pause legend")
	gun.cycle_weapon(1, true)
	check(gun.current_slot != 1, "gun cycle leaves carbine")
	gun.select_last_firearm()
	check(gun.current_slot == 1 and gun.weapons[1].name == "R-6", "Last Firearm restores carbine")
	check(gun._viewmodel_root.has_node("WeaponModel_r6") and gun.weapons[1].ads_fov == 44.0, "Carbine optic")
	await process_frame
	player.camera.look_at(bot._head_area.global_position)
	Input.action_press("fire")
	gun._handle_firing()
	check(bot.hp == 16.0 and gun.weapons[1].mag == 11, "84 damage headshot leaves 16 HP")
	await process_frame
	await process_frame
	gun._process(0.3)
	check(gun.weapons[1].mag == 11, "Holding never repeats")
	Input.action_release("fire")
	await process_frame
	bot.hp = 100.0
	player.camera.look_at(bot.global_position + Vector3.UP)
	Input.action_press("fire")
	gun._handle_firing()
	Input.action_release("fire")
	check(bot.hp == 58.0 and gun.weapons[1].mag == 10, "Fresh tap hits for 42")
	await process_frame
	Input.action_press("fire")
	gun._process(0.24)
	Input.action_release("fire")
	check(gun.weapons[1].mag == 10, "Early tap rejected")
	await process_frame
	Input.action_press("fire")
	gun._process(0.011)
	Input.action_release("fire")
	check(gun.weapons[1].mag == 9, "Quarter-second follow-up")
	player._respawn(player.global_position)
	check(gun.weapons[1].name == "R-6", "Respawn retains replacement")
	player.hud._on_play_again_pressed()
	await scene_changed
	await process_frame
	player = get_first_node_in_group("player")
	check(player.weapon_manager.weapons[1].mag == 12 and config.field_trial() == trials.R6, "Replay refills trial")
	player.hud._on_main_menu_pressed()
	await scene_changed
	await process_frame
	check(config.field_trial() == trials.NONE and config.starting_primary == "MP5", "Menu restores loadout")
	current_scene.open_field_trials()
	await process_frame
	for i in 2:
		_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	check(config.controls.assign("quick_flash", 0, "k%d" % KEY_H), "remap Echo")
	check(config.controls.legend(false).contains("[H] Echo") and config.controls.legend(true).contains(" Echo "), "Echo pause legend")
	await _test_echo()
	profile.record_match_result(10, 1, true, config.selected_map_id)
	check(profile.get_career_stats() == career and profile.last_map_id == "bio_vault", "Career and Continue untouched")
	get_first_node_in_group("player").hud._on_main_menu_pressed()
	await scene_changed
	await process_frame
	current_scene.launch_last_signal()
	await scene_changed
	await process_frame
	gun = current_scene.player.weapon_manager
	check(config.is_last_signal() and gun.weapons[6].name == "FLASHBANG" and gun.weapons[1].auto,
			"Pilot starts without trial gear")
	current_scene.overlay._leave()
	await scene_changed
	await process_frame
	current_scene._launch_route("S7-V1-S-000123")
	await scene_changed
	await process_frame
	check(current_scene.has_node("LocalChallenge") and not config.is_last_signal(), "Pilot to weekly route")
	current_scene.get_node("Player").hud._on_main_menu_pressed()
	await scene_changed
	await process_frame
	check(config.route_code.is_empty() and config.starting_primary == "MP5", "Abandon route restores normal kit")
	config.begin_skirmish()
	check(config.field_trial() == trials.NONE, "Plain Skirmish opts out")
	current_scene._load_solo_arena(config.selected_map_id)
	await scene_changed
	await process_frame
	gun = get_first_node_in_group("player").weapon_manager
	check(gun.weapons[1].auto and gun.weapons[1].mag == 30 and gun.weapons[6].name == "FLASHBANG", "Classic inventory")
	get_first_node_in_group("player").hud._on_main_menu_pressed()
	await scene_changed
	await process_frame
	await process_frame
	audio.ensure_clips_built()
	check(audio.get_clip_variant_count("gun_r6") > 0 and audio._gunshot_spec("R-6").clip == "gun_r6", "Distinct report")
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)


func _test_echo() -> void:
	var player := get_first_node_in_group("player")
	var gun: Node = player.weapon_manager
	var bots := get_nodes_in_group("biomech_bot")
	var near_bot: Node = bots[0]
	var far_bot: Node = bots[1]
	for actor in bots + [player]:
		actor.set_physics_process(false)
	near_bot._has_los = false
	far_bot._has_los = false
	player.global_position = Vector3(0, 30, 0)
	near_bot.global_position = Vector3(5, 30, -4)
	far_bot.global_position = Vector3(24, 30, -4)
	var floor_body := StaticBody3D.new()
	floor_body.set_meta("audio_surface", "metal")
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(32, 1, 32)
	collision.shape = box
	floor_body.add_child(collision)
	current_scene.add_child(floor_body)
	floor_body.position.y = 29.5
	await physics_frame
	player._spawn_protect_timer = 0.0
	player.camera.look_at(Vector3(0, 30, -3))
	await process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	gun._handle_quick_throws()
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	var puck := current_scene.get_child(-1)
	puck.set_physics_process(false)
	for i in 90:
		puck._physics_process(1.0 / 60.0)
		if puck._next > 0:
			break
	check(gun.weapons[6].mag == 0 and gun.weapons[1].name == "AR-15", "Quick flash throws Echo only")
	check(puck._surface == "metal" and player.hud._echo_caption.text == "Footsteps · Metal", "Contact and surface caption")
	check(near_bot._echo == puck and far_bot._echo == null, "Restricted investigation")
	near_bot._sight_timer = 1.0
	near_bot._player = null
	near_bot._physics_process(0.016)
	check(near_bot.velocity.x < 0, "Bot approaches sound")
	near_bot.global_position = puck.global_position + Vector3.RIGHT * 0.5
	near_bot._physics_process(0.016)
	check(near_bot._echo == null, "Arriving ends the search")
	puck._physics_process(0.2)
	check(not puck._lamp.visible, "Reveal blinks")
	puck._physics_process(2.1)
	check(near_bot._echo == null and player.hud._echo_caption.text == "Reload", "Reload never retriggers investigation")
	puck._physics_process(0.71)
	check(puck.is_queued_for_deletion() and player.hud._echo_caption.text.contains("Click"), "Three-second click and expiry")
	await process_frame
	gun.resupply_ammo()
	gun.switch_slot(6)
	gun._fire_once(gun.weapons[6])
	puck = current_scene.get_child(-1)
	puck.set_physics_process(false)
	puck.global_position = Vector3(0, 30.2, -4)
	puck.velocity = Vector3.DOWN
	puck._physics_process(0.1)
	check(puck._next == 1, "Second puck is playing before the shot")
	await physics_frame
	await physics_frame
	player.camera.look_at(puck.global_position)
	gun._fire_hitscan(28.0, "AR-15")
	check(puck.is_queued_for_deletion(), "Equipped puck can be shot")
