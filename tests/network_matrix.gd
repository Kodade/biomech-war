extends Node
## One real ENet participant. The Python runner owns deadlines and stage barriers.
## Only the host drives outcomes. Each peer reports its own match_ended signal.

var role: String
var control: String
var result: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _run() -> void:
	# Remain alive through the arena scene change.
	reparent(get_tree().root)
	var args := OS.get_cmdline_user_args()
	role = args[0]
	control = args[1]
	if not OS.get_user_data_dir().begins_with(OS.get_environment("HOME") + "/"):
		return _fail("profile outside isolated home")
	GameConfig.player_name = "OPERATOR"
	MatchManager.match_ended.connect(_on_result)
	if role == "host":
		# host_game binds all interfaces. Keep this test private and let the OS
		# atomically allocate a free UDP port, then use normal roster registration.
		var peer := ENetMultiplayerPeer.new()
		peer.set_bind_ip("127.0.0.1")
		if peer.create_server(0, NetworkManager.get_max_remote_peers()) != OK:
			return _fail("listen failed")
		multiplayer.multiplayer_peer = peer
		NetworkManager.update_local_profile()
		NetworkManager.set_include_bots(false)
		NetworkManager.set_selected_map(args[3])
		NetworkManager.set_game_mode(args[4])
		print("PORT ", peer.host.get_local_port())
		while NetworkManager.players.size() != 3:
			await get_tree().process_frame
		NetworkManager.start_multiplayer_match()
	elif NetworkManager.join_game("127.0.0.1", args[2].to_int()) != OK:
		return _fail("join failed")

	if args[5] == "rematch":
		await _rehearse()
	else:
		await _round(args[3], args[4], args[5])
	get_tree().quit()


func _rehearse() -> void:
	# join_game returns before clients have received the complete roster.
	while NetworkManager.players.size() != 3:
		await get_tree().process_frame
	var connection := multiplayer.multiplayer_peer
	var local_id := multiplayer.get_unique_id()
	var roster := NetworkManager.players.keys()
	var disconnected := func(_id): _fail("disconnected during rematch")
	multiplayer.peer_disconnected.connect(disconnected)
	for mode in ["tdm", "ffa"]:
		var arena := "sector7_ruins" if mode == "tdm" else "foundry_09"
		if mode == "ffa" and role == "host":
			NetworkManager.set_selected_map(arena)
			NetworkManager.set_game_mode(mode)
			NetworkManager.start_multiplayer_match()
		await _round(arena, mode, "rematch", mode)
		if role == "host":
			NetworkManager.return_to_lobby()
		await get_tree().scene_changed
		if (get_tree().current_scene.scene_file_path != NetworkManager.MENU_SCENE
				or NetworkManager.match_state != NetworkManager.MatchState.LOBBY):
			return _fail("did not return to lobby")
		if multiplayer.multiplayer_peer != connection or multiplayer.get_unique_id() != local_id:
			return _fail("changed connection")
		if NetworkManager.players.size() != 3 or not NetworkManager.players.has_all(roster):
			return _fail("changed lobby roster")
		for pid in roster:
			if NetworkManager.players[pid].name != "OPERATOR":
				return _fail("changed callsign")
		if mode == "ffa":
			multiplayer.peer_disconnected.disconnect(disconnected)
		print("LOBBY ", mode)
		await _wait_for("resume" + mode)
	if role != "host":
		await _wait_for("host_exited")


func _round(map_id: String, mode: String, action: String, suffix := "") -> void:
	result = {}
	while not MatchManager.is_match_active():
		await get_tree().process_frame
	var arena := get_tree().current_scene
	if arena.scene_file_path != "res://scenes/%s.tscn" % map_id or GameConfig.game_mode != mode:
		return _fail("wrong arena or mode")
	for pid in NetworkManager.players:
		if not arena.has_node("Player_%d" % pid):
			return _fail("missing operator %d" % pid)
	if NetworkManager.players.size() != 3:
		return _fail("wrong roster size")
	if action == "rematch":
		var rows := MatchManager.get_scoreboard_sorted()
		if GameConfig.include_bots_in_mp or rows.size() != 3:
			return _fail("expected exactly three players and no bots")
		for row in rows:
			if row.kills != 0 or row.deaths != 0:
				return _fail("stale scores")
	print("READY", suffix, " ", multiplayer.get_unique_id())
	await _wait_for("play" + suffix)
	if role == "drop":
		NetworkManager.disconnect_game()
		print("DROPPED")
		get_tree().quit()
		return

	var departed := action == "drop"
	if departed:
		while NetworkManager.players.size() != 2:
			await get_tree().process_frame
		var missing := FileAccess.get_file_as_string(control.path_join("play")).to_int()
		while arena.has_node("Player_%d" % missing):
			await get_tree().process_frame
		if NetworkManager.players.has(missing) or not MatchManager.is_match_active():
			return _fail("disconnect did not preserve the match")
		print("REMOVED ", missing)

	if role == "host":
		if departed:
			await _wait_for("continue")
		if action == "rematch":
			_score_rehearsal()
		else:
			await _finish(arena)
	while result.is_empty():
		await get_tree().process_frame
	if MatchManager.is_match_active():
		return _fail("match still active")
	if role == "host" and NetworkManager.match_state != NetworkManager.MatchState.POST_MATCH:
		return _fail("host missed POST_MATCH")
	var scores := {}
	for row in MatchManager.get_scoreboard_sorted():
		scores[row.id] = [row.name, row.team, row.kills, row.deaths]
	result.scores = scores
	result.teams = MatchManager.team_scores
	if GameConfig.is_coop():
		result.lives = MatchManager.squad_lives
		result.wave = MatchManager.current_wave
	print("RESULT", suffix, " ", JSON.stringify(result))
	await _wait_for("finish" + suffix)


# The lone Biomech wins TDM. Their opponent then wins FFA.
func _score_rehearsal() -> void:
	var guests := multiplayer.get_peers()
	if NetworkManager.get_player_team(guests[0]) != "biomech":
		guests.reverse()
	var rival := "peer:%d" % guests[0]
	var ally := "peer:%d" % guests[1]
	if GameConfig.is_tdm():
		_score("peer:1", rival, 1)
		_score(ally, rival, 2)
		_score(rival, "peer:1", 4)
	else:
		_score(rival, ally, 1)
		_score("peer:1", rival, 2)
		_score(ally, "peer:1", 4)
	MatchManager.time_left = 0.1


func _score(killer: String, victim: String, count: int) -> void:
	for i in count:
		MatchManager.record_kill_by_id(killer, victim)


func _finish(arena: Node) -> void:
	if GameConfig.is_coop():
		var operator := arena.get_node("Player_1")
		while operator.is_spawn_protected() or not arena.has_node("WaveBot_1_2"):
			await get_tree().process_frame
		var bot := arena.get_node("WaveBot_1_1")
		if not bot.apply_damage(500.0, true, false, operator):
			return _fail("bot damage rejected")
		# Spend the shared reserve through the normal replicated life API.
		# The next operator death must trigger the squad defeat.
		for i in range(9):
			if not MatchManager.consume_squad_life():
				return _fail("expected nine squad lives")
		if not operator.apply_damage(500.0, false, true, arena.get_node("WaveBot_1_2")):
			return _fail("operator damage rejected")
		return

	# Score real host events up to the limit, without waiting for respawn timers.
	for pid in NetworkManager.players:
		if pid == 1 or (GameConfig.is_tdm() and NetworkManager.get_player_team(pid) != "biomech"):
			continue
		for i in range(MatchManager.get_kill_limit()):
			MatchManager.record_kill_by_id("peer:%d" % pid, "peer:1")
		return
	_fail("no opponent")


func _on_result(winner: String, won: bool) -> void:
	if not result.is_empty():
		return _fail("duplicate match result")
	result = {"winner": winner, "won": won}


func _wait_for(stage: String) -> void:
	while not FileAccess.file_exists(control.path_join(stage)):
		await get_tree().process_frame


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
