extends Node
## Run through tests/run_admission_test.py with an isolated loopback directory.

var codes: Array[String] = []
var errors: Array[String] = []
var successes := 0
var failures := 0
var failed := false


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var base := "http://127.0.0.1:" + args[0]
	var port := int(args[1])
	NetworkManager.room_code_ready.connect(func(code: String): codes.append(code))
	NetworkManager.room_code_failed.connect(func(reason: String): errors.append(reason))
	NetworkManager.connection_failed.connect(func(_reason: String): failures += 1)
	NetworkManager.connection_succeeded.connect(_joined)
	var directories: Array = []
	NetworkManager.public_servers_updated.connect(func(rooms): directories.append(rooms))
	NetworkManager.room_client.list_public_rooms(base + "/old")
	await get_tree().create_timer(0.05).timeout
	NetworkManager.room_client.cancel_public_list()
	NetworkManager.room_client.list_public_rooms(base + "/new")
	await get_tree().create_timer(0.55).timeout
	check(directories == [[{"code": "S7-2222"}]], "only the reopened directory responds")
	for path in ["/old", "/error"]:
		GameConfig.room_server_url = base + path
		check(NetworkManager.host_with_room_code(port, "127.0.0.1") == OK, "host A")
		await get_tree().create_timer(0.18).timeout
		NetworkManager.disconnect_game()
		GameConfig.room_server_url = base + "/new"
		check(NetworkManager.host_with_room_code(int(args[2]), "127.0.0.1") == OK, "host B")
		NetworkManager.set_selected_map("foundry_09")
		await get_tree().create_timer(1.35).timeout
		check(codes == ["S7-2222"] and errors.is_empty() and GameConfig.active_room_code == "S7-2222",
				"only B completes after " + path)
		NetworkManager.disconnect_game()
		codes.clear()
		errors.clear()

	GameConfig.room_server_url = base
	NetworkManager.join_by_room_code("1234")
	await get_tree().create_timer(0.05).timeout
	check(NetworkManager.is_join_pending(), "lookup pending")
	NetworkManager.cancel_room_lookup()
	check(not NetworkManager.is_join_pending(), "lookup cancelled")
	NetworkManager.join_by_room_code("1234")
	await get_tree().create_timer(0.7).timeout
	check(errors.size() == 1 and errors[0].contains("not found") and not NetworkManager.is_multiplayer_active(),
			"cancelled same-code lookup cannot win retry")
	NetworkManager.disconnect_game()
	await _test_admission(port)
	print("ADMISSION COMPLETE")
	get_tree().quit(1 if failed else 0)


func _joined() -> void:
	successes += 1
	check(not NetworkManager.is_join_pending() and NetworkManager.players.has(multiplayer.get_unique_id()),
			"member before success")


func _test_admission(port: int) -> void:
	# A second MultiplayerAPI gives the host the same relative RPC path as the client.
	var fixture := Node.new()
	fixture.name = "Server"
	add_child(fixture)
	get_tree().set_multiplayer(SceneMultiplayer.new(), fixture.get_path())
	var host := preload("res://scripts/network_manager.gd").new()
	host.name = "NetworkManager"
	fixture.add_child(host)
	GameConfig.player_name = "Twin"
	check(host.host_game(port) == OK, "local listen host")
	# Simulate a handshake with no registration. An unrelated roster must not admit us.
	multiplayer.connected_to_server.disconnect(NetworkManager._on_connected_to_server)
	check(NetworkManager.join_game("127.0.0.1", port) == OK, "silent handshake")
	await get_tree().create_timer(0.3).timeout
	host._broadcast_roster()
	await get_tree().create_timer(0.2).timeout
	check(NetworkManager.is_join_pending() and successes == 0 and NetworkManager.players.is_empty(),
			"roster missing our ID ignored")
	await get_tree().create_timer(NetworkManager.JOIN_TIMEOUT).timeout
	check(failures == 1 and not NetworkManager.is_join_pending() and not NetworkManager.is_multiplayer_active(),
			"admission timed out once")
	# Keep the client waiting past the server deadline. Only the host can free this slot.
	check(NetworkManager.join_game("127.0.0.1", port) == OK, "second silent handshake")
	NetworkManager._join_timer.start(20.0)
	await get_tree().create_timer(NetworkManager.JOIN_TIMEOUT + 0.8).timeout
	check(failures == 2 and host.multiplayer.get_peers().is_empty() and not NetworkManager.is_join_pending(),
			"host evicted unregistered client")
	multiplayer.connected_to_server.connect(NetworkManager._on_connected_to_server)
	check(NetworkManager.join_game("127.0.0.1", port) == OK, "start cancellable join")
	NetworkManager.disconnect_game()
	await get_tree().create_timer(0.1).timeout
	check(not NetworkManager.is_join_pending() and failures == 2 and successes == 0, "silent cancellation")
	# Simulate the race where transport opens just before the lobby locks.
	host.match_state = host.MatchState.LOADING
	check(NetworkManager.join_game("127.0.0.1", port) == OK, "late join")
	await get_tree().create_timer(0.5).timeout
	check(successes == 0 and failures == 3 and host.players.size() == 1 and not NetworkManager.is_join_pending(),
			"late profile rejected")
	NetworkManager.disconnect_game()
	host.match_state = host.MatchState.LOBBY
	var lookup := NetworkManager.join_by_room_code("5555")
	check(NetworkManager.is_room_lookup_pending(lookup), "retry by code")
	await get_tree().create_timer(0.5).timeout
	host._broadcast_roster()
	await get_tree().create_timer(0.1).timeout
	check(successes == 1 and NetworkManager.players.size() == 2, "duplicate name admitted once")
	NetworkManager.disconnect_game()
	host.disconnect_game()
