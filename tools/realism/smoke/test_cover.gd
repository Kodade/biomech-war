extends SceneTree
## Rendered regression. A black/white target makes transmitted contrast
## measurable even if the environment or smoke tint changes.

const Smoke := preload("res://scripts/projectile_smoke.gd")
var failed := false


func _initialize():
	_run.call_deferred()


func _check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok


func _run():
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	var target := Node3D.new()
	world.add_child(target)
	for side in [-1, 1]:
		var panel := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(5, 5, 0.1)
		panel.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color.WHITE if side > 0 else Color.BLACK
		panel.material_override = mat
		panel.position = Vector3(side * 2.5, 1.5, 0)
		target.add_child(panel)
	var bot = load("res://scripts/biomech_bot.gd").new()
	world.add_child(bot)
	bot.set_physics_process(false)
	bot.position = Vector3(20, 0, 0)
	var hud = load("res://scripts/hud.gd").new()
	world.add_child(hud)
	hud.visible = false
	var cloud = Smoke.spawn_smoke_volume(world, Vector3.ZERO)
	_check(cloud.get_smoke_radius() == 5.5 and cloud.get_node("CloudLifetimeTimer").wait_time == 10.0, "radius and duration")
	await create_timer(1.6).timeout
	paused = true
	# Exclude random haze. The deterministic dome must provide cover by itself.
	cloud.get_node("SmokeHazeParticles").visible = false
	for z in [7, 0, -7]:
		camera.position = Vector3(0, 1.5, z)
		target.position.z = -7 if z >= 0 else 7
		camera.look_at(target.position + Vector3.UP * 1.5)
		_check(hud._smoke_hides_enemy(camera, target), "HUD suppression z=%d" % z)
		_check(bot._is_sight_blocked_by_smoke(camera.position, target.position), "bot cover z=%d" % z)
		cloud.visible = false
		var clear: float = await _contrast()
		cloud.visible = true
		var covered: float = await _contrast()
		_check(clear > 0.6 and covered < 0.05, "z=%d contrast %.3f -> %.3f" % [z, clear, covered])
	# Check a nearby silhouette in both directions, including at the cloud edge.
	# Distances are to the front of the 10 cm panel. Each limit is below
	# the measured contrast of the old puff material at that location.
	for sample in [Vector3(-2, .30, .70), Vector3(-2, .45, .70),
			Vector3(-5, .30, .60), Vector3(2, .30, .80), Vector3(6, 1.10, .55)]:
		camera.position = Vector3(0, 1.5, sample.x)
		target.position.z = sample.x - signf(sample.x) * (sample.y + .05)
		camera.look_at(target.position + Vector3.UP * 1.5)
		cloud.visible = false
		var clear: float = await _contrast()
		cloud.visible = true
		var covered: float = await _contrast()
		_check(clear > .9 and covered < sample.z, "near z=%.1f range %.2f m contrast %.3f -> %.3f" % [sample.x, sample.y, clear, covered])
	# Cross the front surface of puff 7. Clipped entry faces expose the target.
	for child in cloud.get_children():
		if child is MeshInstance3D:
			child.visible = child.name == &"SmokePuff_7"
	var puff = cloud.get_node("SmokePuff_7")
	target.position.z = -7
	camera.rotation = Vector3.ZERO
	for cm in [20, 10, 5, 0, -5, -10, -20]:
		camera.position = puff.position + Vector3.BACK * (puff.scale.z + cm * 0.01)
		var contrast: float = await _contrast()
		_check(contrast < 0.6, "puff entry %d cm contrast %.3f" % [cm, contrast])
	# Follow the same puff out. A clipped back face restores full target
	# contrast in one step instead of clearing gradually before the near plane.
	var previous := 0.0
	for cm in range(60, -11, -2):
		camera.position = puff.position + Vector3.FORWARD * (puff.scale.z - cm * 0.01)
		var contrast: float = await _contrast()
		_check(cm == 60 or absf(contrast - previous) < .15, "puff exit %d cm contrast %.3f" % [cm, contrast])
		previous = contrast
	_check(previous > .90, "clear after puff exit")
	cloud.deactivate()
	_check(not hud._smoke_hides_enemy(camera, target), "HUD recovers")
	_check(not bot._is_sight_blocked_by_smoke(camera.position, target.position), "bot sight recovers")
	paused = false
	world.queue_free()
	await process_frame
	quit(1 if failed else 0)


func _contrast() -> float:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var mid := image.get_size() / 2
	var dx := Vector2i(image.get_width() / 20, 0)
	return absf(image.get_pixelv(mid - dx).get_luminance() - image.get_pixelv(mid + dx).get_luminance())
