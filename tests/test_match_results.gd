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
	_check(mm.get_combatant_team("peer:1") == "resistance" and mm.get_combatant_team("peer:22") == "biomech",
			"Shared callsign preserves opposite teams")
	mm.record_kill_by_id("peer:1", "peer:22")
	_check(mm.get_team_score("resistance") == 1 and mm.get_player_kills() == 1,
			"Shared callsign awards the correct team and operator")
	arena.free()
	mm.stop_match()
	network.disconnect_game()
