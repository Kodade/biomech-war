extends SceneTree
## Live Bio-Vault camera, fixed input sequence. Write only selected frames.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var config = root.get_node("GameConfig")
	config.character_skin = "Biomech Infiltrator" if OS.get_cmdline_user_args().has("--infiltrator") else "Human Resistance"
	config.controls.options.toggle_ads = false
	config.bot_count = 0
	config.selected_map_id = "bio_vault"
	config.graphics.scale_percent = 100
	change_scene_to_file("res://scenes/bio_vault.tscn")
	await scene_changed
	var actor = current_scene.get_node("Player")
	var manager = actor.weapon_manager
	actor._spawn_protect_timer = 0
	manager.grant_rpg()
	for slot in [4, 9]:
		manager.switch_slot(slot)
		for tick in 240:
			await process_frame
			match tick:
				20: Input.action_press("ads")
				52: Input.action_press("fire")
				53:
					if slot == 4:
						Input.action_release("fire")
				62: Input.action_release("ads")
				70: Input.action_press("reload")
				71: Input.action_release("reload")
				182: Input.action_release("fire")
			if tick not in [18, 49, 56, 100, 119, 135, 152, 168, 182, 197, 235]:
				continue
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := OS.get_environment("OUT").path_join("%d-%03d-%d.png" % [slot, tick, image.get_height()])
			if not manager._rifle or image.save_png(path) != OK:
				quit(1)
				return
			print(path, " ", manager._reloading, " ", manager.weapons[9].heat)
	current_scene.queue_free()
	await process_frame
	await process_frame
	quit()
