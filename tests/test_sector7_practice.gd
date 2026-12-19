extends SceneTree
## Run with an isolated profile, as in tests/run_all.sh.
const ARENA := "res://scenes/sector7_ruins.tscn"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	else:
		print("PASS ", label)


func _tap(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


## Bypass the menu just as a direct scene change does. Bio-Vault deliberately
## starts with the stale Sector 7 selection left by the temporary session.
func _check_classic_transition(session: String, tdm: bool, override_difficulty := "terminator") -> void:
	var config := root.get_node("GameConfig")
	var mm := root.get_node("MatchManager")
	var profile := root.get_node("ProfileManager")
	var map_id := "sector7_ruins" if tdm else "bio_vault"
	var mode := "tdm" if tdm else "ffa"
	var expected := "veteran" if override_difficulty.is_empty() else override_difficulty
	var label := "%s -> %s %s (%s): " % [session, map_id, mode, expected]
	config.selected_map_id = "foundry_09"
	config.bot_difficulty = "veteran"
	profile.save_profile()
	if session == "Practice":
		config.begin_practice()
		change_scene_to_file(ARENA)
		await scene_changed
		await process_frame
	else:
		config.begin_skirmish()
	if not override_difficulty.is_empty():
		config.bot_difficulty = override_difficulty
	config.game_mode = mode
	var matches: int = profile.matches_played
	change_scene_to_file(ARENA if tdm else "res://scenes/bio_vault.tscn")
	await scene_changed
	await process_frame
	_check(not current_scene.has_node("Sector7Practice") and not config.is_practice()
			and not config.is_skirmish(), label + "no temporary UI or rules")
	_check(mm.time_left > 590 and mm.get_kill_limit() == (35 if tdm else 25), label + "classic clock and limit")
	for i in 10:
		mm.record_kill_by_id(mm.get_local_entity_id(), "target")
	_check(mm.is_match_active() and mm.get_player_kills() == 10, label + "ten kills do not end the round")
	mm._process(601.0)
	# Let the results panel finish its deferred focus before changing scenes.
	await process_frame
	await process_frame
	_check(not mm.is_match_active() and mm.time_left == 0, label + "timeout ends round")
	_check(profile.matches_played == matches + 1 and profile.last_map_id == map_id, label + "career and Continue")
	var saved := ConfigFile.new()
	_check(saved.load(profile.PROFILE_PATH) == OK and saved.get_value("operator", "bot_difficulty") == expected
			and saved.get_value("career", "matches_played") == matches + 1, label + "classic result saves chosen difficulty")
	config.clear_solo_session()
	_check(config.selected_map_id == map_id and config.game_mode == mode
			and config.bot_difficulty == expected, label + "new setup survives menu cleanup")


func _run() -> void:
	var config := root.get_node("GameConfig")
	config.begin_practice()
	change_scene_to_file(ARENA)
	await scene_changed
	await process_frame
	var drill := current_scene.get_node("Sector7Practice")
	var player := current_scene.get_node("Player")
	var weapons: Node = player.weapon_manager
	_check(not current_scene.has_node("Bot_0"), "quiet start")
	_check(get_nodes_in_group("pickup").size() == 1 and current_scene.has_node("Pickup_1"), "only west vest")
	drill.elapsed = 91.0
	var reserve: int = weapons.weapons[1].reserve
	# Follow the displayed bends with normal movement, including both ramp lips.
	Input.action_press("move_forward")
	for frame in range(1800):
		await physics_frame
		if drill.step >= drill.Step.ROCKET:
			break
		var pos: Vector3 = player.global_position
		var goal: Vector3 = drill._next_point
		goal.y = pos.y
		if pos.distance_to(goal) > 0.01:
			player.look_at(goal)
		Input.action_release("jump")
		if frame % 4 == 0 and player.is_on_floor() and drill.step == drill.Step.POWER and absf(pos.z) < 2.5 \
				and (pos.x < -25 or (pos.x > -20 and pos.x < -18)):
			Input.action_press("jump")
	Input.action_release("move_forward")
	Input.action_release("jump")
	await process_frame
	_check(player.armor == 100, "west vest granted armor")
	_check(weapons.weapons[1].reserve > reserve, "tunnel granted ammo")
	_check(drill.step == drill.Step.ROCKET and weapons.current_slot == 4 and weapons.weapons[9].unlocked, "power crate grants both weapons")
	_check(current_scene.has_node("Bot_0") and not current_scene.has_node("Bot_1") and config.bot_difficulty == "recruit", "one Recruit")
	_check(is_equal_approx(current_scene.get_node("Bot_0")._max_hp, 100.0 * config.get_difficulty_profile("recruit").hp_mult),
			"Practice bot spawns with Recruit health")
	if failures:
		quit(1)
		return
	weapons._fire_once(weapons.weapons[4])
	_check(drill.step == drill.Step.BURST, "rocket fired")
	player._die("RECRUIT")
	await physics_frame
	player._server_respawn()
	_check(not player.is_dead() and drill.step == drill.Step.BURST, "respawn keeps the exercise")
	weapons.switch_slot(9)
	weapons._fire_once(weapons.weapons[9])
	weapons._fire_once(weapons.weapons[9])
	_check(not paused, "wait for cooling")
	for frame in range(90):
		await physics_frame
		if paused:
			break
	_check(paused and drill.step == drill.Step.DONE, "complete over target after cooling")
	var launch := root.gui_get_focus_owner()
	_check(launch is Button and launch.text.contains("Skirmish"), "keyboard and controller focus")
	if not launch:
		quit(1)
		return
	var retry: Button = launch.get_parent().get_child(2)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	await process_frame
	_check(paused and not player.hud._pause_panel.visible and launch.has_focus(), "Esc keeps completion modal")
	_tap(JOY_BUTTON_START)
	await process_frame
	_check(paused and not player.hud._pause_panel.visible and launch.has_focus(), "Start keeps completion modal")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(retry.has_focus(), "D-pad reaches Retry")
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	drill = current_scene.get_node("Sector7Practice")
	_check(not paused and drill.step == drill.Step.VEST and drill.elapsed < 1, "retry resets route and timer")
	drill._finish()
	launch = root.gui_get_focus_owner()
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	_check(config.is_skirmish() and not paused and not current_scene.has_node("Sector7Practice"), "enter Skirmish")
	_check(current_scene.has_node("Bot_4") and get_nodes_in_group("pickup").size() == 6, "normal roster and pickups")
	config.clear_solo_session()
	change_scene_to_file(ARENA)
	await scene_changed
	await process_frame
	_check(not current_scene.has_node("Sector7Practice") and current_scene.has_node("Bot_4"), "classic FFA unchanged")
	# Classic rounds record real results. Preserve the profile on direct test runs.
	var path := "user://profile.cfg"
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	for session in ["Practice", "Skirmish"]:
		await _check_classic_transition(session, true)
		await _check_classic_transition(session, false)
	await _check_classic_transition("Practice", true, "")
	await _check_classic_transition("Practice", false, "")
	await _check_classic_transition("Practice", false, "recruit")
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	config.begin_practice()
	change_scene_to_file(ARENA)
	await scene_changed
	await process_frame
	drill = current_scene.get_node("Sector7Practice")
	drill._finish()
	var menu: Button = root.gui_get_focus_owner().get_parent().get_child(3)
	_tap(JOY_BUTTON_DPAD_UP)
	_check(menu.has_focus(), "D-pad wraps to Main Menu")
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	_check(not paused and current_scene.scene_file_path == "res://scenes/main.tscn", "return to menu")
	quit(1 if failures else 0)
