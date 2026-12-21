extends SceneTree
## Run through tools/rifle_walk.sh using fixed 60 Hz and a disposable profile.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var config := root.get_node("GameConfig")
	var args := OS.get_cmdline_user_args()
	var matrix := args.has("--matrix")
	if matrix:
		# Exercise actual camera aspects instead of the default 16:9 letterbox.
		root.content_scale_size = root.size
		config.base_fov = OS.get_environment("ROUTE_FOV").to_float()
		root.get_node("ProfileManager").comfort.reticle = 3
	config.camera_shake_scale = 0.0 if args.has("--still") else 1.0
	config.bodycam_filter = not args.has("--no-filter")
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
	const Light := preload("res://scripts/realism/vault_light.gd")
	var realism := Light.enabled(args)
	var study := Light.mode(args) == Light.Mode.STUDY
	var study_script := load("res://scripts/rifle_pose.gd")
	if output.is_empty() or study != is_instance_of(manager._reload_pose, study_script):
		printerr("Missing output folder or unexpected rifle pose")
		quit(1)
		return
	var trace := FileAccess.open(output + "/trace.csv", FileAccess.WRITE)
	trace.store_line("tick,x,z,yaw,fov,slot,ammo,reserve,reload,palm_x,palm_y,mag_x,mag_y,muzzle_x,muzzle_y,crouch,eye,actor,leg,wall,tip_gap,grip_mm,shake_x,shake_y,roll,ads")
	while player.is_spawn_protected():
		await process_frame
	# Only the articulated shell, never a bot, physics body or peer.
	var actor = load("res://scripts/character_rig.gd").new()
	current_scene.add_child(actor)
	actor.setup("Man", "Biomech Infiltrator")
	actor.set_weapon_model("ar15")
	actor.rotation.y = -PI / 2
	actor.hide()
	if not actor.find_children("*", "CollisionObject3D").is_empty():
		quit(1)
		return
	player.position = Vector3(-.7, 0.1, 22)
	var rest_left := {}
	var rest_right := {}
	var hold: Vector3
	var pixels := Vector2(root.size) / root.get_visible_rect().size
	player.hud.visible = not args.has("--clean")
	if player.hud._filter.visible != config.bodycam_filter:
		printerr("Unexpected bodycam state")
		quit(1)
		return
	var start := Engine.get_frames_drawn()
	print("Route start ", start)
	if realism and manager._rifle:
		manager._rifle.contact.connect(func(cue):
			print("Contact ", cue, " ", Engine.get_frames_drawn() - start, " remaining ", manager._reload_remaining))
	var shots := 0
	for tick in 900:
		player.rotation.y = .39 * (1.0 - smoothstep(180, 222, tick)) + PI / 2 * (
				smoothstep(540, 576, tick) + 1.5 * smoothstep(720, 755, tick))
		actor.visible = tick >= 360 and tick < 474
		if actor.visible:
			actor.position = Vector3((tick - 411) * .085, 0, 4.6)
			actor.update_locomotion(1.0 / 60, 5.1, false)
		match tick:
			0, 576: Input.action_press("move_forward")
			18: Input.action_press("move_right")
			57: Input.action_release("move_right")
			87, 539, 665: Input.action_release("move_forward")
			225: Input.action_press("ads")
			270, 765: Input.action_press("fire")
			288, 766: Input.action_release("fire")
			320: Input.action_release("ads")
			359: Input.action_press("move_forward", .59)
			360, 785:
				await process_frame
				Input.action_press("reload")
			361, 786: Input.action_release("reload")
			604:
				if not args.has("--fast"):
					Input.action_press("move_forward", .42)
			668: Input.action_press("crouch")
			715: Input.action_release("crouch")
			835: manager.switch_slot(2)
			867: manager.switch_slot(1)
		var sample := tick in [50, 250, 280, 389, 398, 411, 425, 434, 470, 664, 704, 899]
		# Keep every physics step. Only matrix stills need the 3D render pass.
		if matrix:
			root.disable_3d = not sample
		await RenderingServer.frame_post_draw
		var pose = manager._reload_pose
		var imported: bool = manager._rifle != null
		if not is_equal_approx(player._view_fill.light_energy, .68 if imported else 2.8):
			printerr("Unexpected view fill at tick ", tick)
			quit(1)
			return
		if imported != realism or (
				not imported and (not pose or not pose.hand or not pose.magazine
				or (manager.current_slot == 1 and study != is_instance_of(pose, study_script)))):
			printerr("Unexpected weapon at tick ", tick)
			quit(1)
			return
		var palm: Vector2
		var mag: Vector2
		var grip := 0.0
		var wall := 2.0
		var tip_gap := 2.0
		if imported:
			wall = manager._rifle.clearance
			# West chamber face is x = -6 + half the 0.6 m wall thickness.
			tip_gap = manager._active_muzzle.global_position.x + 5.7
			var pair = manager._rifle.pair
			var rig: Skeleton3D = pair.rig
			var wrist := rig.get_bone_global_pose(rig.find_bone("Wrist_L"))
			var right := rig.get_bone_global_pose(rig.find_bone("Wrist_R")).origin
			# The MP5 has its own locked grip. Keep the original AR reference on return.
			var slot: int = manager.current_slot
			if not rest_left.has(slot):
				rest_left[slot] = wrist.origin
				rest_right[slot] = right
			grip = right.distance_to(rest_right[slot])
			var elapsed: float = 1.9 - manager._reload_remaining
			if elapsed <= .21 or elapsed >= 1.78:
				grip = maxf(grip, wrist.origin.distance_to(rest_left[slot]))
			elif elapsed >= .47 and elapsed <= 1.55:
				var local: Vector3 = pair.rifle.get_node("Magazine").transform.affine_inverse() * wrist.origin
				if tick == 389:
					hold = local
				grip = maxf(grip, local.distance_to(hold))
			palm = camera.unproject_position(rig.to_global(wrist.origin))
			# The MP5 magazine is segmented beneath a pivot.
			var magazine: MeshInstance3D = pair.rifle.get_node("Magazine").get_child(12) if slot == 2 else pair.rifle.get_node("Magazine")
			mag = camera.unproject_position(magazine.to_global(magazine.get_aabb().get_center()))
		else:
			palm = camera.unproject_position(pose.hand.get_node("Palm").global_position)
			mag = camera.unproject_position(pose.magazine.get_child(0).global_position)
		var muzzle := camera.unproject_position(manager._active_muzzle.global_position)
		palm *= pixels
		mag *= pixels
		muzzle *= pixels
		var rifle: Dictionary = manager.weapons[1]
		trace.store_csv_line(PackedStringArray([tick, player.position.x, player.position.z,
				player.rotation.y, camera.fov, manager.current_slot, rifle.mag, rifle.reserve,
				manager._reload_remaining, palm.x, palm.y, mag.x, mag.y, muzzle.x, muzzle.y,
				int(player.is_crouched()), camera.global_position.y,
				actor.position.x if actor.visible else -99, actor.left_foot.global_position.y,
				wall, tip_gap, grip * 1000, camera.position.x, camera.position.y,
				camera.rotation.z, int(player.is_aiming())]))
		if tick == 300:
			shots = 30 - rifle.mag
		if (sample if matrix else tick % 2 == 0):
			var frame := root.get_texture().get_image()
			if matrix and tick in [250, 280]:
				var sum := Vector2.ZERO
				var count := 0
				for x in range(-4, 4):
					for y in range(-4, 4):
						var c := frame.get_pixelv(root.size / 2 + Vector2i(x, y))
						if c.r > c.g + .15 and c.b > c.g + .1:
							count += 1
							sum += Vector2(x + .5, y + .5)
				print("Dot ", tick, " ", count, " ", sum.length() / maxi(1, count))
			var path := output + "/%03d.jpg" % (tick if matrix else tick / 2)
			if frame.get_size() != root.size or frame.save_jpg(path, 0.95) != OK:
				printerr("Capture failed ", frame.get_size())
				quit(1)
				return
	trace.close()
	var ok: bool = shots == 4 and manager._cooldown <= 0 and manager.current_slot == 1 and not manager._reloading \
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
