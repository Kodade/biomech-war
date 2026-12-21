extends SceneTree
## Bounded neutral-light check of the actual local manager, HUD and lens.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	config.character_skin = "Human Resistance"
	config.starting_primary = "AR-15"
	config.controls.options.toggle_ads = false
	var comfort = root.get_node("ProfileManager").comfort
	comfort.reticle = 3
	comfort.bold = false
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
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
	for label in ["hip", "raise", "ads", "bold", "kick", "wall", "reload"]:
		if label == "raise":
			Input.action_press("ads")
			camera.fov = 56
		if label == "bold":
			comfort.bold = true
		if label == "kick":
			manager._recoil_rot.x = .1
			manager._recoil_offset.z = .055
		if label == "wall":
			manager._rifle.clearance = .4
		if label == "reload":
			Input.action_release("ads")
			manager._rifle.clearance = 2
			camera.fov = 78
			manager.weapons[1].mag = 0
			manager._reloading = true
			manager._reload_remaining = 1.9
		manager._process(.17 if label == "raise" else .001 if label == "kick" else .71)
		for frame in 6:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var size := image.get_size()
		var center := Vector2(size) / 2
		var sight: Node3D = manager._rifle.pair.rifle.get_node("Sight")
		var projection := camera.unproject_position(sight.global_position) * Vector2(size) / root.get_visible_rect().size
		print(label, " ", size, " sight offset ", projection - center)
		if label in ["ads", "bold", "wall", "kick", "raise"]:
			# Exclude the pink HUD bars that still surround an off-axis lens.
			if actor.hud._ch_top.visible != (label == "raise"):
				quit(1)
				return
			var radius := 4 if size.y == 720 else 6
			var total := Vector2.ZERO
			var count := 0
			for x in range(-radius, radius):
				for y in range(-radius, radius):
					var color := image.get_pixelv(Vector2i(center) + Vector2i(x, y))
					if color.r > color.g + .15 and color.b > color.g + .1:
						total += Vector2(x + .5, y + .5)
						count += 1
			var error := total.length() / maxi(count, 1)
			print("pink pixels ", count, " centroid error ", error)
			if (count == 0) != (label == "raise") or error > 1:
				quit(1)
				return
		var path := OS.get_environment("OUT").path_join(label + str(size.y) + ".png")
		if size.y not in [720, 1080] or image.save_png(path) != OK:
			quit(1)
			return
	quit()
