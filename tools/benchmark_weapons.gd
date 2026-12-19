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
	var config := root.get_node("GameConfig")
	for run in ["cold", "repeat"]:
		config.begin_practice()
		config.starting_primary = "AR-15"
		await process_frame
		var start := Time.get_ticks_usec()
		change_scene_to_file("res://scenes/sector7_ruins.tscn")
		await scene_changed
		await RenderingServer.frame_post_draw
		print("%s deployment %.2f ms" % [run, _elapsed(start)])
		var player := current_scene.get_node("Player")
		var manager: Node = player.weapon_manager
		while player.is_spawn_protected():
			await process_frame
		await process_frame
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
		for lap in 4:
			for slot in [2, 3, 7, 8, 1]:
				await process_frame
				start = Time.get_ticks_usec()
				manager.switch_slot(slot)
				var equip := _elapsed(start)
				if manager.current_slot != slot:
					printerr("Failed to equip slot ", slot)
					quit(1)
					return
				await process_frame
				print("%s lap %d slot %d equip %.3f frame %.2f ms" % [
					run, lap, slot, equip, _elapsed(start)])
	unload_current_scene()
	await process_frame
	await process_frame
	quit()
