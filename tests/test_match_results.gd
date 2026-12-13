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
	var rows: Array[Dictionary] = [
		{"name": "Ace", "kills": 8, "deaths": 2, "team": "resistance"},
		{"name": "Echo", "kills": 5, "deaths": 3, "team": "biomech"},
	]
	_result("ffa", "Ace", rows, "VICTORY")
	_result("tdm", "Resistance", rows, "RESISTANCE VICTORY")
	_result("coop", "Resistance", rows, "RESISTANCE SURVIVED (WAVE 10)")
	rows[1]["kills"] = 8
	# A winner name without "draw" forces the HUD to detect the tie from the scores.
	_result("ffa", "", rows, "MATCH TIED — DRAW")
	config.game_mode = previous_mode
	profile.highest_wave = previous_wave
	quit(1 if failures else 0)


func _result(mode: String, winner: String, rows: Array[Dictionary], title: String) -> void:
	root.get_node("GameConfig").game_mode = mode
	var hud: CanvasLayer = load("res://scripts/hud.gd").new()
	root.add_child(hud)
	if title == "VICTORY":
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
		and not hud._pause_panel.visible and hud._end_title_label.text == title, mode + " " + title)
	hud.free()
