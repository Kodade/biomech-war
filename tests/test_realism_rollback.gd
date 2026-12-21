extends SceneTree
## Launch only via run_realism_rollback.py. Each process loads the same profile.
var failures := 0
var phase: String
var image_path := OS.get_environment("ROLLBACK_IMAGE")


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func run() -> void:
	var home := OS.get_environment("ROLLBACK_HOME")
	if home.is_empty() or not OS.get_user_data_dir().begins_with(home + "/"):
		printerr("Use tests/run_realism_rollback.py with a disposable home")
		quit(1)
		return
	phase = OS.get_cmdline_user_args()[0]
	var config = root.get_node("GameConfig")
	var profile = root.get_node("ProfileManager")
	if phase == "seed":
		seed_profile(config, profile)
	else:
		check_settings(config, profile)
		# Save once in each mode before varying the operator in memory.
		profile.save_profile()
		config.starting_primary = "AR-15"
		for skin in ["Human Resistance", "Biomech Infiltrator"]:
			for gender in ["Man", "Woman"]:
				config.character_skin = skin
				config.character_gender = gender
				print(phase, " ", skin, " ", gender)
				await exercise()
				unload_current_scene()
				await process_frame
				if not image_path.is_empty():
					break
			if not image_path.is_empty():
				break
		check_settings(config, profile)
	if not failures:
		print("PASS rollback ", phase)
	quit(1 if failures else 0)


func seed_profile(config, profile) -> void:
	if FileAccess.file_exists("user://profile.cfg"):
		check(false, "refusing to overwrite existing profile")
		return
	config.camera_shake_scale = 0
	config.base_fov = 97
	config.mouse_sensitivity = .003
	config.gamepad_sensitivity = 3.1
	config.graphics.scale_percent = 40
	config.graphics.msaa = Viewport.MSAA_DISABLED
	config.graphics.bath_shadows = false
	profile.comfort.reticle = 2
	profile.comfort.bold = true
	profile.comfort.large_text = true
	profile.comfort.dark_flash = true
	config.controls.options.toggle_ads = true
	config.controls.options.mouse_ads = .7
	config.controls.options.stick_ads = .4
	check(config.controls.assign("slot_7", 0, "k%d" % KEY_K), "bind K")
	check(config.controls.assign("quick_flash", 2, "b%d" % JOY_BUTTON_RIGHT_STICK), "bind R3")
	profile.save_profile()


func check_settings(config, profile) -> void:
	var prefs = profile.comfort
	check(prefs.reticle == 2 and prefs.bold and prefs.large_text and prefs.dark_flash, "comfort")
	check(config.camera_shake_scale == 0 and config.base_fov == 97, "shake and FOV")
	check(config.mouse_sensitivity == .003 and config.gamepad_sensitivity == 3.1, "sensitivity")
	var graphics = config.graphics
	check(graphics.scale_percent == 40 and graphics.msaa == Viewport.MSAA_DISABLED
			and not graphics.bath_shadows, "lower graphics")
	if not image_path.is_empty():
		check(is_equal_approx(root.scaling_3d_scale, .4) and root.msaa_3d == Viewport.MSAA_DISABLED,
				"applied graphics")
	var controls = config.controls
	check(controls.options.toggle_ads, "toggle aim")
	for action in ["slot_7", "quick_flash"]:
		var expected := "k%d" % KEY_K if action == "slot_7" else "b%d" % JOY_BUTTON_RIGHT_STICK
		var events := InputMap.action_get_events(action)
		check(events.any(func(event): return controls.encode(event) == expected), action)


func exercise() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	manager.set_process(false)
	# Simulate failed loads at the factory boundary without touching installed files.
	if phase in ["invalid", "missing"]:
		if phase == "missing":
			manager._rifle_assets.sleeves = null
		else:
			var empty := Node3D.new()
			var invalid := PackedScene.new()
			check(invalid.pack(empty) == OK, "invalid fixture")
			empty.free()
			manager._rifle_assets.gun = invalid
		manager._refresh_viewmodel()
	await process_frame
	var enabled := phase in ["default", "recovered"]
	check(actor.realism_active == enabled and (manager._rifle != null) == enabled, "activation")
	if not enabled:
		check(manager._viewmodel_root.get_child(0).has_node("Gloves/Left"), "ordinary gloves")
	var hud = actor.hud
	check(hud._ch_top.size == Vector2(4, 14) and hud._ch_top.color == root.get_node(
			"ProfileManager").comfort.COLORS[2], "live reticle")
	check(hud.toast_label.get_theme_font_size("font_size") == 22, "live HUD")
	actor._apply_damage_kick(Vector3.RIGHT, true)
	check(actor._hit_kick == Vector2.ZERO and actor.camera.fov == 97, "zero shake and hip FOV")
	actor._update_camera_motion(.016, 0, false)
	check(actor.camera.position.is_zero_approx() and actor.camera.rotation.z == 0, "still camera")
	if not image_path.is_empty():
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = Vector3(-40, 28, 0)
		arena.add_child(lamp)
		manager._process(1.0)
		await capture("hip")
	Input.action_press("ads")
	actor._physics_process(.016)
	Input.action_release("ads")
	await process_frame
	actor._physics_process(1.0)
	manager._process(1.0)
	check(actor.is_aiming() and is_equal_approx(actor.camera.fov, actor.ADS_FOV), "latched ADS")
	check(actor._look_multiplier(false) == .7 and actor._look_multiplier(true) == .4, "aim scales")
	if not image_path.is_empty():
		await capture("ads")
		return
	await check_inventory(actor, manager, arena)
	check(actor.realism_active == enabled and (manager._rifle != null) == enabled, "respawn mode")


func capture(pose: String) -> void:
	for frame in 5:
		await RenderingServer.frame_post_draw
	var path := image_path + "-" + pose + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "HUD still")


func check_inventory(actor, manager, arena) -> void:
	var states := []
	manager.weapon_updated.connect(func(weapon, mag, reserve, reloading):
		states.append([weapon, mag, reserve, reloading]))
	manager.weapons[1].mag = 12
	manager.weapons[1].reserve = 30
	Input.action_press("reload")
	manager._process(.016)
	Input.action_release("reload")
	# Let the reload input edge expire before simulating a new life.
	await process_frame
	manager._process(.8)
	actor._die("fixture")
	check(not manager.visible and not manager._reloading, "death interrupts reload")
	actor._respawn(Vector3.ZERO)
	manager.set_process(false)
	actor._physics_process(1.0)
	manager._process(2.0)
	check(manager.visible and actor.hp == 100 and not actor.is_aiming()
			and is_equal_approx(actor.camera.fov, 97), "respawn restores hip")
	# A visible manager can still contain a hidden model or receiver.
	var part := "Receiver" if manager._rifle else "UpperReceiver"
	var receiver := manager._viewmodel_root.find_child(part, true, false) as MeshInstance3D
	check(receiver != null and receiver.mesh != null and receiver.is_visible_in_tree(),
			"visible rifle receiver after respawn")
	var crate = load("res://scripts/pickup.gd").new()
	crate.position = Vector3(10, 0, 0)
	arena.add_child(crate)
	var away := Vector3.ZERO
	var inside: Vector3 = crate.global_position
	await move_to(actor, away)
	check(crate._active and states.size() == 2, "no pickup outside crate")
	actor.global_position = inside
	for frame in 6:
		await process_frame
		if not crate._active:
			break
	if crate._active:
		check(false, "player overlap must collect ammo")
		return
	# Count from collection, including the trip back through the disabled area.
	var collected := Engine.get_process_frames()
	await move_to(actor, away)
	await move_to(actor, inside)
	await move_to(actor, away)
	check(states == [["AR-15", 12, 30, true], ["AR-15", 12, 30, false],
			["AR-15", 12, 90, false]], "reload, cancel and single pickup")
	check(actor.hud.ammo_label.text == "12" and actor.hud._reserve_label.text == "/ 90", "ammo HUD")
	var timer := crate.get_child(-1) as Timer
	check(timer != null and timer.one_shot and timer.wait_time == 20, "ammo timer")
	# At fixed 60 Hz, sample both sides of the real Timer's deadline.
	while Engine.get_process_frames() - collected < 1198:
		await process_frame
	check(not crate._active and crate._shape.disabled, "no early return")
	for frame in 5:
		await process_frame
	check(crate._active and not crate._shape.disabled and crate._mesh.visible, "crate returns")
	check(manager.weapons[1].mag == 12 and manager.weapons[1].reserve == 90, "inventory stable")
	await move_to(actor, inside)
	print("weapon_updated ", states)
	check(not crate._active and states.size() == 4 and states.back() == ["AR-15", 12, 150, false],
			"re-entry collects exactly once after respawn")
	check(manager.weapons[1].reserve == 150 and actor.hud._reserve_label.text == "/ 150",
			"second pickup reaches inventory and HUD")


# Allow the physics server to flush overlap events and deferred shape changes.
func move_to(actor: CharacterBody3D, destination: Vector3) -> void:
	actor.global_position = destination
	for frame in 4:
		await physics_frame
