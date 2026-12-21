extends SceneTree
## Exercise the actual camera and local inventory. A wrist-only check misses
## the open ends of the imported arms at wide hip FOV.
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	config.starting_primary = "AR-15"
	var slots := [1, 2, 3, 4, 7, 8, 9]
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		config.character_skin = skin
		var actor = load("res://scenes/player.tscn").instantiate()
		arena.add_child(actor)
		actor.set_physics_process(false)
		var manager = actor.weapon_manager
		manager.set_process(false)
		for slot in slots:
			manager.weapons[slot].unlocked = true
			manager.switch_slot(slot)
			if manager.current_slot != slot or not manager._rifle:
				push_error("Missing imported rig for slot %d" % slot)
				quit(1)
				return
			manager._rifle.clearance = 2
			for fov in [60, 78, 105, 110]:
				actor.camera.fov = fov
				manager._rifle.reset()
				manager._process(.8)
				check_ends(manager, 0)
				if slot == 9:
					continue
				manager.weapons[slot].mag = 0
				manager._reloading = true
				for step in range(1, 50):
					var duration: float = manager.weapons[slot].reload_time
					manager._reload_remaining = duration * (51 - step) / 50
					manager._process(duration / 50)
					check_ends(manager, step)
				manager._reloading = false
			check_chain(manager._rifle.pair)
		print(skin, " slots ", slots, " failures ", failures)
		actor.queue_free()
		await process_frame
	quit(1 if failures else 0)


func check_ends(manager, step: int) -> void:
	var rig: Skeleton3D = manager._rifle.pair.rig
	var camera: Camera3D = manager.camera
	var eye := camera.global_transform.affine_inverse() * rig.global_transform
	var slope := tan(deg_to_rad(camera.fov * .5))
	# Reserve a 60 mm sphere for the cut ring, including folds and seams.
	var margin := .060 * eye.basis.y.length() * sqrt(1 + slope * slope)
	for side in ["Upper_L", "Upper_R"]:
		var end := eye * rig.get_bone_global_pose(rig.find_bone(side)).origin
		if end.y + margin >= end.z * slope:
			failures += 1
			push_error("Exposed %s slot %d FOV %s step %d" % [side, manager.current_slot, camera.fov, step])


func check_chain(pair) -> void:
	var rig: Skeleton3D = pair.rig
	var before: Array[Transform3D] = []
	for i in rig.get_bone_count():
		before.append(rig.get_bone_global_pose(i))
	# Force both cut ends into view. Every descendant must stay planted.
	pair.fit_sleeves(Transform3D(Basis.IDENTITY, Vector3.FORWARD * 1.5))
	for i in rig.get_bone_count():
		var after := rig.get_bone_global_pose(i)
		var moved := after.origin.distance_to(before[i].origin) > .00001
		if moved != (rig.get_bone_parent(i) == -1) or not after.basis.is_equal_approx(before[i].basis):
			failures += 1
			push_error("Unexpected sleeve fit on " + rig.get_bone_name(i))
