extends SceneTree
## Exercise the detached factory and imported triangles without starting a match.
const Pair := preload("res://scripts/realism/rifle_pair.gd")
const SkinProbe := preload("res://tests/test_resistance_rig.gd")


func _initialize() -> void:
	verify.call_deferred()


func verify() -> void:
	quit(1)
	var gun := Pair._scene(Pair.RIFLE)
	var arms := Pair._scene(Pair.ARMS)
	assert(Pair._scene("res://assets/realism/missing.glb") == null)
	assert(Pair._assemble(null, arms) == null and Pair._assemble(gun, null) == null)
	assert(Pair._assemble(arms, gun) == null)
	var arm_faults := ["rig", "clip", "box", "unskinned", "tiny"]
	for defect in ["axis", "missing", "size", "pivot", "physics"] + arm_faults:
		var arm_fault: bool = defect in arm_faults
		var model := (arms if arm_fault else gun).instantiate()
		match defect:
			"axis": model.get_node("GripLeft").rotation.x = 0
			"missing": model.get_node("Sight").free()
			"size": model.get_node("Receiver").mesh = BoxMesh.new()
			"pivot": model.get_node("Action").position.z = .05
			"physics":
				var body := StaticBody3D.new()
				model.add_child(body)
				body.owner = model
			"rig": model.get_node("Resistance/Skeleton3D").set_bone_name(0, "Broken")
			"clip": model.get_node("AnimationPlayer").remove_animation_library("")
			"box":
				var box := BoxMesh.new()
				box.size = Vector3.ONE * .05
				model.get_node("Resistance/Skeleton3D/Glove").mesh = box
			"unskinned", "tiny":
				var glove := model.get_node("Resistance/Skeleton3D/Glove") as MeshInstance3D
				var arrays := glove.mesh.surface_get_arrays(0)
				if defect == "unskinned":
					arrays[Mesh.ARRAY_BONES] = null
					arrays[Mesh.ARRAY_WEIGHTS] = null
				else:
					arrays[Mesh.ARRAY_VERTEX] = Transform3D.IDENTITY.scaled(Vector3.ONE * .1) * arrays[Mesh.ARRAY_VERTEX]
				var replacement := ArrayMesh.new()
				replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				glove.mesh = replacement
		var broken := PackedScene.new()
		assert(broken.pack(model) == OK)
		model.free()
		assert(Pair._assemble(gun if arm_fault else broken, broken if arm_fault else arms) == null, defect)

	var pair = Pair.create()
	assert(pair and not pair.get_parent())
	root.add_child(pair)
	assert(pair.bone_rests.size() == 38 and pair.rests.size() == 10)
	for mesh in pair.find_children("*", "MeshInstance3D", true, false):
		assert(mesh.layers == 2 and mesh.cast_shadow == 0 and mesh.gi_mode == 0)
	for label in ["Action", "Magazine"]:
		var part := pair.rifle.get_node(label) as Node3D
		part.position += Vector3.BACK * .055 if label == "Action" else Vector3(-.018,-.123,.008)
		assert(pair.rests[label] == Transform3D.IDENTITY)
		part.transform = pair.rests[label]
	var sight: Vector3 = pair.rests["Sight"].origin + Vector3(0,-.082,-.28)
	assert(sight.x == 0 and is_zero_approx(sight.y))
	assert(pair.rifle.get_node("Receiver").mesh.get_aabb().end.z < .28 - .05)
	var faces := PackedVector3Array()
	for label in ["Receiver", "Action", "Magazine", "Lens"]:
		faces.append_array(pair.rifle.get_node(label).mesh.get_faces())
	# Work in millimetres for small triangle intersections.
	for i in faces.size():
		faces[i] *= 1000
	var solid := TriangleMesh.new()
	assert(solid.create_from_faces(faces))
	var rig: Skeleton3D = pair.rig
	var initial := PackedVector3Array()
	for pose in ["Grip", "Open", "StraightTrigger", "Release", "Magazine", "Grip"]:
		for lift in [0.0, .25, .5, .7, .75, 1.0]:
			# Resample from authored tracks so the previous elbow fit cannot accumulate.
			pair.player.play(pose)
			pair.player.seek(pair.player.current_animation_length, true)
			pair.player.pause()
			pair.transform = Transform3D(Basis(Vector3.BACK, -.82 * lift),
					Vector3(.24,-.20,-.44) + Vector3(.005,.078,-.10) * lift)
			var wrist := rig.find_bone("Wrist_L")
			var planted := rig.get_bone_global_pose(wrist)
			pair.fit_support_sleeve(lift)
			assert(rig.get_bone_global_pose(wrist).is_equal_approx(planted))
			for side in ["L", "R"]:
				var end: Vector3 = pair.transform * rig.get_bone_global_pose(rig.find_bone("Upper_"+side)).origin
				assert(end.y + .06 < end.z * tan(deg_to_rad(39)), pose + side)
			var skin := skin_faces(rig)
			assert(clear_skin(skin, solid, faces), "%s lift %s" % [pose, lift])
			if pose == "Grip" and lift == 1.0:
				if initial.is_empty():
					initial = skin
				else:
					for i in skin.size():
						assert(skin[i].distance_to(initial[i]) < .01)
		print(pose, " clear on all surfaces at six roll samples")
	pair.free()
	print("PASS detached rifle pair, rejection, sleeve framing and regrip")
	quit(0)


# Merge all surfaces into one acceleration structure per sample.
func skin_faces(rig: Skeleton3D) -> PackedVector3Array:
	var skin := PackedVector3Array()
	for mesh: MeshInstance3D in rig.get_children():
		var vertices: PackedVector3Array
		if mesh.name in [&"Carapace", &"Titanium", &"Status"]:
			vertices = rigid_vertices(mesh, rig)
		else:
			vertices = SkinProbe.deform(mesh, rig)
		var indices: PackedInt32Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		for index in indices:
			skin.append(vertices[index] * 1000)
	return skin


func clear_skin(skin: PackedVector3Array, solid: TriangleMesh, faces: PackedVector3Array) -> bool:
	var surface := TriangleMesh.new()
	assert(surface.create_from_faces(skin))
	return clear_edges(skin, solid) and clear_edges(faces, surface)


# Test both directions so narrow protrusions through a broad face also fail.
func clear_edges(faces: PackedVector3Array, target: TriangleMesh) -> bool:
	for i in range(0, faces.size(), 3):
		for edge in 3:
			var hit := target.intersect_segment(faces[i+edge], faces[i+(edge+1)%3])
			if not hit.is_empty():
				print("Intersection in mm ", hit)
				return false
	return true


# Unlike the fabric probe, require one full influence per hard-shell vertex.
func rigid_vertices(mesh: MeshInstance3D, rig: Skeleton3D) -> PackedVector3Array:
	var poses: Array[Transform3D] = []
	for i in mesh.skin.get_bind_count():
		var bone := rig.find_bone(mesh.skin.get_bind_name(i))
		poses.append(rig.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(i))
	var arrays := mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	for i in points.size():
		assert(weights[4*i] == 1.0)
		points[i] = poses[joints[4*i]] * points[i]
	return points
