extends SceneTree
## Run with an isolated profile. Exercise the real modal, controller and keyboard.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failures += int(not ok)


func _tap(code: int, pad := true) -> void:
	var event: InputEvent
	if pad:
		event = InputEventJoypadButton.new()
		event.button_index = code
	else:
		event = InputEventKey.new()
		event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	await process_frame
	await process_frame


func _fits(panel: Control) -> bool:
	for child in panel.find_children("*", "Control", true, false):
		if child.is_visible_in_tree() and not root.get_visible_rect().encloses(child.get_global_rect()):
			return false
	return true


func _run() -> void:
	create_timer(30).timeout.connect(func(): quit(1))
	root.size = Vector2i(1280, 720)
	var network := root.get_node("NetworkManager")
	var config := root.get_node("GameConfig")
	var profile := root.get_node("ProfileManager")
	network.set_round_settings("short", 0)
	network.set_game_mode("ffa")
	network.set_selected_map("foundry_09")
	var original: Dictionary = config.operator_for_profile()
	var stats: Dictionary = profile.get_career_stats()
	var short: Dictionary = profile.short_results.duplicate()
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var menu := current_scene
	menu._practice_btn.grab_focus()
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_check(menu._practice_options_btn.has_focus(), "D-pad reaches Practice Options")
	await _tap(JOY_BUTTON_A)
	await _tap(KEY_ESCAPE, false)
	_check(menu._practice_options_btn.has_focus(), "Practice Options restores focus")
	await _tap(KEY_DOWN, false)
	if menu._continue_btn.has_focus():
		await _tap(KEY_DOWN, false)
	_check(menu._trials_btn.has_focus(), "Keyboard reaches Field Trials after Practice")
	await _tap(KEY_ENTER, false)
	var picker := menu.get_node("FieldTrials")
	_check(_fits(picker) and root.gui_get_focus_owner().name == "Switchyard", "Catalog fits 720p")
	_check(picker._controls.size() == 8, "Seven live trials and Back fit at 720p")
	await _tap(KEY_UP, false)
	_check(root.gui_get_focus_owner().name == "Back", "Keyboard wraps to Back")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_check(root.gui_get_focus_owner().name == "Switchyard", "Pad wraps inside catalog")
	await _tap(JOY_BUTTON_A)
	_check(root.gui_get_focus_owner().text.contains("DUEL"), "Switchyard dialog")
	await _tap(JOY_BUTTON_B)
	_check(menu._trials_btn.has_focus(), "Switchyard cancel returns to Field Trials")
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	picker = menu.get_node("FieldTrials")
	_check(_fits(picker) and root.gui_get_focus_owner().name == "Arena", "Support arena picker fits")
	await _tap(KEY_ESCAPE, false)
	_check(root.gui_get_focus_owner().name == "Support", "Escape returns to support entry")
	await _tap(JOY_BUTTON_B)
	_check(menu._trials_btn.has_focus(), "Pad closes catalog")
	await _tap(JOY_BUTTON_A)
	await _tap(KEY_DOWN, false)
	await _tap(KEY_ENTER, false)
	root.gui_get_focus_owner().select(2)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	if current_scene == null:
		await scene_changed
	await process_frame
	_check(config.selected_map_id == "bio_vault" and config.support_enabled(1) and config.wave_limit() == 10, "Splicer uses chosen arena and full survival")
	current_scene.get_node("Player").hud._on_main_menu_pressed()
	await scene_changed
	await process_frame
	menu = current_scene
	_check(config.operator_for_profile() == original and not config.support_enabled() and config.wave_limit() == 3, "Restored original setup")
	_check(profile.get_career_stats() == stats and profile.short_results == short, "No trial records")
	var options = profile.deployment_options
	options.overwrite(0)
	var local := ConfigFile.new()
	options.write_config(local)
	options.read_config(local)
	_check("Unscored warm-up" in options.preview(0) and "4 min • 0 bots" in options.preview(0), "Short zero-bot kit")
	options.kits[1].game_mode = "tdm"
	options.kits[1].bot_count = 0
	options.kits[1].round_preset = "short"
	_check("15 kills" in options.preview(1) and "1 bot" in options.preview(1), "Solo minimum preview")
	options.kits[2].game_mode = "coop"
	options.kits[2].round_preset = "short"
	_check("3 waves" in options.preview(2) and "bots" not in options.preview(2), "Sampler preview")
	network.set_game_mode("tdm")
	menu._refresh_lobby()
	menu._preset_btn.select(0)
	menu._preset_btn.item_selected.emit(0)
	_check(config.bot_count == 0 and config.competitive_bot_count() == 1, "Solo minimum preserves opt-out")
	network.set_game_mode("signal_theft")
	options.overwrite(0)
	options.apply(0)
	_check(config.is_solo_warmup() and config.selected_map_id == "foundry_09" and config.is_short_round(), "Kit exits Signal and restores saved rules")
	config.begin_support_setup("foundry_09")
	config.support_trial = config.SupportTrial.BOTH
	_check(" Arc " in config.controls.legend(true) and config.wave_limit() == 10, "Arc hint and full Splicer roster")
	config.clear_solo_session()
	_check(" Frag " in config.controls.legend(false), "Regular frag restored")
	_check(network.host_game(0) == OK, "Private lobby")
	_check("0 bots" in options.preview(1), "Lobby preview keeps opt-out")
	menu._refresh_lobby()
	network.rotation.start(profile.load_rotation())
	menu.open_field_trials()
	await process_frame
	_check(root.gui_get_focus_owner().name == "Signal", "Host gets online trials only")
	await _tap(JOY_BUTTON_A)
	_check(network.rotation.itinerary.is_empty() and not menu._rotation_editor.visible, "Signal Theft stops rotation")
	_check(config.is_signal_theft() and menu._team_btn.has_focus() and not menu._preset_btn.visible, "Host chooses Signal Theft and team")
	_check(network.start_block_reason() != "", "Zero bots requires opposing team")
	menu._count_btn.select(2)
	menu._count_btn.item_selected.emit(2)
	_check(network.start_block_reason() == "" and config.round_preset == "short", "Adjusting bots preserves preset")
	_check(menu._lobby_header.text.contains("90 POINTS") and not menu._lobby_header.text.contains("KILLS"), "Objective lobby rules")
	menu._on_leave_pressed()
	_check(config.game_mode == "ffa" and config.selected_map_id == "foundry_09", "Leaving restores standard setup")
	_check(network.host_game(0) == OK, "Host another private lobby")
	menu._refresh_lobby()
	network.rotation.start(profile.load_rotation())
	menu.open_field_trials()
	await process_frame
	await _tap(KEY_DOWN, false)
	_check(root.gui_get_focus_owner().name == "Switchyard", "Private host can choose yard")
	await _tap(JOY_BUTTON_A)
	_check(_fits(root.gui_get_focus_owner().get_parent()) and root.gui_get_focus_owner().text.contains("2 PLAYERS"), "Private yard fits 720p")
	await _tap(KEY_ENTER, false)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(KEY_ENTER, false)
	_check(config.private_yard and config.is_tdm() and config.split_power, "Apply without launching")
	_check(menu._start_btn.disabled and menu._public_room_check.disabled and not menu._bots_check.visible, "Roster and listing guards")
	network.rotation.start(profile.load_rotation())
	_check(network.rotation.itinerary.is_empty(), "Yard blocks rotations")
	menu._on_public_room_toggled(true)
	_check(not network.build_room_metadata().public, "Private trial cannot be listed")
	menu._edit_lobby()
	menu._preset_btn.select(0)
	menu._preset_btn.item_selected.emit(0)
	_check(config.bot_count == 2 and config.competitive_bot_count() == 0, "Preset keeps previous bot preference")
	options.overwrite(0)
	options.apply(0)
	_check(not config.private_yard and config.game_mode == "ffa" and config.selected_map_id == "foundry_09"
		and config.bot_count == 0 and config.is_short_round(), "Host kit exits trial with original saved rules")
	network.select_yard(false, false, true)
	menu._on_mode_selected(0)
	_check(not config.private_yard and not config.split_power and not menu._map_btn.disabled, "Standard mode exits yard")
	_check(network.rotation.itinerary.is_empty(), "Yard stops rotation")
	menu._on_leave_pressed()
	quit(int(failures > 0))
