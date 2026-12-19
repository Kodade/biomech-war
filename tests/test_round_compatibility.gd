extends SceneTree
## Use the same absolute -s path in two Godot processes with isolated homes.
## Set --path to the current project on one side and imported f83050b on the
## other. Pass -- host <port> and -- client <port>, then reverse the builds.

const ORDER := ["sector7_ruins", "foundry_09", "bio_vault"]
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok


func _run() -> void:
	var network := root.get_node("NetworkManager")
	var config := root.get_node("GameConfig")
	var manager := root.get_node("MatchManager")
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		var clean: Dictionary = network._sanitize_profile({
			"round_protocol": true, "round_rules": {"preset": "short", "count": 2},
		}, 2)
		_check(not clean.has("round_rules") and clean.round_protocol == 0, "Reject profile rules and malformed version")
		_check(network._sanitize_profile({"rotation_protocol": true}, 2).rotation_protocol == 0, "malformed vote version")
		_check(network._sanitize_profile({}, 3).rotation_protocol == 0, "legacy peers receive no ballot")
		_check(network._sanitize_profile({}, 3).round_protocol == 0, "Legacy profile defaults")
		_check(network._sanitize_profile(network._build_local_profile(), 4).round_protocol == 1, "Current profile")
		quit(int(failed))
		return

	create_timer(35).timeout.connect(func():
		printerr("Timed out in ", network.get_match_state_name())
		quit(1)
	)
	var host := args[0] == "host"
	var current := network.has_method("set_round_settings")
	var port := args[1].to_int()
	if host:
		network.set_game_mode("ffa")
		_check(network.host_game(port) == OK, "Listen")
	else:
		if current:
			network.set_round_settings("short", 2)
		_check(network.join_game("127.0.0.1", port) == OK, "Join")
	while network.players.size() != 2:
		await process_frame
	_check(not network.is_join_pending(), "Roster confirmed")

	if host and current:
		# Unsupported rules must never send either build into loading.
		for trial in [["ffa", "short", 5], ["tdm", "classic", 2], ["coop", "short", 5], ["signal_theft", "classic", 5]]:
			network.set_game_mode(trial[0])
			network.set_round_settings(trial[1], trial[2])
			network.start_multiplayer_match()
			_check(network.start_block_reason().contains("update") and network.get_match_state_name() == "lobby", "Update required for %s" % str(trial))
		network.set_round_settings("classic", 5)
		network.set_game_mode("ffa")
		if "rotation" in network:
			network.rotation.start(ORDER)
			_check(network.rotation._voters().is_empty(), "old guest remains outside vote RPCs")

	var modes := ["ffa", "tdm", "coop"]
	for mode in modes:
		if host:
			network.set_game_mode(mode)
			network.set_include_bots(mode != "tdm")
			_check(network.start_block_reason() == "", "Compatible " + mode)
			network.start_multiplayer_match()
		while network.get_match_state_name() != "playing":
			await process_frame
		_check(config.game_mode == mode and manager.is_match_active(), "Deployed " + mode)
		if host and current and "rotation" in network:
			_check(config.selected_map_id == ORDER[modes.find(mode)], "legacy guest follows host rotation")
		if current:
			_check(not config.is_short_round(), "Classic overrides local preset")
		if mode == "coop":
			_check(current_scene.has_node("WaveDirector"), "Survival director")
		else:
			_check(manager.time_left > 590 and manager.get_kill_limit() == (25 if mode == "ffa" else 35), "Classic clock and limit")
			_check(get_nodes_in_group("biomech_bot").size() == (5 if mode == "ffa" else 0), "All or no bots")
		if host:
			await create_timer(0.4).timeout
			if mode == "coop":
				manager.end_coop_match(false, 1)
			else:
				manager._process(601.0)
		while network.get_match_state_name() != "post_match":
			await process_frame
		if host:
			if current and "rotation" in network and mode != "coop":
				network.rotation.cast(network._round_id, 0)
				_check(network.rotation.count(0) == 1, "host can vote with a legacy guest")
			await create_timer(0.3).timeout
			network.return_to_lobby()
		await scene_changed
		_check(network.players.size() == 2, "Rematch retains both peers")
	if host:
		while network.players.size() == 2:
			await process_frame
	network.disconnect_game()
	if current and not host:
		_check(config.is_short_round() and config.bot_count == 2, "Disconnect restores local settings")
	quit(int(failed))
