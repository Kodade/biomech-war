extends SceneTree
## Run alone for solo. For loopback, run three isolated copies with
## -- host <port> and two with -- client <port>.
var failures := 0
var mm: Node
var nm: Node
var config: Node
var winner := ""


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	else:
		print("PASS ", label)


func _run() -> void:
	mm = root.get_node("MatchManager")
	nm = root.get_node("NetworkManager")
	config = root.get_node("GameConfig")
	mm.match_ended.connect(func(team, _won): winner = team)
	create_timer(35).timeout.connect(func(): printerr("timeout"); quit(1))
	var args := OS.get_cmdline_user_args()
	if args.size() == 2:
		await _network(args[0], args[1].to_int())
	else:
		await _solo()
	print("RESULT: ", "FAIL" if failures else "PASS")
	quit(1 if failures else 0)


func _solo() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	var profile := root.get_node("ProfileManager")
	nm.set_game_mode("tdm")
	nm.set_selected_map("bio_vault")
	profile.save_profile()
	current_scene.open_field_trials()
	current_scene.get_node("FieldTrials").find_child("Signal", true, false).pressed.emit()
	profile.save_profile()
	var saved := ConfigFile.new()
	saved.load("user://profile.cfg")
	check(saved.get_value("operator", "game_mode") == "tdm" and saved.get_value("operator", "selected_map") == "bio_vault", "trial preserves saved rules")
	check(config.is_signal_theft() and current_scene._map_btn.disabled, "trial selects and locks Deadlock")
	nm.set_selected_map("bio_vault")
	check(config.selected_map_id == "deadlock_bridge", "map lock enforced")
	config.player_team = "resistance"
	current_scene._on_deploy_pressed()
	await scene_changed
	await process_frame
	await physics_frame
	var game := current_scene.get_node("SignalTheft")
	var player := current_scene.get_node("Player")
	var enemy := current_scene.get_node("Bot_0")
	var ally := current_scene.get_node("Bot_2")
	check(game.routes.roles.size() == 5 and game.routes.roles.values().has(0) and game.routes.roles.values().has(1), "occupy and guard")
	check(enemy.team_id != player.team_id and ally.team_id == player.team_id, "balanced sides")
	var before: float = enemy.position.z
	for frame in range(15):
		await physics_frame
	check(enemy.position.z > before, "live bot advances")
	game.set_physics_process(false)
	check(mm.time_left <= 300 and game.site == 0 and game.display.lamps[0].visible, "live deck")
	player._set_paused(true)
	await process_frame
	await process_frame
	check(not game.display.visible, "markers stay off pause menu")
	player._set_paused(false)
	await process_frame
	await process_frame
	check(game.display.visible and game.display.header.get_rect().end.y < player.hud._spawn_shield_panel.position.y,
		"resume restores markers above spawn badge")
	mm.record_kill_by_id("peer:1", enemy.get_entity_id(), "AR-15", false)
	check(mm.get_player_kills() == 1 and mm.get_team_score("resistance") == 0, "kills only affect personal stats")
	game._physics_process(1.0)
	check(game.points.resistance == 0, "empty")
	player.position = game.SITES[0]
	ally.position = player.position
	enemy.position = player.position + Vector3.DOWN * 5
	game._physics_process(1.0)
	check(game.points.resistance == 1, "no stacking or cross-floor contest")
	enemy.position = player.position
	game._physics_process(1.0)
	check(game.points.resistance == 1 and game.stats["peer:1"] == Vector2.ONE, "contests and hold time")
	enemy._dead = true
	game._physics_process(1.0)
	check(game.points.resistance == 2, "dead defenders excluded")
	enemy._dead = false
	player.position = Vector3(0, 0, 26)
	game.rotate_in = 11
	game._physics_process(1.0)
	check(game.warning_site() == 1 and game.display.header.text.contains("NEXT") and game.display.lamps[1].visible, "ten second warning")
	game.display._process(0.0)
	check(game.display.header.size.x < 1280 and game.display.next_marker.visible, "720p warning fits")
	for i in [1, 2, 3, 0]:
		game.rotate_in = 1
		game._physics_process(1.0)
		check(game.site == i and game.rotate_in == 45, "rotation %d" % i)
	game.send_ping(2, game.SITES[1])
	check(game.display.pings[1].label.text.contains("WEST SERVICE LOWER"), "landmark and floor")
	var overlay = game.display
	var camera: Camera3D = overlay.player.camera
	config.controls.assign("team_ping", 0, "k%d" % KEY_K)
	overlay._process(0.0)
	check("K / R3" in overlay.prompt.text and "[K] Ping" in config.controls.legend(false), "live rebound ping hints")
	config.controls.assign("team_ping", 0, "k%d" % KEY_T)
	var filter_before: bool = config.bodycam_filter
	for enabled in [true, false]:
		config.bodycam_filter = enabled
		for label in [overlay.marker, overlay.next_marker, overlay.pings[1].label]:
			check(label.get_parent() == overlay and overlay.layer > overlay.player.hud.layer, "marker above bodycam")
			for side in [-1, 1]:
				overlay._place(label, camera.to_global(Vector3(side * 100, 0, -1)), Vector2(1280, 720))
				check(Rect2(15, 0, 1250, 720).encloses(label.get_rect()), "edge marker inside viewport")
	config.bodycam_filter = filter_before
	game._last_ping.clear()
	game.send_ping(3, game.SITES[3])
	game._last_ping.clear()
	game.send_ping(99, Vector3.ZERO)
	check(game.display.pings.size() == 1 and game.display.pings[1].label.text.contains("AMMO"), "one static marker per sender")
	game.display._process(4.0)
	check(game.display.pings.is_empty(), "ping expiry")
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_RIGHT_STICK
	event.pressed = true
	root.push_input(event)
	game.display._process(0.45)
	event.pressed = false
	root.push_input(event)
	check(game.display.pings.has(1) and game.display.pings[1].label.text.contains("MOVE"), "hold R3 and release")
	game.display._process(4)
	game._last_ping.clear()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_T
	key.keycode = KEY_T
	key.pressed = true
	root.push_input(key)
	key.pressed = false
	root.push_input(key)
	check(game.display.pings.has(1) and game.display.pings[1].label.text.contains("MARK"), "tap T")
	game.points.biomech = game.points.resistance
	game.remaining = 0.1
	game._physics_process(0.1)
	check(game.overtime and game.site == 0 and game.remaining == 30, "neutral deck overtime")
	player.position = game.SITES[0]
	enemy.position = Vector3.ZERO
	game._physics_process(4.0)
	enemy.position = player.position
	game._physics_process(0.1)
	enemy.position = Vector3.ZERO
	game._physics_process(4.0)
	check(mm.is_match_active(), "interruption resets overtime")
	game._physics_process(1.0)
	check(winner == "RESISTANCE", "five continuous seconds")
	check(mm._scores["peer:1"].hold >= 11 and mm._scores["peer:1"].contest >= 1, "result statistics")
	await process_frame
	change_scene_to_file("res://scenes/deadlock_bridge.tscn")
	await scene_changed
	await process_frame
	game = current_scene.get_node("SignalTheft")
	game.remaining = 0.1
	game._physics_process(0.1)
	game._physics_process(30.0)
	check(winner == "DRAW", "overtime draw")
	await process_frame
	change_scene_to_file("res://scenes/deadlock_bridge.tscn")
	await scene_changed
	await process_frame
	game = current_scene.get_node("SignalTheft")
	game.remaining = 0.1
	game.points.biomech = 12
	game._physics_process(0.1)
	check(winner == "BIOMECH", "regulation leader wins")
	await process_frame
	nm.set_game_mode("tdm")
	change_scene_to_file("res://scenes/deadlock_bridge.tscn")
	await scene_changed
	await process_frame
	check(not current_scene.has_node("SignalTheft") and mm.time_left > 590, "classic bridge restored")


func _network(role: String, port: int) -> void:
	var host := role == "host"
	config.player_team = "resistance"
	if host:
		var peer := ENetMultiplayerPeer.new()
		peer.set_bind_ip("127.0.0.1")
		check(peer.create_server(port, 3) == OK, "loopback server")
		root.multiplayer.multiplayer_peer = peer
		print("PORT ", root.multiplayer.multiplayer_peer.host.get_local_port())
		nm.update_local_profile()
		nm.set_include_bots(false)
		nm.set_game_mode("signal_theft")
		while nm.players.size() < 3:
			await process_frame
		nm.is_public_room = true
		check(not nm.start_block_reason().is_empty(), "private rooms only")
		nm.is_public_room = false
		nm.start_multiplayer_match()
	else:
		check(nm.join_game("127.0.0.1", port) == OK, "join")
	while not mm.is_match_active():
		await process_frame
	var game := current_scene.get_node("SignalTheft")
	check(config.is_signal_theft() and nm.players.size() == 3, "private round")
	var original: String = mm.get_local_player_team()
	if host:
		game.send_ping(1, game.SITES[0])
		await create_timer(0.6).timeout
		game.points.resistance = 89
		current_scene.get_node("Player_1").position = game.SITES[0]
	else:
		game.send_ping(2, game.SITES[1])
		game._physics_process(300.0)
		check(game.remaining > 295.0, "client cannot advance clock")
	while winner.is_empty():
		await process_frame
	check(winner == "RESISTANCE" and mm.get_team_score("resistance") == 90, "final replicated score")
	check(game.display.pings.has(1) == (original == "resistance"), "team ping filtering")
	for pid in nm.players:
		check(game.display.pings.has(pid) == (nm.get_player_team(pid) == original), "peer %d ping visibility" % pid)
	check(game.stats["peer:1"].x >= 0.99, "hold replicated before result")
	if host:
		await create_timer(0.4).timeout
		nm.return_to_lobby()
	while nm.match_state != nm.MatchState.LOBBY or nm.get_player_team(root.multiplayer.get_unique_id()) == original:
		await process_frame
	check(nm.players.size() == 3, "same lobby swapped sides")
	while current_scene == null or current_scene.scene_file_path != nm.MENU_SCENE:
		await process_frame
	check(current_scene._lobby_header.text.contains("SIGNAL THEFT / 5 MIN / 90 POINTS"), "objective lobby on every peer")
	check(current_scene._trials_btn.visible == host and current_scene._count_btn.disabled != host, "only host changes trials and bots")
	check(current_scene._team_btn.selected == int(original == "resistance"), "swapped side selected")
	winner = ""
	if host:
		await create_timer(0.8).timeout
		nm.start_multiplayer_match()
	while not mm.is_match_active():
		await process_frame
	game = current_scene.get_node("SignalTheft")
	check(game.points.resistance == 0 and game.stats.is_empty() and game.display.pings.is_empty(), "clean second round")
	if host:
		await create_timer(0.4).timeout
		game.points.biomech = 89
		current_scene.get_node("Player_1").position = game.SITES[0]
	while winner.is_empty():
		await process_frame
	check(winner == "BIOMECH" and mm.get_team_score("biomech") == 90, "second round result")
	# Stagger teardown so the host can notify the remaining peer.
	await create_timer(1.0 if host else (0.25 if original == "resistance" else 0.65)).timeout
	nm.disconnect_game()
