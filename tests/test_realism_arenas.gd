extends SceneTree
## Run both modes with ARENA_OUT set to compare gameplay manifests.
const Details := preload("res://scripts/realism/arena_details.gd")
const Light := preload("res://scripts/realism/vault_light.gd")
const Smoke := preload("res://scripts/projectile_smoke.gd")
# Standing camera, opposing feet and pitch. The first lane also gets a smoke pass.
const ROUTES := {
	"sector7_ruins": [
		["tunnel", Vector3(0, 0, 11), Vector3(0, 0, -6), -0.08],
		["drain", Vector3(5, 0, 8), Vector3(5, 0, 3), -0.37],
		["ramp", Vector3(28, 0, 0), Vector3(15, 4.4, 0), 0.22],
		["overpass", Vector3(15, 4.4, 0), Vector3(-12, 4.4, 0), -0.09]],
	"foundry_09": [
		["floor", Vector3(-16, 0, 6), Vector3(-16, 0, -6), -0.08],
		["bath", Vector3(-17, 0, 3), Vector3(-21, 0, 0), 0.12],
		["gallery", Vector3(12, 4, 14), Vector3(-9, 4, 14), -0.14],
		["pour", Vector3(-13, 4, 14), Vector3(-21, 0, 0), -0.22]],
	"deadlock_bridge": [
		["sniper", Vector3(6.5, 0, 25), Vector3(6.5, 0, -18), -0.035],
		["convoy", Vector3(-4, 0, -11), Vector3(-3.5, 0, -4), -0.17],
		["lower", Vector3(12, -5, 15), Vector3(12, -5, -12), -0.04],
		["harbor", Vector3(-12, -5, 7), Vector3(-45, -5, 0), 0.04]],
	"switchyard_12": [
		["mail", Vector3(-12, 0, 14), Vector3(-12, 0, 5), -0.18],
		["end-a", Vector3(0, 0, 15), Vector3(0, 0, 11), -0.12],
		["end-b", Vector3(0, 0, -15), Vector3(0, 0, -11), -0.12],
		["bars-a", Vector3(-4.5, 0, 15.5), Vector3(-4.5, 0, 11), -0.56],
		["bars-b", Vector3(-4.5, 0, -15.5), Vector3(-4.5, 0, -11), -0.56],
		["service", Vector3(10.5, 0, -14), Vector3(10.5, -2, 1), -0.24]]
}
var failed := false
var output := OS.get_environment("ARENA_OUT")


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)


func manifest(map: String) -> String:
	var yard := map == "switchyard_12"
	var lines := PackedStringArray([str(current_scene.get_player_spawn_points()),
		str(current_scene._pickups() if yard else current_scene._get_pickup_defs()),
		str(current_scene._bots(1) if yard else current_scene._get_bot_spawns())])
	for shape in current_scene.find_children("*", "CollisionShape3D", true, false):
		if shape.get_parent() is StaticBody3D or shape.get_parent().name.begins_with("Pickup_"):
			lines.append(str(shape.global_transform, shape.shape.get_class(), shape.shape.get_debug_mesh().get_aabb(), shape.disabled))
	for sign_node in current_scene.find_children("*", "Label3D", true, false):
		if sign_node.get_parent() == current_scene:
			lines.append(str(sign_node.text, sign_node.transform))
	return "\n".join(lines)


# Use the same eye and chest heights as the HUD. Exclude combatant bodies
# so a spawn roll cannot obstruct the static map check.
func check_lanes(map: String) -> void:
	var world: World3D = current_scene.get_world_3d()
	var excluded: Array[RID] = []
	for body in current_scene.find_children("*", "CharacterBody3D", true, false):
		excluded.append(body.get_rid())
	for pose in ROUTES[map]:
		if pose[0] not in ["tunnel", "overpass", "floor", "gallery", "sniper", "lower", "mail", "service"]:
			continue
		var eye: Vector3 = pose[1] + Vector3.UP * 1.65
		var chest: Vector3 = pose[2] + Vector3.UP * 1.35
		var query := PhysicsRayQueryParameters3D.create(eye, chest, 1, excluded)
		check(world.direct_space_state.intersect_ray(query).is_empty(), pose[0] + " sightline")
		var volume := Smoke.SmokeVolume.new()
		volume.position = eye.lerp(chest, 0.5)
		current_scene.add_child(volume)
		volume.add_to_group("smoke_volume")
		check(Smoke.blocks_segment(self, eye, chest), pose[0] + " blocked")
		volume.free()
		check(not Smoke.blocks_segment(self, eye, chest), pose[0] + " cleared")


# Inspect the source batches before the headless renderer discards transforms.
func check_ramp_paint() -> void:
	var bridge := preload("res://scripts/ruins/overpass.gd").new()
	bridge._walkway()
	var stripes := 0
	for batch in bridge._batches.values():
		for part in batch:
			var pose: Transform3D = part[0]
			if is_equal_approx(absf(pose.origin.z), 2.18) and pose.basis.x.length() > 8.0:
				stripes += 1
	check(stripes == (0 if Light.enabled() else 2), "continuous ramp paint only in legacy")
	bridge.free()

	var details := Details.new()
	details.rng.seed = 71209
	details._ruins()
	for side in [-1, 1]:
		for edge in [-1, 1]:
			var covered := 0.0
			for part in details.batches[Details.MATTE]:
				var pose: Transform3D = part[0]
				if pose.origin.x * side > 0 and is_equal_approx(pose.origin.z * edge, 2.18):
					covered += pose.basis.x.length()
			check(covered > 2.0 and covered < 8.0, "broken ochre shoulder")
	details.free()


func run() -> void:
	check_ramp_paint()
	var config := root.get_node("GameConfig")
	config.bot_count = 1
	config.starting_primary = "AR-15"
	var graphical := DisplayServer.get_name() != "headless"
	var selected := OS.get_environment("ARENA_ONLY")
	check(selected.is_empty() or ROUTES.has(selected), "recognized map")
	for map in ROUTES:
		if not selected.is_empty() and selected != map:
			continue
		seed(71209)
		config.selected_map_id = map
		if map == "switchyard_12":
			check(config.begin_switchyard(false, false, false), "private layout")
		change_scene_to_file("res://scenes/%s.tscn" % map)
		await scene_changed
		await process_frame
		await process_frame
		check(current_scene.has_node("ArenaDetails") == (graphical and Light.enabled()), map)
		var before := manifest(map)
		if map == "switchyard_12":
			for cue in ["<  MAIL", "MAIL  >", "SERVICE  >", "<  SERVICE", "END A", "END B"]:
				check(before.contains(cue), cue)
		if not output.is_empty():
			var file := FileAccess.open(output + "/" + map + ".txt", FileAccess.WRITE)
			file.store_string(before)
			file.close()
		var details := Details.new()
		current_scene.add_child(details)
		details.build(map)
		check(details.get_child_count() in [2, 3, 4], "batch count")
		for item in details.get_children():
			if item is OmniLight3D:
				check(map == "foundry_09" and item.light_cull_mask == 2 and not item.shadow_enabled, "gun only")
			else:
				check(item is MultiMeshInstance3D and item.cast_shadow == 0, "static dressing")
		check(before == manifest(map), "unchanged geometry, spawns, pickups and patrols")
		await physics_frame
		check_lanes(map)
		details.free()
		if graphical and not output.is_empty():
			await capture(map)
	unload_current_scene()
	for i in 4:
		await process_frame
	print("Arena details ", "FAIL" if failed else "PASS")
	quit(int(failed))


func save_frame(path: String) -> void:
	var frame := root.get_texture().get_image()
	check(frame.get_size() == Vector2i(1280, 720) and frame.save_png(path) == OK, path)


func capture(map: String) -> void:
	var actor := current_scene.get_node("Player")
	var bot := current_scene.get_node("Bot_0")
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	while actor.is_spawn_protected():
		await process_frame
	actor.set_physics_process(false)
	await RenderingServer.frame_post_draw
	var first_frame := Engine.get_frames_drawn()
	var expected := 0
	for route in ROUTES[map]:
		var path := output + "/" + map + "-" + str(route[0])
		var start: Vector3 = route[1]
		var target: Vector3 = route[2]
		actor.position = start
		actor.rotation.y = Vector3.FORWARD.signed_angle_to((target - start) * Vector3(1, 0, 1), Vector3.UP)
		actor.head_pivot.rotation.x = route[3]
		bot.visible = route[0] in ["tunnel", "floor", "gallery", "sniper", "lower",
			"mail", "service", "overpass", "convoy", "ramp"]
		bot.position = target if bot.visible else Vector3(0, 0, 0)
		var details := current_scene.get_node_or_null("ArenaDetails")
		if details:
			details.hide()
		# Replay the same first move in legacy so animated scenery and the
		# match clock have advanced equally at every live capture.
		await measure(actor, start, target, map + " " + route[0] + (" hidden" if details else " warmup"))
		if details:
			details.show()
		await measure(actor, start, target, map + " " + route[0] + " live")
		expected += 148
		check(Engine.get_frames_drawn() - first_frame == expected, path + " frame")
		print("CAPTURE ", map, " ", route[0], " ", Engine.get_frames_drawn())
		save_frame(path + ".png")
		if route == ROUTES[map][0]:
			check(actor.hud._has_enemy_line_of_sight(actor.camera, actor, bot), map + " clear")
			var smoke := Smoke.spawn_smoke_volume(current_scene, start.lerp(target, 0.5))
			for i in 90:
				await RenderingServer.frame_post_draw
			expected += 90
			check(Engine.get_frames_drawn() - first_frame == expected, path + " smoke frame")
			print("CAPTURE ", map, " ", route[0], "-smoke ", Engine.get_frames_drawn())
			check(actor.hud._smoke_hides_enemy(actor.camera, bot), map + " smoke")
			save_frame(path + "-smoke.png")
			smoke.free()


func measure(actor: Node3D, start: Vector3, target: Vector3, label: String) -> void:
	actor.position = start
	for i in 14:
		await RenderingServer.frame_post_draw
	var times: Array[float] = []
	var previous := Time.get_ticks_usec()
	for i in 60:
		actor.position = start + start.direction_to(target) * (i / 120.0)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - previous) / 1000.0)
		previous = now
	times.sort()
	print("ROUTE ", label, " median/p95 ms ", times[30], " ", times[56])
