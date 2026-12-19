extends SceneTree
## Use an isolated home. Run without arguments for solo, then in two processes
## with -- host 24632 and -- client 24632 for a real ENet rematch.

var config: Node
var network: Node
var manager: Node
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	failed = failed or not ok


func _run() -> void:
	config = root.get_node("GameConfig")
	network = root.get_node("NetworkManager")
	manager = root.get_node("MatchManager")
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		await _solo()
	else:
		create_timer(30).timeout.connect(func(): quit(1))
		await _online(args[0] == "host", args[1].to_int())
	print("RESULT: ", "FAIL" if failed else "PASS")
	quit(int(failed))


func _solo() -> void:
	var profile := root.get_node("ProfileManager")
	var path: String = profile.PROFILE_PATH
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	var career: Dictionary = profile.get_career_stats()
	var played: int = profile.short_results.played
	_check(config.round_preset == "classic" and config.bot_count == 5, "Classic defaults")
	network.set_round_settings("unknown", 2)
	network.set_round_settings("short", 6)
	_check(config.round_preset == "classic" and config.bot_count == 5, "Invalid settings rejected")
	network.set_game_mode("ffa")
	await _load(network.MENU_SCENE)
	var menu := current_scene
	menu._on_quick_customize_pressed()
	menu._preset_btn.select(1)
	menu._preset_btn.item_selected.emit(1)
	menu._count_btn.select(2)
	menu._count_btn.item_selected.emit(2)
	_check(menu._rules_label.text.contains("4 MIN") and config.bot_count == 2, "Setup changes rules")
	for pair in [[menu._mode_btn, menu._preset_btn], [menu._difficulty_btn, menu._count_btn]]:
		_check(pair[0].get_node(pair[0].focus_neighbor_right) == pair[1], "D-pad reaches selector")
		_check(menu._menu_scroll.get_global_rect().encloses(pair[1].get_global_rect()), "Selector fits 720p")
	config.begin_practice()
	manager.start_match()
	_check(manager.time_left == 0 and not config.is_short_round(), "Practice ignores preset")
	config.begin_skirmish()
	_check(config.competitive_bot_count() == 5 and not config.is_short_round(), "Skirmish keeps five bots")
	profile.record_match_result(1, 0, true, "sector7_ruins")
	config.clear_solo_session()
	manager.stop_match()
	_check(config.is_short_round() and config.bot_count == 2, "Temporary settings restored")

	for map_id in ["sector7_ruins", "foundry_09", "bio_vault", "deadlock_bridge"]:
		config.selected_map_id = map_id
		await _load("res://scenes/%s.tscn" % map_id)
		_check(get_nodes_in_group("biomech_bot").size() == 2, map_id + " has two bots")
		_check(manager.time_left > 238 and manager.time_left <= 240, "Four-minute clock")
		for i in 9:
			manager.record_kill("YOU", "Target")
		_check(manager.is_match_active(), "Nine kills still playing")
		manager.record_kill("YOU", "Target")
		_check(not manager.is_match_active(), "Ten kills ends FFA")
		await process_frame

	network.set_round_settings("short", 0)
	await _load("res://scenes/deadlock_bridge.tscn")
	_check(get_nodes_in_group("biomech_bot").is_empty(), "Zero-bot solo warm-up")
	manager._process(241.0)
	_check(profile.short_results.played == played + 4, "No free win for an empty arena")
	await process_frame
	network.set_game_mode("tdm")
	await _load("res://scenes/deadlock_bridge.tscn")
	var bot := current_scene.get_node("Bot_0")
	_check(bot.team_id != config.player_team and not current_scene.has_node("Bot_1"), "Solo TDM opponent")
	for i in 14:
		manager.record_kill_by_id(manager.get_local_entity_id(), "bot:Bot_0")
	_check(manager.is_match_active(), "Fourteen kills still playing")
	manager.record_kill_by_id(manager.get_local_entity_id(), "bot:Bot_0")
	_check(not manager.is_match_active(), "Fifteen kills ends TDM")
	await process_frame

	network.set_game_mode("coop")
	await _load("res://scenes/deadlock_bridge.tscn")
	var director := current_scene.get_node("WaveDirector")
	director._on_start_delay_timeout()
	for wave in range(1, 4):
		_check(manager.current_wave == wave, "Started wave %d" % wave)
		var enforcers := 0
		while not director._active_bots.is_empty():
			var enemy: Node = director._active_bots.front()
			enforcers += int(enemy.bot_tier == "enforcer")
			enemy.bot_eliminated.emit(enemy)
			enemy.free()
		_check(enforcers == int(wave == 3), "Enforcer only in wave three")
		if wave < 3:
			director._on_intermission_timeout()
	_check(director.get_upcoming_wave_summary().is_empty(), "No fourth wave preview")
	_check(manager._player_won and manager.current_wave == 3, "Sampler ends at three")
	await process_frame
	profile.load_profile()
	_check(profile.get_career_stats() == career, "Classic career and Continue unchanged")
	_check(profile.short_results.played == played + 6 and profile.short_results.best_wave == 3, "Separate saved results")
	network.set_round_settings("classic", 5)
	_check(config.wave_limit() == 10, "Full survival restored")
	network.set_game_mode("tdm")
	manager.start_match()
	_check(manager.get_kill_limit() == 35 and manager.time_left == 600, "Classic TDM restored")
	manager.stop_match()
	if existed:
		FileAccess.open(path, FileAccess.WRITE).store_buffer(backup)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _load(path: String) -> void:
	change_scene_to_file(path)
	await scene_changed
	await process_frame
	await process_frame


func _online(host: bool, port: int) -> void:
	if host:
		_check(network.host_game(port) == OK, "Host listening")
		print("PORT ", root.multiplayer.multiplayer_peer.host.get_local_port())
		network.set_game_mode("tdm")
		network.set_round_settings("short", 2)
	else:
		network.set_round_settings("classic", 4)
		_check(network.join_game("127.0.0.1", port) == OK, "Joining host")
	while network.players.size() != 2:
		await process_frame
	if not host:
		network.set_round_settings("classic", 1)
		_check(config.is_short_round() and config.bot_count == 2, "Client cannot change rules")
	for short in [true, false]:
		if host:
			if not short:
				network.set_round_settings("classic", 0)
			network.start_multiplayer_match()
		while network.get_match_state_name() != "playing":
			await process_frame
		network.set_round_settings("short", 5)
		_check(manager.get_kill_limit() == (15 if short else 35), "Synced score limit")
		_check(absf(manager.time_left - (240 if short else 600)) < 3, "Synced timer")
		_check(get_nodes_in_group("biomech_bot").size() == (2 if short else 0), "Synced bot count")
		if host:
			await create_timer(0.3).timeout
			manager._process(601.0)
		while network.get_match_state_name() != "post_match":
			await process_frame
		if host:
			await create_timer(0.3).timeout
			network.return_to_lobby()
		await scene_changed
		_check(network.players.size() == 2, "Rematch keeps roster")
	# Switch modes without reconnecting. The solo test exercises each spawn.
	if host:
		network.set_game_mode("coop")
		network.set_round_settings("short", 3)
		network.start_multiplayer_match()
	while network.get_match_state_name() != "playing":
		await process_frame
	_check(config.is_coop() and config.wave_limit() == 3, "Synced sampler")
	if host:
		await create_timer(0.3).timeout
		manager.end_coop_match(true, 3)
	while network.get_match_state_name() != "post_match":
		await process_frame
	_check(manager.current_wave == 3 and manager._player_won, "Replicated sampler win")
	if host:
		while network.players.size() == 2:
			await process_frame
	network.disconnect_game()
	if not host:
		_check(config.bot_count == 4 and not config.is_short_round(), "Disconnect restores local rules")
