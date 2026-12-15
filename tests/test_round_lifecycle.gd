extends SceneTree
## Run two headless processes with isolated homes, host first, then client:
## godot --headless --path . -s tests/test_round_lifecycle.gd -- host 24621
## godot --headless --path . -s tests/test_round_lifecycle.gd -- client 24621
## Repeat with "dedicated" instead of "host". The server never registers a room.

var nm: Node
var mm: Node
var failed := false
var initial_id := 0
var rounds_played := 0
var results_seen := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok


func _run() -> void:
	nm = root.get_node("NetworkManager")
	mm = root.get_node("MatchManager")
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		print("Expected host|dedicated|client and port")
		quit(1)
		return
	create_timer(25.0).timeout.connect(_timeout)
	var port := args[1].to_int()
	if args[0] == "client":
		nm.match_state_changed.connect(_client_state)
		_check(nm.join_game("127.0.0.1", port) == OK, "client connects")
		return

	nm.is_dedicated_server = args[0] == "dedicated"
	nm.dedicated_post_match_delay = 0.4
	_check(nm.host_game(port) == OK, "host listens")
	print("PORT ", get_multiplayer().multiplayer_peer.host.get_local_port())
	# Keep a sentinel code in memory with all room-service calls disabled.
	nm.room_client = null
	root.get_node("GameConfig").active_room_code = "S7-TEST"
	nm.set_include_bots(false)
	nm.set_game_mode("coop")
	while nm.players.size() < (1 if nm.is_dedicated_server else 2):
		await process_frame
	initial_id = get_multiplayer().get_peers()[0]
	nm.set_game_mode("tdm")
	if not nm.is_dedicated_server:
		_check(nm.start_block_reason() == "", "Co-op to TDM splits the roster")
		var teams: Dictionary = nm.players.duplicate(true)
		nm.set_game_mode("ffa")
		nm.set_game_mode("tdm")
		_check(nm.players == teams, "existing split preserved")
		nm.set_local_team(nm.get_player_team(initial_id))
	nm.start_multiplayer_match()
	_check(nm.start_block_reason() != "" and nm.get_match_state_name() == "lobby", "one-sided TDM blocked")
	nm.set_include_bots(true)
	_check(nm.start_block_reason() == "", "bots can fill the empty team")

	for map_id in ["sector7_ruins", "bio_vault"]:
		nm.set_selected_map(map_id)
		nm.start_multiplayer_match()
		_check(nm._waiting_for_arena.has(1), "server must load even without an avatar")
		while nm._waiting_for_arena.has(1):
			await process_frame
		nm._mark_loaded(initial_id, nm._round_id - 1)
		nm._rpc_begin_round(nm._round_id - 1)
		nm._rpc_return_to_lobby(nm._round_id - 1)
		nm.arena_loaded()
		nm.return_to_lobby()
		_check(nm.get_match_state_name() == "loading", "duplicate and stale readiness ignored")
		_check(not mm.is_match_active() and not current_scene.has_node("Bot_0") and not current_scene.has_node("Player_%d" % initial_id), "no clock or actors while client loads")
		while nm.get_match_state_name() == "loading":
			await process_frame
		_check(mm.is_match_active() and current_scene.has_node("Bot_0"), "released match with bots")
		_check(current_scene.scene_file_path.get_file().get_basename() == map_id, "selected arena loaded")
		_check(current_scene.has_node("Player_1") != nm.is_dedicated_server, "correct server avatar policy")
		await create_timer(0.25).timeout
		mm.rpc("_rpc_end_match", "DRAW", "")
		_check(nm.get_match_state_name() == "post_match", "host saw result")
		nm.return_to_lobby()
		if nm.is_dedicated_server:
			_check(nm.get_match_state_name() == "post_match", "dedicated waits for recycle")
		await _wait_for_menu()
		_check(nm.players.has(initial_id) and nm.is_joinable(), "same client in reopened lobby")
		_check(root.get_node("GameConfig").active_room_code == "S7-TEST", "room code retained")
		nm._rpc_load_arena(nm._round_id, nm.ARENA_SCENE)
		_check(nm.get_match_state_name() == "lobby", "old load ignored")

	# The client deliberately stalls again. Shorten only the test server's timer.
	nm._load_timer.wait_time = 0.2
	nm.start_multiplayer_match()
	await _wait_for_menu()
	_check(not mm.is_match_active() and nm.players.has(initial_id), "timeout safely returned to lobby")
	nm._load_timer.wait_time = 10.0
	nm.set_include_bots(false)
	nm.set_game_mode("coop")
	nm.set_game_mode("tdm")
	if nm.is_dedicated_server:
		nm.set_include_bots(true)
	nm.start_multiplayer_match()
	while nm.players.has(initial_id):
		await process_frame
	await _wait_for_menu()
	_check(nm.is_joinable() and not mm.is_match_active(), "disconnect during load cancels unplayable round")
	_finish()


func _wait_for_menu() -> void:
	while nm.get_match_state_name() != "lobby" or current_scene == null or current_scene.scene_file_path != nm.MENU_SCENE:
		await process_frame


func _client_state(_state: int) -> void:
	match nm.get_match_state_name():
		"loading":
			if initial_id == 0:
				initial_id = get_multiplayer().get_unique_id()
			_check(initial_id == get_multiplayer().get_unique_id(), "peer ID retained")
			if nm._round_id == 4:
				_check(rounds_played == 2 and results_seen == 2, "timeout never entered play")
				_finish.call_deferred()
				return
			# Simulate a slower machine before the deferred scene change.
			OS.delay_msec(750)
		"playing":
			rounds_played += 1
			var expected := "sector7_ruins" if rounds_played == 1 else "bio_vault"
			_check(current_scene.scene_file_path.get_file().get_basename() == expected, "client loaded " + expected)
		"post_match":
			results_seen += 1
			nm.return_to_lobby()
			_check(nm.get_match_state_name() == "post_match", "client cannot reopen the lobby")
		"lobby":
			_check(not mm.is_match_active(), "client clock stopped")


func _timeout() -> void:
	print("FAIL lifecycle test timed out in ", nm.get_match_state_name())
	quit(1)


func _finish() -> void:
	root.get_node("GameConfig").active_room_code = ""
	nm.room_client = nm.get_node("RoomCodeClient")
	nm.disconnect_game()
	print("RESULT: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
