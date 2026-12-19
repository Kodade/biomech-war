extends SceneTree
## Two independent peers run the menu -> match -> lobby sequence. The only
## shortcuts are the initial loopback advertisement and the clock/score inputs.
const MAPS := preload("res://scripts/map_registry.gd")
var network
var config
var manager
var profile
var host: bool
var sync_dir: String
var peer_id: int
var code: String


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		quit(1)


# Wait for both processes to observe each UI step before advancing the host.
func _sync(step: String) -> void:
	var mine := "host-" if host else "guest-"
	var other := "guest-" if host else "host-"
	FileAccess.open(sync_dir.path_join(mine + step), FileAccess.WRITE).close()
	while not FileAccess.file_exists(sync_dir.path_join(other + step)):
		await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	host = args[0] == "host"
	sync_dir = args[1]
	network = root.get_node("NetworkManager")
	config = root.get_node("GameConfig")
	manager = root.get_node("MatchManager")
	profile = root.get_node("ProfileManager")
	config.player_name = "Rook"
	config.room_server_url = args[2]
	config.include_bots_in_mp = false
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await process_frame
	current_scene._on_quick_multiplayer_pressed()
	if host:
		_check(network.host_with_room_code(int(args[3]), "127.0.0.1") == OK, "host creation")
		await network.room_code_ready
		code = config.active_room_code
		var file := FileAccess.open(sync_dir.path_join("code"), FileAccess.WRITE)
		file.store_string(code)
		file.close()
	else:
		while code.is_empty():
			await process_frame
			if FileAccess.file_exists(sync_dir.path_join("code")):
				code = FileAccess.get_file_as_string(sync_dir.path_join("code"))
		current_scene._room_code_edit.text = code
		current_scene._join_code_btn.pressed.emit()
		await network.connection_succeeded
		_check(network.players.has(root.multiplayer.get_unique_id()), "success before roster")
	while network.players.size() != 2:
		await process_frame
	peer_id = root.multiplayer.get_unique_id()
	await _sync("admitted")
	await _check_lobby_kits()
	for index in 2:
		await _round(index)
	_check(profile.matches_played == 2 and profile.matches_won == 1, "incorrect career wins")
	profile.load_profile()
	_check(profile.total_kills == 1 and profile.total_deaths == 1 and profile.matches_played == 2,
			"career persisted the wrong row or recorded a round twice")
	await _sync("saved")
	if not host:
		current_scene._leave_btn.pressed.emit()
	else:
		while network.players.size() > 1:
			await process_frame
		current_scene._leave_btn.pressed.emit()
	_check(not network.is_multiplayer_active(), "leave did not restore offline state")
	print("PASS two rounds on one connection")
	quit()


# A saved side must not undo the host's team balance. Wait for a real roster
# round trip so a client changing its gun cannot silently replace host rules.
func _check_lobby_kits() -> void:
	var options = profile.deployment_options
	if host:
		network.set_game_mode("coop")
		options.kits[2].game_mode = "tdm"
		options.kits[2].bot_count = 0
		options.kits[2].player_team = "biomech"
		options.apply(2)
		var guest: int = root.multiplayer.get_peers()[0]
		while network.players[guest].primary != "M870":
			await process_frame
		_check(network.start_block_reason().is_empty(), "kit undid team balance")
	else:
		while config.game_mode != "tdm" or config.bot_difficulty != "recruit":
			await process_frame
		options.apply(0)
		_check(config.starting_primary == "M870", "guest kit lost opening gun")
	_check(config.game_mode == "tdm" and config.selected_map_id == "sector7_ruins"
		and config.bot_difficulty == "recruit" and not config.include_bots_in_mp, "guest kit changed host rules")
	await _sync("kits")


func _round(index: int) -> void:
	var menu = current_scene
	var mode_index := 1 - index
	if host:
		menu._on_quick_customize_pressed()
		menu._map_btn.select(index)
		menu._map_btn.item_selected.emit(index)
		menu._mode_btn.select(mode_index)
		menu._mode_btn.item_selected.emit(mode_index)
		menu._on_quick_multiplayer_pressed()
		await process_frame
		_check(menu._start_btn.is_visible_in_tree() and not menu._start_btn.disabled, "host cannot start")
		menu._start_btn.pressed.emit()
	await scene_changed
	var arena = current_scene
	_check(arena.scene_file_path == MAPS.MAPS[index].scene_path, "wrong map")
	_check(config.game_mode == ["tdm", "ffa"][index], "mode lost")
	while network.get_match_state_name() != "playing":
		await process_frame
	var graphics = arena.get_node("Player_%d" % peer_id).hud.find_child("GraphicsPanel", true, false)
	graphics._test.pressed.emit()
	_check(graphics._test.disabled and not root.disable_3d and not graphics._result.visible,
		"calibration available during live match")
	var rows: Array = manager.get_scoreboard_sorted()
	_check(rows.size() == 2 and rows[0].name != rows[1].name, "duplicate names or extra combatants")
	_check(rows[0].kills == 0 and rows[1].kills == 0, "stale scoreboard")
	if index == 0:
		_check(rows[0].team != rows[1].team, "empty TDM side")
	await _sync("started%d" % index)
	if host:
		var guest: int = root.multiplayer.get_peers()[0]
		var a := "peer:1"
		var b := "peer:%d" % guest
		manager.record_kill_by_id(a if index == 0 else b, b if index == 0 else a)
		manager.time_left = 0.1
	while manager.is_match_active():
		await process_frame
	await process_frame
	var hud = arena.get_node("Player_%d" % peer_id).hud
	_check(hud._end_panel.visible and manager._player_won == (host == (index == 0)), "incorrect result")
	await _sync("results%d" % index)
	if host:
		_check(hud._play_again_btn.is_visible_in_tree(), "missing return to lobby")
		hud._play_again_btn.pressed.emit()
	await scene_changed
	await process_frame
	_check(current_scene._online.is_visible_in_tree() and network.players.size() == 2, "lobby lost")
	_check(network.get_match_state_name() == "lobby" and root.multiplayer.get_unique_id() == peer_id,
			"changed session")
	if host:
		_check(config.active_room_code == code and network.is_joinable(), "room was replaced or closed")
	print("Returned to lobby after ", MAPS.MAPS[index].id)
	await _sync("lobby%d" % index)
