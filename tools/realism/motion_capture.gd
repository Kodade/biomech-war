extends SceneTree
## Offline only. Retain the actual Player camera, remove gameplay and its lights.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var actor = load("res://scenes/player.tscn").instantiate()
	root.add_child(actor)
	var camera: Camera3D = actor.camera
	camera.reparent(root, false)
	for child in camera.get_children():
		child.free()
	actor.free()
	camera.current = true
	camera.cull_mask = 2
	root.scaling_3d_scale = 1.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("777983")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	camera.environment = env
	var lamp := DirectionalLight3D.new()
	lamp.light_cull_mask = 2
	lamp.rotation_degrees = Vector3(-40, 28, 0)
	lamp.light_energy = 2.6
	root.add_child(lamp)
	var pair = preload("res://scripts/realism/rifle_pair.gd").create()
	var carry := Node3D.new()
	camera.add_child(carry)
	carry.position = Vector3(.24, -.20, -.44)
	carry.add_child(pair)
	var motion := preload("res://scripts/realism/rifle_motion.gd").new(pair)
	var stills := {"25pct": .475, "42pct": .798, "57pct": 1.083, "regrip": 1.83}
	for i in 115 + stills.size():
		var label: String = "%03d" % i if i < 115 else stills.keys()[i - 115]
		motion.sample(stills.get(label, i / 60.0), true)
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("OUT").path_join(label + ".png")
		var frame := root.get_texture().get_image()
		if frame.get_size() != Vector2i(1280,720) or frame.save_png(path) != OK:
			quit(1)
			return
	print("Captured 115 frames and four stills FOV ", camera.fov, " near ", camera.near)
	quit()
