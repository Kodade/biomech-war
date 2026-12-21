extends SceneTree
## Sample the local manager at fixed reload ticks. Use a disposable profile and OUT.


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var config := root.get_node("GameConfig")
	config.character_skin = "Biomech Infiltrator"
	config.starting_primary = "AR-15"
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	var manager = actor.weapon_manager
	manager.set_process(false)
	if not manager._rifle or not manager._rifle.pair.rig.has_node("Status"):
		quit(1)
		return
	root.scaling_3d_scale = 1.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("777983")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	actor.camera.environment = env
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-40, 28, 0)
	lamp.light_energy = 2.6
	arena.add_child(lamp)
	manager._rifle.clearance = 2.0
	manager._process(.71)
	manager.weapons[1].mag = 0
	manager._reloading = true
	manager._reload_remaining = 1.9
	var frames := {0:"held", 12:"release", 20:"reach", 29:"grasp", 41:"pull",
			53:"exchange", 64:"fetch", 74:"seat", 86:"bolt", 102:"return", 115:"rest"}
	for tick in 116:
		if tick > 0:
			manager._process(1.0 / 60)
		if not frames.has(tick):
			continue
		for frame in 6:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var path := OS.get_environment("OUT").path_join("ar-%03d-%s.png" % [tick, frames[tick]])
		if image.get_size() != Vector2i(1280, 720) or image.save_png(path) != OK:
			quit(1)
			return
		print(path)
	quit(0 if manager.weapons[1].mag == 30 and not manager._reloading else 1)
