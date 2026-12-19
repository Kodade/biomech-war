extends SceneTree
## Exercise Settings as one session, then check the profile after a temporary run.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", message)
	else:
		print("PASS ", message)


func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	for state in [true, false]:
		event.pressed = state
		root.push_input(event)
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var profile := root.get_node("ProfileManager")
	var config := root.get_node("GameConfig")
	var controls = config.controls
	var options = profile.deployment_options
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var menu := current_scene
	menu._open_settings()
	await process_frame
	await process_frame
	var graphics = menu.find_child("GraphicsPanel", true, false)
	var audio = menu.find_child("ComfortPanel", true, false)
	var switch = menu.find_child("ComfortSwitch", true, false)
	var entry = menu.find_child("ControlsEntry", true, false)
	var bindings = menu.find_child("ControlsPanel", true, false)
	var bounds := Rect2(0, 0, 1280, 720)
	_check(bounds.encloses(graphics.get_global_rect()) and graphics._preview != null, "graphics preview at 720p")
	await _pad(JOY_BUTTON_DPAD_UP)
	_check(switch.has_focus(), "up from sensitivity reaches audio")
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	_check(audio.samples.Ambience.has_focus() and bounds.encloses(audio.get_global_rect()), "audio focus and fit")
	audio.sliders.UI.value = 40
	audio._dark.button_pressed = true
	audio._large.button_pressed = true
	var expected_reticle: int = (profile.comfort.reticle + 1) % profile.comfort.COLORS.size()
	audio._color.pressed.emit()
	audio._dark.grab_focus()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	for i in 8:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	_check(entry.has_focus(), "vertical controller path reaches Controls")
	await _pad(JOY_BUTTON_A)
	_check(bindings.is_visible_in_tree() and not audio.is_visible_in_tree(), "only controls active")
	bindings.confirm.grab_focus()
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_B)
	_check(not bindings.resetting and bindings.confirm.has_focus() and bindings.is_visible_in_tree(),
		"B cancels reset inside Controls")
	controls.assign("slot_7", 0, "k%d" % KEY_K)
	controls.assign("quick_flash", 2, "b%d" % JOY_BUTTON_RIGHT_STICK)
	controls.assign("slot_4", 0, "k%d" % KEY_P)
	bindings.options.toggle_ads.button_pressed = true
	await _pad(JOY_BUTTON_B)
	_check(entry.has_focus() and audio.is_visible_in_tree(), "B returns to originating settings")
	switch.grab_focus()
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	_check(graphics.preset.has_focus(), "back to graphics restores focus path")
	graphics.more.pressed.emit()
	await _pad(JOY_BUTTON_B)
	_check(graphics.more.has_focus() and graphics._basic.visible, "B returns from advanced graphics")
	graphics.more.pressed.emit()
	graphics._effects[0].value = 35
	graphics._report([30, 15, 31, 14])
	_check(graphics._apply.visible, "recommendation awaits consent")
	switch.button_pressed = true
	_check(graphics._proposal.is_empty() and config.graphics.bath_shadows, "switch discards proposal")
	await _pad(JOY_BUTTON_B)
	_check(menu._settings_btn.has_focus(), "B exits Settings")
	menu._open_settings()
	await process_frame
	_check(menu._sens_slider.has_focus() and not bindings.visible, "reopen Settings outside Controls")
	menu._close_settings()
	var network := root.get_node("NetworkManager")
	_check(network.host_game(0) == OK, "host on ephemeral port")
	network.set_game_mode("coop")
	network.set_include_bots(false)
	network.players[22] = {"name": "Guest", "team": "resistance"}
	options.kits[1].game_mode = "tdm"
	options.kits[1].bot_count = 0
	options.kits[1].player_team = "biomech"
	options.apply(1)
	_check(network.start_block_reason().is_empty() and network.get_player_team(1) != network.get_player_team(22),
		"TDM kit retains a playable balanced lobby")
	menu._open_settings()
	switch.button_pressed = false
	graphics.more.pressed.emit()
	graphics._test.pressed.emit()
	_check(graphics._test.disabled and graphics._run == null and not graphics._result.visible
		and not root.disable_3d, "network session blocks calibration even on stale activation")
	menu._close_settings()
	network.disconnect_game()
	options.show_timer = false
	options.kits[0].title = "Test kit"
	options.apply(0)
	config.begin_practice()
	profile.save_profile()
	config.clear_solo_session()
	controls.reset()
	options.read_config(ConfigFile.new())
	profile.comfort.read_config(ConfigFile.new())
	config.graphics.read_config(ConfigFile.new())
	profile.load_profile()
	var preview: String = options.preview(0)
	_check("M870 [K]" in preview and "Flash   Q / R3" in preview and "M870" in controls.legend(false)
		and controls.options.toggle_ads, "actual keyboard and pad bindings in kit and pause")
	var drill = load("res://scripts/sector7_practice.gd").new()
	drill._build_guide()
	_check(drill._weapon_hint("slot_4", false).begins_with("P to equip"), "Practice follows saved controls")
	drill.free()
	_check(options.kits[0].title == "Test kit" and not options.show_timer and config.selected_map_id == "bio_vault"
		and config.starting_primary == "M870" and config.graphics.grain_strength == 35, "kit, timer and graphics survive Practice save")
	_check(profile.comfort.levels.UI == 40 and profile.comfort.dark_flash and profile.comfort.large_text
		and profile.comfort.reticle == expected_reticle, "mixer and comfort survive Practice save")
	quit(int(failures > 0))
