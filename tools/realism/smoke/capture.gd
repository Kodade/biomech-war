extends "res://tools/realism/performance/probe.gd"
## Run with a disposable profile, OUT set to an existing directory and
## --resolution 1280x720 -s res://tools/realism/smoke/capture.gd -- --realism.
## Optional LOADS=1 or 5 repeats Sector 7 in one viewport for exit diagnostics.

var folder := OS.get_environment("OUT")


func _initialize():
	_diagnose.call_deferred()


func _diagnose():
	config = root.get_node("GameConfig")
	if DisplayServer.get_name() == "headless" or not DirAccess.dir_exists_absolute(folder):
		fail("Display and OUT required")
		return
	config.graphics.scale_percent = 40
	config.graphics.msaa = Viewport.MSAA_2X
	config.graphics.apply(root)
	config.bodycam_filter = true
	config.starting_primary = "AR-15"
	var loads := OS.get_environment("LOADS").to_int()
	if loads > 0:
		for i in loads:
			config.begin_practice()
			change_scene_to_file("res://scenes/sector7_ruins.tscn")
			await scene_changed
			for frame in 30:
				await RenderingServer.frame_post_draw
			print("Loaded ", i + 1, " viewport ", root.get_viewport_rid())
	else:
		await _foundry()
	paused = false
	unload_current_scene()
	for i in 6:
		await process_frame
	quit(0 if report.valid else 2)


func _foundry():
	seed(10299)
	config.selected_map_id = "foundry_09"
	config.game_mode = "coop"
	config.bot_count = 5
	change_scene_to_file("res://scenes/foundry_09.tscn")
	await scene_changed
	await process_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var player = current_scene.get_node("Player")
	pose(player, 0)
	await process_frame
	await RenderingServer.frame_post_draw
	_save("clear")
	var director = current_scene.get_node("WaveDirector")
	director._start_delay_timer.stop()
	director._start_wave(7)
	var camera = player.camera
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	print(root.size, " scale ", root.scaling_3d_scale, " msaa ", root.msaa_3d, " modern ", player.realism_active)
	var start := Time.get_ticks_msec()
	var count := 0
	while Time.get_ticks_msec() - start < 13700:
		pose(player, 0)
		count = workload(player, true)
		if player.weapon_manager.current_slot == 4:
			player.weapon_manager.switch_slot(1)
		await process_frame
		if Time.get_ticks_msec() - start > 12000 and (count != 8 or not dense_cloud(camera)):
			fail("Invalid live smoke workload, bots %d, dense %s" % [count, dense_cloud(camera)])
			return
	var clouds := get_nodes_in_group("smoke_volume")
	print("live enemies ", count, " clouds ", clouds.size(), " camera ", camera.global_position, " near ", camera.near)
	if clouds.size() != 2 or player.realism_active != modern:
		fail("Expected renewed cloud and requested presentation")
		return
	# Freeze combat and tweens to compare the very same geometry.
	paused = true
	# The gameplay expiry clock is wall time. Freeze it too so PNG
	# encoding cannot reactivate enemy markers during a paused camera walk.
	for cloud in clouds:
		cloud.expiry_msec = 0
	_overlap(camera, clouds)
	var puff = clouds.back().get_node("SmokePuff_7")
	for variant in ["all", "only7", "without7", "none", "puffs", "all_again"]:
		for cloud in clouds:
			for child in cloud.get_children():
				if child is GeometryInstance3D:
					var seven := child.name == &"SmokePuff_7"
					match variant:
						"only7": child.visible = seven
						"without7": child.visible = not seven
						"none": child.visible = false
						"puffs": child.visible = child is MeshInstance3D
						_: child.visible = true
		var samples := PackedFloat64Array()
		print("BEGIN ", variant, " ", Time.get_ticks_msec())
		for i in 150:
			await RenderingServer.frame_post_draw
			if i >= 30:
				samples.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		_save(variant)
		samples.sort()
		var calls := root.get_render_info(
			Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
		var timing := str(samples[60]) if samples[60] > 0 else "unavailable"
		print(variant, " GPU ms ", timing, " calls ", calls)
	var origin: Vector3 = player.global_position
	for i in range(-10, 121):
		player.global_position = origin + Vector3.FORWARD * (i * 0.1)
		await RenderingServer.frame_post_draw
		var distance: float = puff.global_position.distance_to(camera.global_position) - puff.scale.x
		print("walk ", i, " surface m ", distance, " camera ", camera.global_position)
		_save("walk%03d" % (i + 10))


# Geometric estimate before opaque depth rejection. Excludes random haze.
func _overlap(camera: Camera3D, clouds: Array):
	var total := 0
	var peak := 0
	for y in 36:
		for x in 64:
			var uv := Vector2(x + 0.5, y + 0.5) / Vector2(64, 36)
			var ray := camera.project_ray_normal(uv * root.get_visible_rect().size)
			var eye := camera.global_position
			var layers := 0
			for cloud in clouds:
				for child in cloud.get_children():
					if child is MeshInstance3D and Smoke._segment_intersects_sphere(
						eye, eye + ray * 20.0, child.global_position, child.scale.x
					):
						layers += 1
			total += layers
			peak = maxi(peak, layers)
	print("Puff layers per ray mean ", total / 2304.0, " peak ", peak)


func _save(label):
	if root.get_texture().get_image().save_png(folder + "/" + label + ".png") != OK:
		fail("Capture failed")
