extends SceneTree
## Probe the imported skin without depending on GPU readback or running gameplay.

func _initialize() -> void:
	verify.call_deferred()

static func deform(mesh: MeshInstance3D, rig: Skeleton3D) -> PackedVector3Array:
	var transforms: Array[Transform3D] = []
	for i in mesh.skin.get_bind_count():
		var index := rig.find_bone(mesh.skin.get_bind_name(i))
		assert(index >= 0)
		transforms.append(rig.get_bone_global_pose(index) * mesh.skin.get_bind_pose(i))
	var arrays := mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var mixed := 0
	for i in points.size():
		var pos := Vector3.ZERO
		var total := 0.0
		for j in 4:
			var k := 4*i+j
			pos += (transforms[joints[k]] * points[i]) * weights[k]
			total += weights[k]
		assert(absf(total-1) < .001 and pos.is_finite())
		if weights[4*i+1] > .02:
			mixed += 1
		points[i] = pos
	assert(mixed > 100)
	return points

func verify() -> void:
	quit(1)
	var arms: Node3D = load("res://assets/realism/arms/resistance.glb").instantiate()
	root.add_child(arms)
	assert(arms.transform.is_equal_approx(Transform3D.IDENTITY))
	assert(arms.find_children("*","CollisionObject3D",true,false).is_empty())
	var skeletons := arms.find_children("*","Skeleton3D",true,false)
	assert(skeletons.size()==1)
	var rig: Skeleton3D = skeletons[0]
	var player: AnimationPlayer = arms.find_children("*","AnimationPlayer",true,false)[0]
	assert(rig.get_bone_count() == 38)
	for side in ["L", "R"]:
		for digit in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			var parent := rig.find_bone("Wrist_" + side)
			assert(parent >= 0)
			for n in range(1, 4):
				var joint := rig.find_bone("%s%d_%s" % [digit, n, side])
				assert(joint >= 0 and rig.get_bone_parent(joint) == parent)
				parent = joint
	var glove: MeshInstance3D = arms.find_child("Glove", true, false)
	var mat: StandardMaterial3D = glove.get_active_material(0)
	assert(mat.normal_enabled and mat.ao_enabled)
	for tex in [mat.albedo_texture, mat.normal_texture, mat.roughness_texture, mat.ao_texture]:
		assert(tex and tex.get_width() == 1024)
	for mesh in arms.find_children("*", "MeshInstance3D", true, false):
		assert(mesh.get_node(mesh.skeleton) == rig and mesh.skin.get_bind_count() == 38)
		var arrays: Array = mesh.mesh.surface_get_arrays(0)
		assert(arrays[Mesh.ARRAY_TEX_UV] and arrays[Mesh.ARRAY_TANGENT])
	var rest := PackedVector3Array()
	for clip in ["Grip", "Release", "Open", "StraightTrigger", "Magazine", "Twist"]:
		assert(player.has_animation(clip))
		player.play(clip)
		assert(is_equal_approx(player.current_animation_length, 1.0 / 3.0))
		if clip == "Release":
			player.seek(player.current_animation_length * .5, true)
			rig.force_update_all_bone_transforms()
			var midway := deform(glove, rig)
			var travel := 0.0
			for j in rest.size():
				travel = maxf(travel, midway[j].distance_to(rest[j]))
			assert(travel > .015 and travel < .065)
			assert(check_contacts(midway, clip))
		player.seek(player.current_animation_length, true)
		rig.force_update_all_bone_transforms()
		# Test both elbow pivots against the 78 degree hip and rolled camera frusta.
		for side in ["L", "R"]:
			var elbow := rig.get_bone_global_pose(rig.find_bone("Forearm_" + side)).origin
			for roll in [0.0, .45]:
				var relative := elbow.rotated(Vector3.BACK, roll) + Vector3(.24, -.20, -.44)
				if roll > 0:
					relative += Vector3(-.08, -.04, .05)
				var half_height := -relative.z * tan(deg_to_rad(39))
				assert(absf(relative.y) > half_height + .05 or absf(relative.x) > half_height * 16 / 9 + .05)
		var pts := deform(glove, rig)
		assert(pts.size() > 1000)
		if clip == "Grip":
			rest = pts
		var left := 0.0
		var right := 0.0
		for i in rest.size():
			var travel := rest[i].distance_to(pts[i])
			if rest[i].z < -.1:
				left = maxf(left, travel)
			elif rest[i].z > 0 and rest[i].x > 0:
				right = maxf(right, travel)
		print(clip, " support and firing travel (m) ", left, " ", right)
		if clip != "Grip":
			assert(right > .015)
			if clip == "StraightTrigger":
				assert(left < .0001)
			else:
				assert(left > .03)
		if clip != "Twist":
			assert(check_contacts(pts, clip))
	arms.free()
	print("PASS Resistance skin, maps, contacts and six pose clips")
	quit(0)


# Signed clearance in mm. Negative values indicate compression into a proxy.
func clearance(p: Vector3, center: Vector3, half_size: Vector3) -> float:
	var q := (p - center).abs() - half_size
	return maxf(q.x, maxf(q.y, q.z))


func check_contacts(points: PackedVector3Array, clip: String) -> bool:
	var grip := INF
	var rail := INF
	var receiver := INF
	var guard := INF
	var mag := INF
	var lip := INF
	var plate := INF
	var radius := 140.0 / .45
	var base := Vector3(0, -35-radius*sin(.45), -35-radius+radius*cos(.45))
	for vertex in points:
		var p := vertex * 1000
		var local := (p - Vector3(0,-82,102)).rotated(Vector3.RIGHT, deg_to_rad(22))
		grip = minf(grip, clearance(local, Vector3.ZERO, Vector3(16,52.5,22)))
		rail = minf(rail, clearance(p, Vector3(0,11,-210), Vector3(26,26,120)))
		rail = minf(rail, clearance(p, Vector3(0,-18,-210), Vector3(11,5,110)))
		receiver = minf(receiver, clearance(p, Vector3(0,-20,30), Vector3(22,21,80)))
		receiver = minf(receiver, clearance(p, Vector3(0,14,20), Vector3(24,22,110)))
		guard = minf(guard, clearance(p, Vector3(0,-52,45), Vector3(9,3,27.5)))
		if clip == "Magazine":
			lip = minf(lip, clearance(p, Vector3(-19,-41,-35), Vector3(4,3.5,39)))
			local = (p - base).rotated(Vector3.RIGHT, -.45)
			plate = minf(plate, clearance(local, Vector3.ZERO, Vector3(15.5,5.5,33.5)))
			var start := Vector3(0,-35,-35)
			for i in 8:
				var angle := .45 * (i + .5) / 8
				var step := Vector3.DOWN.rotated(Vector3.RIGHT, angle) * 17.5
				local = (p - start - step*.5).rotated(Vector3.RIGHT, -angle)
				mag = minf(mag, clearance(local, Vector3.ZERO, Vector3(13,11.25,31)))
				start += step
	print("Grip, rail, receiver and mag minimum mm ", Vector4(grip,rail,receiver,mag))
	assert(guard >= 0 and receiver >= 0 and grip > -1.2 and grip < 2)
	if clip == "Magazine":
		print("Lip and floorplate clearance mm ", Vector2(lip, plate))
		assert(lip >= 0 and plate >= 0)
		assert(mag > -.5 and mag < 2 and rail > 20)
	else:
		assert(rail >= 0 and rail < 2)
	return true
