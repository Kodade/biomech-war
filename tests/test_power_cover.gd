extends SceneTree
## Reproduce the low wall that clears the barrel but catches the loading hand.
const SkinTest := preload("res://tests/test_resistance_rig.gd")
const STEP := 1.0 / 60
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var light := DirectionalLight3D.new()
	arena.add_child(light)
	light.rotation.x = -.5
	root.get_node("GameConfig").controls.options.toggle_ads = false
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		root.get_node("GameConfig").character_skin = skin
		for distance in [550, 700, 825]:
			await reload_behind_cover(skin, distance)
	print("Cover failures ", failures)
	quit(1 if failures else 0)


func reload_behind_cover(skin: String, distance: int) -> void:
	var actor = load("res://scenes/player.tscn").instantiate()
	current_scene.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var camera: Camera3D = actor.camera
	var manager = actor.weapon_manager
	manager.set_process(false)
	manager.grant_rpg()
	var kit = manager._rifle
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 1, .11)
	shape.shape = box
	wall.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = box.size
	wall.add_child(mesh)
	current_scene.add_child(wall)
	wall.global_transform = camera.global_transform.translated_local(Vector3(0, -.76, -distance / 1000.0))
	await physics_frame
	kit.probe(camera, actor)
	manager._process(.5)
	manager._fire_once(kit.slot)
	current_scene.get_child(-1).free()
	manager._reloading = true
	manager._reload_remaining = kit.slot.reload_time
	var glove_hits := 0
	var round_hits := 0
	var rig: Skeleton3D = kit.pair.rig
	var bounds := AABB(-box.size * .5, box.size)
	var output := "" if DisplayServer.get_name() == "headless" else OS.get_environment("OUT")
	# Stay at hip for 33 frames after transfer, then verify settled ADS.
	for frame in 224:
		if frame == 178:
			Input.action_press("ads")
			camera.fov = 56
		kit.probe(camera, actor)
		manager._process(STEP)
		var local := wall.global_transform.affine_inverse()
		var to_wall := local * rig.global_transform
		for point in SkinTest.deform(rig.get_node("Glove"), rig):
			if bounds.has_point(to_wall * point):
				glove_hits += 1
				break
		if kit.round_node.visible:
			for part in kit.round_node.get_children():
				var hull: AABB = local * part.global_transform * part.mesh.get_aabb()
				if bounds.intersects(hull):
					round_hits += 1
					break
		if frame == 223:
			var sight := camera.unproject_position(kit.sight.global_position)
			var center := camera.unproject_position(camera.to_global(Vector3.FORWARD))
			print(skin, " ", distance, " mm ADS error ", sight.distance_to(center), " px")
			if sight.distance_to(center) >= 1 or not kit.sight.visible or actor.hud._ch_top.visible:
				failures += 1
		if not output.is_empty() and frame in [0, 68, 143, 148, 155, 177, 223]:
			await RenderingServer.frame_post_draw
			var path := output.path_join("%s-%d-%03d.png" % [skin.get_slice(" ", 0), distance, frame])
			if root.get_texture().get_image().save_png(path) != OK:
				failures += 1
	Input.action_release("ads")
	print(skin, " ", distance, " mm glove frames ", glove_hits, " round frames ", round_hits)
	if glove_hits or round_hits or manager._reloading or kit.slot.mag != 1 or kit.slot.reserve != 1:
		failures += 1
	actor.free()
	wall.free()
