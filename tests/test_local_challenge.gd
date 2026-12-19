extends SceneTree
## Use an isolated home, like tests/run_all.sh.
const Rules := preload("res://scripts/route_rules.gd")
const CODE := "S7-V1-X-000123"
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


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var config := root.get_node("GameConfig")
	var profile := root.get_node("ProfileManager")
	var backups := {}
	for path in [Rules.PATH, profile.PROFILE_PATH]:
		if FileAccess.file_exists(path):
			backups[path] = FileAccess.get_file_as_bytes(path)
	if FileAccess.file_exists(Rules.PATH):
		DirAccess.remove_absolute(Rules.PATH)
	_check(not Rules.earned(), "plate starts locked")
	var matches: int = profile.matches_played
	var last: String = profile.last_map_id
	var monday := 123 * 604800 - 259200
	_check(Rules.weekly(monday, true) == CODE and Rules.weekly(monday + 604799, true) == CODE
		and Rules.weekly(monday - 1, true) != CODE, "Monday UTC round trip")
	for invalid in ["", "S7-V2-X-000123", "S8-V1-X-000123", "S7-V1-Z-000123",
			"S7-V1-X-00012+", "S7-V1-X-0001234", "S7-V1-X--00001"]:
		_check(not config.begin_local_challenge(invalid) and Rules.gates(invalid).is_empty(), "reject " + invalid)
	_check(Rules.gates(CODE) == [4, 1, 3, 5, 2, 0], "V1 reference order")
	config.selected_map_id = "foundry_09"
	config.starting_primary = "M24"
	config.game_mode = "tdm"
	profile.save_profile()
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var menu := current_scene
	menu.open_local_challenge()
	_tap(JOY_BUTTON_B)
	await process_frame
	_check(menu._quick_play_btn.has_focus(), "Back restores launch focus")
	menu._room_lookup_active = true
	menu._launch_route(CODE)
	_check(config.route_code.is_empty(), "join guard")
	menu._room_lookup_active = false
	config.bodycam_filter = true
	profile.comfort.large_text = true
	menu.open_local_challenge()
	await process_frame
	await process_frame
	var panel := menu.get_child(-1)
	_check(root.get_visible_rect().encloses(panel.column.get_global_rect()), "720p setup")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(panel.field.has_focus(), "D-pad reaches code")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(panel.controls[2].has_focus(), "D-pad reaches weekly choices")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	_check(panel.field.text.contains("-X-") and panel.controls[0].has_focus(), "Expert selects a runnable code")
	panel.field.text = CODE
	panel.controls[0].grab_focus()
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	var run := current_scene.get_node("LocalChallenge")
	var player := current_scene.get_node("Player")
	_check(player.hud._filter.is_visible_in_tree() and player.hud._filter.get_parent().layer < run.layer,
			"bodycam precedes route cues while combat HUD is hidden")
	_check(run.code == CODE and run._ticks == 0 and not current_scene.has_node("Bot_0")
			and get_nodes_in_group("pickup").is_empty(), "stationary start without bots or crates")
	_check(config.starting_primary == "AR-15" and config.operator_for_profile().starting_primary == "M24", "fixed kit and saved setup")
	profile.save_profile()
	_tap(JOY_BUTTON_START)
	await process_frame
	_check(paused and player.hud.visible and not run.visible, "pause menu replaces guide")
	_check(player.hud._filter.is_visible_in_tree(), "pause keeps bodycam preview")
	_tap(JOY_BUTTON_START)
	await process_frame
	_check(not paused and not player.hud.visible and run.visible, "resume restores guide")
	Input.action_press("move_forward")
	for frame in range(3000):
		await physics_frame
		if paused:
			break
		var pos: Vector3 = player.global_position
		var goal: Vector3 = run._next_point
		goal.y = pos.y
		if pos.distance_to(goal) > 0.01:
			player.look_at(goal)
		Input.action_release("jump")
		if frame % 4 == 0 and player.is_on_floor() and run.splits.size() == 5 and absf(pos.z) < 2.5 \
				and (pos.x < -25 or (pos.x > -20 and pos.x < -18)):
			Input.action_press("jump")
	Input.action_release("move_forward")
	Input.action_release("jump")
	await process_frame
	await process_frame
	_check(paused and run.splits.size() == 6 and run.trace.size() > 60, "walk all six gates including upper deck")
	if not paused:
		printerr(run.splits, player.global_position, run._next_point)
		quit(1)
		return
	var best := Rules.best(CODE)
	_check(best > 0 and best == run.splits[-1] and Rules.earned(), "saved best and plate")
	_check(Rules.record(CODE, best + 1) and Rules.best(CODE) == best
		and Rules.best(Rules.weekly(monday)) == 0 and Rules.best(Rules.weekly(monday - 1, true)) == 0, "matching times only")
	_check(root.get_visible_rect().encloses(root.gui_get_focus_owner().get_parent().get_global_rect()), "720p results")
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	run = current_scene.get_node("LocalChallenge")
	_check(not paused and run.code == CODE and run.splits.is_empty() and run._ticks == 0, "replay reset")
	player = current_scene.get_node("Player")
	for goal in run._positions:
		player.global_position = goal
		await physics_frame
		await physics_frame
	await process_frame
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	_check(not paused and config.route_code == "" and config.selected_map_id == "foundry_09"
		and config.game_mode == "tdm" and config.starting_primary == "M24", "restore prior setup")
	_check(profile.matches_played == matches and profile.last_map_id == last, "career and Continue untouched")
	_check(Rules.best(CODE) < best, "faster replay replaces the saved best")
	await _check_east_exit()
	for path in [Rules.PATH, profile.PROFILE_PATH]:
		if backups.has(path):
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(backups[path])
			file.close()
		else:
			DirAccess.remove_absolute(path)
	quit(int(failures > 0))


## Standard can count East Yard before the capsule clears the corner of the wall.
func _check_east_exit() -> void:
	current_scene._launch_route("S7-V1-S-000000")
	await scene_changed
	await process_frame
	var run := current_scene.get_node("LocalChallenge")
	var player := current_scene.get_node("Player")
	player.global_position = run._positions[0]
	await physics_frame
	await physics_frame
	player.global_position = Vector3(15.67, 0.001, -12.48)
	await physics_frame
	await physics_frame
	# A marker beyond the wall is visible but cannot be followed directly.
	var travel: Vector3 = run._next_point - player.global_position
	travel.y = 0
	_check(run.splits.size() == 2 and travel.length() > 0.1 and not player.test_move(player.global_transform, travel),
			"East Yard marker clears the wall before turning west toward Far Yard")
