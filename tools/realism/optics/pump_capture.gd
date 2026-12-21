extends SceneTree
## Fixed 60 Hz live Bio-Vault inputs. OUT is a fresh directory per capture.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var config = root.get_node("GameConfig")
	config.character_skin = "Biomech Infiltrator" if OS.get_cmdline_user_args().has("--infiltrator") else "Human Resistance"
	config.starting_primary = "M870"
	config.controls.options.toggle_ads = false
	config.bot_count = 0
	config.selected_map_id = "bio_vault"
	config.graphics.scale_percent = 100
	change_scene_to_file("res://scenes/bio_vault.tscn")
	await scene_changed
	var actor = current_scene.get_node("Player")
	actor.position = Vector3(-.7, .1, 22)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	var slot: Dictionary = manager.weapons[7]
	slot.mag = 1
	for tick in 200:
		await process_frame
		match tick:
			18: Input.action_press("ads")
			48: Input.action_press("fire")
			49: Input.action_release("fire")
			50:
				Input.action_release("ads")
				Input.action_press("reload")
			51: Input.action_release("reload")
		await RenderingServer.frame_post_draw
		if tick not in [15, 46, 51, 72, 81, 94, 103, 106, 111, 117, 139, 160, 174, 195]:
			continue
		var image := root.get_texture().get_image()
		var path := OS.get_environment("OUT").path_join("pump-%03d.jpg" % tick)
		print(tick, " ", image.get_size(), " FOV ", actor.camera.fov, " ammo ", slot.mag, " remaining ", manager._reload_remaining, " hull ", manager._rifle.pair.rifle.get_node("Shell").visible)
		if image.save_jpg(path, .95) != OK or not manager._rifle or manager.current_slot != 7:
			quit(1)
			return
		if (tick == 46 and slot.mag != 1) or (tick == 72 and slot.mag != 0) or (tick == 195 and slot.mag != 6):
			quit(1)
			return
	quit()
