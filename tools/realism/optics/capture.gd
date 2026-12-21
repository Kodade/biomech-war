extends SceneTree
## Bounded neutral-light check of the actual local manager, HUD and lens.
var slots := [3, 8]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	var armored := OS.get_cmdline_user_args().has("--infiltrator")
	config.character_skin = "Biomech Infiltrator" if armored else "Human Resistance"
	config.starting_primary = "AR-15"
	if OS.get_cmdline_user_args().has("--carbines"):
		slots = [2, 1]
		config.begin_field_trial(config.SoloSession.R6)
	config.controls.options.toggle_ads = false
	var comfort = root.get_node("ProfileManager").comfort
	comfort.reticle = 0 if slots.has(1) else 3
	comfort.bold = false
	if slots.has(1) and OS.get_cmdline_user_args().has("--sector"):
		config.bot_count = 0
		config.graphics.scale_percent = 100
		change_scene_to_file("res://scenes/sector7_ruins.tscn")
		await scene_changed
		await vault(current_scene.get_node("Player"))
		return
	if OS.get_cmdline_user_args().has("--vault"):
		config.bot_count = 0
		config.selected_map_id = "bio_vault"
		config.graphics.scale_percent = 100
		change_scene_to_file("res://scenes/bio_vault.tscn")
		await scene_changed
		await vault(current_scene.get_node("Player"))
		return
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	manager.set_process(false)
	if not manager._rifle:
		quit(1)
		return
	var camera: Camera3D = actor.camera
	root.scaling_3d_scale = 1.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("777983")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	camera.environment = env
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-40, 28, 0)
	lamp.light_energy = 2.6
	arena.add_child(lamp)
	for slot in slots:
		manager.weapons[slot].unlocked = true
		manager.switch_slot(slot)
		manager._rifle.clearance = 2
		var gun = manager._rifle.pair.rifle
		var sight = gun.find_child("Sight", true, false)
		for label in ["hip", "cycle", "return", "raise", "align", "ads", "kick", "lower", "reload", "seat", "handle", "rest", "locked"]:
			if (label == "handle" and slot > 2) or (label == "locked" and slot != 3):
				continue
			var delta := .9
			match label:
				"cycle", "kick":
					manager._fire_once(manager.weapons[slot])
					delta = {1: .046, 2: .028, 3: .043, 8: .49}[slot]
				"locked":
					manager.weapons[slot].mag = 1
					manager._fire_once(manager.weapons[slot])
					delta = .45
				"raise":
					Input.action_press("ads")
					camera.fov = manager.weapons[slot].get("ads_fov", 56) if slot != 8 else 38
					delta = .10
				"align":
					camera.fov = manager.weapons[slot].get("ads_fov", 56) if slot != 8 else 25
					delta = .084
				"ads":
					camera.fov = manager.weapons[slot].get("ads_fov", 56) if slot != 8 else 22
				"lower":
					Input.action_release("ads")
					camera.fov = 62
					delta = .1
				"reload":
					camera.fov = 78
					if slot <= 2:
						manager.weapons[slot].mag = 0
					manager._reloading = true
					manager._reload_remaining = manager.weapons[slot].reload_time
					delta = manager._reload_remaining * .37
				"seat":
					delta = manager.weapons[slot].reload_time * (.26 if slot <= 2 else .32)
				"handle":
					delta = manager.weapons[slot].reload_time * .19
				"rest":
					delta = 1.5
			manager._process(delta)
			for frame in 4:
				await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var size := image.get_size()
			var projection := camera.unproject_position(sight.global_position) * Vector2(size) / root.get_visible_rect().size
			print(slot, label, " ", size, " sight offset ", projection - Vector2(size)/2)
			if label == "ads" and projection.distance_to(Vector2(size)/2) > 1:
				quit(1)
				return
			var path := OS.get_environment("OUT").path_join(str(slot)+label+str(size.y)+".png")
			if image.save_png(path) != OK:
				quit(1)
				return
	quit()


# Live physics, input, camera interpolation, bodycam and lighting at 60 Hz.
func vault(actor) -> void:
	var manager = actor.weapon_manager
	if not slots.has(1):
		actor.position = Vector3(-.7, .1, 22)
	actor._spawn_protect_timer = 0
	for slot in slots:
		manager.weapons[slot].unlocked = true
		manager.switch_slot(slot)
		for tick in 185:
			await process_frame
			match tick:
				18: Input.action_press("ads")
				48: Input.action_press("fire")
				49: Input.action_release("fire")
				55: Input.action_release("ads")
				126: Input.action_press("reload")
				127: Input.action_release("reload")
			await RenderingServer.frame_post_draw
			if tick not in [15, 23, 26, 46, 51, 62, 77, 100, 160, 181]:
				continue
			var image := root.get_texture().get_image()
			var path := OS.get_environment("OUT").path_join("%s%d-%03d.jpg" % ["sector" if slot <= 2 else "vault",slot,tick])
			if image.save_jpg(path, .95) != OK or not manager._rifle:
				quit(1)
				return
			var w: Dictionary = manager.weapons[slot]
			if (tick > 48 and w.mag != w.mag_size - 1) or (tick > 126 and not manager._reloading):
				quit(1)
				return
			print(slot, " ", tick, " FOV ", actor.camera.fov, " ammo ", manager.weapons[slot].mag, " reload ", manager._reloading)
	quit()
