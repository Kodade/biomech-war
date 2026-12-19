extends SceneTree
## Uses real player movement, collision, AI perception and crate triggers.
var failures := 0
var config: Node
var player: CharacterBody3D
var first_contact := -1


func _observe() -> void:
	if first_contact == 0 and current_scene != null and current_scene.get_node("Bot_0")._has_los:
		first_contact = Engine.get_physics_frames()
		print("LOS ", player.position, current_scene.get_node("Bot_0").position)


func _initialize() -> void:
	physics_frame.connect(_observe)
	_run.call_deferred()


func _check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", title)
	else:
		print("PASS ", title)


func _start(teams: bool, split: bool, reverse := false) -> void:
	_check(config.begin_switchyard(teams, split, reverse), "Offline launch")
	change_scene_to_file(config.SWITCHYARD_PATH)
	await scene_changed
	await process_frame
	player = current_scene.get_node("Player")
	_check(get_nodes_in_group("biomech_bot").size() == (3 if teams else 1), "Fixed trial roster")
	_check(root.get_node("MatchManager").get_kill_limit() == (15 if teams else 10), "Selected score limit")
	for i in 5:
		await physics_frame


func _walk(x: float, z: float) -> void:
	var target := Vector3(x, 0, z)
	Input.action_press("move_forward")
	for i in 360:
		var offset := target - player.position
		offset.y = 0
		if offset.length() < 0.18:
			break
		player.rotation.y = Vector3.FORWARD.signed_angle_to(offset.normalized(), Vector3.UP)
		await physics_frame
	Input.action_release("move_forward")
	_check(Vector2(player.position.x - x, player.position.z - z).length() < 0.3, "Walk to %s from %s" % [target, player.position])


func _tap(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _menu() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var menu := current_scene
	var previous := root.gui_get_focus_owner()
	menu.open_switchyard()
	await process_frame
	var first := root.gui_get_focus_owner() as Button
	_check(first.text.contains("DUEL"), "Dialog starts on Duel")
	_tap(JOY_BUTTON_A)
	_check(first.button_pressed, "Pad toggles teams")
	_tap(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_check((root.gui_get_focus_owner() as Button).text == "CLASSIC", "Pad moves to pickups")
	_tap(JOY_BUTTON_B)
	await process_frame
	_check(previous.has_focus(), "Back restores focus")
	menu._room_lookup_active = true
	menu._launch_switchyard(true, true, false)
	_check(not config.is_switchyard(), "Pending join blocks launch")
	menu._room_lookup_active = false
	var network := root.get_node("NetworkManager")
	_check(network.host_game(0) == OK, "Start local lobby")
	_check(not config.begin_switchyard(true, true, false), "Lobby blocks trial")
	menu._on_leave_pressed()
	menu.open_switchyard()
	await process_frame
	for i in 3:
		_tap(JOY_BUTTON_A)
		_tap(JOY_BUTTON_DPAD_DOWN)
		await process_frame
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	_check(config.is_switchyard() and config.is_tdm() and config.reverse_yard and config.split_power, "Deploy all options")
	current_scene.get_node("Player").hud._on_play_again_pressed()
	await scene_changed
	await process_frame
	_check(current_scene.scene_file_path == config.SWITCHYARD_PATH and config.split_power, "Retry preserves trial")
	current_scene.get_node("Player").hud._on_main_menu_pressed()
	await scene_changed
	await process_frame
	_check(not config.is_switchyard() and not config.split_power, "Menu clears trial")


func _run() -> void:
	config = root.get_node("GameConfig")
	await _menu()
	config.round_preset = "short"
	var audio := root.get_node("AudioManager")
	for prior in preload("res://scripts/map_registry.gd").get_all_ids():
		config.selected_map_id = prior
		await _start(false, false)
		_check(audio.get_arena_acoustics_id() == "switchyard_12", "Yard audio after " + prior)
		# Headless startup skips playback. Exercise the real bed and exit fade explicitly.
		audio._start_ambience(audio.get_arena_acoustics_id(), null)
		_check(audio._ambience_player.stream.resource_path.ends_with("/sector7_ruins.ogg"), "Outdoor bed")
		audio._soundscape._process(2.0)
		current_scene.get_node("Player").hud._on_main_menu_pressed()
		await scene_changed
		await process_frame
		audio._soundscape._process(1.0)
		_check(audio.get_ambience_map_id().is_empty() and audio._soundscape._sources.is_empty()
			and audio._ambience_player.stream == null, "Menu clears yard sound")
		_check(config.selected_map_id == prior, "Restored " + prior)
	config.bot_count = 0
	config.selected_map_id = "foundry_09"
	config.bot_difficulty = "veteran"
	var before: Dictionary = config.operator_for_profile()
	for reverse in [false, true]:
		await _start(false, true, reverse)
		var bot := current_scene.get_node("Bot_0")
		player.hud.show_pause_menu(true)
		player.hud._process(5.0)
		_check(not player.hud.toast_label.visible, "Pause hides cache reminder")
		player.hud.show_pause_menu(false)
		_check(player.hud.toast_label.visible and player.hud.toast_label.text.contains("PHASE-40"), "Resume restores reminder")
		_check(not bot._check_line_of_sight(player), "Sheltered duel")
		# Push to the near car door at walking speed, then hold the angle.
		var start := Engine.get_physics_frames()
		first_contact = 0
		var side := -1 if reverse else 1
		await _walk(-10.5, 14 * side)
		await _walk(-10.5, 7.6 * side)
		await _walk(-7, 7.6 * side)
		for i in 540:
			if first_contact > 0:
				break
			await physics_frame
		var elapsed := (first_contact - start) / float(Engine.physics_ticks_per_second)
		first_contact = -1
		_check(elapsed >= 4 and elapsed <= 8, "Mail approach contact window")
		print("Duel first bot LOS, reverse=", reverse, " seconds=", elapsed, " position=", bot.position)
		_check(bot._has_los and bot.position.distance_to(bot._start_pos) > 2, "Patrol acquires opponent")
		bot.process_mode = Node.PROCESS_MODE_DISABLED
		bot.position = Vector3(15, 0, 13)
		await _walk(-7, -7.6 * side)
		var guns: Dictionary = player.weapon_manager.weapons
		_check(guns[4].unlocked and not guns[9].unlocked, "Mail car grants RPG alone")
		_check(not current_scene.get_node("Pickup_1")._active, "Consumed once")
	await _start(true, true)
	var profile := root.get_node("ProfileManager")
	var career: Dictionary = profile.get_career_stats()
	profile.record_match_result(1, 1, true, "switchyard_12")
	_check(profile.get_career_stats() == career, "Career and Continue untouched")
	var ally := current_scene.get_node("Bot_2")
	for enemy in [current_scene.get_node("Bot_0"), current_scene.get_node("Bot_1")]:
		_check(not enemy._check_line_of_sight(player) and not enemy._check_line_of_sight(ally), "Screened team starts")
	for i in 270:
		await physics_frame
	_check(ally.position.y < -1 and current_scene.get_node("Bot_1").position.y < -1, "Both patrols descend ramps")
	for i in 3:
		var bot := current_scene.get_node("Bot_%d" % i)
		_check((bot.team_id == player.team_id) == (i == 2), "Balanced team %d" % i)
		bot.process_mode = Node.PROCESS_MODE_DISABLED
		bot.position = Vector3(-15 + i, 0, 14)
	_check(config.operator_for_profile() == before, "Profile stays unchanged")
	_check(current_scene.get_node("Pickup_0")._type_key() == "ammo", "Split Dispatch holds ammo")
	await _walk(10.5, 14)
	await _walk(10.5, 0)
	_check(abs(player.position.y + 2) < 0.1, "Recessed trench")
	var guns: Dictionary = player.weapon_manager.weapons
	_check(guns[9].unlocked and not guns[4].unlocked, "Trench grants Phase alone")
	await _walk(10.5, -14)
	_check(abs(player.position.y) < 0.1, "Ramp returns to grade")
	current_scene._next_alert = 0.01
	await physics_frame
	await physics_frame
	_check(player.hud.toast_label.text.contains("PHASE-40") and current_scene._next_alert > 59, "Minute reminder")
	await _start(false, false)
	current_scene.get_node("Bot_0").process_mode = Node.PROCESS_MODE_DISABLED
	await _walk(-4.4, 14)
	await _walk(-4.4, 5.5)
	await _walk(0, 5.5)
	var ray := PhysicsRayQueryParameters3D.create(player.position + Vector3.UP * 1.6, Vector3.UP * 0.55)
	ray.exclude = [player.get_rid()]
	_check(not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "Dispatch hides crate")
	await _walk(-0.9, 5.5)
	await _walk(-0.9, 1.6)
	await _walk(0, 0)
	guns = player.weapon_manager.weapons
	_check(guns[4].unlocked and guns[9].unlocked, "Classic combined crate")
	config.clear_solo_session()
	_check(config.operator_for_profile() == before and not config.is_switchyard(), "Restore previous operator")
	quit(1 if failures else 0)
