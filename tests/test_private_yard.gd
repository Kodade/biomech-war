extends SceneTree
## Real loopback peers, each with its own profile. See run_trial_peers.py.
var nm: Node
var config: Node
var mm: Node
var host: bool
var size: int
var failed := false
var control: String
var prior_map: String


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true


# All processes share a temporary directory. Wait for confirmation from
# each peer before the host ends a round or switches the lobby rules.
func _barrier(stage: String) -> void:
	var path := control.path_join(stage)
	var marker := FileAccess.open(path + str(root.multiplayer.get_unique_id()), FileAccess.WRITE)
	marker.close()
	for id in nm.players.keys():
		while not FileAccess.file_exists(path + str(id)):
			await process_frame


func _run() -> void:
	create_timer(60).timeout.connect(func(): printerr("Timed out"); quit(1))
	root.size = Vector2i(1280, 720)
	nm = root.get_node("NetworkManager")
	config = root.get_node("GameConfig")
	mm = root.get_node("MatchManager")
	var profile := root.get_node("ProfileManager")
	profile.comfort.large_text = true
	profile.last_map_id = "bio_vault"
	var stats: Dictionary = profile.get_career_stats()
	var args := OS.get_cmdline_user_args()
	host = args[0] == "host"
	size = args[2].to_int()
	control = args[3]
	prior_map = args[4]
	config.selected_map_id = prior_map
	profile.save_profile()
	if host:
		var peer := ENetMultiplayerPeer.new()
		peer.set_bind_ip("127.0.0.1")
		check(peer.create_server(0, 7) == OK, "bind")
		root.multiplayer.multiplayer_peer = peer
		nm.update_local_profile()
		nm.is_public_room = true
		nm.select_yard(size == 4, true, false)
		check(not config.private_yard, "no public trial")
		nm.is_public_room = false
		nm.select_yard(size == 4, true, false)
		check(nm.start_block_reason() != "", "wait for friends")
		print("PORT ", peer.host.get_local_port())
		while nm.players.size() < size:
			await process_frame
		check(not nm.is_joinable(), "full lobby")
		var guest: Dictionary = nm.players[nm.players.keys().max()]
		guest.erase("yard_protocol")
		check(nm.start_block_reason() != "", "legacy peer blocked")
		guest.yard_protocol = nm.YARD_PROTOCOL
		if size == 4:
			var team: String = guest.team
			guest.team = "invalid"
			check(nm.start_block_reason() != "", "invalid side")
			guest.team = "biomech" if team == "resistance" else "resistance"
			check(nm.start_block_reason() != "", "unbalanced")
			guest.team = team
		nm.start_multiplayer_match()
	else:
		check(nm.join_game("127.0.0.1", args[1].to_int()) == OK, "join")
	await _round(false)
	await _round(true)
	check(stats == profile.get_career_stats(), "no career credit")
	profile.save_profile()
	var saved := ConfigFile.new()
	saved.load("user://profile.cfg")
	check(saved.get_value("operator", "game_mode") == "ffa" and saved.get_value("operator", "selected_map") == prior_map, "saved setup")
	if host:
		nm.select_yard(size == 4, false, false)
		nm.start_multiplayer_match()
	print("Waiting for match ", nm.match_state, " ", nm.players.size())
	while not mm.is_match_active():
		await process_frame
	check(not config.split_power and current_scene.get_node("Pickup_0")._type_key() == "rpg", "combined Dispatch")
	var guest_id: int = nm.players.keys().max()
	await _collect([guest_id], 0, "classic")
	if host or root.multiplayer.get_unique_id() == guest_id:
		var body := current_scene.get_node("Player_%d" % guest_id)
		var manager = body._host_weapons if host else body.weapon_manager
		check(manager.weapons[4].unlocked and manager.weapons[9].unlocked, "both Classic weapons")
	await _barrier("leave")
	if root.multiplayer.get_unique_id() == guest_id:
		nm.disconnect_game()
	else:
		while nm.match_state != nm.MatchState.LOBBY:
			await process_frame
		check(not config.reverse_yard, "abort keeps end")
		if host:
			check(nm.start_block_reason() != "", "replacement needed")
			nm.set_game_mode("ffa")
		while config.private_yard:
			await process_frame
		check(not nm._is_known_arena_scene(config.SWITCHYARD_PATH), "classic restored")
		await create_timer(0.4).timeout
	check(not config.private_yard, "trial cleared")
	print("RESULT: ", "FAIL" if failed else "PASS")
	quit(int(failed))


func _round(mirror: bool) -> void:
	print("Waiting for match ", nm.match_state, " ", nm.players.size())
	while not mm.is_match_active():
		await process_frame
	var ids: Array = nm.players.keys()
	ids.sort()
	var me := root.multiplayer.get_unique_id()
	var local := current_scene.get_node("Player_%d" % me)
	check(config.private_yard and config.split_power and config.reverse_yard == mirror, "yard rules")
	check(get_nodes_in_group("biomech_bot").is_empty(), "humans only")
	check(config.selected_map_id == prior_map, "Keep the selected arena")
	var audio := root.get_node("AudioManager")
	check(audio.get_arena_acoustics_id() == "switchyard_12", "Shared rail yard audio")
	check(not audio._clips_built and audio._soundscape._sources.is_empty(), "Headless peers stay silent")
	var used := []
	for id in ids:
		var body := current_scene.get_node("Player_%d" % id)
		var positive: bool = nm.get_player_team(id) == "resistance" if size == 4 else id == 1
		check((body.position.z > 0) == (positive != mirror), "correct end")
		check(body.basis.z.z * body.position.z > 12, "facing inward")
		check(body.spawn_position not in used, "unique spawn")
		used.append(body.spawn_position)
	await create_timer(0.25).timeout
	check(root.get_visible_rect().encloses(local.hud.toast_label.get_global_rect()), "large cache alert fits 720p")
	local.hud.show_pause_menu(true)
	local.hud._process(5.0)
	check(not local.hud.toast_label.visible, "pause hides alert")
	local.hud.show_pause_menu(false)
	check(local.hud.toast_label.text.contains("MAIL CAR") and local.hud.toast_label.text.contains("PHASE-40"), "resume alert")
	var rocket: int = ids[1]
	var plasma: int = ids[2] if size == 4 else 1
	var winners := [rocket, plasma]
	if mirror:
		winners.reverse()
	await _collect(winners, 1, "split" + str(mirror))
	for id in ids:
		if host or id == me:
			var body := current_scene.get_node("Player_%d" % id)
			var manager = body.weapon_manager if id == me else body._host_weapons
			check(manager.weapons[4].unlocked == (id == winners[0]), "RPG only to winner")
			check(manager.weapons[9].unlocked == (id == winners[1]), "Phase only to winner")
	await _barrier("scored" + str(mirror))
	if host:
		mm._rpc_end_match.rpc("DRAW")
	while nm.match_state != nm.MatchState.POST_MATCH:
		await process_frame
	await _barrier("results" + str(mirror))
	if host:
		nm.return_to_lobby()
	print("Waiting for lobby")
	while current_scene == null or current_scene.scene_file_path != nm.MENU_SCENE:
		await process_frame
	check(config.reverse_yard != mirror and current_scene._lobby_header.text.contains("SWITCHYARD"), "mirrored lobby")
	if size == 4 and mirror:
		# Wait for the lobby containers to finish sizing the four loadouts.
		for frame in 4:
			await process_frame
		var roster: VBoxContainer = current_scene._roster_list
		check(roster.get_child_count() == 4 and roster.size.y <= roster.get_parent().size.y,
			"four loadouts fit the 720p roster")
	if not mirror:
		if not host:
			nm.select_yard(size != 4, false, false)
			root.get_node("ProfileManager").deployment_options.apply(0)
			check(config.starting_primary == "M870" and config.private_yard and config.split_power
				and config.is_tdm() == (size == 4), "guest kit changes opening gun only")
		else:
			for id in ids:
				if id != 1:
					while nm.players[id].primary != "M870":
						await process_frame
	await _barrier("lobby" + str(mirror))
	if host and not mirror:
		nm.start_multiplayer_match()


# Stage host proxies first so distance validation works even on a slow client.
# Actual Area3D contacts drive the claims, grants and replicated removal.
func _collect(winners: Array, first: int, stage: String) -> void:
	var me := root.multiplayer.get_unique_id()
	for id in winners:
		if host or id == me:
			var body := current_scene.get_node("Player_%d" % id)
			body.set_physics_process(false)
			body.set_process(false)
			if host and id != me:
				body.position = current_scene.get_node("Pickup_%d" % (first + winners.find(id))).position
	await _barrier(stage)
	if me in winners:
		var pickup := current_scene.get_node("Pickup_%d" % (first + winners.find(me)))
		current_scene.get_node("Player_%d" % me).position = pickup.position
	for i in winners.size():
		while current_scene.get_node("Pickup_%d" % (first + i))._active:
			await process_frame
	if me in winners:
		var manager = current_scene.get_node("Player_%d" % me).weapon_manager
		while not manager.weapons[4].unlocked and not manager.weapons[9].unlocked:
			await process_frame
