extends SceneTree
## Run with Godot 4.7.2 --headless --script tests/test_last_signal.gd
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", title)
	else:
		print("PASS ", title)


func _tap(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _interact() -> void:
	if current_scene.overlay.use_pad != JOY_BUTTON_INVALID:
		_tap(current_scene.overlay.use_pad)
		return
	_tap(JOY_BUTTON_START)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)


func _at(point: Vector3) -> void:
	current_scene.player.position = point + Vector3.UP * 0.1
	_interact()


func _kill_player() -> void:
	var p = current_scene.player
	p._spawn_protect_timer = 0
	p.apply_damage(1000, false, false, null)
	await process_frame
	await process_frame


func _door_clear(x: float) -> bool:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 1, -8), Vector3(x, 1, -10))
	return current_scene.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Follow the displayed bends under real player physics, including door frames.
func _walk_route(stop_in_hall := false) -> void:
	var pilot = current_scene
	var p = pilot.player
	Input.action_press("move_forward")
	for frame in range(420):
		await physics_frame
		if stop_in_hall and p.position.x < -7.5:
			break
		if p.position.distance_to(pilot.RELAY) < 1.3:
			break
		var point: Vector3 = pilot._next_point
		point.y = p.position.y
		if p.position.distance_to(point) > 0.01:
			p.look_at(point)
	Input.action_release("move_forward")
	if stop_in_hall:
		_check(p.position.x < -7.5, "walked out through west portal")
	else:
		_check(p.position.distance_to(pilot.RELAY) < pilot.RANGE, "walked route to relay")


func _route(shortcut: bool) -> void:
	var pilot = current_scene
	var guns = pilot.player.weapon_manager
	_interact()
	_check(pilot.stage == pilot.Stage.COPY, "cannot copy from spawn")
	_at(pilot.iris.position)
	_at(pilot.press.position if shortcut else pilot.repairs.position)
	await process_frame
	await physics_frame
	_check(_door_clear(0) == shortcut and _door_clear(-11), "physical doors match route")
	_check(pilot.stage == pilot.Stage.COLLECT and is_instance_valid(pilot.gate) != shortcut, "shutter follows choice")
	_at(pilot.core.position)
	guns.switch_slot(1)
	guns.cycle_weapon(1)
	_check(guns.current_slot == 3 and guns.weapons[5].mag == 0, "sidearm only including quick throws")
	pilot.get_node("Sentinel").set_physics_process(false)
	if not shortcut:
		await _walk_route(true)
		await _kill_player()
		_check(pilot.core.visible and pilot.core.position.x < -7.5 and pilot.revives == 1, "core dropped at death")
		pilot.player._respawn_timer = 0
		await process_frame
		await process_frame
		_check(not pilot.player.is_dead() and guns.weapons[1].unlocked, "respawn with kit")
		Input.action_press("move_forward")
		for frame in 300:
			await physics_frame
			if pilot._near(pilot.core):
				break
			var goal: Vector3 = pilot._next_point
			goal.y = pilot.player.position.y
			if goal.distance_to(pilot.player.position) > 0.01:
				pilot.player.look_at(goal)
		Input.action_release("move_forward")
		_interact()
		_check(pilot.stage == pilot.Stage.CARRY, "recover core")
	await _walk_route()
	_interact()
	if pilot.stage != pilot.Stage.DEFEND:
		_check(false, "dock from actual position")
		quit(1)
		return
	_check(pilot.stage == pilot.Stage.DEFEND and guns.weapons[5].mag > 0, "relay restores kit")
	_check(pilot.escort.bot_tier == ("splicer" if shortcut else "enforcer"), "remaining escort")
	pilot.boss.hp = 100
	await process_frame
	await process_frame
	_check(pilot.boss.hp == 100, "no passive health regeneration")
	if shortcut:
		var link = pilot.escort.repair
		pilot.escort.set_physics_process(false)
		pilot.boss.set_physics_process(false)
		pilot.escort.position = Vector3(2, 0, -12)
		pilot.boss.position = Vector3(0, 0, -12)
		pilot.boss.armor = 0
		pilot.escort._windup_timer = 0
		pilot.escort._burst_shots_left = 0
		await physics_frame
		await physics_frame
		_check(link.tick(1) and link.cable.visible, "pilot uses shared repair link")
		link.tick(1.9)
		pilot.escort.apply_damage(1, false, false, null)
		_check(not link.cable.visible and pilot.boss.armor == 0, "damage interrupts pilot repair")
		link.tick(3.1)
		link.tick(2.1)
		_check(pilot.boss.armor == 35 and pilot.boss.hp == 100, "completed repair only restores armor")
		pilot.escort.apply_damage(10000, true, false, null)
		pilot.escort.queue_free()
		var hp = pilot.boss.hp
		await process_frame
		await process_frame
		_check(pilot.boss.hp == hp, "dead Splicer stops healing")
		pilot.player.position = pilot.START
		pilot.away = 10
	else:
		pilot.player._spawn_protect_timer = 0
		for bot in [pilot.escort, pilot.boss]:
			bot.apply_damage(10000, true, false, pilot.player)
	await process_frame
	await process_frame
	_check(paused and pilot.overlay.headline.text == ("SIGNAL LOST" if shortcut else "SIGNAL SENT"), "result")
	_check(pilot.overlay.detail.text.contains("Enforcer removed" if shortcut else "Splicer removed"), "route recap")


func _run() -> void:
	var config = root.get_node("GameConfig")
	var profile = root.get_node("ProfileManager")
	var mm = root.get_node("MatchManager")
	config.game_mode = "coop"
	var career = profile.get_career_stats().duplicate(true)
	var last = profile.last_map_id
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var setup = config.operator_for_profile()
	current_scene._room_lookup_active = true
	current_scene.launch_last_signal()
	_check(current_scene != null, "join guard")
	current_scene._room_lookup_active = false
	# Model a Last Firearm binding and a player who moved Quick Frag to E.
	var y := InputEventJoypadButton.new()
	y.button_index = JOY_BUTTON_Y
	y.device = -1
	var e := InputEventKey.new()
	e.keycode = KEY_E
	var added_action := not InputMap.has_action("last_firearm")
	if added_action:
		InputMap.add_action("last_firearm")
	var added_y := not InputMap.action_has_event("last_firearm", y)
	if added_y:
		InputMap.action_add_event("last_firearm", y)
	InputMap.action_add_event("quick_frag", e)
	current_scene.open_field_trials()
	await process_frame
	for i in 5:
		_tap(JOY_BUTTON_DPAD_DOWN)
	_check(root.gui_get_focus_owner().text.contains("LAST SIGNAL"), "pilot in Field Trials")
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	var overlay = current_scene.overlay
	_check(overlay.use_key not in [KEY_E, KEY_T] and overlay.use_pad not in [JOY_BUTTON_Y, JOY_BUTTON_RIGHT_STICK], "avoid quick grenade and Last Firearm")
	_check(InputMap.action_has_event("quick_frag", e) and InputMap.action_has_event("last_firearm", y), "bindings untouched")
	_check(overlay.objective.size.x == 700, "objective spans centered strip")
	profile.record_match_result(1, 2, true, "bio_vault")
	_check(config.operator_for_profile() == setup and config.selected_map_id == "bio_vault", "temporary map excluded from profile")
	_tap(JOY_BUTTON_START)
	_check(paused and current_scene.overlay.resume.has_focus(), "pause focus")
	_tap(JOY_BUTTON_B)
	await _route(false)
	InputMap.action_erase_event("quick_frag", e)
	if added_y:
		InputMap.action_erase_event("last_firearm", y)
	if added_action:
		InputMap.erase_action("last_firearm")
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	_check(current_scene.revives == 2 and current_scene.stage == 0, "retry resets run")
	await _route(true)
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	var key := InputEventKey.new()
	key.keycode = current_scene.overlay.use_key
	key.pressed = true
	current_scene.player.position = Vector3.ZERO
	root.push_input(key)
	_check(current_scene.stage == current_scene.Stage.CHOOSE, "keyboard copies iris")
	current_scene.revives = 0
	await _kill_player()
	_check(paused and current_scene.overlay.detail.text.contains("No revives"), "last death fails")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(root.gui_get_focus_owner().text == "MAIN MENU", "D-pad reaches exit")
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	_check(config.game_mode == "coop" and mm.is_processing() and not mm.is_match_active(), "restored rules and clock")
	_check(config.operator_for_profile() == setup, "all operator choices restored")
	_check(profile.last_map_id == last and profile.get_career_stats() == career, "Continue and career untouched")
	change_scene_to_file("res://scenes/bio_vault.tscn")
	await scene_changed
	await process_frame
	_check(current_scene.has_node("WaveDirector") and not current_scene.has_method("_carry"), "ordinary survival")
	quit(1 if failures else 0)
