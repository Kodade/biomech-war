extends SceneTree
## Offline contact sheet. Use a disposable profile with OUT set to a writable folder.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.scaling_3d_scale = 1.0
	var camera := Camera3D.new()
	camera.fov = 78
	root.add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("777983")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	camera.environment = env
	var lamp := DirectionalLight3D.new()
	lamp.layers = 2
	lamp.rotation_degrees = Vector3(-40, 28, 0)
	lamp.light_energy = 2.6
	root.add_child(lamp)
	var mount := Node3D.new()
	root.add_child(mount)
	var rifle: Node3D = load("res://scripts/weapon_models.gd")._build_ar15()
	rifle.get_node("Gloves").free()
	mount.add_child(rifle)
	var arms := load("res://assets/realism/arms/resistance.glb").instantiate() as Node3D
	mount.add_child(arms)
	var player := arms.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for mesh in mount.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2
	camera.cull_mask = 2
	for pose in ["rest", "rolled", "Release", "Magazine", "side", "Open", "mag_side"]:
		mount.position = Vector3(.24,-.20,-.44)
		mount.rotation.z = 0
		if pose != "rest":
			mount.position += Vector3(-.08,-.04,.05)
			mount.rotation.z = .45
		if pose in ["side", "Open", "mag_side"]:
			mount.transform = Transform3D(Basis(Vector3.UP, 1.1), Vector3(0,.04,-.53))
			camera.fov = 45
		player.play("Magazine" if pose == "mag_side" else pose if player.has_animation(pose) else "Grip")
		player.seek(player.current_animation_length, true)
		player.pause()
		for i in 5:
			await RenderingServer.frame_post_draw
		var path: String = OS.get_environment("OUT") + "/" + pose + ".png"
		print(path, " ", root.get_texture().get_size())
		root.get_texture().get_image().save_png(path)
	quit()
