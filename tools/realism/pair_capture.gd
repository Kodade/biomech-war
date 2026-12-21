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
	camera.add_child(pair)
	var hip := camera.fov
	for label in ["hip", "ads", "roll", "Release", "Magazine", "regrip", "side", "contact", "partial"]:
		var lift := .7 if label == "partial" else 1.0
		camera.fov = 56 if label == "ads" else hip
		pair.transform = Transform3D(Basis.IDENTITY, Vector3(.24,-.20,-.44))
		if label == "ads":
			pair.position = Vector3(0,-.082,-.28)
		elif label in ["side", "contact"]:
			pair.transform = Transform3D(Basis(Vector3.UP, 1.1), Vector3(0,.04,-.53))
			camera.fov = 45
		elif label != "hip":
			pair.position += Vector3(.005,.078,-.10) * lift
			pair.rotation.z = -.82 * lift
		var pose := "Grip"
		if label in ["Magazine", "contact"]:
			pose = "Magazine"
		elif label == "Release":
			pose = "Release"
		pair.player.play(pose)
		pair.player.seek(pair.player.current_animation_length, true)
		pair.player.pause()
		if label in ["roll", "Release", "Magazine", "regrip", "partial"]:
			pair.fit_support_sleeve(lift)
		for frame in 5:
			await RenderingServer.frame_post_draw
		var path := OS.get_environment("OUT").path_join(label + ".png")
		var frame := root.get_texture().get_image()
		if frame.get_size() != Vector2i(1280,720) or frame.save_png(path) != OK:
			quit(1)
			return
		print(label, " FOV ", camera.fov, " near ", camera.near)
	quit()
