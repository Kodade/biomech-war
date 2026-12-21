extends SceneTree
const SkinTest := preload("res://tests/test_resistance_rig.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	config.controls.options.toggle_ads = false
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		config.character_skin = skin
		var actor = load("res://scenes/player.tscn").instantiate()
		current_scene.add_child(actor)
		actor.set_physics_process(false)
		actor._spawn_protect_timer = 0
		var manager = actor.weapon_manager
		manager.set_process(false)
		if OS.get_cmdline_user_args().has("--missing-arms"):
			manager._rifle_assets.sleeves = null
		manager.grant_rpg()
		for slot in [4, 9]:
			manager.switch_slot(slot)
			await process_frame
			print(skin, slot)
			if OS.get_cmdline_user_args().has("--missing-arms") or OS.get_cmdline_user_args().has("--legacy-presentation"):
				check(not manager._rifle and manager._viewmodel_root.get_child(0).has_node("Gloves"), "legacy gloves")
				continue
			var kit = manager._rifle
			check(kit != null, "adapter present")
			if not kit:
				continue
			check(not kit.pair.rifle.has_node("Gloves") and not actor._fp_sleeves.get_child(0).visible, "one set of arms")
			check(kit.pair.find_children("*", "CollisionObject3D", true, false).is_empty(), "no collision")
			for part in kit.pair.find_children("*", "MeshInstance3D", true, false):
				check(part.layers == 2, "local mesh")
			contacts(kit)
			aim(manager, kit)
			if slot == 4:
				rockets(manager, kit)
			else:
				plasma(manager, kit)
			actor._die("test")
			check(not manager.visible and not manager._muzzle_light.visible, "death")
			actor._respawn(actor.global_position)
			actor._spawn_protect_timer = 0
			manager.set_process(false)
			check(manager.visible and not manager._reloading, "respawn")
		actor.free()
	print("Power failures ", failures)
	quit(1 if failures else 0)


func contacts(kit) -> void:
	var rig = kit.pair.rig
	var gun = kit.pair.rifle
	var worst := {}
	var frames := 144 if kit.round_node else 340
	var saved: Dictionary = kit.slot.duplicate()
	for i in frames + 1:
		var t := float(i) / frames if kit.round_node else 0.0
		if kit.round_node:
			kit.slot.mag = 0
		else:
			kit.slot.heat = minf(100, floorf(i * 7.0 / 60) * 7.5) if i < 120 else maxf(0, 100-(i-120) * 28.0 / 60)
			kit.slot.overheated = i >= 120 and i < 252
		kit.pose(t)
		var points := SkinTest.deform(rig.get_node("Glove"), rig)
		var gaps := {}
		for part in gun.find_children("*", "MeshInstance3D", true, false):
			# Only fins move relative to a Phase-40 grip. Keep checking
			# both locks and the full fin travel on every cooling frame.
			if i > 0 and not kit.round_node and not kit.fins.has(part) and part.name not in [&"PistolGrip", &"Foregrip"]:
				continue
			if not part.is_visible_in_tree():
				continue
			var pose: Transform3D = part.transform
			if part.get_parent() == kit.round_node:
				pose = kit.round_node.transform * pose
			var box: AABB = part.mesh.get_aabb()
			var half := box.size * .5
			var center := pose * box.get_center()
			var inv := pose.basis.inverse()
			var nearest := INF
			var flat := INF
			var bounds := (pose * box).grow(.006)
			for point in points:
				if not bounds.has_point(point):
					continue
				var p := inv * (point-center)
				var d := p.abs()-half
				if part.mesh is CylinderMesh:
					var radius := lerpf(part.mesh.bottom_radius, part.mesh.top_radius, clampf(.5 + .5 * p.y / half.y, 0, 1))
					d = Vector3(Vector2(p.x, p.z).length()-radius, d.y, -1)
				var distance := d.max(Vector3.ZERO).length() + minf(0, d[d.max_axis_index()])
				nearest = minf(nearest, distance * 1000)
				# A point on the actual flat face of the 6 mm beveled box
				# gives an upper bound on the glove-to-surface distance.
				if part.name in [&"RearGrip", &"PistolGrip", &"Foregrip", &"Collar"]:
					var face := half - Vector3.ONE * .006
					var axis := d.max_axis_index()
					face[axis] = half[axis]
					var closest := p.abs().min(face)
					closest[axis] = half[axis]
					flat = minf(flat, p.abs().distance_to(closest) * 1000)
			check(nearest >= -1.2, "compression %s frame %d %.3f" % [part.name, i, nearest])
			gaps[part.name] = flat
			if nearest < worst.get(part.name, [10])[0]:
				worst[part.name] = [nearest, i, part.position]
		check(gaps.get("RearGrip", gaps.get("PistolGrip")) <= 5, "trigger lock %d" % i)
		if not kit.round_node or t <= .09 or t >= .94:
			check(gaps.Foregrip <= 5, "support lock %d" % i)
		elif t >= .34 and t <= .73:
			check(gaps.Collar <= 5, "collar lock %d" % i)
		if i in [0, 50, 88, 105, 144]:
			print(i, " ", gaps.get("RearGrip", gaps.get("PistolGrip")), " ", gaps.Foregrip, " ", gaps.get("Collar"))
	print(worst)
	kit.slot.merge(saved, true)
	kit.reset()


func aim(manager, kit) -> void:
	var actor = manager.owner_player
	var config = root.get_node("GameConfig")
	config.camera_shake_scale = 0
	manager._process(1)
	var source: Vector3 = manager._get_muzzle_world_position()
	kit.clearance = .4
	manager._process(.25)
	check(-actor.camera.to_local(manager._active_muzzle.global_position).z < .4, "cover")
	check(source.is_equal_approx(manager._get_muzzle_world_position()), "stable source")
	kit.clearance = 2
	Input.action_press("ads")
	manager._process(1)
	var sight := actor.camera.unproject_position(kit.sight.global_position) as Vector2
	var center := actor.camera.unproject_position(actor.camera.to_global(Vector3.FORWARD)) as Vector2
	check(sight.distance_to(center) < 1 and kit.sight.visible and not actor.hud._ch_top.visible, "centered aim")
	manager._recoil_rot.x = .2
	manager._process(.01)
	check(kit.sight.visible, "zero shake")
	Input.action_release("ads")
	manager._process(1)
	config.camera_shake_scale = 1
	check(not kit.sight.visible and actor.hud._ch_top.visible, "release")


func rockets(manager, kit) -> void:
	var w: Dictionary = kit.slot
	check(w.mag == 1 and w.reserve == 2, "crate")
	manager._fire_once(w)
	current_scene.get_child(-1).free()
	check(w.mag == 0 and not kit.round_node.visible and manager._cooldown == 1.4, "empty tube")
	manager._process(2)
	var cues := []
	kit.contact.connect(func(label): cues.append(label))
	for fraction in [.12, .5, .91, 1.0]:
		cues.clear()
		manager._reloading = true
		manager._reload_remaining = w.reload_time
		manager._process(w.reload_time * fraction)
		if fraction == .5:
			var count: int = manager.weapons[5].mag
			manager._quick_tactical(5)
			check(manager.weapons[5].mag == count-1, "quick throw")
			current_scene.get_child(-1).free()
		elif fraction < 1:
			manager._cancel_reload()
		if fraction < 1:
			check(w.mag == 0 and w.reserve == 2 and not kit.round_node.visible, "abort")
		else:
			check(w.mag == 1 and w.reserve == 1 and kit.round_node.visible, "transfer")
			check(cues == ["release", "out", "seat", "bolt", "grip"], "long frame")
		check(not manager._reloading and kit.pair.transform.is_equal_approx(Transform3D.IDENTITY), "rest")
	manager._fire_once(w)
	current_scene.get_child(-1).free()
	manager._reloading = true
	manager._reload_remaining = w.reload_time * .4
	manager._process(.02)
	manager.switch_slot(5)
	manager.switch_slot(4)
	check(not manager._reloading and not manager._rifle.round_node.visible, "swap abort")
	manager.grant_rocket_only()
	manager._process(1)
	check(manager._rifle.round_node.visible and w.reserve == 2, "replenish")


func plasma(manager, kit) -> void:
	var w: Dictionary = kit.slot
	var cues := []
	kit.contact.connect(func(label): cues.append(label))
	check(kit.fins.size() == 10 and w.heat == 0, "cold")
	manager._cooldown = 0
	for i in 14:
		manager._fire_once(w)
		current_scene.get_child(-1).free()
		check(w.heat == minf(100, (i + 1) * 7.5), "heat per shot")
		if i < 13:
			manager._process(w.fire_rate)
	check(w.overheated and cues == ["vent"] and kit.fins[0].rotation.z != 0, "cutoff")
	var count := current_scene.get_child_count()
	manager._fire_once(w)
	check(current_scene.get_child_count() == count, "locked")
	var timer: Timer
	for child in manager.get_children():
		if child is Timer and child.wait_time == 2.2:
			timer = child
	check(timer != null, "vent clock")
	manager._process(1)
	check(w.heat == 72 and w.overheated, "cooling")
	timer.timeout.emit()
	manager._process(.01)
	check(not w.overheated and cues == ["vent", "grip"], "release")
	manager.switch_slot(4)
	manager._process(.5)
	manager.switch_slot(9)
	check(w.heat < 60 and manager._rifle.core.emission.r > .4, "hot re-equip")
	manager.grant_plasma_only()
	manager._process(.016)
	check(w.heat == 0 and manager._rifle.fins[0].rotation.z == 0, "pickup reset")
