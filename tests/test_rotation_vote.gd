extends "res://tests/playtest_lobby.gd"
## GODOT=/path/to/godot node tests/playtest_lobby.js --rotation
## Real ENet peers, one connection, distinct local profiles, three arena loads.

var series
var teams := {}
const ORDER := ["sector7_ruins", "foundry_09", "deadlock_bridge"]
const PLAYED := ["sector7_ruins", "bio_vault", "deadlock_bridge"]


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	host = args[0] == "host"
	sync_dir = args[1]
	root.size = Vector2i(1280, 720)
	network = root.get_node("NetworkManager")
	config = root.get_node("GameConfig")
	manager = root.get_node("MatchManager")
	profile = root.get_node("ProfileManager")
	series = network.rotation
	profile.comfort.large_text = true
	config.include_bots_in_mp = false
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	current_scene._on_quick_multiplayer_pressed()
	_check(not series.supports("signal_theft") and series.supports("coop"), "mode gate")
	_check(not series.valid(["x", "x", "x"]) and not series.valid(ORDER.slice(0, 2)), "bad order")
	if host:
		_check(network.host_game(int(args[3])) == OK, "host")
		await _sync("listening")
	else:
		await _sync("listening")
		_check(network.join_game("127.0.0.1", int(args[3])) == OK, "join")
	while network.players.size() != 2:
		await process_frame
	peer_id = root.multiplayer.get_unique_id()
	var editor = current_scene._rotation_editor
	_check(editor.is_visible_in_tree() == host and series.itinerary.is_empty(), "opt-in host only")
	_check(current_scene._trials_btn.visible == host, "only the host can open online trials")
	await _sync("ready")
	if host:
		network.set_game_mode("tdm")
		network.set_friendly_fire(true)
		network.set_bot_difficulty("recruit")
		editor.toggle.pressed.emit()
		editor.slots[2].item_selected.emit(3)
		_check(profile.load_rotation() != ORDER, "draft auto-saved")
		await _navigate(KEY_DOWN)
		_check(editor.slots[1].has_focus(), "keyboard slot navigation")
		await _navigate(KEY_DOWN)
		await _navigate(KEY_DOWN)
		_check(editor.save.has_focus(), "keyboard save navigation")
		await process_frame
		await process_frame
		_check(current_scene._mp_scroll.get_global_rect().encloses(editor.save.get_global_rect()), "save clipped")
		editor.save.pressed.emit()
		_check(profile.load_rotation() == ORDER, "save failed")
		var options = profile.deployment_options
		options.kits[0].merge(options.current_setup(), true)
		options.kits[0].selected_map = ORDER[1]
		options.kits[0].starting_primary = "M24"
		current_scene._open_deployment_panel(false)
		var panel = current_scene.get_child(-1)
		await process_frame
		_check(panel._rows[1][0].text.contains("Keep rotation arena"), "host sees kit restriction")
		panel._rows[1][0].pressed.emit()
		await process_frame
		_check(config.selected_map_id == ORDER[0] and config.starting_primary == "M24", "saved kit honors rotation lock")
		current_scene._select_map_dropdown_by_id(ORDER[1])
		current_scene._apply_selections_to_config()
		_check(config.selected_map_id == ORDER[0], "kit and selector cannot override rotation")
	else:
		_check(series.host_supports_votes, "host advertises rotation support")
	for i in 3:
		await _round(i)
	_check(series.itinerary.is_empty() and profile.matches_played == 3, "rotation did not finish")
	_check((profile.load_rotation() == ORDER) == host, "local save lost or leaked")
	if host:
		_check(not current_scene._map_btn.disabled, "manual map still locked")
	await _sync("finish")
	await _disconnect_round()
	print("PASS rotation vote")
	quit()


func _round(i: int) -> void:
	await _sync("deploy%d" % i)
	if host:
		current_scene._start_btn.pressed.emit()
	await scene_changed
	while network.get_match_state_name() != "playing":
		await process_frame
	_check(current_scene.has_node("Player_%d" % peer_id), "local spawn after loading")
	_check(current_scene.scene_file_path == MAPS.get_scene_path(PLAYED[i]), "wrong arena")
	_check(config.game_mode == "tdm" and config.friendly_fire and config.bot_difficulty == "recruit"
			and not config.include_bots_in_mp, "host settings lost")
	for id in network.players:
		if i == 0:
			teams[id] = network.get_player_team(id)
		_check(teams[id] == network.get_player_team(id), "team changed")
	_check(series.votes.is_empty(), "stale votes")
	if host:
		series.cast(network._round_id, 0)
		_check(series.votes.is_empty(), "early vote")
	await _sync("playing%d" % i)
	if host:
		manager.time_left = 0.1
	while manager.is_match_active():
		await process_frame
	await process_frame
	await process_frame
	var hud = current_scene.get_node("Player_%d" % peer_id).hud
	_check(root.get_visible_rect().encloses(hud._end_panel.get_global_rect()), "results clipped")
	_check((hud._ballot != null) == (i < 2), "ballot visibility")
	if i < 2:
		var id: int = network._round_id
		_check(PLAYED[i] not in series.choices, "immediate repeat")
		_check(series.choices[0] == ORDER[i + 1], "wrong default")
		_check(hud._ballot.buttons[0].has_focus(), "vote focus")
		await _navigate(KEY_RIGHT, true)
		_check(hud._ballot.buttons[1].has_focus(), "pad vote navigation")
		await _navigate(KEY_DOWN)
		_check(hud._end_main_menu_btn.has_focus(), "leave unreachable")
		if host:
			series._accept(1, id - 1, 1)
			_check(series.votes.is_empty(), "host accepted a stale vote")
			series._accept(999, id, 1)
			_check(series.votes.is_empty(), "unregistered voter")
		await _sync("vote%d" % i)
		if not host:
			series.cast(id - 1, 0)
			series.cast(id, 2)
			hud._ballot.buttons[1].pressed.emit()
			series.cast(id, 0)
		elif i == 1:
			hud._ballot.buttons[0].pressed.emit()
		while series.votes.size() < i + 1:
			await process_frame
		_check(series.count(1) == 1 and series.count(0) == i, "duplicate or stale vote")
	await _sync("results%d" % i)
	if host:
		hud._play_again_btn.pressed.emit()
		network.return_to_lobby()
	await scene_changed
	await process_frame
	_check(network.players.size() == 2 and root.multiplayer.get_unique_id() == peer_id, "group lost")
	_check(series.votes.is_empty() and series.choices.is_empty(), "ballot not cleared")
	_check(profile.matches_played == i + 1, "duplicate result")
	print("Lobby after ", PLAYED[i])


# A second series exercises the real disconnect handler and zero-vote fallback.
func _disconnect_round() -> void:
	if host:
		network.rotation.start(profile.load_rotation())
		current_scene._start_btn.pressed.emit()
	await scene_changed
	while network.get_match_state_name() != "playing":
		await process_frame
	await _sync("last")
	if host:
		manager.time_left = 0.1
	while manager.is_match_active():
		await process_frame
	if not host:
		series.cast(network._round_id, 1)
		while series.count(1) != 1:
			await process_frame
		network.leave_game()
		return
	var voting_peer: int = teams.keys().max()
	while network.players.size() != 1:
		await process_frame
	series._accept(voting_peer, network._round_id, 1)
	_check(series.votes.is_empty(), "disconnected vote retained or accepted late")
	network.return_to_lobby()
	await scene_changed
	_check(config.selected_map_id == ORDER[1], "empty vote changed order")
	network.leave_game()


func _navigate(key: Key, pad := false) -> void:
	var event
	if pad:
		event = InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_DPAD_RIGHT
	else:
		event = InputEventKey.new()
		event.keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	await process_frame
