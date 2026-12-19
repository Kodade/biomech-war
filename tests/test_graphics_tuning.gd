extends SceneTree
## Use a disposable HOME and CFFIXED_USER_HOME. Omit --headless to run the
## real 4-stage profiler at the current window's backing resolution.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", description)


func _run() -> void:
	var path := "user://profile.cfg"
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	var graphics = root.get_node("GameConfig").graphics
	var cfg := ConfigFile.new()
	graphics.read_config(cfg)
	check(graphics.bath_shadows and graphics.grain_strength == 100
			and graphics.fringe_strength == 100 and graphics.vignette_strength == 100, "legacy defaults")
	cfg.set_value("graphics", "grain_strength", -2)
	cfg.set_value("graphics", "fringe_strength", 120)
	cfg.set_value("graphics", "vignette_strength", "bad")
	cfg.set_value("graphics", "bath_shadows", 0)
	graphics.read_config(cfg)
	check(graphics.grain_strength == 0 and graphics.fringe_strength == 100
			and graphics.vignette_strength == 100 and graphics.bath_shadows, "invalid profile")
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	menu._open_settings()
	await process_frame
	await process_frame
	var panel = menu.find_child("GraphicsPanel", true, false)
	panel.more.pressed.emit()
	await process_frame
	await process_frame
	check(root.get_visible_rect().encloses(panel.get_global_rect()), "advanced page fits")
	check(root.gui_get_focus_owner() == panel._effects[0], "advanced focus")
	for i in 3:
		panel._effects[i].value = i * 25
	panel._shadows.button_pressed = false
	graphics.write_config(cfg)
	graphics.read_config(cfg)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/bodycam_post.gdshader")
	graphics.apply_bodycam(material)
	for i in 3:
		check(material.get_shader_parameter(graphics.EFFECTS[i]) == i * 0.25, "independent strengths")
	check(not graphics.bath_shadows, "shadows persist")
	panel._shadows.button_pressed = true
	panel.preset.item_selected.emit(2)
	if DisplayServer.get_name() != "headless":
		var config := root.get_node("GameConfig")
		var profile := root.get_node("ProfileManager")
		var career: Dictionary = profile.get_career_stats()
		var records: Dictionary = profile.short_results.duplicate()
		config.begin_support_setup("bio_vault")
		config.support_trial = config.SupportTrial.BOTH
		panel._test.pressed.emit()
		await process_frame
		panel.more.pressed.emit()
		await process_frame
		check(not root.disable_3d and panel._run == null and graphics.bath_shadows,
				"cancel restores display during warmup")
		panel._test.pressed.emit()
		for frame in 650:
			await process_frame
			if panel._run == null:
				break
		check(not panel._proposal.is_empty(), "rendered test completed")
		check(config.support_enabled() and config.selected_map_id == "bio_vault"
			and not root.get_node("MatchManager").is_match_active(), "calibration leaves trial session intact")
		check(profile.get_career_stats() == career and profile.short_results == records, "no calibration credit")
		config.clear_solo_session()
		print(panel._result.text)
		panel.more.pressed.emit()
		await process_frame
		check(not root.disable_3d, "window restored")
	else:
		panel._test.pressed.emit()
		check(panel._proposal.is_empty() and not panel._apply.visible, "no fabricated headless result")
		panel.more.pressed.emit()
	panel._report([24, 16, 19, 15])
	check(panel._apply.visible and panel._proposal.scale == 100 and not panel._proposal.shadows,
			"drop only bath shadows when that meets budget")
	panel.more.pressed.emit()
	check(graphics.bath_shadows and graphics.scale_percent == 100 and panel._proposal.is_empty(),
			"cancel discards proposal")
	panel._report([16, 15, 30, 29])
	panel._apply.pressed.emit()
	root.get_node("ProfileManager").load_profile()
	check(graphics.bath_shadows and graphics.scale_percent == 85 and graphics.msaa == 1,
			"Apply persists a slower bridge recommendation")
	check(graphics.grain_strength == 0 and graphics.vignette_strength == 50, "Apply preserves effects")
	menu.queue_free()
	await process_frame
	var hud = load("res://scripts/hud.gd").new()
	root.add_child(hud)
	hud.show_pause_menu(true)
	paused = true
	await process_frame
	panel = hud.find_child("GraphicsPanel", true, false)
	check(panel.fps.get_node(panel.fps.focus_neighbor_bottom) == panel.more, "pause focus entry")
	panel.more.pressed.emit()
	await process_frame
	await process_frame
	check(root.get_visible_rect().encloses(hud._pause_panel.get_global_rect()), "pause advanced fits")
	panel._effects[1].value = 72
	check(is_equal_approx(hud._filter.material.get_shader_parameter("fringe_strength"), 0.72),
			"live shader update during pause")
	panel._report([25, 14, 24, 16])
	hud.show_pause_menu(false)
	check(panel._proposal.is_empty() and graphics.bath_shadows, "closing pause discards recommendation")
	paused = false
	hud.queue_free()
	for frame in 4:
		await process_frame
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Graphics tuning failures: ", failures)
	quit(1 if failures else 0)
