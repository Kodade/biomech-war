extends SceneTree
## Headless contract plus optional bounded in-game comparisons.
const Light := preload("res://scripts/realism/vault_light.gd")
const Kit := preload("res://scripts/vault/kit.gd")
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)


func run() -> void:
	check(Light.enabled(PackedStringArray()), "default on")
	check(not Light.enabled(PackedStringArray(["--rifle-study"])), "study room")
	check(not Light.enabled(PackedStringArray(["--legacy-presentation"])), "legacy room")
	check(Light.enabled(PackedStringArray(["--realism"])), "opt in")
	check(not Light.enabled(PackedStringArray(["--legacy-presentation", "--realism"])), "rollback")
	var arena := Node3D.new()
	var room := Kit.new()
	arena.add_child(room)
	var cool := room.fill(Vector3.ZERO, Kit.BLUE, 4.6, 7.8)
	var key := DirectionalLight3D.new()
	arena.add_child(key)
	var fill := OmniLight3D.new()
	var beam := SpotLight3D.new()
	var masks := [key.light_cull_mask, cool.light_cull_mask, beam.light_cull_mask]
	Light.equip(arena, fill, beam, true)
	check(fill.light_energy < 1 and cool.light_cull_mask == masks[1] + 2, "cool fixture")
	check(key.light_cull_mask == masks[0] - 2 and beam.light_cull_mask == masks[2] - 2, "no overlap")
	Light.equip(arena, fill, beam, false)
	check([key.light_cull_mask, cool.light_cull_mask, beam.light_cull_mask] == masks, "restore")
	arena.free()
	fill.free()
	beam.free()
	var lab := preload("res://scripts/server_lab/room.gd").new()
	preload("res://scripts/realism/vault_details.gd").build(lab)
	check(lab.get_child_count() == 4, "three batches and one runoff mesh")
	for detail in lab.get_children():
		check(detail is GeometryInstance3D and detail.cast_shadow == 0, "visual only")
		if detail is MeshInstance3D:
			for point in detail.mesh.get_faces():
				check(absf(point.x) >= 1.0, "dry center")
	lab.free()
	var output := OS.get_environment("VAULT_OUT")
	if not output.is_empty():
		await capture(output)
	print("Vault light ", "FAIL" if failed else "PASS")
	quit(int(failed))


func capture(output: String) -> void:
	var config := root.get_node("GameConfig")
	config.bot_count = 0
	config.starting_primary = "AR-15"
	config.graphics.msaa = Viewport.MSAA_2X
	root.msaa_3d = Viewport.MSAA_2X
	for map in ["bio_vault", "sector7_ruins"]:
		seed(59593)
		config.selected_map_id = map
		change_scene_to_file("res://scenes/%s.tscn" % map)
		await scene_changed
		var actor := current_scene.get_node("Player")
		while actor.is_spawn_protected():
			await process_frame
		var active: bool = map == "bio_vault" and Light.enabled()
		print("Map ", map, " frame ", Engine.get_frames_drawn(), " fill ", actor._view_fill.light_energy)
		check(is_equal_approx(actor._view_fill.light_energy, 0.68 if active else 2.8), map)
		check(actor.realism_active == Light.enabled(), "pair activation")
		check(bool(actor._flashlight.light_cull_mask & 2) != active, "flashlight layer")
		if map == "bio_vault":
			var shapes := FileAccess.open(output + "/geometry.txt", FileAccess.WRITE)
			for col in current_scene.find_children("*", "CollisionShape3D", true, false):
				shapes.store_line(str(col.global_transform, col.shape.get_debug_mesh().get_aabb()))
			shapes.close()
			actor.set_physics_process(false)
			for pose in [["aisle", 0, 21.5, 0], ["warm", -2.15, 18.25, 0.52], ["door", 0, 12, 0], ["cool", 0, 3.55, 0]]:
				actor.position = Vector3(pose[1], 0, pose[2])
				actor.rotation.y = pose[3]
				for i in 20:
					await process_frame
				paused = true
				for scale in [40, 50, 67, 100]:
					root.scaling_3d_scale = scale * 0.01
					for body in [false, true]:
						actor.hud._set_bodycam(body)
						for flash in [false, true]:
							if actor.is_flashlight_on() != flash:
								actor._toggle_flashlight()
							for i in 3:
								await RenderingServer.frame_post_draw
							var frame := root.get_texture().get_image()
							var file := "%s/%s-%d-b%d-f%d.png" % [output, pose[0], scale, int(body), int(flash)]
							check(frame.get_size() == Vector2i(1280, 720) and frame.save_png(file) == OK, file)
				paused = false
			actor.weapon_manager.switch_slot(2)
			check(actor.realism_active == active, "MP5 activation")
			check(is_equal_approx(actor._view_fill.light_energy, .68 if active else 2.8), "MP5 fill")
			# Force a real fallback now that every standard slot supports both rigs.
			actor.weapon_manager._rifle_assets = null
			actor.weapon_manager.switch_slot(1)
			check(not actor.realism_active, "missing assets")
			check(is_equal_approx(actor._view_fill.light_energy, 2.8), "slot fallback")
			check(bool(actor._flashlight.light_cull_mask & 2), "flashlight restored")
		unload_current_scene()
		await process_frame
		await process_frame
