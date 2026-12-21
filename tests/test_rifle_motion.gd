extends "res://tests/test_rifle_pair.gd"
const Motion := preload("res://scripts/realism/rifle_motion.gd")


func verify() -> void:
	quit(1)
	if OS.get_cmdline_user_args().has("--infiltrator"):
		root.get_node("GameConfig").character_skin = "Biomech Infiltrator"
	var pair = Pair.create()
	root.add_child(pair)
	var motion := Motion.new(pair)
	var rig: Skeleton3D = pair.rig
	if rig.has_node("Ripstop"):
		var cloth: MeshInstance3D = rig.get_node("Ripstop")
		assert(cloth.mesh.resource_path == Pair.CUFFS and cloth.get_active_material(0))
	var left := rig.find_bone("Wrist_L")
	var right := rig.find_bone("Wrist_R")
	var mag: Node3D = pair.rifle.get_node("Magazine")
	var action: Node3D = pair.rifle.get_node("Action")
	var start := snapshot(pair)
	var firing := rig.get_bone_global_pose(right)
	var support := rig.get_bone_global_pose(left)
	# Repeated shots must target the same pose without moving the action.
	motion.press_trigger(1)
	var pressed := snapshot(pair)
	assert(pressed != start and action.transform == pair.rests.Action)
	motion.press_trigger(1)
	assert(snapshot(pair) == pressed)
	motion.press_trigger(.5)
	assert(snapshot(pair) != pressed and snapshot(pair) != start)
	motion.sample(0, false)
	assert(snapshot(pair) == start)
	motion.sample(.475, false)
	var hold := rig.get_bone_global_pose(left)
	assert(hold.origin.distance_to(Vector3(-.0476, -.17898, -.09695)) < .005)
	motion.sample(1.43, true)
	assert(action.position.z > .04)
	motion.sample(1.43, false)
	assert(action.transform == pair.rests.Action)

	# Scrub backwards across ownership changes and interrupt each phase.
	for seconds in [1.83, 1.68, 1.43, 1.083, .89, .798, .475, .311, .142]:
		motion.sample(seconds, true)
		var expected := snapshot(pair)
		motion.sample(0, false)
		assert(snapshot(pair) == start)
		motion.sample(seconds, true)
		assert(snapshot(pair) == expected)
		motion.sample(1.9, true)
		assert(snapshot(pair) == start)

	for frame in 115:
		var t := frame / 60.0
		motion.sample(t, true)
		assert(rig.get_bone_global_pose(right).is_equal_approx(firing))
		var wrist := rig.get_bone_global_pose(left)
		if t <= .21 or t >= 1.78:
			assert(wrist.is_equal_approx(support))
		if t >= .47 and t <= 1.55:
			assert(wrist.is_equal_approx(mag.transform * hold))
		if t <= .50 or t >= 1.23:
			assert(mag.transform == pair.rests.Magazine)
		else:
			assert(mag.position.y < 0)

	# Check actual skinned triangles at contacts and on both clearance arcs.
	var samples := [.17, .25, .32, .401, .452, .46, .475, .55, .798, .89, 1.083, 1.19, 1.43, 1.567, 1.64, 1.72, 1.83]
	if OS.get_cmdline_user_args().has("--dense"):
		for i in 115:
			samples.append(i / 60.0)
	for press in [.5, 1.0]:
		motion.sample(0, false)
		motion.press_trigger(press)
		check_clearance(pair, "press %s" % press)
	for t in samples:
		motion.sample(t, true)
		check_clearance(pair, "reload %s" % t)
	pair.free()
	print("PASS rifle motion, locks, arbitrary seeks, cancel, clearance and exact rest")
	quit(0)


func check_clearance(pair: Pair, label: String) -> void:
	var faces := PackedVector3Array()
	for part_name in ["Receiver", "Action", "Magazine", "Lens"]:
		var part: MeshInstance3D = pair.rifle.get_node(part_name)
		faces.append_array(part.transform * part.mesh.get_faces())
	for i in faces.size():
		faces[i] *= 1000
	var solid := TriangleMesh.new()
	assert(solid.create_from_faces(faces))
	var skin := skin_faces(pair.rig)
	assert(clear_skin(skin, solid, faces), "Skin crossing at %s" % label)


func snapshot(pair: Pair) -> Array:
	var result := [pair.transform]
	for part in pair.rifle.get_children():
		result.append(part.transform)
	for i in pair.rig.get_bone_count():
		result.append(pair.rig.get_bone_pose(i))
	return result
