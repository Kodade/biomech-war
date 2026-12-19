extends SceneTree
## Run with an isolated HOME. The real menu writes profile.cfg when leaving Settings.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func send(event: InputEvent) -> void:
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	send(event)


func pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	send(event)


# Simulate a pre-trials profile, then move a conflicting binding into the
# vacant Ping slot. The vacancy moves to Frag and must survive a restart.
func _check_ping_upgrade(controls, column: int) -> void:
	controls.reset()
	var legacy := ConfigFile.new()
	var layout: Dictionary = controls.bindings.duplicate(true)
	layout.erase("team_ping")
	layout.jump[0] = "k%d" % KEY_K
	if column == 0:
		layout.reload[0] = "k%d" % KEY_T
	else:
		layout.jump[2] = "b%d" % JOY_BUTTON_RIGHT_STICK
	legacy.set_value("controls", "bindings", layout)
	controls.read_config(legacy)
	var device := "keyboard" if column == 0 else "pad"
	check(controls.bindings.team_ping[column] == "" and controls.label("jump") == "K",
		"occupied Ping default on " + device)
	var code: String = layout.quick_frag[column]
	check(controls.assign("team_ping", column, code) and controls.bindings.quick_frag[column] == "",
		"move Frag to Ping on " + device)
	var expected: Dictionary = controls.bindings.duplicate(true)
	var saved := ConfigFile.new()
	controls.write_config(saved)
	var file := "user://ping_upgrade_%d.cfg" % Time.get_ticks_usec()
	check(saved.save(file) == OK, "save upgraded " + device)
	controls.reset()
	var restored := ConfigFile.new()
	check(restored.load(file) == OK, "load upgraded " + device)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	controls.read_config(restored)
	check(controls.bindings == expected, "Ping conflict move survives restart on " + device)
	var prior_build := ConfigFile.new()
	prior_build.set_value("controls", "bindings", expected.duplicate(true))
	controls.read_config(prior_build)
	check(controls.bindings == expected, "recover prior trial save without counts on " + device)
	restored.get_value("controls", "bindings").fire[2 - column] = ""
	controls.read_config(restored)
	check(controls.label("jump") == "Space" and controls.label("fire") == "LMB",
		"truncated migrated layout rejected on " + device)


func _run() -> void:
	var path := "user://profile.cfg"
	var had_file := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if had_file else PackedByteArray()
	var controls = root.get_node("GameConfig").controls
	for column in [0, 2]:
		_check_ping_upgrade(controls, column)
	controls.reset()
	var truncated := ConfigFile.new()
	var missing: Dictionary = controls.bindings.duplicate(true)
	missing.jump[0] = "k%d" % KEY_K
	missing.fire[0] = ""
	truncated.set_value("controls", "bindings", missing)
	controls.read_config(truncated)
	check(controls.label("jump") == "Space", "reject incomplete trial layout without counts")
	var legacy := ConfigFile.new()
	controls.assign("reload", 0, "k%d" % KEY_K)
	controls.write_config(legacy)
	legacy.erase_section_key("controls", "binding_counts")
	legacy.get_value("controls", "bindings").erase("team_ping")
	controls.read_config(legacy)
	check(controls.label("reload") == "K" and controls.label("team_ping") == "T"
		and controls.label("team_ping", true) == "R3", "old layouts gain free defaults")
	controls.assign("jump", 2, "b%d" % JOY_BUTTON_RIGHT_STICK)
	controls.assign("reload", 0, "k%d" % KEY_T)
	controls.write_config(legacy)
	legacy.erase_section_key("controls", "binding_counts")
	legacy.get_value("controls", "bindings").erase("team_ping")
	controls.read_config(legacy)
	controls.write_config(legacy)
	controls.read_config(legacy)
	check(controls.label("reload") == "T" and controls.label("jump", true) == "R3"
		and controls.bindings.team_ping == ["", "", ""], "old assignments survive migration and reload")
	controls.reset()
	for action in ["fire", "ads", "move_left", "sprint", "crouch", "scoreboard", "team_ping"]:
		check(not controls.assign(action, 0, "m4"), "reject wheel on " + action)
	check(not controls.assign("weapon_prev", 0, "m1") and controls.label("fire") == "LMB",
		"reverse wheel swap cannot break fire")
	for code in ["k1", "m4"]:
		var malformed := ConfigFile.new()
		controls.write_config(malformed)
		var layout: Dictionary = malformed.get_value("controls", "bindings")
		layout.fire[0] = code
		layout.weapon_prev[0] = "m1"
		controls.read_config(malformed)
		check(controls.label("fire") == "LMB" and controls.bindings.weapon_prev[0] == "m4",
			"invalid saved fire binding resets layout " + code)
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	menu._open_settings()
	await process_frame
	var entry = menu.find_child("ControlsEntry", true, false)
	var panel = menu.find_child("ControlsPanel", true, false)
	check(menu._settings_btn.get_focus_mode_with_override() == Control.FOCUS_NONE, "settings blocks background focus")
	entry.grab_focus()
	key(KEY_ENTER)
	await process_frame
	await process_frame
	check(panel.is_visible_in_tree() and panel.cells[0].has_focus(), "keyboard opens controls")
	var bounds := Rect2(0, 0, 1280, 720)
	check(bounds.encloses(panel.get_global_rect()), "controls fit 720p")
	var original_size: Vector2 = panel.size
	controls.assign("move_forward", 0, "k%d" % OS.find_keycode_from_string("On-screen keyboard"))
	controls.assign("move_left", 0, "k%d" % OS.find_keycode_from_string("MediaPrevious"))
	panel._refresh()
	await process_frame
	check(panel.cells[0].text == "Screen kbd" and panel.cells[0].tooltip_text == "On-screen keyboard"
		and "On-screen keyboard" in panel.status.text, "full on-screen keyboard label on hover and focus")
	pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	check(panel.cells[3].text == "Media prev" and panel.cells[3].tooltip_text == "MediaPrevious"
		and "MediaPrevious" in panel.status.text and panel.size == original_size, "pad reads long names without resizing")
	controls.reset()
	panel._refresh()
	pad(JOY_BUTTON_DPAD_UP)
	pad(JOY_BUTTON_DPAD_RIGHT)
	check(panel.cells[1].has_focus(), "D-pad moves between bindings")
	pad(JOY_BUTTON_DPAD_UP)
	check(panel.pages[1].has_focus(), "D-pad reaches page controls")
	for i in 4:
		pad(JOY_BUTTON_A)
		check(panel.page == (i + 1) % 4, "controller changes page")
		await process_frame
		check(bounds.encloses(panel.get_global_rect()), panel.title.text)
		if panel.page == 2:
			check(panel.cells[-1].is_visible_in_tree() and panel.cells[-1].text == "R3"
				and bounds.encloses(panel.cells[-1].get_global_rect()), "Equipment exposes Team Ping at 720p")
	pad(JOY_BUTTON_DPAD_DOWN)
	key(KEY_ENTER)
	key(KEY_R)
	check(panel.pending != "" and controls.label("reload") == "R", "conflict waits for confirmation")
	key(KEY_ESCAPE)
	check(panel.visible and controls.label("move_forward") == "W", "cancel keeps both keys")
	panel.cells[0].pressed.emit()
	key(KEY_R)
	await process_frame
	await process_frame
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_A)
	check(controls.label("reload") == "W" and controls.movement(false).begins_with("R"), "swap")
	check(InputMap.action_get_events("move_forward").size() == 3, "alternate arrow and analog retained")
	panel.cells[17].grab_focus()
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_B)
	check(panel.pending != "", "B can be assigned during capture")
	pad(JOY_BUTTON_START)
	check(controls.label("jump", true) == "A", "Start cancels capture")
	panel.cells[17].pressed.emit()
	pad(JOY_BUTTON_RIGHT_STICK)
	check(panel.pending != "", "R3 conflicts with Team Ping")
	panel._confirm()
	check(controls.label("jump", true) == "R3", "controller capture")
	panel._page(1)
	panel.cells[0].pressed.emit()
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_XBUTTON1
	mouse.position = Vector2(50, 50)
	send(mouse)
	check(controls.label("fire") == "Mouse 4", "mouse capture")
	panel.cells[2].pressed.emit()
	var trigger := InputEventJoypadMotion.new()
	trigger.axis = JOY_AXIS_TRIGGER_LEFT
	trigger.axis_value = 0.9
	root.push_input(trigger)
	check(panel.pending != "", "analog trigger conflict detected")
	panel.confirm.pressed.emit()
	check(controls.label("ads", true) == "RT" and controls.label("fire", true) == "LT", "trigger swap")
	check(controls.legend(true).contains("[LT] Fire"), "pause legend follows profile")
	var practice = load("res://scripts/sector7_practice.gd").new()
	practice._build_guide()
	check(practice._weapon_hint("slot_4", true).contains("LT to fire")
		and practice._weapon_hint("slot_9", false).contains("Mouse 4"), "Practice uses actual controls")
	practice.free()
	panel.options.mouse_ads.value = 0.75
	panel.options.toggle_ads.button_pressed = true
	panel.options.toggle_crouch.button_pressed = true
	key(KEY_ESCAPE)
	check(not panel.visible and entry.has_focus(), "back restores focus")
	controls.reset()
	root.get_node("ProfileManager").load_profile()
	check(controls.label("jump", true) == "R3" and controls.label("reload") == "W"
		and controls.options.toggle_ads and controls.options.mouse_ads == 0.75, "profile round trip")
	entry.pressed.emit()
	panel.confirm.pressed.emit()
	pad(JOY_BUTTON_B)
	check(controls.label("reload") == "W", "reset can be cancelled")
	panel.confirm.pressed.emit()
	panel.confirm.pressed.emit()
	check(controls.label("reload") == "R" and not controls.options.toggle_ads, "reset defaults")
	root.get_node("ProfileManager").load_profile()
	menu.queue_free()
	await process_frame
	# Read the actual live HUD after its frame update, not the binding helper.
	controls.assign("toggle_flashlight", 0, "k%d" % KEY_K)
	controls.assign("toggle_flashlight", 2, "b%d" % JOY_BUTTON_RIGHT_STICK)
	var operator = load("res://scenes/player.tscn").instantiate()
	root.add_child(operator)
	var badge: Label = operator.hud._flashlight_badge
	for pad_active in [false, true]:
		operator.using_gamepad = pad_active
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			await process_frame # Leave the draw callback before freeing the player.
		var expected := "[R3] LIGHT: ON" if pad_active else "[K] LIGHT: ON"
		check(badge.is_visible_in_tree() and badge.text == expected, "live flashlight badge " + expected)
	operator.free()
	await _check_ammo_bounds(controls)
	var player = load("res://scripts/player.gd").new()
	Input.action_press("ads")
	Input.action_press("crouch")
	player._update_actions()
	Input.action_release("ads")
	Input.action_release("crouch")
	check(player.is_aiming() and player._crouch_latched, "toggle persists on release")
	check(player._look_multiplier(false) == 0.75 and player._look_multiplier(true) == 0.6, "independent ADS")
	player._is_scoped = true
	controls.options.stick_scope = 0.5
	check(player._look_multiplier(false) == 0.35 and player._look_multiplier(true) == 0.5, "independent scope")
	player.free()
	var weapons = load("res://scripts/weapon_manager.gd").new()
	weapons.switch_slot(2)
	weapons.select_last_firearm()
	check(weapons.current_slot == 1, "last firearm")
	weapons.switch_slot(3)
	weapons.cycle_weapon(1)
	check(weapons.current_slot == 5, "default cycle includes frag")
	weapons.select_last_firearm()
	weapons.select_last_firearm()
	check(weapons.current_slot == 1, "grenades preserve the previous firearm pair")
	weapons.switch_slot(3)
	weapons.cycle_weapon(1, true)
	check(weapons.current_slot == 7 and controls.label("quick_frag", true) == "D-Right",
		"firearm cycling skips grenades and preserves throws")
	weapons.free()
	var cfg := ConfigFile.new()
	controls.write_config(cfg)
	cfg.set_value("controls", "mouse_ads", "bad")
	cfg.set_value("controls", "toggle_ads", 2)
	cfg.get_value("controls", "bindings").jump[0] = "m999"
	controls.read_config(cfg)
	check(controls.label("jump") == "Space" and controls.label("reload") == "R"
		and controls.options.mouse_ads == 1.0 and not controls.options.toggle_ads, "bad profile falls back")
	if had_file:
		FileAccess.open(path, FileAccess.WRITE).store_buffer(backup)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(int(failures > 0))


func _check_ammo_bounds(controls) -> void:
	var prefs = root.get_node("ProfileManager").comfort
	var previous: bool = prefs.large_text
	controls.assign("toggle_flashlight", 0, "k%d" % KEY_PAGEDOWN)
	for large in [false, true]:
		prefs.large_text = large
		var operator = load("res://scenes/player.tscn").instantiate()
		root.add_child(operator)
		var hud = operator.hud
		hud.update_weapon("PHASE-40 PLASMA", 100, 0, true)
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			await process_frame
		var panel: Rect2 = hud._ammo_panel.get_global_rect()
		check(hud._flashlight_badge.text.begins_with("[PageDown]") and hud.weapon_label.text == "PHASE-40 PLASMA"
			and panel.end.x == 1260 and panel.encloses(hud.weapon_label.get_global_rect())
			and panel.encloses(hud._flashlight_badge.get_global_rect()),
			"Phase-40 bounds at 720p, large=%s %s" % [large, panel])
		operator.free()
	prefs.large_text = previous
