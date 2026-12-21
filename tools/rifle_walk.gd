extends SceneTree
## Run through tools/rifle_walk.sh using fixed 60 Hz and a disposable profile.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var config := root.get_node("GameConfig")
	config.bot_count = 0
	config.selected_map_id = "bio_vault"
	config.starting_primary = "AR-15"
	config.graphics.scale_percent = 100
	config.graphics.msaa = Viewport.MSAA_2X
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_2X
	seed(59593)
	change_scene_to_file("res://scenes/bio_vault.tscn")
	await scene_changed
	var player := current_scene.get_node("Player")
	var manager: Node = player.weapon_manager
	var camera: Camera3D = player.camera
	var output := OS.get_environment("RIFLE_OUT")
	var realism := OS.get_cmdline_user_args().has("--realism")
	var study := OS.get_cmdline_user_args().has("--rifle-study")
	var study_script := load("res://scripts/rifle_pose.gd")
	if output.is_empty() or study != is_instance_of(manager._reload_pose, study_script):
		printerr("Missing output folder or unexpected rifle pose")
		quit(1)
		return
	var trace := FileAccess.open(output + "/trace.csv", FileAccess.WRITE)
	trace.store_line("tick,x,z,yaw,fov,slot,ammo,reserve,reload,palm_x,palm_y,mag_x,mag_y,muzzle_x,muzzle_y")
	while player.is_spawn_protected():
		await process_frame
	player.position = Vector3(0, 0.1, 22)
	player.hud.visible = not OS.get_cmdline_user_args().has("--clean")
	var start := Engine.get_frames_drawn()
	print("Route start ", start)
	if realism and manager._rifle:
		manager._rifle.contact.connect(func(cue):
			print("Contact ", cue, " ", Engine.get_frames_drawn() - start, " remaining ", manager._reload_remaining))
	var shots := 0
	for tick in 900:
		player.rotation.y = 0.22 * (1.0 - smoothstep(145, 215, tick)) + 2.9 * smoothstep(675, 733, tick)
		match tick:
			0, 359: Input.action_press("move_forward")
			22: Input.action_press("move_right")
			51: Input.action_release("move_right")
			99, 448: Input.action_release("move_forward")
			225: Input.action_press("ads")
			270, 739: Input.action_press("fire")
			288, 740: Input.action_release("fire")
			320: Input.action_release("ads")
			360, 760:
				await process_frame
				Input.action_press("reload")
			361, 761: Input.action_release("reload")
			565: Input.action_press("crouch")
			650: Input.action_release("crouch")
			810: manager.switch_slot(2)
			842: manager.switch_slot(1)
		await RenderingServer.frame_post_draw
		var pose = manager._reload_pose
		var imported: bool = manager._rifle != null
		if imported != (realism and manager.current_slot == 1) or (
				not imported and (not pose or not pose.hand or not pose.magazine
				or (manager.current_slot == 1 and study != is_instance_of(pose, study_script)))):
			printerr("Unexpected weapon at tick ", tick)
			quit(1)
			return
		var palm: Vector2
		var mag: Vector2
		if imported:
			var pair = manager._rifle.pair
			var rig: Skeleton3D = pair.rig
			var wrist := rig.get_bone_global_pose(rig.find_bone("Wrist_L"))
			palm = camera.unproject_position(rig.to_global(wrist.origin))
			var magazine: MeshInstance3D = pair.rifle.get_node("Magazine")
			mag = camera.unproject_position(magazine.to_global(magazine.get_aabb().get_center()))
		else:
			palm = camera.unproject_position(pose.hand.get_node("Palm").global_position)
			mag = camera.unproject_position(pose.magazine.get_child(0).global_position)
		var muzzle := camera.unproject_position(manager._active_muzzle.global_position)
		var rifle: Dictionary = manager.weapons[1]
		trace.store_csv_line(PackedStringArray([tick, player.position.x, player.position.z,
				player.rotation.y, camera.fov, manager.current_slot, rifle.mag, rifle.reserve,
				manager._reload_remaining, palm.x, palm.y, mag.x, mag.y, muzzle.x, muzzle.y]))
		if tick == 300:
			shots = 30 - rifle.mag
		if tick % 2 == 0:
			var frame := root.get_texture().get_image()
			if frame.get_size() != Vector2i(1280, 720) or frame.save_jpg(output + "/%03d.jpg" % (tick / 2), 0.95) != OK:
				printerr("Capture failed ", frame.get_size())
				quit(1)
				return
	trace.close()
	var ok: bool = shots >= 2 and manager.current_slot == 1 and not manager._reloading \
			and manager.weapons[1].mag == 29 and manager.weapons[1].reserve == 120 - shots
	print("Rifle walk ", ok, " shots ", shots, " position ", player.position)
	unload_current_scene()
	await process_frame
	# Movie Maker mixes only on frame advance. Drain the looping arena voices
	# while the driver is still ticking, after the scene has left the tree.
	root.get_node("AudioManager").queue_free()
	for frame in 8:
		await process_frame
	quit(0 if ok else 1)
