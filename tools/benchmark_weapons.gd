extends SceneTree
## Optional, graphical only. Use a disposable profile like tests/run_all.sh.
## godot --resolution 1280x720 --audio-driver Dummy -s res://tools/benchmark_weapons.gd
## Cold means first arena in this process, not a flushed disk or shader cache.
## Intervals include frame pacing and rendering submission, not GPU completion.


func _initialize() -> void:
	_run.call_deferred()


func _elapsed(start: int) -> float:
	return (Time.get_ticks_usec() - start) / 1000.0


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Run with a display to measure frame intervals.")
		quit(1)
		return
	Engine.max_fps = 60
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size = Vector2i(1280, 720)
	var config := root.get_node("GameConfig")
	config.graphics.scale_percent = 40
	config.graphics.msaa = Viewport.MSAA_2X
	config.graphics.apply(root)
	var modern := not OS.get_cmdline_user_args().has("--legacy-presentation")
	print("startup_ms=", _elapsed(0), " modern=", modern)
	for run in ["cold", "repeat"]:
		config.begin_practice()
		config.starting_primary = "AR-15"
		await process_frame
		var start := Time.get_ticks_usec()
		change_scene_to_file("res://scenes/sector7_ruins.tscn")
		await scene_changed
		await RenderingServer.frame_post_draw
		print("%s deployment %.2f ms" % [run, _elapsed(start)])
		print("texture=", root.get_texture().get_size(), " scale=", root.scaling_3d_scale,
				" msaa=", root.msaa_3d, " cap=", Engine.max_fps)
		if (root.get_texture().get_size() != Vector2(1280, 720)
				or not is_equal_approx(root.scaling_3d_scale, .4)
				or root.msaa_3d != Viewport.MSAA_2X or Engine.max_fps != 60):
			quit(1)
			return
		var player := current_scene.get_node("Player")
		var manager: Node = player.weapon_manager
		while player.is_spawn_protected():
			await process_frame
		await process_frame
		print(run, " playable_ms=", _elapsed(start), " since_start_ms=", _elapsed(0))
		var mag: int = manager.weapons[1].mag
		start = Time.get_ticks_usec()
		Input.action_press("fire")
		await process_frame
		Input.action_release("fire")
		if manager.weapons[1].mag >= mag:
			printerr("No shot fired")
			quit(1)
			return
		print("%s first fire frame %.2f ms" % [run, _elapsed(start)])
		await create_timer(0.5).timeout
		var frames: Array[float] = []
		for lap in 4:
			for slot in [2, 3, 7, 8, 1]:
				await process_frame
				var pipelines := _pipelines()
				start = Time.get_ticks_usec()
				manager.switch_slot(slot)
				var equip := _elapsed(start)
				if manager.current_slot != slot or (manager._rifle != null) != modern:
					printerr("Failed to equip slot ", slot)
					quit(1)
					return
				# These are CPU signal boundaries. Compilation counters can
				# include other scene work and never measure GPU execution time.
				await RenderingServer.frame_pre_draw
				var pre := _elapsed(start)
				await RenderingServer.frame_post_draw
				var post := _elapsed(start)
				await process_frame
				var frame := _elapsed(start)
				frames.append(frame)
				print("%s lap %d slot %d equip %.3f frame %.3f ms pre %.3f draw %.3f wait %.3f pipelines %s" % [
					run, lap, slot, equip, frame, pre - equip, post - pre, frame - post,
					_pipelines() - pipelines])
		frames.sort()
		print(run, " swap p95=", frames[18], " p99=", frames[19])
	unload_current_scene()
	await process_frame
	await process_frame
	quit()


# Deltas in mesh, surface, draw and specialization order.
func _pipelines() -> Vector4i:
	return Vector4i(
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION))
