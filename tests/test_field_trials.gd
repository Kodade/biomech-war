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
	menu._trials_btn.grab_focus()
	await _tap(KEY_ENTER, false)
	var picker := menu.get_node("FieldTrials")
	_check(_fits(picker) and root.gui_get_focus_owner().name == "Switchyard", "Catalog fits 720p")
	# Exercise the complete seven-entry footprint before adding more live modes.
	picker._page("FIELD TRIALS", "EXPERIMENTAL   /   NO CAREER CREDIT")
	for i in 7:
		picker._trial("Trial%d" % i, "TRIAL %d" % i, "Single-line trial description", picker._back)
	picker._finish_page()
	await process_frame
	await process_frame
	_check(_fits(picker), "Seven trials and Back fit at 720p")
	picker._catalog()
	await process_frame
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
	_check(network.host_game(0) == OK, "Private lobby")
	menu._refresh_lobby()
	menu.open_field_trials()
	await process_frame
	_check(root.gui_get_focus_owner().name == "Signal", "Host gets online trials only")
	await _tap(JOY_BUTTON_A)
	_check(config.is_signal_theft() and menu._team_btn.has_focus() and not menu._preset_btn.visible, "Host chooses Signal Theft and team")
	_check(network.start_block_reason() != "", "Zero bots requires opposing team")
	menu._count_btn.select(2)
	menu._count_btn.item_selected.emit(2)
	_check(network.start_block_reason() == "" and config.round_preset == "short", "Adjusting bots preserves preset")
	_check(menu._lobby_header.text.contains("90 POINTS") and not menu._lobby_header.text.contains("KILLS"), "Objective lobby rules")
	menu._on_leave_pressed()
	_check(config.game_mode == "ffa" and config.selected_map_id == "foundry_09", "Leaving restores standard setup")
	quit(int(failures > 0))
