extends SceneTree
## Use an isolated home. This exercises the actual menu, profile and ArenaSession.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	else:
		print("PASS ", label)


func _tap(key: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var config := root.get_node("GameConfig")
	var profile := root.get_node("ProfileManager")
	var options = profile.deployment_options
	var legacy := ConfigFile.new()
	legacy.set_value("kits", "0", {"starting_primary": "RPG", "title": "  ",
		"selected_map": 7, "game_mode": [], "bot_difficulty": false, "friendly_fire": "yes",
		"player_team": {"bad": true}})
	options.read_config(legacy)
	_check(options.kits.size() == 3 and options.kits[0].title == "Breach"
		and options.kits[0].selected_map == "bio_vault" and not options.kits[0].friendly_fire
		and options.kits[0].starting_primary == "M870" and options.kits[1].starting_primary == "M24"
		and options.kits[2].bot_difficulty == "recruit", "missing and invalid values use starter kits")
	var key := InputEventKey.new()
	key.keycode = KEY_K
	InputMap.action_erase_events("quick_frag")
	InputMap.action_add_event("quick_frag", key)
	var summary: String = options.preview(0)

	_check("Frag   K" in summary and "1911" in summary and "10 min" in summary, "live bindings and full loadout")
	config.character_gender = "Woman"
	config.character_skin = "Biomech Infiltrator"
	config.bot_difficulty = "terminator"
	config.game_mode = "tdm"
	config.friendly_fire = true
	config.player_team = "biomech"
	config.selected_map_id = "foundry_09"
	options.overwrite(1)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var menu := current_scene
	menu._on_quick_customize_pressed()
	_tap(JOY_BUTTON_DPAD_UP)
	_check(menu._kits_btn.has_focus(), "controller reaches saved kits")
	_tap(JOY_BUTTON_A)
	await process_frame
	await process_frame
	var panel := menu.get_child(-1)
	_check(root.gui_get_focus_owner() is OptionButton and panel._body.get_global_rect().end.y <= 720, "kit preview fits")
	panel._confirm()
	_check(panel._rows[0][0].has_focus(), "overwrite defaults to Cancel")
	_tap(JOY_BUTTON_B)
	_check(panel._rows[3][0].has_focus(), "B cancels overwrite and restores focus")
	panel._rename()
	panel._rows[0][0].grab_focus()
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	escape.pressed = false
	root.push_input(escape)
	_check(panel._rows[2][0].has_focus(), "Escape leaves name entry without closing kits")
	panel._rename()
	_tap(JOY_BUTTON_B)
	_check(panel._rows[2][0].has_focus(), "B leaves keyboard")
	_tap(JOY_BUTTON_B)
	_check(menu._kits_btn.has_focus(), "B returns from saved kits")
	await process_frame
	_tap(JOY_BUTTON_A)
	panel = menu.get_child(-1)
	panel._rename()
	await process_frame
	await process_frame
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_A)
	_check(panel._rows[0][0].text == "1" and panel._body.get_global_rect().end.y <= 720, "controller clears and types at 720p")
	panel._rows[-2][0].pressed.emit()
	panel._apply()
	await process_frame
	_check(config.selected_map_id == "bio_vault" and config.starting_primary == "M870"
		and config.character_gender == "Woman" and config.character_skin == "Biomech Infiltrator", "apply leaves cosmetics unchanged")
	options.read_config(ConfigFile.new())
	profile.load_profile()
	_check(options.kits[0].title == "1" and "TERMINATOR" in options.preview(1), "rename and overwrite survive reload")
	# An ENet client has no authority over the lobby, including the arena.
	var client := ENetMultiplayerPeer.new()
	_check(client.create_client("127.0.0.1", 65530) == OK, "client peer created")
	root.multiplayer.multiplayer_peer = client
	options.apply(1)
	_check(config.game_mode == "ffa" and config.selected_map_id == "bio_vault"
		and config.bot_difficulty == "veteran" and config.starting_primary == "AR-15",
		"client only applies opening gun")
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	client.close()
	options.apply(1)
	_check(config.game_mode == "tdm" and config.friendly_fire and config.player_team == "biomech"
		and config.selected_map_id == "foundry_09" and config.bot_difficulty == "terminator", "team rules restored")
	menu._load_selections_from_config()
	var original: Dictionary = config.operator_for_profile()
	menu._practice_btn.grab_focus()
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(menu._practice_options_btn.has_focus() and menu._practice_btn.get_global_rect().end.x <= menu._practice_options_btn.position.x, "practice options beside guided start")
	_tap(JOY_BUTTON_A)
	await process_frame
	_tap(JOY_BUTTON_A)
	_check(not options.show_timer, "timer disabled by controller")
	_tap(JOY_BUTTON_B)
	_check(menu._practice_options_btn.has_focus(), "B returns from Practice Options")
	await process_frame
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	await scene_changed
	await process_frame
	await process_frame
	var drill := current_scene.get_node("Sector7Practice")
	var player := current_scene.get_node("Player")
	_check(player.position.z < -20 and not drill._marker.visible and not "Target" in drill._header.text
		and drill._direction == "" and current_scene.has_node("Pickup_0")
		and not drill._crate.is_in_group("pickup"), "new start without route, radar blip or timer")
	drill.elapsed = 62.0
	player.global_position = drill._crate.global_position
	# Pickup contact is reported by physics. Headless rendering can submit
	# many process frames without a single physics tick.
	for i in 10:
		await physics_frame
		if paused:
			break
	_check(paused and options.last_crate_seconds >= 62 and not current_scene.has_node("Bot_0"), "real pickup records time without combat")
	if paused:
		var result: Label = root.gui_get_focus_owner().get_parent().get_child(0)
		_check(result.text == "SECTOR 7   /   CRATE FOUND", "hidden timer stays hidden on completion")
	var cfg := ConfigFile.new()
	cfg.load(profile.PROFILE_PATH)
	# Text serialization can round the final digits of a fractional second.
	var saved_seconds: Variant = cfg.get_value("practice", "last_crate_seconds")
	_check(options.last_crate_seconds >= 62 and saved_seconds is float and is_finite(saved_seconds)
		and absf(saved_seconds - options.last_crate_seconds) <= 1e-10
		and cfg.get_value("operator", "selected_map") == original.selected_map
		and config.operator_for_profile() == original, "record saves outside career and temporary setup")
	paused = false
	quit(1 if failures else 0)
