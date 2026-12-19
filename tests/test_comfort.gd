extends SceneTree
## Run with an isolated user home. Also preserve any existing profile.
const PROFILE := "user://profile.cfg"
const SCREEN := Rect2(0, 0, 1280, 720)
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _tap(event: InputEvent) -> void:
	for state in [true, false]:
		event.pressed = state
		root.push_input(event)
		await process_frame


func _pad(code: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = code
	await _tap(event)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	await _tap(event)


func _run() -> void:
	var existed := FileAccess.file_exists(PROFILE)
	var backup := FileAccess.get_file_as_bytes(PROFILE) if existed else PackedByteArray()
	root.size = Vector2i(1280, 720)
	AudioServer.set_bus_layout(load("res://default_bus_layout.tres"))
	var profile = root.get_node("ProfileManager")
	var audio = root.get_node("AudioManager")
	audio.ensure_clips_built()
	var prefs = profile.comfort
	var bad := ConfigFile.new()
	bad.set_value("comfort", "Ambience", -50)
	bad.set_value("comfort", "reticle", "bad")
	bad.set_value("comfort", "bold", "false")
	prefs.read_config(bad)
	_check(prefs.levels.Ambience == 0 and prefs.reticle == 0 and not prefs.bold, "Invalid settings")
	prefs.read_config(ConfigFile.new())
	_check(prefs.bar_size() == Vector2(2, 10) and prefs.text_size(18) == 18, "Legacy HUD")
	_check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambience")) == -6, "Bed trim")
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	menu._open_settings()
	await process_frame
	var panel = menu.find_child("ComfortPanel", true, false)
	var switch = menu.find_child("ComfortSwitch", true, false)
	menu._bodycam_check.grab_focus()
	await _key(KEY_RIGHT)
	_check(switch.has_focus(), "Keyboard reaches comfort switch")
	await _pad(JOY_BUTTON_A)
	await process_frame
	_check(panel.is_visible_in_tree() and SCREEN.encloses(panel.get_global_rect()), "Comfort at 720p")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	for bus in prefs.levels:
		_check(panel.samples[bus].has_focus(), "Pad reaches sample " + bus)
		await _pad(JOY_BUTTON_A)
		_check(audio._sample != null and audio._sample.playing and audio._sample.bus == bus
				and audio._sample.stream != null, "Real sample " + bus)
		await _key(KEY_DOWN)
		_check(panel.sliders[bus].has_focus(), "Keyboard reaches slider " + bus)
		await _key(KEY_LEFT)
		_check(prefs.levels[bus] == 95, "Keyboard adjusts " + bus)
		await _pad(JOY_BUTTON_DPAD_DOWN)
	_check(panel._color.has_focus(), "Reticle selection")
	await _pad(JOY_BUTTON_A)
	await _key(KEY_ENTER)
	for button in [panel._bold, panel._large, panel._dark]:
		await _pad(JOY_BUTTON_DPAD_DOWN)
		_check(button.has_focus() and SCREEN.encloses(button.get_global_rect()), button.text)
		await _pad(JOY_BUTTON_A)
	_check(panel._prompt.get_theme_font_size("font_size") == 22, "Live text preview")
	panel.sliders.Ambience.value = 50
	panel.sliders.Feedback.value = 0
	panel.sliders.UI.value = 25
	panel.samples.Ambience.pressed.emit()
	await _key(KEY_ESCAPE)
	_check(not panel.is_visible_in_tree() and menu._settings_btn.has_focus(), "Escape restores focus")
	_check(audio._sample != null and audio._sample.stream == null, "Closing stops sample")
	menu._open_settings()
	await process_frame
	panel._dark.grab_focus()
	await _pad(JOY_BUTTON_B)
	_check(not panel.is_visible_in_tree(), "Pad cancel closes settings")
	menu.free()
	prefs.read_config(ConfigFile.new())
	profile.load_profile()
	_check(prefs.levels == {"Ambience": 50, "Feedback": 0, "UI": 25}, "Mixer round trip")
	_check(prefs.dark_flash and prefs.bold and prefs.large_text and prefs.reticle == 2, "HUD round trip")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Feedback")), "Feedback muted")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambience")),
			-6 + linear_to_db(0.5)), "Bed attenuation")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("UI")),
			linear_to_db(0.25)), "UI attenuation")
	_check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("World")) == 0, "World unchanged")
	await _check_hud(prefs)
	# Let the dummy mixer release the final menu cue before shutdown.
	await create_timer(0.5).timeout
	if existed:
		var file := FileAccess.open(PROFILE, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE))
	print("Comfort failures: ", failures)
	quit(1 if failures else 0)


func _check_hud(prefs) -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var hud = load("res://scripts/hud.gd").new()
	arena.add_child(hud)
	hud.update_weapon("Phase-40", 100, 100, true)
	hud.update_vitals(100, 100)
	await process_frame
	await process_frame
	_check(hud._ch_top.size == Vector2(4, 14) and hud._ch_top.color == prefs.COLORS[2], "Reticle")
	_check(hud.toast_label.get_theme_font_size("font_size") == 22, "Large prompts")
	for widget in [hud._ammo_panel, hud._vitals_panel, hud.toast_label]:
		_check(SCREEN.encloses(widget.get_global_rect()), "HUD bounds " + str(widget.get_global_rect()))
	var rig = load("res://scripts/character_rig.gd").new()
	arena.add_child(rig)
	var effects = load("res://scripts/projectile_grenade.gd").effects_for(arena)
	for dark in [false, true]:
		prefs.dark_flash = dark
		rig.flash_stun()
		_check(is_equal_approx(rig._flash_duration, 0.4) and (rig._flash_color.b < 0.3) == dark,
				"Character stun cue")
		effects.present(Vector3.ZERO, 5.5, true)
		var light = arena.get_child(-1)
		_check(light is OmniLight3D and is_equal_approx(light.light_energy, 0.6 if dark else 12.0),
				"Flashbang light")
		for power in [0.3, 1.0]:
			hud.trigger_flashbang(power)
			for i in range(1, 151):
				hud._process(1.0 / 60)
				var tint: Color = hud.flash_overlay.color
				_check(absf(tint.a - maxf(0, power - 0.45 * i / 60)) < 0.00001,
						"Identical flash opacity and recovery")
				_check((tint.r < 0.1) == dark, "Flash presentation")
	arena.free()
