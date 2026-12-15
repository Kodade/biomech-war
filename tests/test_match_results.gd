extends SceneTree
## Exercise the same HUD entry points used by the player, with a fresh panel per result.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS  " if ok else "FAIL  ", label)
	if not ok:
		failures += 1


func _run() -> void:
	# Keep the Co-op results screen from saving a new career record to disk.
	var profile := root.get_node("ProfileManager")
	var previous_wave: int = profile.highest_wave
	profile.highest_wave = 10
	var config := root.get_node("GameConfig")
	var previous_mode: String = config.game_mode
	var previous_bots: bool = config.include_bots_in_mp
	var rows: Array[Dictionary] = [
		{"name": "Ace", "kills": 8, "deaths": 2, "team": "resistance"},
		{"name": "Echo", "kills": 5, "deaths": 3, "team": "biomech"},
	]
	_result("ffa", "Ace", rows, "VICTORY", true)
	_result("tdm", "Resistance", rows, "RESISTANCE VICTORY")
	_result("coop", "Resistance", rows, "RESISTANCE SURVIVED (WAVE 10)")
	rows[0]["name"] = "Quickdraw"
	_result("ffa", "Quickdraw", rows, "VICTORY")
	rows[0]["name"] = "DRAW"
	_result("ffa", "DRAW", rows, "VICTORY")
	rows[1]["kills"] = 8
	_result("ffa", "", rows, "MATCH TIED — DRAW")
	# A tied clock must also be a draw in the authoritative result.
	var mm := root.get_node("MatchManager")
	mm.start_match()
	mm.register_entity("bot:1", "Zed")
	_check(mm._get_timer_result("YOU") == ["DRAW", ""], "FFA timeout with equal scores has no winner")
	mm.stop_match()
	_test_shared_callsign()
	config.include_bots_in_mp = previous_bots
	config.game_mode = previous_mode
	profile.highest_wave = previous_wave
	quit(1 if failures else 0)


func _result(mode: String, winner: String, rows: Array[Dictionary], title: String, check_focus := false) -> void:
	root.get_node("GameConfig").game_mode = mode
	var hud: CanvasLayer = load("res://scripts/hud.gd").new()
	root.add_child(hud)
	if check_focus:
		paused = true
		hud.show_pause_menu(true)
		var focus := root.gui_get_focus_owner()
		_check(focus is Button and focus.text == "RESUME", "Pause opens on Resume")
		if focus is Button:
			var down := focus.find_valid_focus_neighbor(SIDE_BOTTOM)
			var up := focus.find_valid_focus_neighbor(SIDE_TOP)
			_check(down is Button and down.text == "MAIN MENU" and up is CheckButton,
				"Resume connects to Main Menu and Bodycam Filter")
		paused = false
	hud.show_end_of_match(winner, winner != "", rows)
	_check(hud._end_panel.is_visible_in_tree() and hud._end_backdrop.is_visible_in_tree()
		and not hud._pause_panel.visible and hud._end_title_label.text == title, "%s %s %s" % [mode, winner, title])
	hud.free()


func _test_shared_callsign() -> void:
	var config := root.get_node("GameConfig")
	var network := root.get_node("NetworkManager")
	var mm := root.get_node("MatchManager")
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	var err := peer.create_server(0)
	_check(err == OK, "Loopback host for team scoring")
	if err != OK:
		return
	root.multiplayer.multiplayer_peer = peer
	config.game_mode = "tdm"
	config.include_bots_in_mp = false
	network.players = {
		1: {"name": "OPERATOR", "team": "resistance"},
		22: {"name": "OPERATOR", "team": "biomech"},
	}
	# Exercise the full spawn sequence. Registering rows directly misses duplicate writes.
	var arena := (load("res://scenes/bio_vault.tscn") as PackedScene).instantiate()
	root.add_child(arena)
	# The synthetic second peer cannot send readiness. Release the arena as the host would.
	network._set_match_state(network.MatchState.PLAYING)
	_check(mm.get_combatant_team("peer:1") == "resistance" and mm.get_combatant_team("peer:22") == "biomech",
			"Shared callsign preserves opposite teams")
	mm.record_kill_by_id("peer:1", "peer:22")
	_check(mm.get_team_score("resistance") == 1 and mm.get_player_kills() == 1,
			"Shared callsign awards the correct team and operator")
	arena.free()
	mm.stop_match()
	config.game_mode = "ffa"
	_test_labels()
	_test_local_credit()
	network.disconnect_game()


func _test_labels() -> void:
	var mm := root.get_node("MatchManager")
	# Literal suffixes may arrive before or after the duplicates, including bots.
	var roster := [
		["peer:1", "T-800 #2", 1], ["peer:22", "T-800", 22],
		["bot:B", "T-800", 0], ["bot:A", "T-800", 0], ["peer:33", "T-800 #3", 33],
	]
	for order in [[0, 1, 2, 3, 4], [4, 3, 2, 1, 0], [1, 2, 3, 0, 4]]:
		mm.start_match()
		for index in order:
			var entry: Array = roster[index]
			mm.register_entity(entry[0], entry[1], "", entry[2])
		var labels: Array = []
		for entry in roster:
			labels.append(mm.get_entity_display_name(entry[0]))
		_check(labels == ["T-800 #2", "T-800", "T-800 #5", "T-800 #4", "T-800 #3"],
				"Deterministic literal and generated labels for %s" % str(order))
		mm.stop_match()


func _test_local_credit() -> void:
	var mm := root.get_node("MatchManager")
	var profile := root.get_node("ProfileManager")
	var path: String = profile.PROFILE_PATH
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	var before: Dictionary = profile.get_career_stats()
	mm.start_match()
	mm.register_entity("peer:1", "Rook #2", "", 1)
	mm.register_entity("peer:22", "Rook", "", 22)
	mm.register_entity("peer:33", "Rook", "", 33)
	_check(mm.get_entity_display_name("peer:1") == "Rook #2" and mm.get_entity_display_name("peer:33") == "Rook #3",
			"Literal Rook #2 keeps its label")
	var hud: CanvasLayer = load("res://scripts/hud.gd").new()
	root.add_child(hud)
	# Force identical display text to exercise identity independently of suffix allocation.
	mm._scores["peer:33"]["name"] = "Rook #2"
	mm.kill_recorded.emit("peer:33", "peer:22", "", false)
	_check(hud.toast_label.text == "", "Remote namesake earns no local toast")
	mm.record_kill_by_id("peer:1", "peer:33")
	_check(hud.toast_label.text == "ELIMINATED Rook #2", "Local elimination uses IDs and displays the label")
	mm.record_kill_by_id("peer:1", "peer:22")
	var namesakes: Array[Dictionary] = [mm._scores["peer:1"], mm._scores["peer:33"]]
	hud._refresh_scoreboard_rows(hud._scoreboard_rows_box, namesakes)
	var panels: Array = hud._scoreboard_rows_box.get_children()
	var local_style: StyleBoxFlat = panels[0].get_theme_stylebox("panel")
	var remote_style: StyleBoxFlat = panels[1].get_theme_stylebox("panel")
	_check(local_style.bg_color != remote_style.bg_color, "Only local namesake highlighted")
	mm.time_left = 0.0
	mm._process(0.1)
	_check(profile.matches_won == before.matches_won + 1, "Authoritative timeout credits local winner")
	mm.match_ended.emit("Rook #2", true)
	var saved := ConfigFile.new()
	_check(saved.load(path) == OK and saved.get_value("career", "total_kills") == before.total_kills + 2
			and saved.get_value("career", "total_deaths") == before.total_deaths
			and saved.get_value("career", "matches_played") == before.matches_played + 1
			and saved.get_value("career", "matches_won") == before.matches_won + 1,
			"Timeout winner persists 2/0 and one victory despite duplicate notification")
	hud.free()
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
